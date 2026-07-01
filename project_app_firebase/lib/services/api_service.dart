// lib/services/api_service.dart - ENHANCED WITH DEBUG LOGGING

import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:developer' as developer;
import 'package:http/http.dart' as http;
import '../models/sensor_reading.dart';
import '../models/device.dart';
import '../models/daily_summary.dart';

class ApiService {
  static const String baseUrl = 'https://unecliptic-maia-trainable.ngrok-free.dev';
  static const Duration timeoutDuration = Duration(seconds: 10);

  // ═══════════════════════════════════════════════════════════
  // HEALTH CHECK
  // ═══════════════════════════════════════════════════════════

  static Future<bool> checkBackendHealth() async {
    developer.log('═══════════════════════════════════════', name: 'ApiService');
    developer.log('🔍 Starting health check...', name: 'ApiService');
    developer.log('📍 Target: $baseUrl/health', name: 'ApiService');

    try {
      developer.log('📡 Sending HTTP GET request...', name: 'ApiService');

      final response = await http
          .get(
            Uri.parse('$baseUrl/health'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(
            const Duration(seconds: 5),
            onTimeout: () {
              developer.log('⏱️ Request timed out after 5 seconds', name: 'ApiService');
              throw TimeoutException('Health check timed out');
            },
          );

      developer.log('✅ Response received!', name: 'ApiService');
      developer.log('📊 Status Code: ${response.statusCode}', name: 'ApiService');
      developer.log('📄 Response Body: ${response.body}', name: 'ApiService');
      developer.log('═══════════════════════════════════════', name: 'ApiService');

      return response.statusCode == 200;
    } on SocketException catch (e) {
      developer.log('❌ SOCKET EXCEPTION', name: 'ApiService');
      developer.log('   → ${e.message}', name: 'ApiService');
      developer.log('   → Address: ${e.address}', name: 'ApiService');
      developer.log('   → Port: ${e.port}', name: 'ApiService');
      developer.log('', name: 'ApiService');
      developer.log('🔧 Possible causes:', name: 'ApiService');
      developer.log('   1. Backend not running', name: 'ApiService');
      developer.log('   2. Wrong IP address (check with ipconfig)', name: 'ApiService');
      developer.log('   3. Firewall blocking port 8000', name: 'ApiService');
      developer.log('   4. Not on same WiFi network', name: 'ApiService');
      developer.log('═══════════════════════════════════════', name: 'ApiService');
      return false;
    } on TimeoutException {
      developer.log('❌ TIMEOUT EXCEPTION', name: 'ApiService');
      developer.log('   → Request took longer than 5 seconds', name: 'ApiService');
      developer.log('', name: 'ApiService');
      developer.log('🔧 Possible causes:', name: 'ApiService');
      developer.log('   1. Backend is slow/overloaded', name: 'ApiService');
      developer.log('   2. Network congestion', name: 'ApiService');
      developer.log('   3. Firewall partially blocking', name: 'ApiService');
      developer.log('═══════════════════════════════════════', name: 'ApiService');
      return false;
    } on FormatException catch (e) {
      developer.log('❌ FORMAT EXCEPTION', name: 'ApiService');
      developer.log('   → Invalid response format', name: 'ApiService');
      developer.log('   → ${e.message}', name: 'ApiService');
      developer.log('═══════════════════════════════════════', name: 'ApiService');
      return false;
    } catch (e) {
      developer.log('❌ UNKNOWN ERROR', name: 'ApiService');
      developer.log('   → Type: ${e.runtimeType}', name: 'ApiService');
      developer.log('   → Error: $e', name: 'ApiService');
      developer.log('═══════════════════════════════════════', name: 'ApiService');
      return false;
    }
  }

  // ═══════════════════════════════════════════════════════════
  // DEVICE ENDPOINTS
  // ═══════════════════════════════════════════════════════════

  static Future<List<Device>> getAllDevices() async {
    try {
      developer.log('Fetching all devices...', name: 'ApiService');

      final response = await http
          .get(
            Uri.parse('$baseUrl/api/devices/'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        List<dynamic> jsonList = json.decode(response.body);
        developer.log('✅ Loaded ${jsonList.length} devices', name: 'ApiService');
        return jsonList.map((json) => Device.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load devices: ${response.statusCode}');
      }
    } on TimeoutException {
      developer.log('❌ Timeout fetching devices', name: 'ApiService');
      throw Exception('Request timeout - check backend connection');
    } catch (e) {
      developer.log('❌ Error loading devices: $e', name: 'ApiService');
      throw Exception('Error loading devices: $e');
    }
  }

  static Future<void> registerDevice({
    required String deviceId,
    required String name,
    String? location,
    String? machineType,
  }) async {
    final response = await http
        .post(
          Uri.parse('$baseUrl/api/devices/register'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'device_id': deviceId,
            'name': name,
            if (location != null) 'location': location,
            if (machineType != null) 'machine_type': machineType,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200 && response.statusCode != 201) {
      final body = jsonDecode(response.body);
      throw Exception(body['detail'] ?? 'Registration failed');
    }
  }

  static Future<Device?> getDevice(String deviceId) async {
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/api/devices/$deviceId'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        return Device.fromJson(json.decode(response.body));
      } else if (response.statusCode == 404) {
        developer.log('Device $deviceId not found', name: 'ApiService');
        return null;
      } else {
        throw Exception('Failed to load device: ${response.statusCode}');
      }
    } catch (e) {
      developer.log('Error loading device: $e', name: 'ApiService');
      return null;
    }
  }

  // ═══════════════════════════════════════════════════════════
  // SENSOR READING ENDPOINTS
  // ═══════════════════════════════════════════════════════════

  static Future<List<SensorReading>> getLatestReadings(
    String deviceId, {
    int limit = 50,
  }) async {
    try {
      final response = await http
          .get(
            Uri.parse(
                '$baseUrl/api/sensors/latest?device_id=$deviceId&limit=$limit'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        List<dynamic> jsonList = json.decode(response.body);
        return jsonList.map((json) => SensorReading.fromJson(json)).toList();
      } else if (response.statusCode == 404) {
        return [];
      } else {
        throw Exception('Failed to load readings: ${response.statusCode}');
      }
    } catch (e) {
      developer.log('Error loading readings: $e', name: 'ApiService');
      return [];
    }
  }

  static Future<SensorReading?> getCurrentReading(String deviceId) async {
    try {
      developer.log('Fetching current reading for $deviceId...', name: 'ApiService');

      final response = await http
          .get(
            Uri.parse('$baseUrl/api/sensors/current?device_id=$deviceId'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final reading = SensorReading.fromJson(json.decode(response.body));
        developer.log('✅ Current reading: ${reading.power}W', name: 'ApiService');
        return reading;
      }

      developer.log('⚠️ No current reading (status: ${response.statusCode})',
          name: 'ApiService');
      return null;
    } catch (e) {
      developer.log('❌ Error loading current reading: $e', name: 'ApiService');
      return null;
    }
  }

  static Future<Map<String, dynamic>> getSensorStats(
    String deviceId, {
    int hours = 24,
  }) async {
    try {
      developer.log('Fetching stats for $deviceId (${hours}h)...', name: 'ApiService');

      final response = await http
          .get(
            Uri.parse(
                '$baseUrl/api/sensors/stats?device_id=$deviceId&hours=$hours'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final stats = json.decode(response.body);
        developer.log('✅ Stats loaded: ${stats['data_points']} points',
            name: 'ApiService');
        return stats;
      } else {
        throw Exception('Failed to load stats: ${response.statusCode}');
      }
    } catch (e) {
      developer.log('❌ Error loading stats: $e', name: 'ApiService');
      return {
        'device_id': deviceId,
        'period_hours': hours,
        'avg_power': 0.0,
        'peak_power': 0.0,
        'total_energy': 0.0,
        'total_carbon': 0.0,
        'data_points': 0,
      };
    }
  }

  // ═══════════════════════════════════════════════════════════
  // ANALYTICS ENDPOINTS
  // ═══════════════════════════════════════════════════════════

  static Future<DailySummary?> getDailySummary(
    String deviceId, {
    DateTime? date,
  }) async {
    try {
      final queryDate = (date ?? DateTime.now()).toIso8601String();
      final response = await http
          .get(
            Uri.parse(
                '$baseUrl/api/analytics/daily-summary?device_id=$deviceId&date=$queryDate'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        return DailySummary.fromJson(json.decode(response.body));
      }
      return null;
    } catch (e) {
      developer.log('Error loading daily summary: $e', name: 'ApiService');
      return null;
    }
  }

  static Future<Map<String, dynamic>> getWeeklySummary(String deviceId) async {
    try {
      final response = await http
          .get(
            Uri.parse(
                '$baseUrl/api/analytics/weekly-summary?device_id=$deviceId'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('Failed to load weekly summary');
      }
    } catch (e) {
      developer.log('Error loading weekly summary: $e', name: 'ApiService');
      return {};
    }
  }

  static Future<Map<String, dynamic>> getMonthlySummary(
    String deviceId,
    int year,
    int month,
  ) async {
    try {
      final response = await http
          .get(
            Uri.parse(
                '$baseUrl/api/analytics/monthly-summary?device_id=$deviceId&year=$year&month=$month'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('Failed to load monthly summary');
      }
    } catch (e) {
      developer.log('Error loading monthly summary: $e', name: 'ApiService');
      return {};
    }
  }

  static Future<Map<String, dynamic>> getCarbonEquivalents(
    String deviceId, {
    int days = 30,
  }) async {
    try {
      final response = await http
          .get(
            Uri.parse(
                '$baseUrl/api/analytics/carbon-equivalents?device_id=$deviceId&days=$days'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('Failed to load carbon equivalents');
      }
    } catch (e) {
      developer.log('Error loading carbon equivalents: $e', name: 'ApiService');
      return {};
    }
  }

  static Future<List<Map<String, dynamic>>> getAnomaliesForAlerts(
    String deviceId, {
    int limit = 50,
  }) async {
    try {
      developer.log('Fetching anomalies for alerts ($deviceId)...', name: 'ApiService');

      final response = await http
          .get(
            Uri.parse(
                '$baseUrl/api/analytics/anomalies?device_id=$deviceId&limit=$limit'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final List data = json.decode(response.body);
        developer.log('✅ Loaded ${data.length} anomalies', name: 'ApiService');
        return data.cast<Map<String, dynamic>>();
      }
      if (response.statusCode == 404) return [];
      throw Exception('Failed to load anomalies: ${response.statusCode}');
    } catch (e) {
      developer.log('❌ Error loading anomalies: $e', name: 'ApiService');
      return [];
    }
  }

  static Future<bool> acknowledgeAnomaly(int anomalyId) async {
    try {
      developer.log('Acknowledging anomaly $anomalyId...', name: 'ApiService');

      final response = await http
          .put(
            Uri.parse(
                '$baseUrl/api/analytics/anomalies/$anomalyId/acknowledge'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        developer.log('✅ Anomaly $anomalyId acknowledged', name: 'ApiService');
        return true;
      }
      return false;
    } catch (e) {
      developer.log('❌ Error acknowledging anomaly: $e', name: 'ApiService');
      return false;
    }
  }

  // ═══════════════════════════════════════════════════════════
  // POLLING FOR REAL-TIME UPDATES
  // ═══════════════════════════════════════════════════════════

  static Stream<SensorReading?> pollCurrentReading(
    String deviceId, {
    Duration interval = const Duration(seconds: 5),
  }) {
    return Stream.periodic(interval, (_) async {
      return await getCurrentReading(deviceId);
    }).asyncMap((future) => future);
  }

  static Stream<Map<String, dynamic>> pollSensorStats(
    String deviceId, {
    Duration interval = const Duration(seconds: 10),
    int hours = 24,
  }) {
    return Stream.periodic(interval, (_) async {
      return await getSensorStats(deviceId, hours: hours);
    }).asyncMap((future) => future);
  }

  // ═══════════════════════════════════════════════════════════
  // ML MODEL ENDPOINTS
  // ═══════════════════════════════════════════════════════════

  static Future<Map<String, dynamic>> getMLModelStatus() async {
    try {
      developer.log('Fetching ML model status...', name: 'ApiService');

      final response = await http
          .get(
            Uri.parse('$baseUrl/api/ml/status'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final status = json.decode(response.body);
        developer.log('✅ ML status loaded', name: 'ApiService');
        return status;
      }
      throw Exception('Failed to load ML status: ${response.statusCode}');
    } catch (e) {
      developer.log('❌ Error loading ML status: $e', name: 'ApiService');
      return {'forecasting': {}, 'anomaly': {}};
    }
  }

  static Future<Map<String, dynamic>> getForecast(
    String deviceId, {
    int hours = 24,
  }) async {
    try {
      developer.log('Fetching forecast for $deviceId (${hours}h)...', name: 'ApiService');

      final response = await http
          .get(
            Uri.parse('$baseUrl/api/ml/forecast/$deviceId?hours=$hours'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        developer.log('✅ Forecast loaded', name: 'ApiService');
        return data;
      }
      throw Exception('Failed to load forecast: ${response.statusCode}');
    } catch (e) {
      developer.log('❌ Error loading forecast: $e', name: 'ApiService');
      return {};
    }
  }

  static Future<Map<String, dynamic>> scanAnomalies(
    String deviceId, {
    int hours = 24,
  }) async {
    try {
      developer.log('Scanning anomalies for $deviceId (${hours}h)...', name: 'ApiService');

      final response = await http
          .get(
            Uri.parse('$baseUrl/api/ml/anomalies/$deviceId?hours=$hours'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(timeoutDuration);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        developer.log('✅ Anomaly scan complete', name: 'ApiService');
        return data;
      }
      throw Exception('Failed to scan anomalies: ${response.statusCode}');
    } catch (e) {
      developer.log('❌ Error scanning anomalies: $e', name: 'ApiService');
      return {};
    }
  }

  static Future<Map<String, dynamic>> trainForecasting(
    String deviceId, {
    int days = 30,
  }) async {
    try {
      developer.log('Training forecasting model for $deviceId...', name: 'ApiService');

      final response = await http
          .post(
            Uri.parse(
                '$baseUrl/api/ml/train/forecasting?device_id=$deviceId&days=$days'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 120));

      if (response.statusCode == 200) {
        final result = json.decode(response.body);
        developer.log('✅ Forecasting model trained', name: 'ApiService');
        return result;
      }
      throw Exception('Training failed: ${response.statusCode}');
    } catch (e) {
      developer.log('❌ Error training forecasting model: $e', name: 'ApiService');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> trainAnomaly(
    String deviceId, {
    int days = 30,
  }) async {
    try {
      developer.log('Training anomaly model for $deviceId...', name: 'ApiService');

      final response = await http
          .post(
            Uri.parse(
                '$baseUrl/api/ml/train/anomaly?device_id=$deviceId&days=$days'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 120));

      if (response.statusCode == 200) {
        final result = json.decode(response.body);
        developer.log('✅ Anomaly model trained', name: 'ApiService');
        return result;
      }
      throw Exception('Training failed: ${response.statusCode}');
    } catch (e) {
      developer.log('❌ Error training anomaly model: $e', name: 'ApiService');
      rethrow;
    }
  }
}