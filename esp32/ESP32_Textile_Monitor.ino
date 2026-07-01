// ═══════════════════════════════════════════════════════════
// GOGREEN - INTEGRATED ESP32 TEXTILE MONITOR
// ═══════════════════════════════════════════════════════════
// Combines all sensors with optimized MQTT publishing
// Compatible with backend ML pipeline
// ═══════════════════════════════════════════════════════════

#include <WiFi.h>
#include <PubSubClient.h>
#include <DHT.h>
#include <ArduinoJson.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>

// ═══════════════════════════════════════════════════════════
// PIN DEFINITIONS
// ═══════════════════════════════════════════════════════════
#define SCT013_PIN 6              // Current sensor
#define DHTPIN 4                  // DHT sensor
#define FLOW_SENSOR_PIN 10        // Water flow sensor
#define I2C_SDA 1                 // OLED SDA
#define I2C_SCL 2                 // OLED SCL

// ═══════════════════════════════════════════════════════════
// SENSOR CONFIGURATIONS
// ═══════════════════════════════════════════════════════════
#define DHTTYPE DHT11             // Use DHT11 or DHT22
#define VOLTAGE_REF 3.3
#define ADC_RESOLUTION 4095
#define MAINS_VOLTAGE 220
#define PULSES_PER_LITER 450.0

// ═══════════════════════════════════════════════════════════
// OLED DISPLAY
// ═══════════════════════════════════════════════════════════
#define SCREEN_WIDTH 128
#define SCREEN_HEIGHT 64
#define OLED_RESET -1

Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, OLED_RESET);
DHT dht(DHTPIN, DHTTYPE);

// ═══════════════════════════════════════════════════════════
// WIFI & MQTT CONFIGURATION
// ═══════════════════════════════════════════════════════════
const char* WIFI_SSID = "Hazim Ansari";
const char* WIFI_PASSWORD = "Pakistan31372";

const char* MQTT_BROKER = "broker.hivemq.com";  // Use your broker
const int MQTT_PORT = 1883;
const char* DEVICE_ID = "ESP32_001";  // UNIQUE for each device

// IMPORTANT: Match backend MQTT_TOPIC pattern
// Backend expects: gogreen/textile/+/data
String MQTT_TOPIC = "gogreen/textile/" + String(DEVICE_ID) + "/data";

WiFiClient espClient;
PubSubClient mqttClient(espClient);

// ═══════════════════════════════════════════════════════════
// SENSOR VARIABLES
// ═══════════════════════════════════════════════════════════
// Current sensor
float current = 0.0;
float voltage = MAINS_VOLTAGE;
float power = 0.0;
float energy = 0.0;

// DHT sensor
float temperature = 0.0;
float humidity = 0.0;

// Flow sensor
volatile unsigned long pulseCount = 0;
volatile unsigned long lastPulseTime = 0;
float flowRate = 0.0;
float totalVolume = 0.0;

// Timing
unsigned long lastReadTime = 0;
unsigned long lastPublishTime = 0;
unsigned long lastDisplayUpdate = 0;

const unsigned long READ_INTERVAL = 5000;      // Read sensors every 5s
const unsigned long PUBLISH_INTERVAL = 10000;  // Publish every 10s
const unsigned long DISPLAY_INTERVAL = 1000;   // Update display every 1s

bool oledWorking = false;
bool wifiConnected = false;
bool mqttConnected = false;

// ═══════════════════════════════════════════════════════════
// INTERRUPT SERVICE ROUTINE
// ═══════════════════════════════════════════════════════════
void IRAM_ATTR pulseCounter() {
    pulseCount++;
    lastPulseTime = millis();
}

// ═══════════════════════════════════════════════════════════
// SETUP
// ═══════════════════════════════════════════════════════════
void setup() {
    Serial.begin(115200);
    delay(2000);
    
    Serial.println("\n╔════════════════════════════════════════════════════╗");
    Serial.println("║        GOGREEN ESP32 TEXTILE MONITOR              ║");
    Serial.println("╚════════════════════════════════════════════════════╝\n");
    
    // Initialize OLED
    Wire.begin(I2C_SDA, I2C_SCL);
    if (display.begin(SSD1306_SWITCHCAPVCC, 0x3C)) {
        oledWorking = true;
        display.clearDisplay();
        display.setTextSize(1);
        display.setTextColor(SSD1306_WHITE);
        display.setCursor(20, 20);
        display.println("GOGREEN");
        display.setCursor(10, 35);
        display.println("Initializing...");
        display.display();
        Serial.println("✅ OLED initialized");
    } else {
        Serial.println("⚠️  OLED not found");
    }
    
    // Initialize sensors
    dht.begin();
    pinMode(FLOW_SENSOR_PIN, INPUT_PULLUP);
    attachInterrupt(digitalPinToInterrupt(FLOW_SENSOR_PIN), pulseCounter, FALLING);
    
    Serial.println("✅ Sensors initialized");
    
    // Connect to WiFi
    connectWiFi();
    
    // Setup MQTT
    mqttClient.setServer(MQTT_BROKER, MQTT_PORT);
    mqttClient.setCallback(mqttCallback);
    
    Serial.println("\n╔════════════════════════════════════════════════════╗");
    Serial.println("║              SYSTEM READY                         ║");
    Serial.println("╚════════════════════════════════════════════════════╝\n");
    Serial.printf("Device ID: %s\n", DEVICE_ID);
    Serial.printf("MQTT Topic: %s\n\n", MQTT_TOPIC.c_str());
}

// ═══════════════════════════════════════════════════════════
// MAIN LOOP
// ═══════════════════════════════════════════════════════════
void loop() {
    unsigned long currentTime = millis();
    
    // Maintain WiFi connection
    if (WiFi.status() != WL_CONNECTED) {
        wifiConnected = false;
        connectWiFi();
    } else {
        wifiConnected = true;
    }
    
    // Maintain MQTT connection
    if (!mqttClient.connected()) {
        mqttConnected = false;
        connectMQTT();
    } else {
        mqttConnected = true;
        mqttClient.loop();
    }
    
    // Read sensors
    if (currentTime - lastReadTime >= READ_INTERVAL) {
        lastReadTime = currentTime;
        readAllSensors();
        calculateEnergy();
    }
    
    // Publish to MQTT
    if (currentTime - lastPublishTime >= PUBLISH_INTERVAL) {
        lastPublishTime = currentTime;
        if (mqttConnected) {
            publishData();
        }
    }
    
    // Update OLED display
    if (currentTime - lastDisplayUpdate >= DISPLAY_INTERVAL) {
        lastDisplayUpdate = currentTime;
        updateDisplay();
    }
    
    delay(10);
}

// ═══════════════════════════════════════════════════════════
// WIFI CONNECTION
// ═══════════════════════════════════════════════════════════
void connectWiFi() {
    Serial.print("[WiFi] Connecting to: ");
    Serial.println(WIFI_SSID);
    
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
    
    int attempts = 0;
    while (WiFi.status() != WL_CONNECTED && attempts < 20) {
        delay(500);
        Serial.print(".");
        attempts++;
    }
    
    if (WiFi.status() == WL_CONNECTED) {
        Serial.println("\n[WiFi] ✅ Connected!");
        Serial.print("[WiFi] IP: ");
        Serial.println(WiFi.localIP());
        wifiConnected = true;
    } else {
        Serial.println("\n[WiFi] ❌ Connection failed!");
        wifiConnected = false;
    }
}

// ═══════════════════════════════════════════════════════════
// MQTT CONNECTION
// ═══════════════════════════════════════════════════════════
void connectMQTT() {
    if (!wifiConnected) return;
    
    Serial.print("[MQTT] Connecting to broker...");
    
    String clientId = String(DEVICE_ID) + "_" + String(random(0xffff), HEX);
    
    if (mqttClient.connect(clientId.c_str())) {
        Serial.println(" ✅ Connected!");
        mqttConnected = true;
        
        // Subscribe to control topic (optional)
        String controlTopic = "gogreen/textile/" + String(DEVICE_ID) + "/control";
        mqttClient.subscribe(controlTopic.c_str());
    } else {
        Serial.print(" ❌ Failed! Error: ");
        Serial.println(mqttClient.state());
        mqttConnected = false;
    }
}

// ═══════════════════════════════════════════════════════════
// MQTT CALLBACK (for receiving commands)
// ═══════════════════════════════════════════════════════════
void mqttCallback(char* topic, byte* payload, unsigned int length) {
    Serial.print("[MQTT] Message received: ");
    String message;
    for (int i = 0; i < length; i++) {
        message += (char)payload[i];
    }
    Serial.println(message);
    
    // Parse commands (e.g., reset, calibrate)
    if (message == "reset") {
        energy = 0.0;
        totalVolume = 0.0;
        Serial.println("[CMD] Counters reset!");
    }
}

// ═══════════════════════════════════════════════════════════
// READ ALL SENSORS
// ═══════════════════════════════════════════════════════════
void readAllSensors() {
    // Read current sensor (SCT-013)
    long sum = 0;
    for (int i = 0; i < 100; i++) {
        int val = analogRead(SCT013_PIN);
        sum += val;
        delayMicroseconds(200);
    }
    
    float avgValue = sum / 100.0;
    float voltageSensor = (avgValue / ADC_RESOLUTION) * VOLTAGE_REF;
    float offset = VOLTAGE_REF / 2;
    voltageSensor -= offset;
    
    current = abs(voltageSensor / 0.066);  // 66mV per Amp for SCT-013-030
    if (current < 0.1) current = 0.0;
    
    power = voltage * current;
    
    // Read DHT sensor
    temperature = dht.readTemperature();
    humidity = dht.readHumidity();
    
    if (isnan(temperature)) temperature = 0.0;
    if (isnan(humidity)) humidity = 0.0;
    
    // Read flow sensor
    noInterrupts();
    unsigned long pulses = pulseCount;
    pulseCount = 0;
    interrupts();
    
    float timeElapsed = READ_INTERVAL / 1000.0;  // seconds
    flowRate = (pulses / PULSES_PER_LITER) * (60.0 / timeElapsed);  // L/min
    totalVolume += (pulses / PULSES_PER_LITER);
}

// ═══════════════════════════════════════════════════════════
// CALCULATE ENERGY
// ═══════════════════════════════════════════════════════════
void calculateEnergy() {
    float timeInHours = (READ_INTERVAL / 1000.0) / 3600.0;
    float energyIncrement = (power / 1000.0) * timeInHours;  // kWh
    energy += energyIncrement;
}

// ═══════════════════════════════════════════════════════════
// PUBLISH DATA TO MQTT
// ═══════════════════════════════════════════════════════════
void publishData() {
    // Create JSON document (MUST match backend schema!)
    StaticJsonDocument<512> doc;
    
    doc["device_id"] = DEVICE_ID;
    doc["timestamp"] = millis();  // Backend will use server timestamp
    doc["current"] = round(current * 100) / 100.0;
    doc["voltage"] = voltage;
    doc["power"] = round(power * 100) / 100.0;
    doc["energy"] = round(energy * 10000) / 10000.0;
    doc["temperature"] = round(temperature * 10) / 10.0;
    doc["humidity"] = round(humidity * 10) / 10.0;
    doc["flow_rate"] = round(flowRate * 100) / 100.0;
    doc["total_volume"] = round(totalVolume * 100) / 100.0;
    
    // Serialize to string
    char jsonBuffer[512];
    serializeJson(doc, jsonBuffer);
    
    // Publish
    if (mqttClient.publish(MQTT_TOPIC.c_str(), jsonBuffer)) {
        Serial.println("[MQTT] ✅ Data published!");
        Serial.println(jsonBuffer);
    } else {
        Serial.println("[MQTT] ❌ Publish failed!");
    }
}

// ═══════════════════════════════════════════════════════════
// UPDATE OLED DISPLAY
// ═══════════════════════════════════════════════════════════
void updateDisplay() {
    if (!oledWorking) return;
    
    display.clearDisplay();
    display.setTextSize(1);
    display.setTextColor(SSD1306_WHITE);
    
    // Header
    display.setCursor(30, 0);
    display.println("GOGREEN");
    display.drawLine(0, 10, 128, 10, SSD1306_WHITE);
    
    // Connection status
    display.setCursor(0, 13);
    display.print("WiFi:");
    display.print(wifiConnected ? "OK" : "X");
    display.print(" MQTT:");
    display.println(mqttConnected ? "OK" : "X");
    
    // Sensor data
    display.setCursor(0, 25);
    display.print("P:");
    display.print(power, 0);
    display.print("W ");
    display.print("I:");
    display.print(current, 1);
    display.println("A");
    
    display.setCursor(0, 37);
    display.print("T:");
    display.print(temperature, 1);
    display.print("C ");
    display.print("H:");
    display.print(humidity, 0);
    display.println("%");
    
    display.setCursor(0, 49);
    display.print("Flow:");
    display.print(flowRate, 1);
    display.println("L/m");
    
    display.display();
}

// ═══════════════════════════════════════════════════════════
// END OF CODE
// ═══════════════════════════════════════════════════════════