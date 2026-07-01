# gogreen/backend/app/routers/ml.py

"""
Machine Learning API Routes

FIXES vs original:
  1. GET /status               — was missing, mobile app polls this every 10s
  2. Route ordering fixed      — /forecast/next-hours and /forecast/tomorrow
                                 must be registered BEFORE /forecast/{device_id}
                                 otherwise FastAPI matches "next-hours" / "tomorrow"
                                 as a device_id path param and never reaches them
  3. Training accepts JSON body OR query params (mobile sends JSON body)
  4. /anomalies/{device_id}    — alias route added for mobile app path
"""

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from datetime import datetime, timedelta, timezone
from typing import Optional
from pydantic import BaseModel
from app import crud
from app.database import get_db
from ml_models.forecasting import EmissionForecaster
from ml_models.anomaly_detection import AnomalyDetector
import logging

logger = logging.getLogger(__name__)
router = APIRouter()

# ---------------------------------------------------------------------------
# Singletons — loaded once at startup
# ---------------------------------------------------------------------------
forecaster = EmissionForecaster()
detector = AnomalyDetector()

try:
    forecaster.load_model()
    logger.info("[ML] Forecasting model loaded")
except FileNotFoundError:
    logger.warning("[ML] Forecasting model not found — train via POST /train/forecasting")

try:
    detector.load_model()
    logger.info("[ML] Anomaly model loaded")
except FileNotFoundError:
    logger.warning("[ML] Anomaly model not found — train via POST /train/anomaly")


# ---------------------------------------------------------------------------
# Request body (mobile app sends JSON, Swagger sends query params)
# ---------------------------------------------------------------------------
class TrainRequest(BaseModel):
    device_id: str
    days: int = 30
    contamination: float = 0.05


# ===========================================================================
# STATUS
# ===========================================================================

@router.get("/status")
def get_ml_status():
    """Return training status of both models. Mobile polls this every 10s."""
    return {
        "forecasting": {
            "is_trained": forecaster.is_trained,
            "feature_names": forecaster.feature_names if forecaster.is_trained else [],
            "n_features": forecaster.n_features if forecaster.is_trained else 0,
        },
        "anomaly": {
            "is_trained": detector.is_trained,
            "thresholds": detector.thresholds if detector.is_trained else {},
            "num_features": detector.num_features if detector.is_trained else 0,
        },
    }


# ===========================================================================
# TRAINING
# ===========================================================================

@router.post("/train/forecasting")
async def train_forecasting(
    request: Optional[TrainRequest] = None,
    device_id: Optional[str] = Query(None),
    days: int = Query(30, ge=7, le=90),
    db: Session = Depends(get_db),
):
    """Train the emission forecasting model. Accepts JSON body or query params."""
    _device_id = (request.device_id if request else None) or device_id
    _days = (request.days if request else None) or days

    if not _device_id:
        raise HTTPException(status_code=422, detail="device_id is required")

    end_date = datetime.now(timezone.utc)
    start_date = end_date - timedelta(days=_days)
    readings = crud.get_readings_by_date_range(db, _device_id, start_date, end_date)

    if len(readings) < 100:
        raise HTTPException(
            status_code=400,
            detail=f"Insufficient data: {len(readings)} readings (need ≥ 100). "
                   "Run generate_test_data.py first.",
        )

    timestamps = [r.timestamp for r in readings]
    power_values = [r.power for r in readings]
    temp_vals = [r.temperature for r in readings if r.temperature is not None]
    hum_vals = [r.humidity for r in readings if r.humidity is not None]
    use_temp = len(temp_vals) / len(readings) > 0.8
    use_hum = len(hum_vals) / len(readings) > 0.8

    metrics = forecaster.train(
        timestamps=timestamps,
        power_values=power_values,
        temperature_values=temp_vals if use_temp else None,
        humidity_values=hum_vals if use_hum else None,
    )
    forecaster.save_model()

    return {
        "status": "success",
        "message": "Forecasting model trained",
        "device_id": _device_id,
        "training_data_days": _days,
        "metrics": metrics,
    }


@router.post("/train/anomaly")
async def train_anomaly(
    request: Optional[TrainRequest] = None,
    device_id: Optional[str] = Query(None),
    days: int = Query(30, ge=7, le=90),
    contamination: float = Query(0.05, ge=0.01, le=0.2),
    db: Session = Depends(get_db),
):
    """Train the anomaly detection model. Accepts JSON body or query params."""
    _device_id = (request.device_id if request else None) or device_id
    _days = (request.days if request else None) or days
    _contamination = (request.contamination if request else None) or contamination

    if not _device_id:
        raise HTTPException(status_code=422, detail="device_id is required")

    end_date = datetime.now(timezone.utc)
    start_date = end_date - timedelta(days=_days)
    readings = crud.get_readings_by_date_range(db, _device_id, start_date, end_date)

    if len(readings) < 100:
        raise HTTPException(
            status_code=400,
            detail=f"Insufficient data: {len(readings)} readings (need ≥ 100).",
        )

    power_values = [r.power for r in readings]
    current_values = [r.current for r in readings]
    temp_vals = [r.temperature for r in readings if r.temperature is not None]
    flow_vals = [r.flow_rate for r in readings if r.flow_rate is not None]

    new_detector = AnomalyDetector(contamination=_contamination)
    metrics = new_detector.train(
        power_values=power_values,
        current_values=current_values,
        temperature_values=temp_vals if temp_vals else None,
        flow_rate_values=flow_vals if flow_vals else None,
    )
    new_detector.save_model()

    # Replace global singleton so /detect calls use the fresh model immediately
    global detector
    detector = new_detector

    return {
        "status": "success",
        "message": "Anomaly detection model trained",
        "device_id": _device_id,
        "training_data_days": _days,
        "contamination": _contamination,
        "metrics": metrics,
    }


# ===========================================================================
# FORECASTING
# FIX: static routes (/forecast/next-hours, /forecast/tomorrow) MUST come
# before the dynamic route (/forecast/{device_id}) or FastAPI treats the
# literal strings as device_id values.
# ===========================================================================

@router.get("/forecast/next-hours")
async def forecast_next_hours(
    device_id: str = Query(...),
    hours: int = Query(24, ge=1, le=168),
    db: Session = Depends(get_db),
):
    """Forecast power and carbon for next N hours."""
    if not forecaster.is_trained:
        raise HTTPException(status_code=400, detail="Forecasting model not trained.")

    readings = crud.get_latest_readings(db, device_id, limit=100)
    if not readings:
        raise HTTPException(status_code=404, detail="No data found for this device.")

    recent_power = [r.power for r in reversed(readings)]
    recent_temps = [r.temperature for r in reversed(readings) if r.temperature is not None]
    recent_hum = [r.humidity for r in reversed(readings) if r.humidity is not None]
    avg_temp = sum(recent_temps[-10:]) / len(recent_temps[-10:]) if recent_temps else None
    avg_hum = sum(recent_hum[-10:]) / len(recent_hum[-10:]) if recent_hum else None

    start_time = datetime.now(timezone.utc)
    predictions = forecaster.predict_next_hours(
        start_time=start_time,
        hours=hours,
        recent_power_values=recent_power,
        temperature=avg_temp,
        humidity=avg_hum,
    )

    return {
        "device_id": device_id,
        "forecast_start": start_time,
        "forecast_hours": hours,
        "predictions": predictions,
    }


@router.get("/forecast/tomorrow")
async def forecast_tomorrow(
    device_id: str = Query(...),
    db: Session = Depends(get_db),
):
    """Forecast tomorrow's 24-hour energy and carbon totals."""
    if not forecaster.is_trained:
        raise HTTPException(status_code=400, detail="Forecasting model not trained.")

    readings = crud.get_latest_readings(db, device_id, limit=100)
    if not readings:
        raise HTTPException(status_code=404, detail="No data found.")

    recent_power = [r.power for r in reversed(readings)]
    recent_temps = [r.temperature for r in reversed(readings) if r.temperature is not None]
    recent_hum = [r.humidity for r in reversed(readings) if r.humidity is not None]
    avg_temp = sum(recent_temps[-10:]) / len(recent_temps[-10:]) if recent_temps else None
    avg_hum = sum(recent_hum[-10:]) / len(recent_hum[-10:]) if recent_hum else None

    tomorrow_start = (
        datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0)
        + timedelta(days=1)
    )
    predictions = forecaster.predict_next_hours(
        start_time=tomorrow_start,
        hours=24,
        recent_power_values=recent_power,
        temperature=avg_temp,
        humidity=avg_hum,
    )

    total_energy = sum(p["predicted_energy_kwh"] for p in predictions)
    total_carbon = sum(p["predicted_carbon_kg"] for p in predictions)

    return {
        "device_id": device_id,
        "date": tomorrow_start.date(),
        "hourly_predictions": predictions,
        "daily_total": {
            "energy_kwh": round(total_energy, 4),
            "carbon_kg": round(total_carbon, 4),
            "estimated_cost_pkr": round(total_energy * 25, 2),
        },
    }


# FIX: dynamic route last — after all static /forecast/* routes
@router.get("/forecast/{device_id}")
async def forecast_by_device_id(
    device_id: str,
    hours: int = Query(24, ge=1, le=168),
    db: Session = Depends(get_db),
):
    """Mobile app alias: GET /api/ml/forecast/{device_id}?hours=24"""
    return await forecast_next_hours(device_id=device_id, hours=hours, db=db)


# ===========================================================================
# ANOMALY DETECTION
# Same pattern: static routes before dynamic /{device_id}
# ===========================================================================

@router.post("/anomaly/detect")
async def detect_anomaly_single(
    device_id: str = Query(...),
    power: float = Query(...),
    current: Optional[float] = Query(None),
    temperature: Optional[float] = Query(None),
    flow_rate: Optional[float] = Query(None),
    db: Session = Depends(get_db),
):
    """Check whether a single reading is anomalous."""
    if not detector.is_trained:
        raise HTTPException(status_code=400, detail="Anomaly model not trained.")

    readings = crud.get_latest_readings(db, device_id, limit=10)
    recent_power = [r.power for r in reversed(readings)] if readings else None

    result = detector.detect(power, current, temperature, flow_rate, recent_power)

    if result["is_anomaly"]:
        device = crud.get_device_by_id(db, device_id)
        if device:
            expected = (
                sum(recent_power) / len(recent_power) if recent_power else power
            )
            crud.create_anomaly(
                db,
                device.id,
                "high_power" if power > 1000 else "unusual_pattern",
                result["severity"],
                f"Anomalous power: {power}W (severity: {result['severity_label']})",
                power,
                expected,
            )

    return {
        "device_id": device_id,
        "power": power,
        "detection_result": result,
        "timestamp": datetime.now(timezone.utc),
    }


@router.get("/anomaly/scan")
async def scan_for_anomalies(
    device_id: str = Query(...),
    hours: int = Query(24, ge=1, le=168),
    db: Session = Depends(get_db),
):
    """Scan recent data for anomalies and return full report."""
    if not detector.is_trained:
        raise HTTPException(status_code=400, detail="Anomaly model not trained.")

    end_date = datetime.now(timezone.utc)
    start_date = end_date - timedelta(hours=hours)
    readings = crud.get_readings_by_date_range(db, device_id, start_date, end_date)

    if not readings:
        raise HTTPException(status_code=404, detail="No data found for this period.")

    power_values = [r.power for r in readings]
    current_values = [r.current for r in readings]
    temp_vals = [r.temperature for r in readings if r.temperature is not None]
    flow_vals = [r.flow_rate for r in readings if r.flow_rate is not None]

    results = detector.detect_batch(
        power_values=power_values,
        current_values=current_values,
        temperature_values=temp_vals if temp_vals else None,
        flow_rate_values=flow_vals if flow_vals else None,
    )

    anomaly_count = sum(1 for r in results if r["is_anomaly"])
    anomalies = [
        {
            "timestamp": readings[i].timestamp,
            "power": readings[i].power,
            "current": readings[i].current,
            "severity": results[i]["severity_label"],
            "score": results[i]["anomaly_score"],
        }
        for i, r in enumerate(results)
        if r["is_anomaly"]
    ]

    return {
        "device_id": device_id,
        "scan_period_hours": hours,
        "total_readings": len(readings),
        "anomalies_found": anomaly_count,
        "anomaly_rate": round(anomaly_count / len(readings) * 100, 2),
        "severity_breakdown": {
            "low": sum(1 for r in results if r["severity"] == 1),
            "medium": sum(1 for r in results if r["severity"] == 2),
            "high": sum(1 for r in results if r["severity"] == 3),
            "critical": sum(1 for r in results if r["severity"] == 4),
        },
        "anomalies": anomalies,
    }


# FIX: dynamic route last
@router.get("/anomalies/{device_id}")
async def anomalies_by_device_id(
    device_id: str,
    hours: int = Query(24, ge=1, le=168),
    db: Session = Depends(get_db),
):
    """Mobile app alias: GET /api/ml/anomalies/{device_id}?hours=24"""
    return await scan_for_anomalies(device_id=device_id, hours=hours, db=db)