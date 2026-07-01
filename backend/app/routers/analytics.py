# gogreen/backend/app/routers/analytics.py

"""
Analytics API Routes
Provides data analysis and visualization endpoints

ADDED:
  PUT /anomalies/{anomaly_id}/acknowledge
      Marks an anomaly as acknowledged (read).
      Called by the Flutter AlertsScreen when user taps/dismisses an alert.
"""

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from typing import List, Optional
from datetime import datetime, timedelta, timezone
from app import crud, schemas, models
from app.database import get_db
from app.carbon_calculator import CarbonCalculator

router = APIRouter()


@router.get("/daily-summary")
def get_daily_summary(
    device_id: str = Query(...),
    date: Optional[datetime] = Query(None),
    db: Session = Depends(get_db),
):
    """
    Get daily summary for a device.
    If date not provided, returns today's summary.

    Example:
    GET /api/analytics/daily-summary?device_id=ESP32_001&date=2025-12-14
    """
    if date is None:
        date = datetime.now(timezone.utc)

    summary = crud.get_daily_summary(db, device_id, date)

    if not summary:
        raise HTTPException(status_code=404, detail="No data found for specified date")

    return summary


@router.get("/weekly-summary")
def get_weekly_summary(
    device_id: str = Query(...),
    db: Session = Depends(get_db),
):
    """Get summary for last 7 days."""
    summaries = []
    today = datetime.now(timezone.utc)

    for i in range(7):
        date = today - timedelta(days=i)
        summary = crud.get_daily_summary(db, device_id, date)
        if summary:
            summaries.append(summary)

    return {
        "device_id": device_id,
        "period": "last_7_days",
        "daily_summaries": summaries,
        "total_energy": sum(s["total_energy"] for s in summaries),
        "total_carbon": sum(s["total_carbon"] for s in summaries),
    }


@router.get("/monthly-summary")
def get_monthly_summary(
    device_id: str = Query(...),
    year: int = Query(...),
    month: int = Query(..., ge=1, le=12),
    db: Session = Depends(get_db),
):
    """
    Get summary for entire month.

    Example:
    GET /api/analytics/monthly-summary?device_id=ESP32_001&year=2025&month=12
    """
    summaries = []

    if month == 12:
        next_month = datetime(year + 1, 1, 1)
    else:
        next_month = datetime(year, month + 1, 1)

    days_in_month = (next_month - datetime(year, month, 1)).days

    for day in range(1, days_in_month + 1):
        date = datetime(year, month, day)
        summary = crud.get_daily_summary(db, device_id, date)
        if summary:
            summaries.append(summary)

    return {
        "device_id": device_id,
        "year": year,
        "month": month,
        "daily_summaries": summaries,
        "total_energy": sum(s["total_energy"] for s in summaries),
        "total_carbon": sum(s["total_carbon"] for s in summaries),
        "avg_daily_energy": (
            sum(s["total_energy"] for s in summaries) / len(summaries)
            if summaries
            else 0
        ),
    }


@router.get("/carbon-equivalents")
def get_carbon_equivalents(
    device_id: str = Query(...),
    days: int = Query(30, ge=1, le=365),
    db: Session = Depends(get_db),
):
    """Get carbon emission equivalents (trees, km driven, etc.)"""
    end_date = datetime.now(timezone.utc)
    start_date = end_date - timedelta(days=days)

    readings = crud.get_readings_by_date_range(db, device_id, start_date, end_date)

    if not readings:
        raise HTTPException(status_code=404, detail="No data found")

    total_carbon = sum(r.carbon_emission for r in readings)
    equivalents = CarbonCalculator.get_equivalents(total_carbon)

    return {
        "device_id": device_id,
        "period_days": days,
        "total_carbon_kg": round(total_carbon, 2),
        "equivalents": equivalents,
    }


@router.get("/energy-cost")
def calculate_energy_cost(
    device_id: str = Query(...),
    days: int = Query(30, ge=1, le=365),
    rate_per_kwh: float = Query(25.0, description="PKR per kWh"),
    db: Session = Depends(get_db),
):
    """
    Calculate electricity cost for specified period.
    Default rate: 25 PKR per kWh.
    """
    end_date = datetime.now(timezone.utc)
    start_date = end_date - timedelta(days=days)

    readings = crud.get_readings_by_date_range(db, device_id, start_date, end_date)

    if not readings:
        raise HTTPException(status_code=404, detail="No data found")

    total_energy = sum(r.energy for r in readings)
    cost = CarbonCalculator.calculate_cost(total_energy, rate_per_kwh)

    return {
        "device_id": device_id,
        "period_days": days,
        "total_energy_kwh": round(total_energy, 4),
        "rate_per_kwh": rate_per_kwh,
        "total_cost_pkr": cost,
        "avg_daily_cost": round(cost / days, 2),
    }


@router.get("/comparison")
def compare_periods(
    device_id: str = Query(...),
    period1_start: datetime = Query(...),
    period1_end: datetime = Query(...),
    period2_start: datetime = Query(...),
    period2_end: datetime = Query(...),
    db: Session = Depends(get_db),
):
    """
    Compare energy consumption between two time periods.
    Useful for measuring improvement after optimization.
    """
    period1_readings = crud.get_readings_by_date_range(
        db, device_id, period1_start, period1_end
    )
    period2_readings = crud.get_readings_by_date_range(
        db, device_id, period2_start, period2_end
    )

    if not period1_readings or not period2_readings:
        raise HTTPException(
            status_code=404, detail="Insufficient data for comparison"
        )

    def calculate_metrics(readings):
        return {
            "total_energy": sum(r.energy for r in readings),
            "total_carbon": sum(r.carbon_emission for r in readings),
            "avg_power": sum(r.power for r in readings) / len(readings),
            "peak_power": max(r.power for r in readings),
        }

    def calc_change(old, new):
        if old == 0:
            return 0
        return round(((new - old) / old) * 100, 2)

    p1 = calculate_metrics(period1_readings)
    p2 = calculate_metrics(period2_readings)

    return {
        "device_id": device_id,
        "period1": {"start": period1_start, "end": period1_end, "metrics": p1},
        "period2": {"start": period2_start, "end": period2_end, "metrics": p2},
        "changes": {
            "energy_change_percent": calc_change(p1["total_energy"], p2["total_energy"]),
            "carbon_change_percent": calc_change(p1["total_carbon"], p2["total_carbon"]),
            "avg_power_change_percent": calc_change(p1["avg_power"], p2["avg_power"]),
        },
    }


@router.get("/anomalies", response_model=List[schemas.AnomalyResponse])
def get_anomalies(
    device_id: str = Query(...),
    limit: int = Query(50, ge=1, le=500),
    db: Session = Depends(get_db),
):
    """Get recent anomalies detected for a device."""
    anomalies = crud.get_recent_anomalies(db, device_id, limit)
    return anomalies


# NEW — acknowledge endpoint used by AlertsScreen
@router.put("/anomalies/{anomaly_id}/acknowledge")
def acknowledge_anomaly(
    anomaly_id: int,
    db: Session = Depends(get_db),
):
    """
    Mark an anomaly as acknowledged (read) in the database.
    Called by the Flutter AlertsScreen when the user taps an alert.
    """
    updated = (
        db.query(models.Anomaly)
        .filter(models.Anomaly.id == anomaly_id)
        .update({"acknowledged": True})
    )
    db.commit()

    if updated == 0:
        raise HTTPException(status_code=404, detail=f"Anomaly {anomaly_id} not found")

    return {"status": "acknowledged", "id": anomaly_id}


@router.get("/hourly-pattern")
def get_hourly_pattern(
    device_id: str = Query(...),
    days: int = Query(7, ge=1, le=30),
    db: Session = Depends(get_db),
):
    """
    Get average power consumption pattern by hour of day.
    Useful for identifying peak usage times.
    """
    end_date = datetime.now(timezone.utc)
    start_date = end_date - timedelta(days=days)

    readings = crud.get_readings_by_date_range(db, device_id, start_date, end_date)

    if not readings:
        raise HTTPException(status_code=404, detail="No data found")

    hourly_data: dict = {i: [] for i in range(24)}
    for reading in readings:
        hourly_data[reading.timestamp.hour].append(reading.power)

    hourly_averages = {
        hour: round(sum(powers) / len(powers), 2) if powers else 0
        for hour, powers in hourly_data.items()
    }

    return {
        "device_id": device_id,
        "period_days": days,
        "hourly_pattern": hourly_averages,
        "peak_hour": max(hourly_averages, key=hourly_averages.get),
        "lowest_hour": min(hourly_averages, key=hourly_averages.get),
    }