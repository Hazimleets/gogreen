# GoGreen — Developer Cheat Sheet & Deep Docs

> Everything you need to understand, debug, extend, or present the GoGreen system.

---

## PART 1: HOW DATA FLOWS (Trace Any Request)

### Path 1: ESP32 → Database (Real-time MQTT)

```
ESP32 reads sensors (every 5s)
    │
    ▼
ESP32 publishes JSON to MQTT topic:
    "gogreen/textile/ESP32_001/data"
    │
    ▼
broker.hivemq.com (public free broker)
    │
    ▼
mqtt_client.py → on_message() fires
    │
    ├─► Validates required fields [device_id, current, voltage, power, energy]
    │
    ├─► Creates SensorReadingCreate schema (Pydantic validates types/ranges)
    │
    ├─► crud.create_sensor_reading(db, reading)
    │       ├─► get_or_create_device() [auto-registers unknown devices]
    │       ├─► CarbonCalculator.calculate_emission(energy_kwh)
    │       │       = energy × 0.45 kg/kWh (Pakistan emission factor)
    │       └─► Inserts SensorReading row + updates device.last_seen
    │
    └─► If AnomalyDetector is trained:
            detector.detect(power, current, temp, flow_rate, recent_power)
            If anomaly: crud.create_anomaly(db, ...)
```

### Path 2: Mobile App → Dashboard Numbers

```
DashboardScreen.initState()
    │
    ├─► ApiService.checkBackendHealth() → GET /health
    │       returns true/false → shows green/red dot
    │
    ├─► ApiService.pollCurrentReading(deviceId, interval: 5s)
    │       Stream.periodic → GET /api/sensors/current?device_id=ESP32_001
    │       → crud.get_latest_readings(db, device_id, limit=1)
    │       → Returns most recent SensorReading row
    │       → SensorReading.fromJson() → updates currentReading state
    │
    └─► ApiService.pollSensorStats(deviceId, interval: 10s, hours: 24)
            GET /api/sensors/stats?device_id=ESP32_001&hours=24
            → Queries all readings in last 24h
            → Returns avg_power, peak_power, total_energy, total_carbon
            → Updates stats state → card values update
```

### Path 3: ML Training + Prediction

```
TRAINING (manual trigger via app or script):
POST /api/ml/train/forecasting?device_id=ESP32_001&days=30
    │
    ▼
ml.py router → fetches 30 days of readings from DB
    │
    ▼
forecaster.train(timestamps, power_values, temp_values, humidity_values)
    │
    ├─► prepare_data() → creates DataFrame with lag features, rolling mean
    ├─► Splits 80% train / 20% test
    ├─► scaler.fit_transform() → normalizes features
    ├─► LinearRegression().fit()
    └─► Returns MAE, RMSE, R² metrics
    │
    ▼
forecaster.save_model() → joblib.dump() to ml_models/saved/forecasting_model.pkl

PREDICTION:
GET /api/ml/forecast/next-hours?device_id=ESP32_001&hours=24
    │
    ▼
Gets last 100 readings → extracts recent_power list
    │
    ▼
forecaster.predict_next_hours(start_time, 24, recent_power)
    │
    └─► Loop 24 times:
            predict(timestamp, recent_power[-10:])
                → extract [hour, day_of_week, day, month, lag1, lag2, lag3, rolling_mean]
                → scale → model.predict()
            predicted_energy = power / 1000  (kW for 1 hour)
            predicted_carbon = energy × 0.45
            Append prediction to history for next iteration
```

---

## PART 2: EVERY FILE EXPLAINED

### `app/config.py`
Loads all environment variables from `.env` using `pydantic_settings.BaseSettings`.  
Key fields: `DATABASE_URL`, `EMISSION_FACTOR` (0.45), `MQTT_BROKER`.  
`extra = 'ignore'` means unknown env vars don't crash the app.  
Access anywhere: `from app.config import settings` then `settings.EMISSION_FACTOR`.

### `app/database.py`
Creates the SQLAlchemy engine with connection pooling (`pool_size=10`).  
`SessionLocal` is the session factory — one session per request.  
`get_db()` is a FastAPI dependency that yields a session and closes it after the request.  
`Base` is the declarative base all models inherit from.

### `app/models.py`
Defines all database tables as Python classes. Key tables:

| Model | Table | Purpose |
|---|---|---|
| Device | devices | One row per ESP32 |
| SensorReading | sensor_readings | Time-series sensor data (grows fast) |
| Anomaly | anomalies | ML-detected unusual patterns |
| Prediction | predictions | Future forecasts (currently not stored) |
| DailySummary | daily_summaries | Pre-aggregated daily stats (for speed) |
| User | users | Mobile app accounts (Firebase handles auth, this is optional) |
| AlertConfig | alert_configs | User-configured thresholds |

**Important:** `SensorReading.device_id` stores the *integer* primary key of Device, not the string `"ESP32_001"`. That's why every CRUD function calls `get_device_by_id()` first to resolve the string → int.

### `app/schemas.py`
Pydantic models for request/response validation. Two purposes:
1. **Input validation:** `SensorReadingCreate` enforces `current` is 0–100A, `voltage` is 0–500V, etc.
2. **Output serialization:** `SensorReadingResponse` controls exactly what the API returns.

`from_attributes = True` (was `orm_mode = True` in Pydantic v1) allows converting SQLAlchemy model instances directly to schema.

### `app/crud.py`
All database interaction lives here. No SQL in routers.

Key functions:
- `get_or_create_device()` — auto-registers devices seen for the first time via MQTT
- `create_sensor_reading()` — also calls carbon calculator before saving
- `get_daily_summary()` — uses `func.sum()`, `func.avg()`, `func.max()` — these are SQL aggregations, very efficient
- `get_readings_by_date_range()` — uses `and_()` for compound WHERE clause

### `app/carbon_calculator.py`
Pure math, no DB access.

```python
# Core formula:
emission_kg = energy_kwh × 0.45   # Pakistan grid factor

# Equivalents:
trees_needed = carbon_kg / 21      # 1 tree absorbs ~21kg CO₂/year
km_driven = carbon_kg / 0.12       # Car emits ~0.12kg CO₂/km
```

Emission factor is 0.45 kg CO₂/kWh. Pakistan's actual factor varies (0.4–0.5) — this is a reasonable middle value.

### `app/mqtt_client.py`
The real-time heart of the backend. Runs as a background thread via `loop_start()`.

**Important paho-mqtt 2.0 change:** Must pass `callback_api_version=CallbackAPIVersion.VERSION2` to `mqtt.Client()`. The old API had different callback signatures.

**on_message flow:** Receives JSON → validates fields → creates schema → stores in DB → optionally runs anomaly detection.

**Why not forecast on every message?** Forecasting is CPU-intensive (it's commented out). It should run on a schedule (every hour), not per message.

### `app/routers/sensors.py`
REST endpoints for raw sensor data. The `POST /reading` endpoint is for manual testing — normal data flow is ESP32 → MQTT → auto-stored.

### `app/routers/analytics.py`
Higher-level analysis endpoints. All return pre-computed summaries, not raw data.

`/comparison` is powerful for the FYP demo — compare before/after any optimization.  
`/hourly-pattern` shows which hours consume most power — useful for scheduling insights.

### `app/routers/ml.py`
Two sets of endpoints: training (`POST`) and inference (`GET`).  
Models are module-level singletons (`forecaster = EmissionForecaster()`). They load saved `.pkl` files on startup. If not found, they log a warning but don't crash.

### `ml_models/anomaly_detection.py`
**Isolation Forest explained:** Builds random binary trees by picking a random feature and a random split value. Normal points need many splits to isolate (they cluster together). Anomalies are isolated in very few splits. The anomaly score is based on average path length.

`contamination=0.05` means "I expect 5% of my training data to be anomalies." This affects the decision boundary.

The `num_features` attribute is critical — saved with the model so `detect()` can pad or truncate feature vectors to match what the model was trained on.

### `ml_models/forecasting.py`
**Lag features explained:** `power_lag_1` = power from the previous reading. This gives the model recent context — if power was high 5 minutes ago, it's probably still high.

**Rolling mean:** Average of last 6 readings = 30 minutes of smoothed trend. Removes noise.

**Why Linear Regression?** Simple, fast, interpretable. For an FYP it's perfect. Real production systems would use LSTM or Prophet for better accuracy on time series.

The `feature_names` list is saved with the model. If you train with temperature and then predict without it, the code adds default values (20°C, 50% humidity) rather than crashing.

### `generate_test_data.py`
Generates realistic synthetic data matching textile factory patterns:
- Peak power at 14:00 (~1300W)
- Night minimum at 03:00 (~240W)  
- Weekend reduction (Saturday 60%, Sunday 30%)
- 3% random anomalies (spikes, dips, stuck values)
- Temperature varies by time of day and season (sin curve)
- Flow rate proportional to power (more production = more water)

**Why is it needed?** You can't train ML models without data. This script lets you demo the full system without waiting weeks for real data to accumulate.

### `lib/services/api_service.dart`
All HTTP calls to the backend. Key patterns:

- `pollCurrentReading()` returns a `Stream<SensorReading?>` using `Stream.periodic` — the Flutter dashboard subscribes to this stream and rebuilds on each new value.
- Training endpoints use 60-second timeout (normal API uses 10s) because ML training takes time.
- Failed requests return empty maps/lists rather than throwing — prevents the whole screen from crashing if one endpoint fails.

### `lib/screens/dashboard/dashboard_screen.dart`
Most complex screen. Uses two stream subscriptions + a Timer for health checks.

`dispose()` cancels all subscriptions — critical to prevent memory leaks and "setState called after dispose" errors.

The circular gauge uses `CircularProgressIndicator` with `value = power / 2000` — simple but effective.

---

## PART 3: DATABASE SCHEMA (Quick Reference)

```sql
-- Key columns only

devices
  id           INTEGER PK
  device_id    VARCHAR(50) UNIQUE   -- "ESP32_001"
  name         VARCHAR(100)
  location     VARCHAR(200)
  machine_type VARCHAR(50)
  is_active    BOOLEAN DEFAULT true
  last_seen    DATETIME

sensor_readings
  id              INTEGER PK
  device_id       INTEGER FK → devices.id
  timestamp       DATETIME INDEX
  current         FLOAT   -- Amperes
  voltage         FLOAT   -- Volts
  power           FLOAT   -- Watts
  energy          FLOAT   -- kWh (cumulative per reading interval)
  temperature     FLOAT   -- °C (nullable)
  humidity        FLOAT   -- % (nullable)
  flow_rate       FLOAT   -- L/min (nullable)
  total_volume    FLOAT   -- Liters (nullable)
  carbon_emission FLOAT   -- kg CO₂ (calculated on insert)

anomalies
  id                   INTEGER PK
  device_id            INTEGER FK → devices.id
  timestamp            DATETIME
  anomaly_type         VARCHAR(50)  -- "high_power" | "unusual_pattern"
  severity             INTEGER      -- 1=Low, 2=Medium, 3=High, 4=Critical
  description          TEXT
  actual_value         FLOAT
  expected_value       FLOAT
  deviation_percentage FLOAT
  acknowledged         BOOLEAN DEFAULT false
```

---

## PART 4: ENVIRONMENT VARIABLES REFERENCE

```env
# Required
DATABASE_URL=postgresql://user:password@localhost:5432/gogreen_db
SECRET_KEY=any-random-string-at-least-32-chars

# MQTT (defaults work fine with HiveMQ public broker)
MQTT_BROKER=broker.hivemq.com
MQTT_PORT=1883
MQTT_TOPIC=gogreen/textile/+/data
MQTT_CLIENT_ID=gogreen_backend

# Carbon math
EMISSION_FACTOR=0.45   # kg CO₂ per kWh (Pakistan grid)

# Optional ML
MIN_TRAINING_SAMPLES=100
AUTO_TRAIN_MODELS=false

# Logging
LOG_LEVEL=INFO
```

---

## PART 5: COMMON DEBUG COMMANDS

```bash
# Check if backend is running
curl http://localhost:8000/health

# Check DB has data
curl "http://localhost:8000/api/sensors/stats?device_id=ESP32_001&hours=24"

# Manually push a test reading
curl -X POST http://localhost:8000/api/sensors/reading \
  -H "Content-Type: application/json" \
  -d '{"device_id":"ESP32_001","current":5.5,"voltage":220,"power":1210,"energy":0.0034}'

# Check what devices are registered
curl http://localhost:8000/api/devices/

# Get last 5 readings
curl "http://localhost:8000/api/sensors/latest?device_id=ESP32_001&limit=5"

# Train forecasting from terminal
curl -X POST "http://localhost:8000/api/ml/train/forecasting?device_id=ESP32_001&days=30"

# Get 24-hour forecast
curl "http://localhost:8000/api/ml/forecast/next-hours?device_id=ESP32_001&hours=24"

# Check PostgreSQL directly
psql -U postgres -d gogreen_db -c "SELECT COUNT(*) FROM sensor_readings;"
psql -U postgres -d gogreen_db -c "SELECT * FROM devices;"
```

---

## PART 6: WHAT'S MISSING / GAPS IN CURRENT CODE

### 1. Alerts Screen — Hardcoded Data
**File:** `lib/screens/alerts/alerts_screen.dart`  
**Problem:** Alert list is hardcoded. Real anomalies from the ML model are stored in the database but never fetched by this screen.  
**Fix needed:** Call `GET /api/analytics/anomalies?device_id=ESP32_001&limit=50` in `initState()` and map the response to the alert card format.

### 2. ML Router Missing from Backend
**File:** `app/routers/ml.py` exists but the mobile app calls endpoints like `/api/ml/forecast/{device_id}` and `/api/ml/anomalies/{device_id}` and `/api/ml/status` that don't exist in the current `ml.py` router.  
**Fix needed:** Add these three endpoints to `ml.py`.

### 3. Prediction Results Not Persisted
**File:** `app/routers/ml.py` — `forecast_tomorrow()` calculates predictions but never saves them to the `predictions` table.  
**Fix needed:** Loop through predictions and call `crud.create_prediction()` (which needs to be written in `crud.py`).

### 4. DailySummary Table Not Used
**File:** `app/models.py` defines `DailySummary` but nothing populates it. The analytics router recalculates from raw data every time, which gets slow as the table grows.  
**Fix needed:** A background task (APScheduler) that runs at midnight and writes daily summaries.

### 5. Push Notifications Not Implemented
**File:** `app/mqtt_client.py` — `_check_anomaly()` has `# TODO: Send push notification`.  
**Fix needed:** Firebase Cloud Messaging (FCM) integration.

### 6. AlertConfig Table Not Used
**File:** `app/models.py` defines `AlertConfig` but there are no endpoints or UI to manage it.

### 7. Devices Screen — Add Device Does Nothing
**File:** `lib/screens/devices/devices_screen.dart` — the "Add" button shows a dialog but doesn't call the API.

---

## PART 7: IMPROVEMENT ROADMAP (Prioritized)

See `IMPROVEMENTS.md` for full details with implementation hints.

**Quick wins (1–2 days each):**
- Fix Alerts screen to use real API data
- Add missing ML status/forecast/anomaly endpoints
- WebSocket for true real-time push (eliminate polling)

**Medium effort (3–5 days):**
- Push notifications via FCM
- Daily summary pre-aggregation with APScheduler  
- Multi-device comparison dashboard

**Big features (1–2 weeks):**
- LSTM model upgrade for better forecast accuracy
- PDF/Excel report generation
- Admin web dashboard (React)

---

## PART 8: FYP PRESENTATION TALKING POINTS

### Problem Statement
"Textile factories in Pakistan have no per-machine energy visibility. They receive one monthly electricity bill for the entire factory with no breakdown of which machine consumed what, making optimization impossible. Our carbon monitoring solution fills this gap."

### Technical Novelty
- End-to-end IoT pipeline from physical sensor to ML prediction in a single integrated system
- Unsupervised anomaly detection (Isolation Forest) requires no labeled data — it learns normal behavior automatically
- Pakistan-specific carbon emission factor (0.45 kg CO₂/kWh) makes the carbon calculations locally relevant

### Demo Script
1. Show live dashboard with power gauge updating every 5 seconds
2. Navigate to Analytics → show weekly power chart
3. Show Carbon Equivalents — "this week's consumption = X trees needed"
4. Open ML Models → show 24-hour forecast chart
5. Show anomaly list from ML scan
6. Show ESP32 device with OLED display running live

### Key Numbers to Memorize
- 0.45 kg CO₂ per kWh — Pakistan's grid emission factor
- 1 tree absorbs ~21 kg CO₂ per year
- Isolation Forest: 100 trees, contamination = 5%
- App polls current reading every 5 seconds
- Test dataset: 8,640 readings = 30 days × 288 per day (every 5 min)