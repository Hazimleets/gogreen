// lib/models/daily_summary.dart

class DailySummary {
  final DateTime date;
  final double totalEnergy;
  final double totalCarbon;
  final double? avgPower;
  final double? peakPower;
  final double? avgTemperature;
  final double? totalWater;
  final int anomalyCount;

  DailySummary({
    required this.date,
    required this.totalEnergy,
    required this.totalCarbon,
    this.avgPower,
    this.peakPower,
    this.avgTemperature,
    this.totalWater,
    required this.anomalyCount,
  });

  factory DailySummary.fromJson(Map<String, dynamic> json) {
    return DailySummary(
      date: DateTime.parse(json['date']),
      totalEnergy: json['total_energy'].toDouble(),
      totalCarbon: json['total_carbon'].toDouble(),
      avgPower: json['avg_power']?.toDouble(),
      peakPower: json['peak_power']?.toDouble(),
      avgTemperature: json['avg_temperature']?.toDouble(),
      totalWater: json['total_water']?.toDouble(),
      anomalyCount: json['anomaly_count'],
    );
  }
}