# gogreen/backend/app/models.py

from sqlalchemy import Column, Integer, String, Float, DateTime, Boolean, ForeignKey, Text
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from app.database import Base


class Device(Base):
    __tablename__ = "devices"

    id = Column(Integer, primary_key=True, index=True)
    device_id = Column(String(50), unique=True, nullable=False, index=True)
    name = Column(String(100), nullable=False)
    location = Column(String(200))
    machine_type = Column(String(50))
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    last_seen = Column(DateTime(timezone=True), onupdate=func.now())

    sensor_readings = relationship("SensorReading", back_populates="device")
    anomalies = relationship("Anomaly", back_populates="device")
    predictions = relationship("Prediction", back_populates="device")


class SensorReading(Base):
    __tablename__ = "sensor_readings"

    id = Column(Integer, primary_key=True, index=True)
    device_id = Column(Integer, ForeignKey("devices.id"), nullable=False, index=True)
    timestamp = Column(DateTime(timezone=True), server_default=func.now(), index=True)

    # Electrical
    current = Column(Float, nullable=False)         # A
    voltage = Column(Float, nullable=False)         # V
    power = Column(Float, nullable=False)           # W
    energy = Column(Float, nullable=False)          # kWh

    # Environmental (air)
    temperature = Column(Float)                     # °C  (DHT11 air temp)
    humidity = Column(Float)                        # %

    # FIX: DS18B20 water temperature — was missing, now stored
    water_temp = Column(Float)                      # °C

    # Water usage
    flow_rate = Column(Float)                       # L/min
    total_volume = Column(Float)                    # L

    # Calculated
    carbon_emission = Column(Float, nullable=False) # kg CO₂

    device = relationship("Device", back_populates="sensor_readings")


class Anomaly(Base):
    __tablename__ = "anomalies"

    id = Column(Integer, primary_key=True, index=True)
    device_id = Column(Integer, ForeignKey("devices.id"), nullable=False, index=True)
    timestamp = Column(DateTime(timezone=True), server_default=func.now(), index=True)
    anomaly_type = Column(String(50), nullable=False)
    severity = Column(Integer, nullable=False)
    description = Column(Text)
    actual_value = Column(Float)
    expected_value = Column(Float)
    deviation_percentage = Column(Float)
    acknowledged = Column(Boolean, default=False)

    device = relationship("Device", back_populates="anomalies")


class Prediction(Base):
    __tablename__ = "predictions"

    id = Column(Integer, primary_key=True, index=True)
    device_id = Column(Integer, ForeignKey("devices.id"), nullable=False, index=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    prediction_date = Column(DateTime(timezone=True), nullable=False, index=True)
    predicted_energy = Column(Float, nullable=False)
    predicted_carbon = Column(Float, nullable=False)
    confidence_score = Column(Float)
    actual_energy = Column(Float)
    actual_carbon = Column(Float)
    accuracy_percentage = Column(Float)

    device = relationship("Device", back_populates="predictions")


class DailySummary(Base):
    __tablename__ = "daily_summaries"

    id = Column(Integer, primary_key=True, index=True)
    device_id = Column(Integer, ForeignKey("devices.id"), nullable=False, index=True)
    date = Column(DateTime(timezone=True), nullable=False, index=True)
    total_energy = Column(Float, nullable=False)
    total_carbon = Column(Float, nullable=False)
    avg_power = Column(Float)
    peak_power = Column(Float)
    avg_temperature = Column(Float)
    avg_water_temp = Column(Float)                  # DS18B20 daily average
    total_water = Column(Float)
    anomaly_count = Column(Integer, default=0)
    operating_hours = Column(Float)
    estimated_cost = Column(Float)


class User(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True, index=True)
    email = Column(String(100), unique=True, nullable=False, index=True)
    hashed_password = Column(String(255), nullable=False)
    full_name = Column(String(100))
    role = Column(String(20), default="operator")
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())


class AlertConfig(Base):
    __tablename__ = "alert_configs"

    id = Column(Integer, primary_key=True, index=True)
    device_id = Column(Integer, ForeignKey("devices.id"), nullable=False)
    alert_type = Column(String(50), nullable=False)
    threshold_value = Column(Float, nullable=False)
    is_enabled = Column(Boolean, default=True)
    notification_email = Column(String(100))
    push_notification = Column(Boolean, default=True)