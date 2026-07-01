// lib/screens/alerts/alerts_screen.dart

// lib/screens/alerts/alerts_screen.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../services/api_service.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  List<Map<String, dynamic>> alerts = [];
  bool isLoading = true;
  bool hasError = false;
  String selectedDeviceId = 'ESP32_001';

  @override
  void initState() {
    super.initState();
    _loadAlerts();
  }

  Future<void> _loadAlerts() async {
    setState(() {
      isLoading = true;
      hasError = false;
    });

    try {
      final response = await http
          .get(
            Uri.parse(
              '${ApiService.baseUrl}/api/analytics/anomalies'
              '?device_id=$selectedDeviceId&limit=50',
            ),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          alerts = data.map((a) {
            return {
              'id': a['id'],
              'type': _severityToType(a['severity'] ?? 1),
              'title': _formatTitle(a['anomaly_type'] ?? 'unknown'),
              'message': a['description'] ?? 'Anomaly detected',
              'timestamp': DateTime.tryParse(a['timestamp'] ?? '') ?? DateTime.now(),
              'isRead': a['acknowledged'] ?? false,
              'actual_value': a['actual_value'],
              'expected_value': a['expected_value'],
              'deviation_pct': a['deviation_percentage'],
              'severity': a['severity'],
            };
          }).toList();
          isLoading = false;
        });
      } else if (response.statusCode == 404) {
        setState(() {
          alerts = [];
          isLoading = false;
        });
      } else {
        setState(() {
          hasError = true;
          isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        hasError = true;
        isLoading = false;
      });
    }
  }

  Future<void> _acknowledgeAlert(int alertId, int index) async {
    try {
      final response = await http
          .put(
            Uri.parse(
                '${ApiService.baseUrl}/api/analytics/anomalies/$alertId/acknowledge'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200 && mounted) {
        setState(() => alerts[index]['isRead'] = true);
      }
    } catch (_) {
      if (mounted) setState(() => alerts[index]['isRead'] = true);
    }
  }

  Future<void> _acknowledgeAll() async {
    for (int i = 0; i < alerts.length; i++) {
      if (!alerts[i]['isRead']) {
        await _acknowledgeAlert(alerts[i]['id'] as int, i);
      }
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All alerts marked as read')),
      );
    }
  }

  String _severityToType(int severity) {
    switch (severity) {
      case 4:
        return 'critical';
      case 3:
        return 'warning';
      case 2:
        return 'warning';
      default:
        return 'info';
    }
  }

  String _formatTitle(String anomalyType) {
    return anomalyType
        .split('_')
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = alerts.where((a) => !(a['isRead'] as bool)).length;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Alerts'),
            Text(
              isLoading
                  ? 'Loading...'
                  : '$unreadCount unread notification${unreadCount == 1 ? '' : 's'}',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.done_all),
            tooltip: 'Mark all as read',
            onPressed: alerts.isEmpty ? null : _acknowledgeAll,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _loadAlerts,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (hasError) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cloud_off, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'Could not load alerts',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _loadAlerts,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (alerts.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline, size: 64, color: Colors.green[300]),
            const SizedBox(height: 16),
            Text(
              'No anomalies detected',
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
            const SizedBox(height: 4),
            Text(
              'Machine is operating normally',
              style: TextStyle(fontSize: 13, color: Colors.grey[400]),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: _loadAlerts,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAlerts,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: alerts.length,
        itemBuilder: (context, index) => _buildAlertCard(alerts[index], index),
      ),
    );
  }

  Widget _buildAlertCard(Map<String, dynamic> alert, int index) {
    final type = alert['type'] as String;
    final isRead = alert['isRead'] as bool;
    final timestamp = alert['timestamp'] as DateTime;

    final Color color;
    final IconData icon;
    switch (type) {
      case 'critical':
        color = Colors.red;
        icon = Icons.error;
        break;
      case 'warning':
        color = Colors.orange;
        icon = Icons.warning;
        break;
      default:
        color = Colors.blue;
        icon = Icons.info;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: isRead ? null : color.withValues(alpha: 0.05),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.2),
          child: Icon(icon, color: color),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                alert['title'] as String,
                style: TextStyle(
                  fontWeight: isRead ? FontWeight.normal : FontWeight.bold,
                ),
              ),
            ),
            if (!isRead)
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(alert['message'] as String),
            const SizedBox(height: 4),
            if (alert['deviation_pct'] != null)
              Text(
                'Deviation: ${(alert['deviation_pct'] as num).toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 11,
                  color: color,
                  fontWeight: FontWeight.w500,
                ),
              ),
            const SizedBox(height: 2),
            Text(
              _getTimeAgo(timestamp),
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
        onTap: () {
          _acknowledgeAlert(alert['id'] as int, index);
          _showAlertDetails(context, alert);
        },
      ),
    );
  }

  String _getTimeAgo(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  void _showAlertDetails(BuildContext context, Map<String, dynamic> alert) {
    final color = _getAlertColor(alert['type'] as String);
    final icon = _getAlertIcon(alert['type'] as String);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(alert['title'] as String)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(alert['message'] as String),
            const SizedBox(height: 16),
            if (alert['actual_value'] != null)
              _detailRow('Actual value',
                  '${(alert['actual_value'] as num).toStringAsFixed(2)} W'),
            if (alert['expected_value'] != null)
              _detailRow('Expected value',
                  '${(alert['expected_value'] as num).toStringAsFixed(2)} W'),
            if (alert['deviation_pct'] != null)
              _detailRow('Deviation',
                  '${(alert['deviation_pct'] as num).toStringAsFixed(1)}%'),
            _detailRow('Severity', _severityLabel(alert['severity'] as int? ?? 1)),
            const SizedBox(height: 8),
            Text(
              'Detected: ${_formatDateTime(alert['timestamp'] as DateTime)}',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(label,
                style: TextStyle(color: Colors.grey[600])),
          ),
          Text(value,
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  String _severityLabel(int s) {
    switch (s) {
      case 4: return 'Critical';
      case 3: return 'High';
      case 2: return 'Medium';
      default: return 'Low';
    }
  }

  IconData _getAlertIcon(String type) {
    switch (type) {
      case 'critical': return Icons.error;
      case 'warning': return Icons.warning;
      default: return Icons.info;
    }
  }

  Color _getAlertColor(String type) {
    switch (type) {
      case 'critical': return Colors.red;
      case 'warning': return Colors.orange;
      default: return Colors.blue;
    }
  }

  String _formatDateTime(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/'
        '${dt.month.toString().padLeft(2, '0')}/'
        '${dt.year}  '
        '${dt.hour.toString().padLeft(2, '0')}:'
        '${dt.minute.toString().padLeft(2, '0')}';
  }
}