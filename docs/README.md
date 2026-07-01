# 🌿 GoGreen — Carbon Footprint Monitor for Textile Industry

> **Final Year Project** | IoT + Machine Learning + Mobile App  
> Real-time energy monitoring, anomaly detection, and carbon emission forecasting for industrial textile machines.

---

## Table of Contents

1. [Project Overview](#project-overview)
2. [Architecture](#architecture)
3. [Tech Stack](#tech-stack)
4. [Project Structure](#project-structure)
5. [Setup & Installation](#setup--installation)
6. [Running the System](#running-the-system)
7. [API Reference](#api-reference)
8. [ML Models](#ml-models)
9. [ESP32 Hardware](#esp32-hardware)
10. [Mobile App Screens](#mobile-app-screens)
11. [Known Issues & Fixes](#known-issues--fixes)
12. [Improvement Roadmap](#improvement-roadmap)

---

## Project Overview

GoGreen is an end-to-end IoT system that monitors the energy consumption and carbon emissions of industrial textile machinery in real time.

**The Problem:** Textile factories have no visibility into per-machine energy usage or carbon emissions, making it impossible to optimize consumption or report environmental impact.

**The Solution:** An ESP32 microcontroller attached to each machine reads electrical current, voltage, temperature, humidity, and water flow data every 5 seconds, publishes it over MQTT, and a FastAPI backend stores and analyzes it. A Flutter mobile app gives factory managers a live dashboard, historical analytics, AI-powered forecasts, and anomaly alerts.

### What it does

- Measures real-time power (W), energy (kWh), current (A), voltage (V)
- Calculates carbon emissions using Pakistan's grid emission factor (0.45 kg CO₂/kWh)
- Detects anomalous consumption patterns using Isolation Forest ML
- Forecasts next 24 hours of energy/carbon using Linear Regression
- Displays everything on an OLED screen on the device and in a Flutter mobile app

---

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                         HARDWARE LAYER                           │
│                                                                   │
│  SCT-013 ──┐                                                      │
│  DHT11 ────┼──► ESP32 ──► OLED Display (live readings)          │
│  YF-S201 ──┘      │                                              │
│                    │  WiFi / MQTT Publish                         │
└────────────────────┼────────────────────────────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────────────────────────────┐
│                       MQTT BROKER                                 │
│              broker.hivemq.com:1883 (public)                     │
│         Topic: gogreen/textile/{device_id}/data                  │
└─────────────────────────────────────────────────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────────────────────────────┐
│                      BACKEND (FastAPI)                            │
│                                                                   │
│  mqtt_client.py ──► Subscribes to MQTT                           │
│       │                                                           │
│       ▼                                                           │
│  crud.py ──► SQLAlchemy ──► PostgreSQL                           │
│       │                                                           │
│       ▼                                                           │
│  AnomalyDetector (Isolation Forest) ── Real-time check          │
│                                                                   │
│  REST API Endpoints:                                              │
│    /api/sensors     /api/analytics                               │
│    /api/devices     /api/ml                                      │
│                                                                   │
│  Exposed via ngrok (HTTPS tunnel for mobile app)                 │
└─────────────────────────────────────────────────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────────────────────────────┐
│                   MOBILE APP (Flutter)                            │
│                                                                   │
│  Dashboard ── Analytics ── Alerts ── ML Models ── Devices        │
│                                                                   │
│  Firebase Auth ── Login / Signup / Auto session                  │
│  ApiService ────── HTTP polling (5s readings, 10s stats)         │
└─────────────────────────────────────────────────────────────────┘
```

---

## Tech Stack

| Layer | Technology | Purpose |
|---|---|---|
| Hardware | ESP32 + Arduino C++ | Sensor reading & MQTT publish |
| Sensors | SCT-013, DHT11, YF-S201 | Current, temp/humidity, flow |
| Display | SSD1306 OLED (128x64) | On-device live readout |
| Protocol | MQTT (paho-mqtt, PubSubClient) | IoT data transport |
| Backend | FastAPI (Python 3.11+) | REST API server |
| Database | PostgreSQL + SQLAlchemy | Persistent storage |
| ML | scikit-learn (Isolation Forest + Linear Regression) | Anomaly detection + forecasting |
| Auth | Firebase Authentication | Mobile app login |
| Mobile | Flutter (Dart) | Cross-platform mobile app |
| Tunnel | ngrok | Expose local backend to mobile |

---

## Project Structure

```
gogreen/
├── backend/
│   ├── app/
│   │   ├── main.py              # FastAPI app entry point, MQTT startup
│   │   ├── config.py            # Settings from .env (Pydantic)
│   │   ├── database.py          # SQLAlchemy engine + session
│   │   ├── models.py            # DB table definitions (Device, SensorReading, Anomaly, etc.)
│   │   ├── schemas.py           # Pydantic request/response models
│   │   ├── crud.py              # All database queries
│   │   ├── carbon_calculator.py # CO₂ math + cost + equivalents
│   │   ├── mqtt_client.py       # MQTT subscriber + real-time ML
│   │   └── routers/
│   │       ├── sensors.py       # /api/sensors endpoints
│   │       ├── analytics.py     # /api/analytics endpoints
│   │       ├── devices.py       # /api/devices endpoints
│   │       └── ml.py            # /api/ml endpoints
│   ├── ml_models/
│   │   ├── forecasting.py       # EmissionForecaster (Linear Regression)
│   │   ├── anomaly_detection.py # AnomalyDetector (Isolation Forest)
│   │   ├── train_ml_models.py   # Training script (run manually)
│   │   └── saved/               # Trained .pkl model files (gitignored)
│   ├── generate_test_data.py    # Synthetic data generator for ML training
│   ├── tests/
│   │   └── test_api.py          # Manual API test script
│   └── .env                     # Environment variables (never commit)
│
├── esp32/
│   └── gogreen_esp32.ino        # Arduino sketch (all sensors + MQTT)
│
└── mobile/
    └── lib/
        ├── main.dart            # App entry, Firebase init, auth stream
        ├── utils/navigation.dart
        ├── models/
        │   ├── sensor_reading.dart
        │   ├── device.dart
        │   └── daily_summary.dart
        ├── services/
        │   └── api_service.dart  # All HTTP calls to backend
        └── screens/
            ├── auth/
            │   ├── login_screen.dart
            │   └── signup_screen.dart
            ├── dashboard/dashboard_screen.dart
            ├── analytics/analytics_screen.dart
            ├── alerts/alerts_screen.dart
            ├── ml_models/ml_models_screen.dart
            └── devices/devices_screen.dart
```

---

## Setup & Installation

### Prerequisites

- Python 3.11+
- PostgreSQL running locally
- Flutter SDK 3.x
- Arduino IDE with ESP32 board support
- ngrok account (free tier works)

### 1. Backend Setup

```bash
# Clone and navigate
cd gogreen/backend

# Create virtual environment
python -m venv venv
source venv/bin/activate  # Windows: venv\Scripts\activate

# Install dependencies
pip install fastapi uvicorn sqlalchemy psycopg2-binary pydantic-settings
pip install paho-mqtt scikit-learn numpy pandas joblib
pip install python-jose passlib bcrypt
```

Create `.env` file in `backend/`:

```env
DATABASE_URL=postgresql://postgres:yourpassword@localhost:5432/gogreen_db
SECRET_KEY=your-secret-key-here-make-it-long
MQTT_BROKER=broker.hivemq.com
MQTT_PORT=1883
MQTT_TOPIC=gogreen/textile/+/data
MQTT_CLIENT_ID=gogreen_backend
EMISSION_FACTOR=0.45
LOG_LEVEL=INFO
```

Create the PostgreSQL database:

```sql
CREATE DATABASE gogreen_db;
```

### 2. Run the Backend

```bash
cd gogreen/backend
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Tables are auto-created on first run. Visit `http://localhost:8000/docs` for the interactive API docs.

### 3. Expose Backend via ngrok

```bash
ngrok http 8000
```

Copy the HTTPS URL (e.g. `https://abc123.ngrok-free.app`) and paste it into `mobile/lib/services/api_service.dart`:

```dart
static const String baseUrl = 'https://abc123.ngrok-free.app';
```

### 4. Generate Test Data (for ML training)

```bash
cd gogreen/backend
python generate_test_data.py
```

This creates ~8,640 realistic sensor readings (30 days × 288 readings/day) for `ESP32_001`.

### 5. Train ML Models

```bash
python ml_models/train_ml_models.py
```

Trains both the forecasting and anomaly models, saves them to `ml_models/saved/`.

### 6. ESP32 Setup

Open `gogreen_esp32.ino` in Arduino IDE. Update these constants:

```cpp
const char* WIFI_SSID = "YourWiFiName";
const char* WIFI_PASSWORD = "YourWiFiPassword";
const char* DEVICE_ID = "ESP32_001";  // Unique per device
```

Wiring:
- SCT-013 current sensor → GPIO 8
- DHT11 temperature/humidity → GPIO 4
- YF-S201 flow sensor → GPIO 10
- OLED SDA → GPIO 42, SCL → GPIO 41

Flash to ESP32, open Serial Monitor at 115200 baud to verify.

### 7. Flutter App Setup

```bash
cd gogreen/mobile
flutter pub get
flutter run
```

Firebase is already configured via `firebase_options.dart`. If setting up fresh, run `flutterfire configure`.

---

## Running the System

Full startup order:

```
1. Start PostgreSQL
2. Start backend:     uvicorn app.main:app --reload
3. Start ngrok:       ngrok http 8000
4. Update baseUrl in api_service.dart (if ngrok URL changed)
5. Flash ESP32 (or run generate_test_data.py for simulation)
6. Run Flutter app:   flutter run
```

Verify everything is working:

```bash
# Health check
curl http://localhost:8000/health

# Run API tests
python tests/test_api.py
```

---

## API Reference

### Health

| Method | Endpoint | Description |
|---|---|---|
| GET | `/health` | Backend + DB + MQTT status |
| GET | `/` | API info and available endpoints |

### Devices `/api/devices`

| Method | Endpoint | Description |
|---|---|---|
| POST | `/register` | Register new ESP32 device |
| GET | `/` | List all devices |
| GET | `/{device_id}` | Get specific device |

### Sensors `/api/sensors`

| Method | Endpoint | Params | Description |
|---|---|---|---|
| POST | `/reading` | body: SensorReadingCreate | Manually create a reading |
| GET | `/current` | `device_id` | Most recent reading |
| GET | `/latest` | `device_id`, `limit` | Last N readings |
| GET | `/range` | `device_id`, `start_date`, `end_date` | Readings in date range |
| GET | `/stats` | `device_id`, `hours` | Aggregated stats for period |

### Analytics `/api/analytics`

| Method | Endpoint | Params | Description |
|---|---|---|---|
| GET | `/daily-summary` | `device_id`, `date` | One day summary |
| GET | `/weekly-summary` | `device_id` | Last 7 days |
| GET | `/monthly-summary` | `device_id`, `year`, `month` | Full month |
| GET | `/carbon-equivalents` | `device_id`, `days` | Trees, km driven, etc. |
| GET | `/energy-cost` | `device_id`, `days`, `rate_per_kwh` | Cost in PKR |
| GET | `/comparison` | period1/period2 params | Compare two periods |
| GET | `/anomalies` | `device_id`, `limit` | Recent anomalies |
| GET | `/hourly-pattern` | `device_id`, `days` | Avg power by hour of day |

### ML `/api/ml`

| Method | Endpoint | Params | Description |
|---|---|---|---|
| POST | `/train/forecasting` | `device_id`, `days` | Train forecast model |
| POST | `/train/anomaly` | `device_id`, `days`, `contamination` | Train anomaly model |
| GET | `/forecast/next-hours` | `device_id`, `hours` | Predict next N hours |
| GET | `/forecast/tomorrow` | `device_id` | Full tomorrow forecast |
| POST | `/anomaly/detect` | power, current, temp, flow_rate | Single reading check |
| GET | `/anomaly/scan` | `device_id`, `hours` | Scan recent data |

---

## ML Models

### Anomaly Detection — Isolation Forest

**File:** `ml_models/anomaly_detection.py`

Isolation Forest works by randomly partitioning data. Points that are isolated quickly (few splits needed) are anomalies — they're "different" from the normal cluster.

**Features used:**
- Power consumption (W)
- Rate of change in power (W/interval)
- Current draw (A)
- Temperature (°C) — if available
- Water flow rate (L/min) — if available

**Severity levels:**
| Score | Severity | Meaning |
|---|---|---|
| Normal | 0 | Business as usual |
| ≥ 10th percentile | Low (1) | Slightly unusual |
| ≥ 5th percentile | Medium (2) | Investigate soon |
| ≥ 1st percentile | High (3) | Investigate now |
| < 1st percentile | Critical (4) | Immediate action |

**Training:** Needs minimum 100 readings. Run `train_ml_models.py` or call `POST /api/ml/train/anomaly`.

### Forecasting — Linear Regression

**File:** `ml_models/forecasting.py`

Predicts future power consumption (and derived carbon/energy) using time-based features and lag values from historical data.

**Features used:**
- Hour of day, day of week, day of month, month
- power_lag_1, power_lag_2, power_lag_3 (last 3 readings)
- Rolling mean of last 6 readings
- Temperature and humidity (if ≥80% of readings have them)

**Output per hour:**
```json
{
  "timestamp": "2025-12-15T14:00:00",
  "predicted_power": 1187.5,
  "predicted_energy_kwh": 1.1875,
  "predicted_carbon_kg": 0.5344
}
```

**Accuracy interpretation:**
- R² > 0.90 → Excellent
- R² > 0.70 → Good
- R² > 0.50 → Moderate (get more data)
- R² < 0.50 → Poor (check data quality)

---

## ESP32 Hardware

**Publish interval:** Every 10 seconds  
**Sensor read interval:** Every 5 seconds  
**Display update:** Every 1 second

**MQTT Message format:**
```json
{
  "device_id": "ESP32_001",
  "timestamp": 123456789,
  "current": 5.52,
  "voltage": 220,
  "power": 1214.4,
  "energy": 0.0337,
  "temperature": 28.5,
  "humidity": 65.0,
  "flow_rate": 2.5,
  "total_volume": 12.3
}
```

**Current calculation (SCT-013):**
```
voltage_sensor = (ADC_reading / 4095) × 3.3V − 1.65V (offset)
current = |voltage_sensor / 0.066|   (sensitivity: 66mV/A for SCT-013 100A)
power = 220V × current
```

**Energy accumulation:**
```
energy += (power_watts / 1000) × (5s / 3600s)   [kWh per interval]
```

---

## Mobile App Screens

### Dashboard
- Live circular power gauge (0–2000W with color: green/orange/red)
- Real-time current, energy, carbon, avg power cards
- Environmental metrics: temperature, humidity, flow rate
- 24-hour summary: peak power, data point count
- Backend connection indicator (green/red dot)
- Polls `/api/sensors/current` every 5s, `/api/sensors/stats` every 10s

### Analytics
- Period selector: Week / Month / Year
- Bar charts for power consumption and carbon emissions
- Summary cards: peak power, avg power, total CO₂
- Carbon equivalents: trees needed, km driven, flights
- Auto-generated insights based on thresholds

### Alerts
- Static alert list (currently hardcoded — needs API integration, see roadmap)
- Four types: critical (red), warning (orange), success (green), info (blue)
- Mark all as read, tap for detail dialog

### ML Models
- Forecasting and anomaly model status cards (trained / not trained)
- 24-hour forecast bar chart
- Recent anomalies list with severity badges
- Train buttons for both models
- Auto-refreshes every 10 seconds

### Devices
- Lists all registered ESP32 devices
- Online/offline status (last seen < 10 minutes = online)
- Demo fallback if API fails (3 sample devices)
- Add device dialog (UI only — needs backend wiring)

---

## Known Issues & Fixes

### Issue: `numpy` import error in `generate_test_data.py`
**Fix:** `numpy` is imported inside `if __name__ == "__main__"` — this is intentional to avoid circular imports. Make sure numpy is installed: `pip install numpy`.

### Issue: Feature count mismatch during prediction
**Fix:** Already handled in `anomaly_detection.py` via `self.num_features` padding. If you retrain with different sensors connected, delete the old `.pkl` file and retrain.

### Issue: MQTT reconnection loop
**Fix:** The `on_disconnect` callback logs the warning but doesn't auto-reconnect. The `loop_start()` in paho-mqtt 2.0 handles reconnection automatically if the broker is reachable.

### Issue: ngrok URL changes on every restart
**Fix:** Use a static ngrok domain (free on newer ngrok plans) or set `NGROK_AUTHTOKEN` and use `--domain your-fixed-domain.ngrok-free.app`.

### Issue: Alerts screen uses hardcoded data
**Status:** Known gap. The backend has `/api/analytics/anomalies` — alerts screen needs to fetch from it (see improvement roadmap).

### Issue: `withOpacity` Flutter deprecation warnings
**Fix:** Already fixed throughout the codebase — replaced with `withValues(alpha: x)`.

---

## Improvement Roadmap

See `IMPROVEMENTS.md` for the full prioritized list of what to build next.

---

*Built with ❤️ for FYP — IoT + ML + Mobile*