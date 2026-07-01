import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../models/device.dart';

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<Device> devices = [];
  bool isLoading = true;

  // Controllers for Add Device form
  final _deviceIdController = TextEditingController();
  final _nameController = TextEditingController();
  final _locationController = TextEditingController();
  final _machineTypeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    loadDevices();
  }

  @override
  void dispose() {
    _deviceIdController.dispose();
    _nameController.dispose();
    _locationController.dispose();
    _machineTypeController.dispose();
    super.dispose();
  }

  Future<void> loadDevices() async {
    try {
      final loadedDevices = await ApiService.getAllDevices();
      if (mounted) {
        setState(() {
          devices = loadedDevices;
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          devices = _getDemoDevices();
          isLoading = false;
        });
      }
    }
  }

  List<Device> _getDemoDevices() {
    return [
      Device(
        id: 1,
        deviceId: 'ESP32_001',
        name: 'Main Production Line',
        location: 'Floor 1, Section A',
        machineType: 'Textile Loom',
        isActive: true,
        createdAt: DateTime.now().subtract(const Duration(days: 30)),
        lastSeen: DateTime.now().subtract(const Duration(minutes: 2)),
      ),
      Device(
        id: 2,
        deviceId: 'ESP32_002',
        name: 'Dyeing Machine #1',
        location: 'Floor 2, Section B',
        machineType: 'Industrial Dyer',
        isActive: true,
        createdAt: DateTime.now().subtract(const Duration(days: 25)),
        lastSeen: DateTime.now().subtract(const Duration(minutes: 5)),
      ),
      Device(
        id: 3,
        deviceId: 'ESP32_003',
        name: 'Cutting Unit',
        location: 'Floor 1, Section C',
        machineType: 'Automated Cutter',
        isActive: false,
        createdAt: DateTime.now().subtract(const Duration(days: 20)),
        lastSeen: DateTime.now().subtract(const Duration(hours: 2)),
      ),
    ];
  }

  Future<void> _registerDevice() async {
    final deviceId = _deviceIdController.text.trim();
    final name = _nameController.text.trim();
    final location = _locationController.text.trim();
    final machineType = _machineTypeController.text.trim();

    if (deviceId.isEmpty || name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Device ID and Name are required'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      await ApiService.registerDevice(
        deviceId: deviceId,
        name: name,
        location: location.isEmpty ? null : location,
        machineType: machineType.isEmpty ? null : machineType,
      );

      if (mounted) {
        Navigator.pop(context);
        _deviceIdController.clear();
        _nameController.clear();
        _locationController.clear();
        _machineTypeController.clear();

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Device registered successfully'),
            backgroundColor: Colors.green,
          ),
        );
        loadDevices(); // refresh list
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to register device: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Devices'),
            Text(
              '${devices.where((d) => d.isActive).length} active devices',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: _showAddDeviceDialog,
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : devices.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.devices_other, size: 64, color: Colors.grey[400]),
                      const SizedBox(height: 16),
                      Text('No devices found',
                          style: TextStyle(fontSize: 18, color: Colors.grey[600])),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(
                        onPressed: _showAddDeviceDialog,
                        icon: const Icon(Icons.add),
                        label: const Text('Add Device'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: loadDevices,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: devices.length,
                    itemBuilder: (context, index) =>
                        _buildDeviceCard(devices[index]),
                  ),
                ),
    );
  }

  Widget _buildDeviceCard(Device device) {
    final isOnline = device.isActive &&
        device.lastSeen != null &&
        DateTime.now().difference(device.lastSeen!).inMinutes < 10;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          ListTile(
            leading: CircleAvatar(
              backgroundColor: isOnline
                  ? Colors.green.withValues(alpha: 0.2)
                  : Colors.grey.withValues(alpha: 0.2),
              child: Icon(Icons.sensors,
                  color: isOnline ? Colors.green : Colors.grey),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(device.name,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isOnline
                        ? Colors.green.withValues(alpha: 0.2)
                        : Colors.grey.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isOnline ? 'Online' : 'Offline',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isOnline ? Colors.green : Colors.grey,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text('ID: ${device.deviceId}'),
                if (device.location != null) Text('📍 ${device.location}'),
                if (device.machineType != null) Text('⚙️ ${device.machineType}'),
                if (device.lastSeen != null)
                  Text(
                    'Last seen: ${_getTimeAgo(device.lastSeen!)}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
              ],
            ),
            onTap: () => _showDeviceDetails(device),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.analytics, size: 18),
                  label: const Text('Stats'),
                ),
                TextButton.icon(
                  onPressed: () {},
                  icon: Icon(
                    device.isActive ? Icons.pause : Icons.play_arrow,
                    size: 18,
                  ),
                  label: Text(device.isActive ? 'Disable' : 'Enable'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _getTimeAgo(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  void _showDeviceDetails(Device device) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.sensors, size: 32, color: Colors.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(device.name,
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildDetailRow('Device ID', device.deviceId),
            _buildDetailRow('Location', device.location ?? 'N/A'),
            _buildDetailRow('Machine Type', device.machineType ?? 'N/A'),
            _buildDetailRow('Status', device.isActive ? 'Active' : 'Inactive'),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(label,
                style: TextStyle(
                    color: Colors.grey[600], fontWeight: FontWeight.w500)),
          ),
          Expanded(
              child: Text(value,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  void _showAddDeviceDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.add_circle_outline, color: Color(0xFF3F6B4F)),
            SizedBox(width: 8),
            Text('Register New Device'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _deviceIdController,
                decoration: const InputDecoration(
                  labelText: 'Device ID *',
                  hintText: 'e.g. ESP32_002',
                  prefixIcon: Icon(Icons.memory),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Machine Name *',
                  hintText: 'e.g. Dyeing Machine #2',
                  prefixIcon: Icon(Icons.factory),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _locationController,
                decoration: const InputDecoration(
                  labelText: 'Location',
                  hintText: 'e.g. Floor 2, Section B',
                  prefixIcon: Icon(Icons.location_on),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _machineTypeController,
                decoration: const InputDecoration(
                  labelText: 'Machine Type',
                  hintText: 'e.g. Industrial Loom',
                  prefixIcon: Icon(Icons.settings),
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _deviceIdController.clear();
              _nameController.clear();
              _locationController.clear();
              _machineTypeController.clear();
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF3F6B4F),
              foregroundColor: Colors.white,
            ),
            onPressed: _registerDevice,
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Register'),
          ),
        ],
      ),
    );
  }
}