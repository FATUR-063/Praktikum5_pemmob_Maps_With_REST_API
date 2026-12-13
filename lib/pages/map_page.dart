import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/location_model.dart';
import '../services/api_service.dart';

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final ApiService _apiService = ApiService();
  final MapController _mapController = MapController();

  // Koordinat Kampus 4 UAD Yogyakarta (Ringroad Selatan)
  static const LatLng _initialCenter = LatLng(-7.8332, 110.3831);

  List<LocationModel> _locations = [];
  bool _isPicking = false;
  LatLng? _pickedPoint;

  @override
  void initState() {
    super.initState();
    _fetchLocations();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _fetchLocations() async {
    try {
      final data = await _apiService.getLocations();
      if (!mounted) return;
      setState(() => _locations = data);
    } catch (e) {
      _showMessage('Error: $e');
    }
  }

  Future<Position?> _getPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      _showMessage('Aktifkan GPS terlebih dahulu.');
      return null;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      _showMessage('Izin lokasi ditolak.');
      return null;
    }
    if (permission == LocationPermission.deniedForever) {
      _showMessage('Izin lokasi diblokir. Buka pengaturan aplikasi.');
      await Geolocator.openAppSettings();
      return null;
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  Future<void> _goToMyLocation() async {
    final pos = await _getPosition();
    if (pos == null || !mounted) return;
    _mapController.move(LatLng(pos.latitude, pos.longitude), 16);
  }

  Future<void> _addRecommendation() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Pilih Cara Menentukan Lokasi',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.my_location, color: Colors.orange),
              title: const Text('Gunakan GPS'),
              subtitle: const Text('Tandai langsung di posisi kamu sekarang'),
              onTap: () => Navigator.pop(sheetContext, 'gps'),
            ),
            ListTile(
              leading: const Icon(Icons.location_pin, color: Colors.red),
              title: const Text('Pilih di Peta'),
              subtitle: const Text('Ketuk titik lokasi langsung di peta'),
              onTap: () => Navigator.pop(sheetContext, 'pick'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (!mounted || choice == null) return;

    if (choice == 'gps') {
      final position = await _getPosition();
      if (position == null || !mounted) return;
      await _saveRecommendation(LatLng(position.latitude, position.longitude));
    } else if (choice == 'pick') {
      setState(() {
        _isPicking = true;
        _pickedPoint = _mapController.camera.center;
      });
    }
  }

  Future<void> _saveRecommendation(LatLng point) async {
    final result = await showModalBottomSheet<({String name, String desc})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddLocationSheet(point: point),
    );

    if (result == null || !mounted) return;

    try {
      final success = await _apiService.addLocation(
        LocationModel(
          id: '',
          name: result.name,
          description: result.desc,
          latitude: point.latitude,
          longitude: point.longitude,
        ),
      );
      if (!mounted) return;
      if (success) {
        setState(() {
          _isPicking = false;
          _pickedPoint = null;
        });
        await _fetchLocations();
        _mapController.move(point, 16);
        _showMessage('Rekomendasi berhasil disimpan!');
      } else {
        _showMessage('Gagal menyimpan data.');
      }
    } catch (e) {
      _showMessage('Error: $e');
    }
  }

  void _showDetail(LocationModel loc) {
    final (icon, color) = _markerStyle(loc);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: color.withValues(alpha: 0.15),
                    child: Icon(icon, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      loc.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                loc.description.isNotEmpty
                    ? loc.description
                    : 'Belum ada deskripsi.',
                style: const TextStyle(fontSize: 15),
              ),
              const SizedBox(height: 12),
              Text(
                'Koordinat: ${loc.latitude.toStringAsFixed(5)}, '
                '${loc.longitude.toStringAsFixed(5)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  (IconData, Color) _markerStyle(LocationModel loc) {
    final text = '${loc.name} ${loc.description}'.toLowerCase();
    if (text.contains('kopi') ||
        text.contains('kafe') ||
        text.contains('cafe') ||
        text.contains('es ') ||
        text.contains('teh')) {
      return (Icons.local_cafe, Colors.brown);
    }
    if (text.contains('bakso') ||
        text.contains('mie') ||
        text.contains('soto') ||
        text.contains('ramen')) {
      return (Icons.ramen_dining, Colors.redAccent);
    }
    if (text.contains('jajan') ||
        text.contains('snack') ||
        text.contains('martabak') ||
        text.contains('roti') ||
        text.contains('burger')) {
      return (Icons.fastfood, Colors.deepPurple);
    }
    return (Icons.restaurant, Colors.orange);
  }

  Marker _buildMarker(LocationModel loc) {
    final (icon, color) = _markerStyle(loc);
    return Marker(
      point: LatLng(loc.latitude, loc.longitude),
      width: 110,
      height: 80,
      child: GestureDetector(
        onTap: () => _showDetail(loc),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 34),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [
                  BoxShadow(blurRadius: 3, color: Colors.black26),
                ],
              ),
              child: Text(
                loc.name,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('KulinerHunt'),
        actions: [
          IconButton(
            tooltip: 'Lokasi Saya',
            icon: const Icon(Icons.my_location),
            onPressed: _goToMyLocation,
          ),
          IconButton(
            tooltip: 'Muat Ulang',
            icon: const Icon(Icons.refresh),
            onPressed: _fetchLocations,
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _initialCenter,
              initialZoom: 14,
              onTap: (tapPosition, point) {
                if (_isPicking) {
                  setState(() => _pickedPoint = point);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.kuliner_hunt',
              ),
              MarkerLayer(markers: _locations.map(_buildMarker).toList()),
              if (_isPicking && _pickedPoint != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _pickedPoint!,
                      width: 50,
                      height: 50,
                      child: const Icon(
                        Icons.location_pin,
                        color: Colors.red,
                        size: 46,
                      ),
                    ),
                  ],
                ),
              const RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                ],
              ),
            ],
          ),
          if (_isPicking)
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(12),
                color: Colors.white,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.touch_app, color: Colors.red),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Ketuk peta untuk memindahkan pin, lalu konfirmasi.',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: _isPicking
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.extended(
                  heroTag: 'cancel_pick',
                  backgroundColor: Colors.grey.shade200,
                  foregroundColor: Colors.black87,
                  onPressed: () => setState(() {
                    _isPicking = false;
                    _pickedPoint = null;
                  }),
                  icon: const Icon(Icons.close),
                  label: const Text('Batal'),
                ),
                const SizedBox(width: 12),
                FloatingActionButton.extended(
                  heroTag: 'confirm_pick',
                  onPressed: _pickedPoint == null
                      ? null
                      : () => _saveRecommendation(_pickedPoint!),
                  icon: const Icon(Icons.check),
                  label: const Text('Simpan Titik Ini'),
                ),
              ],
            )
          : FloatingActionButton.extended(
              heroTag: 'add_rec',
              onPressed: _addRecommendation,
              icon: const Icon(Icons.add_location_alt),
              label: const Text('Rekomendasiin!'),
            ),
    );
  }
}

class _AddLocationSheet extends StatefulWidget {
  const _AddLocationSheet({required this.point});

  final LatLng point;

  @override
  State<_AddLocationSheet> createState() => _AddLocationSheetState();
}

class _AddLocationSheetState extends State<_AddLocationSheet> {
  final _nameController = TextEditingController();
  final _descController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      (name: name, desc: _descController.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Tambah Rekomendasi Kuliner',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Titik: ${widget.point.latitude.toStringAsFixed(5)}, '
              '${widget.point.longitude.toStringAsFixed(5)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Nama Tempat / Menu',
                hintText: 'Misal: Warung Ayam Geprek Bu Rum',
                prefixIcon: Icon(Icons.fastfood, color: Colors.orange),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Deskripsi (Menu Andalan / Kisaran Harga)',
                hintText: 'Misal: Paket ayam + es teh Rp 15.000',
                prefixIcon: Icon(Icons.notes),
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _submit,
                  icon: const Icon(Icons.save),
                  label: const Text('Simpan'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}