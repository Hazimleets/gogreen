// ═══════════════════════════════════════════════════════════
// GOGREEN - INTEGRATED ESP32 TEXTILE MONITOR
// ═══════════════════════════════════════════════════════════

#include <WiFi.h>
#include <PubSubClient.h>
#include <DHT.h>
#include <ArduinoJson.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>

#define SCT013_PIN 8
#define DHTPIN 4
#define FLOW_SENSOR_PIN 10
#define I2C_SDA 42
#define I2C_SCL 41

#define DHTTYPE DHT11
#define VOLTAGE_REF 3.3
#define ADC_RESOLUTION 4095
#define MAINS_VOLTAGE 220
#define PULSES_PER_LITER 450.0

#define SCREEN_WIDTH 128
#define SCREEN_HEIGHT 64
#define OLED_RESET -1

Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, OLED_RESET);
DHT dht(DHTPIN, DHTTYPE);

const char* WIFI_SSID = "Tenda_1D2118";
const char* WIFI_PASSWORD = "1234554321";
const char* MQTT_BROKER = "broker.hivemq.com";
const int MQTT_PORT = 1883;
const char* DEVICE_ID = "ESP32_001";

char MQTT_TOPIC[64];
char CONTROL_TOPIC[64];

WiFiClient espClient;
PubSubClient mqttClient(espClient);

float current = 0.0;
float voltage = MAINS_VOLTAGE;
float power = 0.0;
float energy = 0.0;
float temperature = 0.0;
float humidity = 0.0;

volatile unsigned long pulseCount = 0;
volatile unsigned long lastPulseTime = 0;
float flowRate = 0.0;
float totalVolume = 0.0;

unsigned long lastReadTime = 0;
unsigned long lastPublishTime = 0;
unsigned long lastDisplayUpdate = 0;
unsigned long lastWifiAttempt = 0;

const unsigned long READ_INTERVAL = 5000;
const unsigned long PUBLISH_INTERVAL = 10000;
const unsigned long DISPLAY_INTERVAL = 1000;
const unsigned long WIFI_RETRY_INTERVAL = 30000;

bool oledWorking = false;
bool wifiConnected = false;
bool mqttConnected = false;

void IRAM_ATTR pulseCounter() {
    pulseCount++;
    lastPulseTime = millis();
}

void setup() {
    Serial.begin(115200);
    delay(2000);

    snprintf(MQTT_TOPIC,    sizeof(MQTT_TOPIC),    "gogreen/textile/%s/data",    DEVICE_ID);
    snprintf(CONTROL_TOPIC, sizeof(CONTROL_TOPIC), "gogreen/textile/%s/control", DEVICE_ID);

    WiFi.mode(WIFI_STA);
    delay(500);

    Serial.println("\nGOGREEN ESP32 TEXTILE MONITOR");

    Wire.begin(I2C_SDA, I2C_SCL);
    delay(100);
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
        Serial.println("OLED initialized");
    } else {
        Serial.println("OLED not found");
    }

    dht.begin();
    pinMode(FLOW_SENSOR_PIN, INPUT_PULLUP);
    attachInterrupt(digitalPinToInterrupt(FLOW_SENSOR_PIN), pulseCounter, FALLING);
    Serial.println("Sensors initialized");

    connectWiFi();

    mqttClient.setServer(MQTT_BROKER, MQTT_PORT);
    mqttClient.setCallback(mqttCallback);

    Serial.printf("Device ID: %s\n", DEVICE_ID);
    Serial.printf("MQTT Topic: %s\n\n", MQTT_TOPIC);
}

void loop() {
    unsigned long currentTime = millis();

    if (WiFi.status() != WL_CONNECTED) {
        wifiConnected = false;
        if (currentTime - lastWifiAttempt > WIFI_RETRY_INTERVAL) {
            lastWifiAttempt = currentTime;
            connectWiFi();
        }
    } else {
        wifiConnected = true;
    }

    if (wifiConnected && !mqttClient.connected()) {
        mqttConnected = false;
        connectMQTT();
    } else if (mqttClient.connected()) {
        mqttConnected = true;
        mqttClient.loop();
    }

    if (currentTime - lastReadTime >= READ_INTERVAL) {
        lastReadTime = currentTime;
        readAllSensors();
        calculateEnergy();
    }

    if (currentTime - lastPublishTime >= PUBLISH_INTERVAL) {
        lastPublishTime = currentTime;
        if (mqttConnected) publishData();
    }

    if (currentTime - lastDisplayUpdate >= DISPLAY_INTERVAL) {
        lastDisplayUpdate = currentTime;
        updateDisplay();
    }

    delay(10);
}

void connectWiFi() {
    if (WiFi.status() == WL_CONNECTED) return;

    Serial.print("[WiFi] Connecting to: ");
    Serial.println(WIFI_SSID);

    WiFi.mode(WIFI_STA);
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);

    int attempts = 0;
    while (WiFi.status() != WL_CONNECTED && attempts < 20) {
        delay(500);
        Serial.print(".");
        attempts++;
    }

    if (WiFi.status() == WL_CONNECTED) {
        Serial.println("\n[WiFi] Connected!");
        Serial.print("[WiFi] IP: ");
        Serial.println(WiFi.localIP());
        wifiConnected = true;
    } else {
        Serial.println("\n[WiFi] Connection failed!");
        wifiConnected = false;
    }
}

void connectMQTT() {
    if (!wifiConnected) return;

    Serial.print("[MQTT] Connecting to broker...");

    char clientId[32];
    snprintf(clientId, sizeof(clientId), "%s_%04X", DEVICE_ID, (unsigned)random(0xffff));

    if (mqttClient.connect(clientId)) {
        Serial.println(" Connected!");
        mqttConnected = true;
        mqttClient.subscribe(CONTROL_TOPIC);
    } else {
        Serial.print(" Failed! Error: ");
        Serial.println(mqttClient.state());
        mqttConnected = false;
    }
}

void mqttCallback(char* topic, byte* payload, unsigned int length) {
    Serial.print("[MQTT] Message received: ");
    char message[length + 1];
    memcpy(message, payload, length);
    message[length] = '\0';
    Serial.println(message);

    if (strcmp(message, "reset") == 0) {
        energy = 0.0;
        totalVolume = 0.0;
        Serial.println("[CMD] Counters reset!");
    }
}

void readAllSensors() {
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

    current = abs(voltageSensor / 0.066);
    if (current < 0.1) current = 0.0;
    power = voltage * current;

    temperature = dht.readTemperature();
    humidity = dht.readHumidity();
    if (isnan(temperature)) temperature = 0.0;
    if (isnan(humidity)) humidity = 0.0;

    noInterrupts();
    unsigned long pulses = pulseCount;
    pulseCount = 0;
    interrupts();

    float timeElapsed = READ_INTERVAL / 1000.0;
    flowRate = (pulses / PULSES_PER_LITER) * (60.0 / timeElapsed);
    totalVolume += (pulses / PULSES_PER_LITER);
}

void calculateEnergy() {
    float timeInHours = (READ_INTERVAL / 1000.0) / 3600.0;
    energy += (power / 1000.0) * timeInHours;
}

void publishData() {
    StaticJsonDocument<512> doc;
    doc["device_id"] = DEVICE_ID;
    doc["timestamp"] = millis();
    doc["current"] = round(current * 100) / 100.0;
    doc["voltage"] = voltage;
    doc["power"] = round(power * 100) / 100.0;
    doc["energy"] = round(energy * 10000) / 10000.0;
    doc["temperature"] = round(temperature * 10) / 10.0;
    doc["humidity"] = round(humidity * 10) / 10.0;
    doc["flow_rate"] = round(flowRate * 100) / 100.0;
    doc["total_volume"] = round(totalVolume * 100) / 100.0;

    char jsonBuffer[512];
    serializeJson(doc, jsonBuffer);

    if (mqttClient.publish(MQTT_TOPIC, jsonBuffer)) {
        Serial.println("[MQTT] Data published!");
        Serial.println(jsonBuffer);
    } else {
        Serial.println("[MQTT] Publish failed!");
    }
}

void updateDisplay() {
    if (!oledWorking) return;

    display.clearDisplay();
    display.setTextSize(1);
    display.setTextColor(SSD1306_WHITE);

    display.setCursor(30, 0);
    display.println("GOGREEN");
    display.drawLine(0, 10, 128, 10, SSD1306_WHITE);

    display.setCursor(0, 13);
    display.print("WiFi:");
    display.print(wifiConnected ? "OK" : "X");
    display.print(" MQTT:");
    display.println(mqttConnected ? "OK" : "X");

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