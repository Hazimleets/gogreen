# gogreen/backend/generate_test_data.py

"""
Generate realistic test data for ML model training
"""

import random
import numpy as np   # FIX: was imported inside __main__ but used inside function
from datetime import datetime, timedelta
from app.database import SessionLocal
from app import crud, schemas
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


def generate_realistic_textile_data(device_id: str = "ESP32_001", days: int = 30):
    """
    Generate realistic textile factory sensor data.

    Patterns:
    - Daily power cycles (low at night, high during working hours)
    - Weekly patterns (lower on weekends)
    - ±10% random variation
    - 3% anomaly injection (spike / dip / stuck)
    - Seasonal temperature via sine curve
    - Water flow proportional to power
    - DS18B20 water temperature (35–45°C, correlated with power)
    """
    logger.info("=" * 70)
    logger.info("GENERATING REALISTIC TEST DATA")
    logger.info(f"Device: {device_id} | Duration: {days} days")
    logger.info("=" * 70)

    hourly_pattern = {
        0: 280,  1: 260,  2: 250,  3: 240,
        4: 260,  5: 300,  6: 450,  7: 700,
        8: 900,  9: 1100, 10: 1200, 11: 1250,
        12: 1150, 13: 1200, 14: 1300, 15: 1280,
        16: 1150, 17: 950,  18: 700,  19: 500,
        20: 400,  21: 350,  22: 320,  23: 300,
    }

    day_multipliers = {
        0: 1.0, 1: 1.0, 2: 1.0, 3: 1.0,
        4: 0.95, 5: 0.6, 6: 0.3,
    }

    start_date = datetime.utcnow() - timedelta(days=days)
    total_readings = days * 24 * 12  # every 5 minutes

    logger.info(f"Generating {total_readings} readings...")

    db = SessionLocal()
    anomaly_count = 0
    last_power = 500.0

    try:
        for i in range(total_readings):
            timestamp = start_date + timedelta(minutes=i * 5)
            hour = timestamp.hour
            day_of_week = timestamp.weekday()

            power = hourly_pattern[hour] * day_multipliers[day_of_week]
            power *= random.uniform(0.9, 1.1)

            # Inject anomalies
            if random.random() < 0.03:
                anomaly_count += 1
                kind = random.choice(["spike", "dip", "stuck"])
                if kind == "spike":
                    power *= random.uniform(1.5, 2.0)
                elif kind == "dip":
                    power *= random.uniform(0.3, 0.6)
                else:
                    power = last_power

            voltage = 220.0
            current = power / voltage
            energy = (power / 1000) * (5 / 60)

            # Air temperature (DHT11)
            day_of_year = timestamp.timetuple().tm_yday
            seasonal_temp = 25 + 5 * np.sin(2 * np.pi * day_of_year / 365)
            hour_adj = -3 if hour < 6 else (3 if 13 <= hour < 17 else 0)
            temperature = seasonal_temp + hour_adj + random.uniform(-2, 2)

            humidity = 65 - (temperature - 25) * 1.5 + random.uniform(-5, 5)
            humidity = max(30, min(85, humidity))

            # Water temperature (DS18B20) — rises with load, range 35–45°C
            load_ratio = power / 1300.0  # 1300W = typical peak
            water_temp = 35 + load_ratio * 8 + random.uniform(-1, 1)
            water_temp = round(max(30, min(50, water_temp)), 1)

            flow_rate = max(0, (power / 100) + random.uniform(-2, 2))
            total_volume = flow_rate * (5 / 60)

            reading = schemas.SensorReadingCreate(
                device_id=device_id,
                timestamp=timestamp,
                current=round(current, 2),
                voltage=round(voltage, 1),
                power=round(power, 2),
                energy=round(energy, 4),
                temperature=round(temperature, 1),
                humidity=round(humidity, 1),
                water_temp=water_temp,
                flow_rate=round(flow_rate, 2),
                total_volume=round(total_volume, 2),
            )

            crud.create_sensor_reading(db, reading)
            last_power = power

            if (i + 1) % 500 == 0:
                logger.info(f"   {(i+1)/total_readings*100:.1f}% ({i+1}/{total_readings})")

        logger.info("✅ DATA GENERATION COMPLETED!")
        logger.info(f"   Readings: {total_readings} | Anomalies: {anomaly_count}")

    except Exception as e:
        logger.error(f"❌ Error: {e}")
        import traceback
        traceback.print_exc()
    finally:
        db.close()


if __name__ == "__main__":
    generate_realistic_textile_data(device_id="ESP32_001", days=30)