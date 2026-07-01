// lib/models/sensor_reading.dart

class SensorReading {
  final int id;
  final int deviceId;
  final DateTime timestamp;
  final double current;
  final double voltage;
  final double power;
  final double energy;
  final double? temperature;
  final double? humidity;
  final double? waterTemperature;
  final double? flowRate;
  final double? totalVolume;
  final double carbonEmission;

  SensorReading({
    required this.id,
    required this.deviceId,
    required this.timestamp,
    required this.current,
    required this.voltage,
    required this.power,
    required this.energy,
    this.temperature,
    this.humidity,
    this.waterTemperature,
    this.flowRate,
    this.totalVolume,
    required this.carbonEmission,
  });

  factory SensorReading.fromJson(Map<String, dynamic> json) {
    return SensorReading(
      id: json['id'],
      deviceId: json['device_id'],
      timestamp: DateTime.parse(json['timestamp']),
      current: (json['current'] as num).toDouble(),
      voltage: (json['voltage'] as num).toDouble(),
      power: (json['power'] as num).toDouble(),
      energy: (json['energy'] as num).toDouble(),
      temperature: (json['temperature'] as num?)?.toDouble(),
      humidity: (json['humidity'] as num?)?.toDouble(),
      waterTemperature: (json['water_temp'] as num?)?.toDouble(),
      flowRate: (json['flow_rate'] as num?)?.toDouble(),
      totalVolume: (json['total_volume'] as num?)?.toDouble(),
      carbonEmission: (json['carbon_emission'] as num).toDouble(),
    );
  }
}