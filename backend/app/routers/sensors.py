# gogreen/backend/app/routers/sensors.py

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from typing import List
from datetime import datetime, timedelta, timezone
from app import crud, schemas
from app.database import get_db

router = APIRouter()


@router.post("/reading", response_model=schemas.SensorReadingResponse)
def create_reading(
    reading: schemas.SensorReadingCreate,
    db: Session = Depends(get_db),
):
    """Manually create a sensor reading (for testing). Normal flow: ESP32 → MQTT."""
    return crud.create_sensor_reading(db, reading)


@router.get("/latest", response_model=List[schemas.SensorReadingResponse])
def get_latest_readings(
    device_id: str = Query(...),
    limit: int = Query(100, ge=1, le=1000),
    db: Session = Depends(get_db),
):
    """
    Get latest N readings for a device.
    FIX: returns [] instead of 404 when no readings yet — Flutter handles empty state.
    """
    return crud.get_latest_readings(db, device_id, limit)


@router.get("/range", response_model=List[schemas.SensorReadingResponse])
def get_readings_by_range(
    device_id: str = Query(...),
    start_date: datetime = Query(...),
    end_date: datetime = Query(...),
    db: Session = Depends(get_db),
):
    return crud.get_readings_by_date_range(db, device_id, start_date, end_date)


@router.get("/current", response_model=schemas.SensorReadingResponse)
def get_current_reading(
    device_id: str = Query(...),
    db: Session = Depends(get_db),
):
    """
    Get most recent reading.
    FIX: returns 404 with clear message if no data yet (not a crash).
    """
    readings = crud.get_latest_readings(db, device_id, limit=1)
    if not readings:
        raise HTTPException(
            status_code=404,
            detail=f"No readings found for device {device_id}. "
                   "Check that the ESP32 is publishing data.",
        )
    return readings[0]


@router.get("/stats")
def get_sensor_stats(
    device_id: str = Query(...),
    hours: int = Query(24, ge=1, le=168),
    db: Session = Depends(get_db),
):
    """Statistical summary for specified time window. Returns zeros if no data."""
    end_date = datetime.now(timezone.utc)
    start_date = end_date - timedelta(hours=hours)
    readings = crud.get_readings_by_date_range(db, device_id, start_date, end_date)

    # FIX: return zero-filled response instead of 404 so Flutter dashboard
    # doesn't crash on first launch before any data arrives
    if not readings:
        return {
            "device_id": device_id,
            "period_hours": hours,
            "start_date": start_date,
            "end_date": end_date,
            "data_points": 0,
            "avg_power": 0.0,
            "peak_power": 0.0,
            "min_power": 0.0,
            "total_energy": 0.0,
            "total_carbon": 0.0,
        }

    powers = [r.power for r in readings]
    energies = [r.energy for r in readings]
    carbons = [r.carbon_emission for r in readings]

    return {
        "device_id": device_id,
        "period_hours": hours,
        "start_date": start_date,
        "end_date": end_date,
        "data_points": len(readings),
        "avg_power": round(sum(powers) / len(powers), 2),
        "peak_power": round(max(powers), 2),
        "min_power": round(min(powers), 2),
        "total_energy": round(sum(energies), 4),
        "total_carbon": round(sum(carbons), 4),
    }