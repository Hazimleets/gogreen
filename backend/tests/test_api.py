# gogreen/backend/tests/test_api.py

"""
API Testing Script
Tests all endpoints to ensure they work correctly
"""

import requests
import json
from datetime import datetime, timedelta

BASE_URL = "http://localhost:8000"


def test_health_check():
    """Test health endpoint"""
    print("\n[TEST] Health Check...")
    response = requests.get(f"{BASE_URL}/health")
    print(f"Status: {response.status_code}")
    print(f"Response: {response.json()}")
    assert response.status_code == 200


def test_register_device():
    """Test device registration"""
    print("\n[TEST] Register Device...")
    device_data = {
        "device_id": "ESP32_TEST_001",
        "name": "Test Machine",
        "location": "Test Floor",
        "machine_type": "Motor"
    }
    response = requests.post(
        f"{BASE_URL}/api/devices/register",
        json=device_data
    )
    print(f"Status: {response.status_code}")
    print(f"Response: {response.json()}")


def test_create_reading():
    """Test creating sensor reading"""
    print("\n[TEST] Create Sensor Reading...")
    reading_data = {
        "device_id": "ESP32_TEST_001",
        "current": 5.5,
        "voltage": 220,
        "power": 1210,
        "energy": 0.0034,
        "temperature": 28.5,
        "humidity": 65.0,
        "flow_rate": 2.5,
        "total_volume": 0.5
    }
    response = requests.post(
        f"{BASE_URL}/api/sensors/reading",
        json=reading_data
    )
    print(f"Status: {response.status_code}")
    print(f"Response: {response.json()}")


def test_get_latest_readings():
    """Test getting latest readings"""
    print("\n[TEST] Get Latest Readings...")
    response = requests.get(
        f"{BASE_URL}/api/sensors/latest",
        params={"device_id": "ESP32_TEST_001", "limit": 10}
    )
    print(f"Status: {response.status_code}")
    print(f"Number of readings: {len(response.json())}")


def test_get_daily_summary():
    """Test getting daily summary"""
    print("\n[TEST] Get Daily Summary...")
    today = datetime.utcnow().isoformat()
    response = requests.get(
        f"{BASE_URL}/api/analytics/daily-summary",
        params={"device_id": "ESP32_TEST_001", "date": today}
    )
    print(f"Status: {response.status_code}")
    if response.status_code == 200:
        print(f"Response: {json.dumps(response.json(), indent=2)}")


def test_sensor_stats():
    """Test sensor statistics"""
    print("\n[TEST] Get Sensor Stats...")
    response = requests.get(
        f"{BASE_URL}/api/sensors/stats",
        params={"device_id": "ESP32_TEST_001", "hours": 24}
    )
    print(f"Status: {response.status_code}")
    if response.status_code == 200:
        print(f"Response: {json.dumps(response.json(), indent=2)}")


def run_all_tests():
    """Run all tests"""
    print("=" * 50)
    print("API TESTING SUITE")
    print("=" * 50)
    
    try:
        test_health_check()
        test_register_device()
        test_create_reading()
        test_get_latest_readings()
        test_get_daily_summary()
        test_sensor_stats()
        
        print("\n" + "=" * 50)
        print("ALL TESTS COMPLETED!")
        print("=" * 50)
        
    except Exception as e:
        print(f"\n[ERROR] Test failed: {e}")


if __name__ == "__main__":
    run_all_tests()