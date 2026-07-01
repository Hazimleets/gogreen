// lib/models/device.dart

class Device {
  final int id;
  final String deviceId;
  final String name;
  final String? location;
  final String? machineType;
  final bool isActive;
  final DateTime createdAt;
  final DateTime? lastSeen;

  Device({
    required this.id,
    required this.deviceId,
    required this.name,
    this.location,
    this.machineType,
    required this.isActive,
    required this.createdAt,
    this.lastSeen,
  });

  factory Device.fromJson(Map<String, dynamic> json) {
    return Device(
      id: json['id'],
      deviceId: json['device_id'],
      name: json['name'],
      location: json['location'],
      machineType: json['machine_type'],
      isActive: json['is_active'],
      createdAt: DateTime.parse(json['created_at']),
      lastSeen: json['last_seen'] != null 
          ? DateTime.parse(json['last_seen']) 
          : null,
    );
  }
}