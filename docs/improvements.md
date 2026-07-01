# GoGreen — Improvements & What to Build Next

Gaps found in code review + prioritized ideas to make the system stronger for FYP and beyond.

---

## 🔴 CRITICAL FIXES (Broken right now)

### 1. Fix Alerts Screen — Wire to Real API

**File:** `lib/screens/alerts/alerts_screen.dart`  
**Problem:** Alerts are hardcoded. The ML model stores real anomalies in the database, but the screen never fetches them.

```dart
// In _AlertsScreenState, add:
Future<void> _loadAnomalies() async {
  setState(() => isLoading = true);
  try {
    final response = await http.get(
      Uri.parse('${ApiService.baseUrl}/api/analytics/anomalies?device_id=ESP32_001&limit=50'),
    );
    if (response.statusCode == 200) {
      final List data = json.decode(response.body);
      setState(() {
        alerts = data.map((a) => {
          'id': a['id'],
          'type': _severityToType(a['severity']),
          'title': a['anomaly_type'].replaceAll('_', ' ').toUpperCase(),
          'message': a['description'] ?? 'Anomaly detected',
          'timestamp': DateTime.parse(a['timestamp']),
          'isRead': a['acknowledged'],
        }).toList();
        isLoading = false;
      });
    }
  } catch (e) { setState(() => isLoading = false); }
}

String _severityToType(int severity) {
  switch(severity) {
    case 4: return 'critical';
    case 3: return 'warning';
    case 2: return 'warning';
    default: return 'info';
  }
}
```

---

### 2. Add Missing ML Endpoints to Backend

The Flutter app (`api_service.dart`) calls these endpoints that don't exist yet:
- `GET /api/ml/status` — model training status
- `GET /api/ml/forecast/{device_id}?hours=24` — forecast
- `GET /api/ml/anomalies/{device_id}?hours=24` — anomaly scan

Add to `app/routers/ml.py`:

```python
@router.get("/status")
def get_ml_status():
    """Get status of all ML models"""
    return {
        "forecasting": {
            "is_trained": forecaster.is_trained,
            "features": forecaster.feature_names if forecaster.is_trained else []
        },
        "anomaly": {
            "is_trained": detector.is_trained,
            "thresholds": detector.thresholds if detector.is_trained else {}
        }
    }

@router.get("/forecast/{device_id}")
async def get_forecast_by_id(device_id: str, hours: int = Query(24), db: Session = Depends(get_db)):
    """Alias endpoint matching what mobile app calls"""
    # redirect to existing forecast/next-hours logic
    return await forecast_next_hours(device_id=device_id, hours=hours, db=db)

@router.get("/anomalies/{device_id}")
async def get_anomalies_by_id(device_id: str, hours: int = Query(24), db: Session = Depends(get_db)):
    """Alias endpoint matching what mobile app calls"""
    return await scan_for_anomalies(device_id=device_id, hours=hours, db=db)
```

---

### 3. Fix Training Endpoints — Query Params vs Body

`api_service.dart` sends training requests as JSON body:
```dart
body: json.encode({'device_id': deviceId, 'days': days})
```

But the router reads them as query params:
```python
async def train_forecasting(device_id: str = Query(...), days: int = Query(30)):
```

These never match. Fix the router to accept a request body, or fix the Flutter service to use query params:

```dart
// Option A: Fix Dart to use query params (easier)
Uri.parse('$baseUrl/api/ml/train/forecasting?device_id=$deviceId&days=$days')
// with POST and no body

// Option B: Fix Python to accept body
class TrainRequest(BaseModel):
    device_id: str
    days: int = 30

async def train_forecasting(request: TrainRequest, db: Session = Depends(get_db)):
    device_id = request.device_id
    days = request.days
```

---

## 🟡 QUICK WINS (1–2 days each)

### 4. WebSocket for True Real-Time Updates

Currently the app polls every 5 seconds. WebSocket gives instant push when new data arrives.

**Backend:**
```python
# app/main.py
from fastapi import WebSocket
from fastapi.websockets import WebSocketDisconnect

connected_clients = []

@app.websocket("/ws/{device_id}")
async def websocket_endpoint(websocket: WebSocket, device_id: str):
    await websocket.accept()
    connected_clients.append((device_id, websocket))
    try:
        while True:
            await websocket.receive_text()  # keep alive
    except WebSocketDisconnect:
        connected_clients.remove((device_id, websocket))
```

Then in `mqtt_client.py`, after storing a reading:
```python
import asyncio
for dev_id, ws in connected_clients:
    if dev_id == reading.device_id:
        asyncio.run(ws.send_json(reading_dict))
```

**Flutter:**
```dart
// Replace polling stream with WebSocket
WebSocketChannel channel = WebSocketChannel.connect(
  Uri.parse('ws://your-backend/ws/ESP32_001'),
);
channel.stream.listen((data) {
  final reading = SensorReading.fromJson(json.decode(data));
  setState(() => currentReading = reading);
});
```

---

### 5. Add Acknowledge Anomaly Button

The `anomalies` table has an `acknowledged` field but there's no endpoint or UI to set it.

**Backend:**
```python
@router.put("/anomalies/{anomaly_id}/acknowledge")
def acknowledge_anomaly(anomaly_id: int, db: Session = Depends(get_db)):
    db.query(models.Anomaly).filter(
        models.Anomaly.id == anomaly_id
    ).update({"acknowledged": True})
    db.commit()
    return {"status": "acknowledged"}
```

**Flutter:** Add a swipe-to-acknowledge or tap action in the alerts card.

---

### 6. Energy Cost Calculator Screen

Backend already has `/api/analytics/energy-cost` with adjustable PKR/kWh rate. Build a simple Flutter screen with a slider for the electricity rate that recalculates cost live.

```dart
// Simple slider widget
Slider(
  value: ratePerKwh,
  min: 15, max: 60,
  onChanged: (val) => setState(() { ratePerKwh = val; _loadCost(); }),
)
Text('PKR ${totalCost.toStringAsFixed(2)}')
```

---

### 7. Period Comparison Screen

Backend has `/api/analytics/comparison` which compares two time periods and returns percentage changes. This is great for showing "after we turned off machines at night, energy dropped X%".

Build a screen with two date range pickers and display the `changes` dict as before/after cards.

---

## 🟢 MEDIUM FEATURES (3–5 days each)

### 8. Push Notifications via Firebase Cloud Messaging (FCM)

When the backend detects an anomaly via MQTT, it should push a notification to the mobile app.

**Steps:**
1. Add `firebase-admin` to backend: `pip install firebase-admin`
2. Download service account JSON from Firebase Console
3. In `mqtt_client.py` `_check_anomaly()`:

```python
import firebase_admin
from firebase_admin import credentials, messaging

cred = credentials.Certificate("firebase-service-account.json")
firebase_admin.initialize_app(cred)

def send_push_notification(device_id: str, title: str, body: str, user_token: str):
    message = messaging.Message(
        notification=messaging.Notification(title=title, body=body),
        data={"device_id": device_id},
        token=user_token,
    )
    messaging.send(message)
```

4. Store FCM tokens per user in the `users` table when app starts.

---

### 9. Daily Summary Pre-aggregation (APScheduler)

The analytics endpoints recalculate from raw data every call. As `sensor_readings` grows (288 rows/day/device), queries slow down. Pre-aggregate nightly.

```bash
pip install apscheduler
```

```python
# app/main.py
from apscheduler.schedulers.asyncio import AsyncIOScheduler

scheduler = AsyncIOScheduler()

@scheduler.scheduled_job('cron', hour=0, minute=5)
async def aggregate_daily_summaries():
    db = SessionLocal()
    yesterday = datetime.utcnow() - timedelta(days=1)
    devices = crud.get_all_devices(db)
    for device in devices:
        summary = crud.get_daily_summary(db, device.device_id, yesterday)
        if summary:
            # Write to daily_summaries table
            pass
    db.close()

# In lifespan startup:
scheduler.start()
```

---

### 10. Multi-Device Dashboard

The current dashboard is single-device. For a factory with 10 machines, add a fleet overview:

- Summary table: Device | Power | Carbon | Status | Last Seen
- Tap any row to drill into that device's dashboard
- Total factory power = sum of all devices

Backend change needed: `GET /api/sensors/fleet-summary` — queries all active devices.

---

### 11. CSV/PDF Report Export

Factory managers want to share reports. 

**Backend:**
```python
# Install: pip install reportlab pandas

@router.get("/report/monthly")
def generate_monthly_report(device_id: str, year: int, month: int, format: str = "csv"):
    # Fetch data, build PDF/CSV, return as FileResponse
    pass
```

**Flutter:** Use `url_launcher` to open the report URL in browser, or `dio` to download and share via `share_plus`.

---

## 🔵 BIG FEATURES (1–2 weeks each)

### 12. Upgrade to LSTM Forecasting

Linear Regression works but LSTM (Long Short-Term Memory) would capture temporal patterns much better — daily cycles, weekly patterns.

```bash
pip install tensorflow  # or pytorch
```

The `EmissionForecaster` class is already designed to be swappable — just change the `train()` and `predict()` implementations.

LSTM architecture for this use case:
```
Input: sequence of last 48 hourly readings (2 days history)
LSTM(64) → LSTM(32) → Dense(1)
Output: next hour power prediction
```

---

### 13. Anomaly Root Cause Analysis

Current system flags anomalies but doesn't explain *why*. Upgrade the anomaly card to show:

- "Power is 35% above average for this time of day"
- "Unusual pattern during expected off-hours (2 AM)"
- "Temperature spike correlates with power spike — possible cooling failure"

This requires comparing the flagged reading against the hourly pattern baseline from `/api/analytics/hourly-pattern`.

---

### 14. Admin Web Dashboard (React)

A browser-based view for supervisors who don't have the mobile app:
- All devices on one screen
- Historical charts (use Chart.js or Recharts)
- Alert management

The FastAPI backend already supports CORS — just point a React app at the same base URL.

---

### 15. MQTT → Your Own Broker (Security)

Currently using `broker.hivemq.com` — a public broker. Anyone who knows your topic string can subscribe to your data.

For production:
1. Deploy Mosquitto: `docker run -p 1883:1883 eclipse-mosquitto`
2. Add username/password auth
3. Update `MQTT_BROKER`, `MQTT_USERNAME`, `MQTT_PASSWORD` in `.env`
4. Update ESP32 sketch to use credentials

---

### 16. Offline Mode for Mobile App

If backend is unreachable, the app shows an error. Instead, cache the last known readings locally using `shared_preferences` or `sqflite`.

```dart
// On successful API response:
prefs.setString('last_reading', json.encode(reading.toJson()));

// On API failure:
final cached = prefs.getString('last_reading');
if (cached != null) {
  setState(() => currentReading = SensorReading.fromJson(json.decode(cached)));
  // Show "cached data from X minutes ago" banner
}
```

---

## Summary Table

| # | Feature | Priority | Effort | Impact |
|---|---|---|---|---|
| 1 | Fix Alerts screen API | 🔴 Critical | 2h | Fixes broken screen |
| 2 | Add missing ML endpoints | 🔴 Critical | 2h | Fixes broken ML screen |
| 3 | Fix training request format | 🔴 Critical | 1h | Makes training work |
| 4 | WebSocket real-time | 🟡 High | 1 day | Better UX |
| 5 | Acknowledge anomaly button | 🟡 Medium | 3h | Completes alert flow |
| 6 | Cost calculator screen | 🟡 Medium | 4h | Useful demo feature |
| 7 | Period comparison screen | 🟡 Medium | 1 day | Strong FYP demo |
| 8 | FCM push notifications | 🟢 Medium | 2 days | Impresses evaluators |
| 9 | Daily summary scheduler | 🟢 Medium | 1 day | Performance fix |
| 10 | Multi-device dashboard | 🟢 Medium | 2 days | Scales to real factory |
| 11 | Report export CSV/PDF | 🟢 Medium | 2 days | Practical deliverable |
| 12 | LSTM forecasting | 🔵 Big | 1 week | Better ML accuracy |
| 13 | Root cause analysis | 🔵 Big | 1 week | Deeper ML insights |
| 14 | Admin web dashboard | 🔵 Big | 2 weeks | More complete product |
| 15 | Private MQTT broker | 🔵 Big | 1 day | Security |
| 16 | Offline mode | 🔵 Big | 3 days | Better UX |