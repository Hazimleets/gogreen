// lib/screens/analytics/analytics_screen.dart
//
// ADDITIONS FROM ORIGINAL:
//   1. Hourly Pattern Chart — 24-hour bar chart, peak/lowest hour highlighted
//   2. Energy Cost Calculator — live PKR/kWh slider with weekly/monthly cost
//   3. Shift-based Breakdown — Morning/Afternoon/Night energy split with progress bars

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../services/api_service.dart';
import 'dart:developer' as developer;

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  String selectedPeriod = 'Week';
  bool isLoading = true;
  String deviceId = 'ESP32_001';

  // Real data from backend
  Map<String, dynamic> weeklyData = {};
  Map<String, dynamic> monthlyData = {};
  Map<String, dynamic> statsData = {};
  Map<String, dynamic> carbonData = {};

  // Hourly pattern data
  Map<String, dynamic> hourlyPatternData = {};
  bool hourlyLoading = false;

  // Chart data built from real data
  List<double> chartPowerData = [];
  List<double> chartCarbonData = [];
  List<String> chartLabels = [];

  double peakPower = 0;
  double avgPower = 0;
  double totalEnergy = 0;
  double totalCarbon = 0;

  // Energy cost calculator
  double ratePerKwh = 25.0;

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadHourlyPattern();
  }

  Future<void> _loadData() async {
    setState(() => isLoading = true);
    try {
      final now = DateTime.now();

      final hours = selectedPeriod == 'Week'
          ? 168
          : selectedPeriod == 'Month'
              ? 720
              : 8760;

      final stats = await ApiService.getSensorStats(deviceId, hours: hours);
      final weekly = await ApiService.getWeeklySummary(deviceId);
      final monthly =
          await ApiService.getMonthlySummary(deviceId, now.year, now.month);
      final carbon = await ApiService.getCarbonEquivalents(deviceId,
          days: selectedPeriod == 'Week'
              ? 7
              : selectedPeriod == 'Month'
                  ? 30
                  : 365);

      if (mounted) {
        setState(() {
          statsData = stats;
          weeklyData = weekly;
          monthlyData = monthly;
          carbonData = carbon;

          peakPower = (stats['peak_power'] ?? 0).toDouble();
          avgPower = (stats['avg_power'] ?? 0).toDouble();
          totalEnergy = (stats['total_energy'] ?? 0).toDouble();
          totalCarbon = (stats['total_carbon'] ?? 0).toDouble();

          _buildChartData();
          isLoading = false;
        });
      }
    } catch (e) {
      developer.log('Error loading analytics: $e', name: 'Analytics');
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _loadHourlyPattern() async {
    setState(() => hourlyLoading = true);
    try {
      final response = await http
          .get(
            Uri.parse(
                '${ApiService.baseUrl}/api/analytics/hourly-pattern?device_id=$deviceId&days=7'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 && mounted) {
        setState(() {
          hourlyPatternData = json.decode(response.body);
          hourlyLoading = false;
        });
      } else {
        if (mounted) setState(() => hourlyLoading = false);
      }
    } catch (e) {
      developer.log('Error loading hourly pattern: $e', name: 'Analytics');
      if (mounted) setState(() => hourlyLoading = false);
    }
  }

  void _buildChartData() {
    if (selectedPeriod == 'Week') {
      final days = weeklyData['daily_summaries'] as List? ?? [];
      if (days.isNotEmpty) {
        chartPowerData =
            days.map<double>((d) => (d['avg_power'] ?? 0).toDouble()).toList();
        chartCarbonData = days
            .map<double>((d) => (d['total_carbon'] ?? 0).toDouble())
            .toList();
        chartLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      } else {
        chartPowerData = [avgPower];
        chartCarbonData = [totalCarbon];
        chartLabels = ['Now'];
      }
    } else if (selectedPeriod == 'Month') {
      final weeks = monthlyData['weekly_breakdown'] as List? ?? [];
      if (weeks.isNotEmpty) {
        chartPowerData = weeks
            .map<double>((w) => (w['avg_power'] ?? 0).toDouble())
            .toList();
        chartCarbonData = weeks
            .map<double>((w) => (w['total_carbon'] ?? 0).toDouble())
            .toList();
        chartLabels = List.generate(weeks.length, (i) => 'W${i + 1}');
      } else {
        chartPowerData = [avgPower];
        chartCarbonData = [totalCarbon];
        chartLabels = ['This Month'];
      }
    } else {
      final months = monthlyData['monthly_breakdown'] as List? ?? [];
      if (months.isNotEmpty) {
        chartPowerData = months
            .map<double>((m) => (m['avg_power'] ?? 0).toDouble())
            .toList();
        chartCarbonData = months
            .map<double>((m) => (m['total_carbon'] ?? 0).toDouble())
            .toList();
        chartLabels = [
          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
        ].take(months.length).toList();
      } else {
        chartPowerData = [avgPower];
        chartCarbonData = [totalCarbon];
        chartLabels = ['This Year'];
      }
    }

    if (chartLabels.length != chartPowerData.length) {
      chartLabels = List.generate(chartPowerData.length, (i) => '${i + 1}');
    }
  }

  // ─────────────────────────────────────────────────────────
  // Shift helpers
  // ─────────────────────────────────────────────────────────
  Map<String, double> _calculateShiftEnergy() {
    final pattern =
        hourlyPatternData['hourly_pattern'] as Map<String, dynamic>? ?? {};
    if (pattern.isEmpty) return {'morning': 0, 'afternoon': 0, 'night': 0};

    double morning = 0, afternoon = 0, night = 0;

    pattern.forEach((hourStr, value) {
      final hour = int.tryParse(hourStr) ?? 0;
      final watts = (value as num).toDouble();
      // Convert avg watts → approximate kWh for that hour
      final kwh = watts / 1000;
      if (hour >= 6 && hour < 14) {
        morning += kwh;
      } else if (hour >= 14 && hour < 22) {
        afternoon += kwh;
      } else {
        night += kwh;
      }
    });

    return {'morning': morning, 'afternoon': afternoon, 'night': night};
  }

  // ─────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF3F6B4F),
        foregroundColor: Colors.white,
        title: const Text('Analytics'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              _loadData();
              _loadHourlyPattern();
            },
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                await _loadData();
                await _loadHourlyPattern();
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildPeriodSelector(),
                    const SizedBox(height: 24),
                    _buildChartCard(
                      'Power Consumption',
                      'W avg',
                      Colors.orange,
                      Icons.flash_on,
                      chartPowerData,
                    ),
                    const SizedBox(height: 16),
                    _buildChartCard(
                      'Carbon Emissions',
                      'kg CO₂',
                      Colors.green,
                      Icons.eco,
                      chartCarbonData,
                    ),
                    const SizedBox(height: 24),
                    const Text('Summary',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildSummaryCards(),
                    const SizedBox(height: 24),
                    // ── NEW: Energy Cost Calculator ──
                    const Text('Energy Cost',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildEnergyCostCard(),
                    const SizedBox(height: 24),
                    // ── NEW: Shift Breakdown ──
                    const Text('Shift Breakdown',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildShiftBreakdown(),
                    const SizedBox(height: 24),
                    // ── NEW: Hourly Pattern ──
                    const Text('Hourly Usage Pattern',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildHourlyPatternCard(),
                    const SizedBox(height: 24),
                    const Text('Carbon Equivalents',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildCarbonEquivalents(),
                    const SizedBox(height: 24),
                    const Text('Insights',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildInsights(),
                  ],
                ),
              ),
            ),
    );
  }

  // ─────────────────────────────────────────────────────────
  // NEW: Energy Cost Calculator
  // ─────────────────────────────────────────────────────────
  Widget _buildEnergyCostCard() {
    final weeklyCost = totalEnergy * ratePerKwh;
    final monthlyCost = weeklyCost * 4.3;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.attach_money, color: Color(0xFF3F6B4F)),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Electricity Rate',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                Text(
                  'PKR ${ratePerKwh.toStringAsFixed(0)}/kWh',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF3F6B4F),
                      fontSize: 16),
                ),
              ],
            ),
            Slider(
              value: ratePerKwh,
              min: 10,
              max: 80,
              divisions: 70,
              activeColor: const Color(0xFF3F6B4F),
              label: 'PKR ${ratePerKwh.toStringAsFixed(0)}',
              onChanged: (val) => setState(() => ratePerKwh = val),
            ),
            const Divider(),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildCostItem(
                    'This Period',
                    'PKR ${weeklyCost.toStringAsFixed(0)}',
                    Icons.calendar_today,
                    Colors.blue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildCostItem(
                    'Est. Monthly',
                    'PKR ${monthlyCost.toStringAsFixed(0)}',
                    Icons.calendar_month,
                    Colors.orange,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lightbulb_outline,
                      color: Colors.green, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Shifting peak hours to night saves ~18% — saves PKR ${(weeklyCost * 0.18).toStringAsFixed(0)}/period',
                      style: const TextStyle(fontSize: 12, color: Colors.green),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCostItem(
      String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(fontSize: 11, color: Colors.grey[600])),
          const SizedBox(height: 2),
          Text(value,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: color)),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────
  // NEW: Shift Breakdown
  // ─────────────────────────────────────────────────────────
  Widget _buildShiftBreakdown() {
    final shifts = _calculateShiftEnergy();
    final morning = shifts['morning']!;
    final afternoon = shifts['afternoon']!;
    final night = shifts['night']!;
    final total = morning + afternoon + night;

    if (total == 0) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('No shift data available',
              style: TextStyle(color: Colors.grey[500])),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildShiftRow(
              '🌅 Morning Shift',
              '6 AM – 2 PM',
              morning,
              total,
              Colors.orange,
            ),
            const SizedBox(height: 16),
            _buildShiftRow(
              '☀️ Afternoon Shift',
              '2 PM – 10 PM',
              afternoon,
              total,
              Colors.blue,
            ),
            const SizedBox(height: 16),
            _buildShiftRow(
              '🌙 Night Shift',
              '10 PM – 6 AM',
              night,
              total,
              Colors.indigo,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline,
                      color: Colors.blue, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _shiftInsight(morning, afternoon, night),
                      style:
                          const TextStyle(fontSize: 12, color: Colors.blue),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShiftRow(String label, String time, double value, double total,
      Color color) {
    final pct = total > 0 ? value / total : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 13)),
            Text('${value.toStringAsFixed(2)} kWh',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: color,
                    fontSize: 13)),
          ],
        ),
        const SizedBox(height: 2),
        Text(time,
            style: TextStyle(fontSize: 11, color: Colors.grey[500])),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 10,
            backgroundColor: Colors.grey[200],
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        const SizedBox(height: 2),
        Text('${(pct * 100).toStringAsFixed(1)}% of total',
            style: TextStyle(fontSize: 10, color: Colors.grey[500])),
      ],
    );
  }

  String _shiftInsight(double morning, double afternoon, double night) {
    if (morning >= afternoon && morning >= night) {
      return 'Morning shift uses the most energy. Consider load scheduling.';
    } else if (afternoon >= morning && afternoon >= night) {
      return 'Afternoon shift is your peak consumption period.';
    } else {
      return 'Night shift has high usage. Check for idle machines running overnight.';
    }
  }

  // ─────────────────────────────────────────────────────────
  // NEW: Hourly Pattern Chart
  // ─────────────────────────────────────────────────────────
  Widget _buildHourlyPatternCard() {
    if (hourlyLoading) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final pattern =
        hourlyPatternData['hourly_pattern'] as Map<String, dynamic>? ?? {};

    if (pattern.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('No hourly data available',
              style: TextStyle(color: Colors.grey[500])),
        ),
      );
    }

    final peakHour = hourlyPatternData['peak_hour'] as int? ?? 0;
    final lowestHour = hourlyPatternData['lowest_hour'] as int? ?? 0;

    // Build ordered list of 24 values
    final List<double> hourlyValues = List.generate(24, (i) {
      final val = pattern[i.toString()] ?? pattern['$i'] ?? 0;
      return (val as num).toDouble();
    });

    final maxVal =
        hourlyValues.reduce((a, b) => a > b ? a : b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Peak / Lowest summary
            Row(
              children: [
                Expanded(
                  child: _buildHourStat(
                    '⚡ Peak Hour',
                    _formatHour(peakHour),
                    '${hourlyValues[peakHour].toStringAsFixed(0)}W',
                    Colors.red,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildHourStat(
                    '🔋 Lowest Hour',
                    _formatHour(lowestHour),
                    '${hourlyValues[lowestHour].toStringAsFixed(0)}W',
                    Colors.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // 24-hour bar chart
            SizedBox(
              height: 120,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate(24, (hour) {
                  final value = hourlyValues[hour];
                  final barHeight =
                      maxVal > 0 ? (value / maxVal) * 100 : 0.0;
                  final isPeak = hour == peakHour;
                  final isLowest = hour == lowestHour;

                  Color barColor = const Color(0xFF3F6B4F);
                  if (isPeak) barColor = Colors.red;
                  if (isLowest) barColor = Colors.green;

                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            height: barHeight < 3 ? 3 : barHeight,
                            decoration: BoxDecoration(
                              color: barColor,
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(2)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 4),
            // Hour labels — show every 6 hours
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: ['12AM', '6AM', '12PM', '6PM', '11PM']
                  .map((l) => Text(l,
                      style: TextStyle(
                          fontSize: 9, color: Colors.grey[500])))
                  .toList(),
            ),
            const SizedBox(height: 12),
            // Maintenance suggestion
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.build_outlined,
                      color: Colors.green, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '💡 Schedule maintenance at ${_formatHour(lowestHour)} — lowest power usage hour.',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.green),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHourStat(
      String label, String time, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 11, color: Colors.grey[600])),
          const SizedBox(height: 2),
          Text(time,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: color)),
          Text(value,
              style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        ],
      ),
    );
  }

  String _formatHour(int hour) {
    if (hour == 0) return '12 AM';
    if (hour < 12) return '$hour AM';
    if (hour == 12) return '12 PM';
    return '${hour - 12} PM';
  }

  // ─────────────────────────────────────────────────────────
  // ORIGINAL WIDGETS (unchanged)
  // ─────────────────────────────────────────────────────────
  Widget _buildPeriodSelector() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: ['Week', 'Month', 'Year'].map((period) {
            final isSelected = selectedPeriod == period;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ElevatedButton(
                  onPressed: () {
                    setState(() => selectedPeriod = period);
                    _loadData();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isSelected
                        ? const Color(0xFF3F6B4F)
                        : Colors.grey[200],
                    foregroundColor:
                        isSelected ? Colors.white : Colors.black87,
                    elevation: isSelected ? 2 : 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: Text(period),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildChartCard(
    String title,
    String unit,
    Color color,
    IconData icon,
    List<double> data,
  ) {
    if (data.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 24),
                  const SizedBox(width: 8),
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 20),
              Text('No data available',
                  style: TextStyle(color: Colors.grey[500])),
              const SizedBox(height: 20),
            ],
          ),
        ),
      );
    }

    final maxValue = data.reduce((a, b) => a > b ? a : b);
    if (maxValue == 0) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(children: [
                Icon(icon, color: color),
                const SizedBox(width: 8),
                Text(title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 16),
              Text('All values are zero',
                  style: TextStyle(color: Colors.grey[500])),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                Text(unit,
                    style:
                        TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 150,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate(data.length, (index) {
                  final value = data[index];
                  final height = (value / maxValue) * 130;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            value >= 1000
                                ? '${(value / 1000).toStringAsFixed(1)}k'
                                : value.toStringAsFixed(0),
                            style: const TextStyle(fontSize: 9),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: height < 4 ? 4 : height,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: chartLabels
                  .map((l) => Text(l,
                      style: TextStyle(
                          fontSize: 10, color: Colors.grey[600])))
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCards() {
    return Row(
      children: [
        Expanded(
          child: Card(
            color: Colors.blue.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Icon(Icons.trending_up,
                      color: Colors.blue, size: 32),
                  const SizedBox(height: 8),
                  const Text('Peak Power',
                      style: TextStyle(fontSize: 12)),
                  Text(
                    '${peakPower.toStringAsFixed(0)} W',
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Card(
            color: Colors.green.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Icon(Icons.bolt, color: Colors.green, size: 32),
                  const SizedBox(height: 8),
                  const Text('Avg Power',
                      style: TextStyle(fontSize: 12)),
                  Text(
                    '${avgPower.toStringAsFixed(0)} W',
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Card(
            color: Colors.orange.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Icon(Icons.eco, color: Colors.orange, size: 32),
                  const SizedBox(height: 8),
                  const Text('CO₂', style: TextStyle(fontSize: 12)),
                  Text(
                    '${totalCarbon.toStringAsFixed(2)} kg',
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCarbonEquivalents() {
    if (carbonData.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('No carbon data available',
              style: TextStyle(color: Colors.grey[500])),
        ),
      );
    }

    final equivalents = carbonData['equivalents'] as Map? ?? {};

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (equivalents['trees_needed'] != null)
              _buildEquivalentRow(
                Icons.park,
                Colors.green,
                'Trees needed to offset',
                '${equivalents['trees_needed']} trees',
              ),
            if (equivalents['km_driven'] != null)
              _buildEquivalentRow(
                Icons.directions_car,
                Colors.blue,
                'Equivalent km driven',
                '${(equivalents['km_driven'] as num).toStringAsFixed(1)} km',
              ),
            if (equivalents['flights'] != null)
              _buildEquivalentRow(
                Icons.flight,
                Colors.purple,
                'Short flights equivalent',
                '${(equivalents['flights'] as num).toStringAsFixed(2)} flights',
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEquivalentRow(
      IconData icon, Color color, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
              child: Text(label, style: const TextStyle(fontSize: 14))),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: color,
                  fontSize: 14)),
        ],
      ),
    );
  }

  Widget _buildInsights() {
    final insights = <Map<String, dynamic>>[];

    if (peakPower > 2000) {
      insights.add({
        'icon': Icons.warning_amber,
        'title': 'High Peak Power',
        'message':
            'Peak power reached ${peakPower.toStringAsFixed(0)}W. Consider load balancing.',
        'color': Colors.orange,
      });
    }

    if (totalCarbon > 10) {
      insights.add({
        'icon': Icons.eco,
        'title': 'Carbon Footprint',
        'message':
            'Total CO₂ this period: ${totalCarbon.toStringAsFixed(2)} kg. Plant trees to offset.',
        'color': Colors.green,
      });
    }

    if (avgPower > 0) {
      insights.add({
        'icon': Icons.lightbulb_outline,
        'title': 'Average Consumption',
        'message':
            'Average power is ${avgPower.toStringAsFixed(0)}W. Total energy: ${totalEnergy.toStringAsFixed(2)} kWh.',
        'color': Colors.blue,
      });
    }

    if (insights.isEmpty) {
      insights.add({
        'icon': Icons.info_outline,
        'title': 'No Data Yet',
        'message': 'Keep the device running to see insights here.',
        'color': Colors.grey,
      });
    }

    return Column(
      children: insights.map((insight) {
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: Icon(insight['icon'] as IconData,
                color: insight['color'] as Color, size: 28),
            title: Text(insight['title'] as String,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(insight['message'] as String),
            ),
          ),
        );
      }).toList(),
    );
  }
}