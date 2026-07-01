# gogreen/backend/app/mqtt_client.py

import paho.mqtt.client as mqtt
from paho.mqtt.enums import CallbackAPIVersion
import json
import logging
from datetime import datetime, timezone
from app.database import SessionLocal
from app import crud, schemas
from app.config import settings
from ml_models.anomaly_detection import AnomalyDetector
from ml_models.forecasting import EmissionForecaster

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


class EnhancedMQTTClient:

    def __init__(self):
        self.client = mqtt.Client(
            callback_api_version=CallbackAPIVersion.VERSION2,
            client_id=settings.MQTT_CLIENT_ID,
        )
        self.client.on_connect = self.on_connect
        self.client.on_message = self.on_message
        self.client.on_disconnect = self.on_disconnect

        if settings.MQTT_USERNAME and settings.MQTT_PASSWORD:
            self.client.username_pw_set(settings.MQTT_USERNAME, settings.MQTT_PASSWORD)

        self.anomaly_detector = None
        self.forecaster = None
        self._load_ml_models()

        self.messages_received = 0
        self.anomalies_detected = 0

    def _load_ml_models(self):
        try:
            self.anomaly_detector = AnomalyDetector()
            self.anomaly_detector.load_model()
            logger.info("[ML] Anomaly detector loaded")
        except FileNotFoundError:
            logger.warning("[ML] Anomaly detector not found — train it first")

        try:
            self.forecaster = EmissionForecaster()
            self.forecaster.load_model()
            logger.info("[ML] Forecaster loaded")
        except FileNotFoundError:
            logger.warning("[ML] Forecaster not found — train it first")

    def on_connect(self, client, userdata, flags, reason_code, properties):
        if reason_code == 0:
            logger.info(f"[MQTT] ✅ Connected to {settings.MQTT_BROKER}")
            # Subscribe to wildcard — receives gogreen/textile/ESP32_001/data etc.
            client.subscribe(settings.MQTT_TOPIC)
            logger.info(f"[MQTT] 📡 Subscribed to: {settings.MQTT_TOPIC}")
        else:
            logger.error(f"[MQTT] ❌ Connection failed: {reason_code}")

    def on_disconnect(self, client, userdata, flags, reason_code, properties):
        if reason_code != 0:
            logger.warning(f"[MQTT] ⚠️ Unexpected disconnect ({reason_code}), reconnecting...")

    def on_message(self, client, userdata, msg):
        try:
            self.messages_received += 1
            payload = msg.payload.decode("utf-8")
            logger.info(f"[MQTT] 📨 {msg.topic}")

            data = json.loads(payload)

            # Validate required fields
            for field in ("device_id", "current", "voltage", "power", "energy"):
                if field not in data:
                    logger.error(f"[MQTT] ❌ Missing field: {field}")
                    return

            # Sanity-check values
            if float(data["power"]) > 5000:
                logger.warning(f"[MQTT] ⚠️ Rejected: power={data['power']}W")
                return
            if float(data["current"]) > 25:
                logger.warning(f"[MQTT] ⚠️ Rejected: current={data['current']}A")
                return

            # FIX: parse water_temp from ESP32 payload (was ignored before)
            def _float_or_none(val):
                """Return float if val is a valid non-zero number, else None."""
                try:
                    f = float(val)
                    return f if f != 0.0 else None
                except (TypeError, ValueError):
                    return None

            reading = schemas.SensorReadingCreate(
                device_id=data["device_id"],
                timestamp=datetime.now(timezone.utc),
                current=float(data["current"]),
                voltage=float(data["voltage"]),
                power=float(data["power"]),
                energy=float(data["energy"]),
                temperature=_float_or_none(data.get("temperature")),
                humidity=_float_or_none(data.get("humidity")),
                water_temp=_float_or_none(data.get("water_temp")),   # FIX: DS18B20
                flow_rate=_float_or_none(data.get("flow_rate")),
                total_volume=_float_or_none(data.get("total_volume")),
            )

            db = SessionLocal()
            try:
                db_reading = crud.create_sensor_reading(db, reading)
                logger.info(
                    f"[DB] ✅ ID:{db_reading.id} | "
                    f"P:{reading.power}W | "
                    f"T:{reading.temperature}°C | "
                    f"Tw:{reading.water_temp}°C"
                )

                if self.anomaly_detector and self.anomaly_detector.is_trained:
                    self._check_anomaly(db, db_reading, reading)
            finally:
                db.close()

        except json.JSONDecodeError as e:
            logger.error(f"[MQTT] ❌ JSON error: {e}")
        except Exception as e:
            logger.error(f"[MQTT] ❌ Error: {e}")

    def _check_anomaly(self, db, db_reading, reading):
        try:
            recent = crud.get_latest_readings(db, reading.device_id, limit=10)
            recent_power = [r.power for r in recent] if recent else None

            result = self.anomaly_detector.detect(
                reading.power,
                reading.current,
                reading.temperature,
                reading.flow_rate,
                recent_power,
            )

            if result["is_anomaly"]:
                self.anomalies_detected += 1
                device = crud.get_device_by_id(db, reading.device_id)
                if device:
                    anomaly_type = (
                        "high_power" if reading.power > 1500 else "unusual_pattern"
                    )
                    expected = (
                        sum(recent_power) / len(recent_power)
                        if recent_power
                        else reading.power
                    )
                    description = (
                        f"Anomaly: {reading.power}W "
                        f"(severity: {result['severity_label']})"
                    )
                    crud.create_anomaly(
                        db,
                        device.id,
                        anomaly_type,
                        result["severity"],
                        description,
                        reading.power,
                        expected,
                    )
                    logger.warning(f"[ML] ⚠️  {description}")
        except Exception as e:
            logger.error(f"[ML] Anomaly check error: {e}")

    def connect(self):
        try:
            logger.info(
                f"[MQTT] 🔌 Connecting to {settings.MQTT_BROKER}:{settings.MQTT_PORT}"
            )
            self.client.connect(settings.MQTT_BROKER, settings.MQTT_PORT, 60)
            self.client.loop_start()
            logger.info("[MQTT] ✅ Client started")
        except Exception as e:
            logger.error(f"[MQTT] ❌ {e}")

    def disconnect(self):
        self.client.loop_stop()
        self.client.disconnect()
        logger.info("[MQTT] 🔌 Disconnected")
        logger.info(f"[STATS] Messages: {self.messages_received}, Anomalies: {self.anomalies_detected}")

    def get_stats(self):
        return {
            "messages_received": self.messages_received,
            "anomalies_detected": self.anomalies_detected,
            "ml_models_loaded": {
                "anomaly_detector": self.anomaly_detector is not None and self.anomaly_detector.is_trained,
                "forecaster": self.forecaster is not None and self.forecaster.is_trained,
            },
        }


mqtt_client = EnhancedMQTTClient()