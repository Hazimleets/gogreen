# gogreen/backend/app/schemas.py

from pydantic import BaseModel, Field, validator
from datetime import datetime, timezone
from typing import Optional


# ── Sensor Reading ───────────────────────────────────────────────────────────

class SensorReadingCreate(BaseModel):
    device_id: str = Field(..., min_length=1, max_length=50)
    timestamp: Optional[datetime] = None
    current: float = Field(..., ge=0, le=100)
    voltage: float = Field(..., ge=0, le=500)
    power: float = Field(..., ge=0)
    energy: float = Field(..., ge=0)
    temperature: Optional[float] = Field(None, ge=-50, le=100)   # DHT11 air temp
    humidity: Optional[float] = Field(None, ge=0, le=100)
    water_temp: Optional[float] = Field(None, ge=-10, le=120)    # FIX: DS18B20
    flow_rate: Optional[float] = Field(None, ge=0)
    total_volume: Optional[float] = Field(None, ge=0)

    @validator("timestamp", pre=True, always=True)
    def set_timestamp(cls, v):
        return v or datetime.now(timezone.utc)

    class Config:
        from_attributes = True


class SensorReadingResponse(BaseModel):
    id: int
    device_id: int
    timestamp: datetime
    current: float
    voltage: float
    power: float
    energy: float
    temperature: Optional[float]
    humidity: Optional[float]
    water_temp: Optional[float]                                   # FIX: DS18B20
    flow_rate: Optional[float]
    total_volume: Optional[float]
    carbon_emission: float

    class Config:
        from_attributes = True


# ── Device ───────────────────────────────────────────────────────────────────

class DeviceCreate(BaseModel):
    device_id: str = Field(..., min_length=1, max_length=50)
    name: str = Field(..., min_length=1, max_length=100)
    location: Optional[str] = Field(None, max_length=200)
    machine_type: Optional[str] = Field(None, max_length=50)


class DeviceResponse(BaseModel):
    id: int
    device_id: str
    name: str
    location: Optional[str]
    machine_type: Optional[str]
    is_active: bool
    created_at: datetime
    last_seen: Optional[datetime]

    class Config:
        from_attributes = True


# ── Anomaly ──────────────────────────────────────────────────────────────────

class AnomalyResponse(BaseModel):
    id: int
    device_id: int
    timestamp: datetime
    anomaly_type: str
    severity: int
    description: Optional[str]
    actual_value: Optional[float]
    expected_value: Optional[float]
    deviation_percentage: Optional[float]
    acknowledged: bool

    class Config:
        from_attributes = True


# ── Analytics ────────────────────────────────────────────────────────────────

class DailySummaryResponse(BaseModel):
    date: datetime
    total_energy: float
    total_carbon: float
    avg_power: Optional[float]
    peak_power: Optional[float]
    avg_temperature: Optional[float]
    avg_water_temp: Optional[float]
    total_water: Optional[float]
    anomaly_count: int
    operating_hours: Optional[float]
    estimated_cost: Optional[float]

    class Config:
        from_attributes = True


class DateRangeRequest(BaseModel):
    start_date: datetime
    end_date: datetime
    device_id: Optional[str] = None


# ── Predictions ──────────────────────────────────────────────────────────────

class PredictionResponse(BaseModel):
    id: int
    device_id: int
    created_at: datetime
    prediction_date: datetime
    predicted_energy: float
    predicted_carbon: float
    confidence_score: Optional[float]
    actual_energy: Optional[float]
    actual_carbon: Optional[float]
    accuracy_percentage: Optional[float]

    class Config:
        from_attributes = True