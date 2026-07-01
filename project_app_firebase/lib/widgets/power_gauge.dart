// lib/widgets/power_gauge.dart

import 'package:flutter/material.dart';

class PowerGauge extends StatelessWidget {
  final double power;
  final double maxPower;

  const PowerGauge({
    super.key,
    required this.power,
    this.maxPower = 2000,
  });

  @override
  Widget build(BuildContext context) {
    final percentage = (power / maxPower * 100).clamp(0, 100);
    
    Color getColor() {
      if (percentage < 50) return Colors.green;
      if (percentage < 75) return Colors.orange;
      return Colors.red;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text(
              'Power Consumption',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 200,
                  height: 200,
                  child: CircularProgressIndicator(
                    value: percentage / 100,
                    strokeWidth: 20,
                    backgroundColor: Colors.grey[200],
                    valueColor: AlwaysStoppedAnimation<Color>(getColor()),
                  ),
                ),
                Column(
                  children: [
                    Text(
                      power.toStringAsFixed(0),  // FIXED: Removed unnecessary interpolation
                      style: TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                        color: getColor(),
                      ),
                    ),
                    const Text(
                      'WATTS',
                      style: TextStyle(
                        fontSize: 16,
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
              '${percentage.toStringAsFixed(1)}% of max capacity',
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}