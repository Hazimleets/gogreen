# gogreen/backend/app/crud.py

from sqlalchemy.orm import Session
from sqlalchemy import func, and_
from datetime import datetime, timedelta, timezone
from typing import List, Optional
from app import models, schemas
from app.carbon_calculator import CarbonCalculator


# ── Device ───────────────────────────────────────────────────────────────────

def get_device_by_id(db: Session, device_id: str) -> Optional[models.Device]:
    return db.query(models.Device).filter(
        models.Device.device_id == device_id
    ).first()


def create_device(db: Session, device: schemas.DeviceCreate) -> models.Device:
    db_device = models.Device(
        device_id=device.device_id,
        name=device.name,
        location=device.location,
        machine_type=device.machine_type,
    )
    db.add(db_device)
    db.commit()
    db.refresh(db_device)
    return db_device


def get_or_create_device(db: Session, device_id: str) -> models.Device:
    device = get_device_by_id(db, device_id)
    if not device:
        device = create_device(
            db,
            schemas.DeviceCreate(
                device_id=device_id,
                name=f"Device {device_id}",
                location="Unknown",
                machine_type="Unknown",
            ),
        )
    return device


def get_all_devices(db: Session) -> List[models.Device]:
    return db.query(models.Device).all()


def update_device_last_seen(db: Session, device_id: int):
    db.query(models.Device).filter(models.Device.id == device_id).update(
        {"last_seen": datetime.now(timezone.utc)}
    )
    db.commit()


# ── Sensor Readings ───────────────────────────────────────────────────────────

def create_sensor_reading(
    db: Session, reading: schemas.SensorReadingCreate
) -> models.SensorReading:
    device = get_or_create_device(db, reading.device_id)
    carbon = CarbonCalculator.calculate_emission(reading.energy)

    db_reading = models.SensorReading(
        device_id=device.id,
        timestamp=reading.timestamp,
        current=reading.current,
        voltage=reading.voltage,
        power=reading.power,
        energy=reading.energy,
        temperature=reading.temperature,
        humidity=reading.humidity,
        water_temp=reading.water_temp,       # FIX: store DS18B20 value
        flow_rate=reading.flow_rate,
        total_volume=reading.total_volume,
        carbon_emission=carbon,
    )

    db.add(db_reading)
    db.commit()
    db.refresh(db_reading)
    update_device_last_seen(db, device.id)
    return db_reading


def get_latest_readings(
    db: Session, device_id: str, limit: int = 100
) -> List[models.SensorReading]:
    device = get_device_by_id(db, device_id)
    if not device:
        return []
    return (
        db.query(models.SensorReading)
        .filter(models.SensorReading.device_id == device.id)
        .order_by(models.SensorReading.timestamp.desc())
        .limit(limit)
        .all()
    )


def get_readings_by_date_range(
    db: Session, device_id: str, start_date: datetime, end_date: datetime
) -> List[models.SensorReading]:
    device = get_device_by_id(db, device_id)
    if not device:
        return []
    return (
        db.query(models.SensorReading)
        .filter(
            and_(
                models.SensorReading.device_id == device.id,
                models.SensorReading.timestamp >= start_date,
                models.SensorReading.timestamp <= end_date,
            )
        )
        .order_by(models.SensorReading.timestamp)
        .all()
    )


# ── Analytics ────────────────────────────────────────────────────────────────

def get_daily_summary(
    db: Session, device_id: str, date: datetime
) -> Optional[dict]:
    device = get_device_by_id(db, device_id)
    if not device:
        return None

    start_date = date.replace(hour=0, minute=0, second=0, microsecond=0)
    end_date = start_date + timedelta(days=1)

    result = db.query(
        func.sum(models.SensorReading.energy).label("total_energy"),
        func.sum(models.SensorReading.carbon_emission).label("total_carbon"),
        func.avg(models.SensorReading.power).label("avg_power"),
        func.max(models.SensorReading.power).label("peak_power"),
        func.avg(models.SensorReading.temperature).label("avg_temperature"),
        func.avg(models.SensorReading.water_temp).label("avg_water_temp"),  # FIX
        func.sum(models.SensorReading.total_volume).label("total_water"),
    ).filter(
        and_(
            models.SensorReading.device_id == device.id,
            models.SensorReading.timestamp >= start_date,
            models.SensorReading.timestamp < end_date,
        )
    ).first()

    if not result or result.total_energy is None:
        return None

    anomaly_count = db.query(models.Anomaly).filter(
        and_(
            models.Anomaly.device_id == device.id,
            models.Anomaly.timestamp >= start_date,
            models.Anomaly.timestamp < end_date,
        )
    ).count()

    return {
        "date": date,
        "total_energy": round(result.total_energy or 0, 4),
        "total_carbon": round(result.total_carbon or 0, 4),
        "avg_power": round(result.avg_power or 0, 2),
        "peak_power": round(result.peak_power or 0, 2),
        "avg_temperature": round(result.avg_temperature or 0, 1),
        "avg_water_temp": round(result.avg_water_temp or 0, 1) if result.avg_water_temp else None,
        "total_water": round(result.total_water or 0, 2),
        "anomaly_count": anomaly_count,
    }


# ── Anomalies ────────────────────────────────────────────────────────────────

def create_anomaly(
    db: Session,
    device_id: int,
    anomaly_type: str,
    severity: int,
    description: str,
    actual_value: float,
    expected_value: float,
) -> models.Anomaly:
    deviation = (
        abs((actual_value - expected_value) / expected_value * 100)
        if expected_value != 0
        else 0
    )
    db_anomaly = models.Anomaly(
        device_id=device_id,
        anomaly_type=anomaly_type,
        severity=severity,
        description=description,
        actual_value=actual_value,
        expected_value=expected_value,
        deviation_percentage=deviation,
    )
    db.add(db_anomaly)
    db.commit()
    db.refresh(db_anomaly)
    return db_anomaly


def get_recent_anomalies(
    db: Session, device_id: str, limit: int = 50
) -> List[models.Anomaly]:
    device = get_device_by_id(db, device_id)
    if not device:
        return []
    return (
        db.query(models.Anomaly)
        .filter(models.Anomaly.device_id == device.id)
        .order_by(models.Anomaly.timestamp.desc())
        .limit(limit)
        .all()
    )