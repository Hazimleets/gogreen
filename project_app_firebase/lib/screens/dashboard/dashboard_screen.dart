// lib/screens/dashboard/dashboard_screen.dart
// COMPLETE FIXED VERSION - Replace entire file with this

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';
import 'dart:developer' as developer;
import '../../services/api_service.dart';
import '../../models/sensor_reading.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool isLoading = true;
  bool isBackendConnected = false;
  String selectedDeviceId = 'ESP32_001';

  SensorReading? currentReading;
  Map<String, dynamic> stats = {};

  StreamSubscription<SensorReading?>? readingSubscription;
  StreamSubscription<Map<String, dynamic>>? statsSubscription;
  Timer? healthCheckTimer;

  @override
  void initState() {
    super.initState();
    _initializeDashboard();
  }

  @override
  void dispose() {
    readingSubscription?.cancel();
    statsSubscription?.cancel();
    healthCheckTimer?.cancel();
    super.dispose();
  }

  Future<void> _initializeDashboard() async {
    await _checkBackendHealth();
    if (isBackendConnected) {
      _startRealtimeUpdates();
    } else {
      if (mounted) {
        setState(() => isLoading = false);
        _showConnectionError();
      }
    }
  }

  Future<void> _checkBackendHealth() async {
    try {
      final healthy = await ApiService.checkBackendHealth();
      if (mounted) {
        setState(() {
          isBackendConnected = healthy;
          isLoading = !healthy;
        });
      }

      if (healthy) {
        developer.log('✅ Backend connected', name: 'Dashboard');
      }
    } catch (e) {
      developer.log('❌ Backend error: $e', name: 'Dashboard');
      if (mounted) {
        setState(() {
          isBackendConnected = false;
          isLoading = false;
        });
      }
    }

    healthCheckTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _checkBackendHealth(),
    );
  }

  void _startRealtimeUpdates() {
    readingSubscription = ApiService.pollCurrentReading(
      selectedDeviceId,
      interval: const Duration(seconds: 5),
    ).listen(
      (reading) {
        if (mounted && reading != null) {
          setState(() {
            currentReading = reading;
            isLoading = false;
          });
        }
      },
      onError: (error) {
        developer.log('Error: $error', name: 'Dashboard');
      },
    );

    statsSubscription = ApiService.pollSensorStats(
      selectedDeviceId,
      interval: const Duration(seconds: 10),
      hours: 24,
    ).listen(
      (newStats) {
        if (mounted && newStats.isNotEmpty) {
          setState(() => stats = newStats);
        }
      },
      onError: (error) {
        developer.log('Stats error: $error', name: 'Dashboard');
      },
    );
  }

  void _showConnectionError() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red),
            SizedBox(width: 8),
            Text('Backend Error'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cannot connect to backend.'),
            SizedBox(height: 12),
            Text('Check:'),
            Text('1. Backend is running'),
            Text('2. Correct IP in ApiService'),
            Text('3. Same WiFi network'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _initializeDashboard();
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  // ─── Efficiency Score Calculation ────────────────────────────────────────────
  //
  // Score is computed from two sub-factors (0–100 each), averaged:
  //
  //  1. Load Factor (50 pts max)
  //     Ideal band: 40%–80% of maxPower (2000 W).
  //     Operating below 40% → underloaded (wasted capacity).
  //     Operating above 80% → overloaded (stress / degradation risk).
  //     Peak score at ~60% load.
  //
  //  2. Stability Factor (50 pts max)
  //     Derived from how close avgPower is to current power.
  //     A stable machine runs near its average; large deviation = unstable.
  //
  // Final score = clamp(loadScore + stabilityScore, 0, 100)
  //
  Map<String, dynamic> _computeEfficiency() {
    const maxPower = 2000.0;
    final power = currentReading?.power ?? 0.0;
    final avgPower = (stats['avg_power'] ?? 0.0).toDouble();

    // --- Load Factor sub-score (0–50) ---
    final loadRatio = (power / maxPower).clamp(0.0, 1.0);
    double loadScore;
    if (loadRatio < 0.4) {
      // Underloaded: scale 0→50 as ratio goes 0→0.4
      loadScore = (loadRatio / 0.4) * 50;
    } else if (loadRatio <= 0.8) {
      // Ideal band: full 50 pts
      loadScore = 50.0;
    } else {
      // Overloaded: drop from 50→0 as ratio goes 0.8→1.0
      loadScore = ((1.0 - loadRatio) / 0.2) * 50;
    }

    // --- Stability sub-score (0–50) ---
    // If we have no stats yet, assume perfect stability.
    double stabilityScore = 50.0;
    if (avgPower > 0) {
      final deviation = (power - avgPower).abs();
      final deviationRatio = (deviation / avgPower).clamp(0.0, 1.0);
      // Full score at 0% deviation, 0 at ≥100% deviation
      stabilityScore = (1.0 - deviationRatio) * 50;
    }

    final score = (loadScore + stabilityScore).clamp(0.0, 100.0).round();

    String label;
    Color color;
    IconData icon;
    if (score >= 80) {
      label = 'Excellent';
      color = const Color(0xFF2E7D32); // deep green
      icon = Icons.verified;
    } else if (score >= 60) {
      label = 'Good';
      color = const Color(0xFF388E3C); // green
      icon = Icons.thumb_up;
    } else if (score >= 40) {
      label = 'Fair';
      color = const Color(0xFFF57C00); // orange
      icon = Icons.warning_amber_rounded;
    } else {
      label = 'Poor';
      color = const Color(0xFFC62828); // red
      icon = Icons.error_outline;
    }

    return {
      'score': score,
      'label': label,
      'color': color,
      'icon': icon,
      'loadScore': loadScore.round(),
      'stabilityScore': stabilityScore.round(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final username = user?.displayName ?? user?.email?.split('@')[0] ?? 'User';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF3F6B4F),
        foregroundColor: Colors.white,
        title: LayoutBuilder(
          builder: (context, constraints) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Dashboard', style: TextStyle(fontSize: 20)),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          'Welcome, $username',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.normal,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: isBackendConnected ? Colors.green : Colors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.devices),
            onSelected: (deviceId) {
              setState(() {
                selectedDeviceId = deviceId;
                readingSubscription?.cancel();
                statsSubscription?.cancel();
                _startRealtimeUpdates();
              });
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'ESP32_001', child: Text('ESP32_001')),
              PopupMenuItem(value: 'ESP32_002', child: Text('ESP32_002')),
            ],
          ),
          IconButton(
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Logout'),
                  content: const Text('Are you sure?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Logout'),
                    ),
                  ],
                ),
              );
              if (confirm == true) {
                await FirebaseAuth.instance.signOut();
              }
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : !isBackendConnected
              ? _buildConnectionErrorView()
              : RefreshIndicator(
                  onRefresh: _refreshData,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPowerGauge(),
                        const SizedBox(height: 16),
                        _buildQuickStatsGrid(),
                        const SizedBox(height: 24),
                        _buildEnvironmentalMetrics(),
                        const SizedBox(height: 16),
                        _buildEfficiencyScore(),
                        const SizedBox(height: 24),
                        _buildDailySummary(),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildConnectionErrorView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.cloud_off, size: 80, color: Colors.red),
          const SizedBox(height: 16),
          const Text(
            'Backend Disconnected',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            ApiService.baseUrl,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _initializeDashboard,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildPowerGauge() {
    final power = currentReading?.power ?? 0.0;
    const maxPower = 2000.0;
    final percentage = (power / maxPower * 100).clamp(0, 100);

    Color getColor() {
      if (percentage < 50) return Colors.green;
      if (percentage < 75) return Colors.orange;
      return Colors.red;
    }

    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Power Consumption',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, color: Colors.green, size: 8),
                      SizedBox(width: 4),
                      Text(
                        'LIVE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 180,
                  height: 180,
                  child: CircularProgressIndicator(
                    value: percentage / 100,
                    strokeWidth: 15,
                    backgroundColor: Colors.grey[200],
                    valueColor: AlwaysStoppedAnimation(getColor()),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      power.toStringAsFixed(0),
                      style: TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                        color: getColor(),
                      ),
                    ),
                    const Text(
                      'WATTS',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              '${percentage.toStringAsFixed(1)}% of max',
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickStatsGrid() {
    final current = currentReading?.current ?? 0.0;
    final energy = stats['total_energy'] ?? 0.0;
    final carbon = stats['total_carbon'] ?? 0.0;
    final avgPower = stats['avg_power'] ?? 0.0;

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.3,
      children: [
        _buildStatCard('Current', '${current.toStringAsFixed(2)} A', Icons.flash_on, Colors.orange),
        _buildStatCard('Energy (24h)', '${energy.toStringAsFixed(2)} kWh', Icons.battery_charging_full, Colors.blue),
        _buildStatCard('Carbon (24h)', '${carbon.toStringAsFixed(2)} kg', Icons.co2, Colors.green),
        _buildStatCard('Avg Power', '${avgPower.toStringAsFixed(0)} W', Icons.analytics, Colors.purple),
      ],
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: color, size: 28),
            const Spacer(),
            Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(title, style: TextStyle(fontSize: 11, color: Colors.grey[600]), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Widget _buildEnvironmentalMetrics() {
    final temp = currentReading?.temperature ?? 0.0;
    final humidity = currentReading?.humidity ?? 0.0;
    final flowRate = currentReading?.flowRate ?? 0.0;
    final waterTemp = currentReading?.waterTemperature ?? 0.0; // NEW

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Environmental Metrics', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildMetricItem(
                    Icons.thermostat, 'Air Temp',
                    '${temp.toStringAsFixed(1)}°C', Colors.red,
                  ),
                ),
                Expanded(
                  child: _buildMetricItem(
                    Icons.water_drop, 'Humidity',
                    '${humidity.toStringAsFixed(0)}%', Colors.blue,
                  ),
                ),
                Expanded(
                  child: _buildMetricItem(
                    Icons.waves, 'Flow',
                    '${flowRate.toStringAsFixed(1)} L/m', Colors.cyan,
                  ),
                ),
                Expanded(
                  child: _buildMetricItem(
                    Icons.thermostat_outlined, 'Water Temp', // NEW
                    '${waterTemp.toStringAsFixed(1)}°C', Colors.teal,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricItem(IconData icon, String label, String value, Color color) {
    return Column(
      children: [
        Icon(icon, color: color, size: 32),
        const SizedBox(height: 8),
        Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[600]), textAlign: TextAlign.center),
      ],
    );
  }

  // ─── Machine Efficiency Score Card ───────────────────────────────────────────
  Widget _buildEfficiencyScore() {
    final eff = _computeEfficiency();
    final score = eff['score'] as int;
    final label = eff['label'] as String;
    final color = eff['color'] as Color;
    final icon = eff['icon'] as IconData;
    final loadScore = eff['loadScore'] as int;
    final stabilityScore = eff['stabilityScore'] as int;

    // 10 segments; filled = score ÷ 10 (rounded)
    final filledSegments = (score / 10).round().clamp(0, 10);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────────────────
            Row(
              children: [
                const Text(
                  'Machine Efficiency Score',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Icon(icon, color: color, size: 20),
              ],
            ),
            const SizedBox(height: 16),

            // ── Score number + label ─────────────────────────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$score',
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: color,
                    height: 1,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6, left: 4),
                  child: Text(
                    '/ 100',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey[500],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: color.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ── Segmented bar ────────────────────────────────────────────────
            Row(
              children: List.generate(10, (i) {
                final filled = i < filledSegments;
                return Expanded(
                  child: Container(
                    margin: EdgeInsets.only(right: i < 9 ? 3 : 0),
                    height: 10,
                    decoration: BoxDecoration(
                      color: filled ? color : Colors.grey[200],
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 14),

            // ── Sub-scores ───────────────────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: _buildSubScore(
                    'Load Factor',
                    loadScore,
                    50,
                    Icons.speed,
                    Colors.blue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildSubScore(
                    'Stability',
                    stabilityScore,
                    50,
                    Icons.show_chart,
                    Colors.teal,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // ── Caption ──────────────────────────────────────────────────────
            Text(
              'Based on load factor (ideal 40–80% of 2000 W) and power stability vs 24 h average.',
              style: TextStyle(fontSize: 11, color: Colors.grey[500]),
            ),
          ],
        ),
      ),
    );
  }

  /// Mini sub-score pill used inside the efficiency card.
  Widget _buildSubScore(
    String label,
    int value,
    int maxValue,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                ),
                Text(
                  '$value / $maxValue',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailySummary() {
    final peakPower = stats['peak_power'] ?? 0.0;
    final dataPoints = stats['data_points'] ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('24-Hour Summary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            _buildSummaryRow('Peak Power', '${peakPower.toStringAsFixed(0)} W'),
            _buildSummaryRow('Data Points', '$dataPoints readings'),
            _buildSummaryRow('Device', selectedDeviceId),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[600])),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Future<void> _refreshData() async {
    await _checkBackendHealth();
    if (mounted) setState(() => isLoading = true);

    final reading = await ApiService.getCurrentReading(selectedDeviceId);
    final newStats = await ApiService.getSensorStats(selectedDeviceId);

    if (mounted) {
      setState(() {
        if (reading != null) currentReading = reading;
        if (newStats.isNotEmpty) stats = newStats;
        isLoading = false;
      });
    }
  }
}