# gogreen/backend/app/config.py

from pydantic_settings import BaseSettings
from typing import Optional


class Settings(BaseSettings):
    # Database
    DATABASE_URL: str

    # MQTT — topic uses wildcard to receive from all ESP32 devices
    # ESP32 publishes to: gogreen/textile/ESP32_001/data
    MQTT_BROKER: str = "broker.hivemq.com"
    MQTT_PORT: int = 1883
    MQTT_TOPIC: str = "gogreen/textile/+/data"   # FIX: was "textile/machine1/data"
    MQTT_CLIENT_ID: str = "gogreen_backend"
    MQTT_USERNAME: Optional[str] = None
    MQTT_PASSWORD: Optional[str] = None

    # API
    API_HOST: str = "0.0.0.0"
    API_PORT: int = 8000
    API_TITLE: str = "GoGreen Carbon Footprint Monitor"
    API_VERSION: str = "1.0.0"

    # Carbon Calculation (Pakistan grid emission factor)
    EMISSION_FACTOR: float = 0.45  # kg CO₂ per kWh

    # Security
    SECRET_KEY: str = "changeme-in-production"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 30

    # CORS
    ALLOWED_ORIGINS: list = [
        "http://localhost",
        "http://localhost:3000",
        "http://127.0.0.1",
    ]

    # ML Model Settings
    min_training_samples: int = 100
    auto_train_models: bool = False
    model_update_frequency: int = 24  # hours

    # Logging
    log_level: str = "INFO"
    log_file: str = "logs/gogreen.log"

    class Config:
        env_file = ".env"
        case_sensitive = False
        extra = "ignore"


settings = Settings()