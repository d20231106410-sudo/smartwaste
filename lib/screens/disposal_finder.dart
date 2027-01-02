import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/app_back_button.dart';

class DisposalFinderScreen extends StatefulWidget {
  final String? wasteCategory;

  const DisposalFinderScreen({super.key, this.wasteCategory});

  @override
  State<DisposalFinderScreen> createState() => _DisposalFinderScreenState();
}

class _DisposalFinderScreenState extends State<DisposalFinderScreen> {
  static const Color green = Color(0xFF07875B);

  Position? _userPosition;
  bool _loading = true;
  bool _loadingPoints = true;
  String _errorMessage = '';
  String _dbError = '';
  String _selectedCategory = 'All';

  final List<String> _categories = ['All', 'Domestic', 'Recyclable', 'Bulky', 'E-Waste'];

  List<Map<String, dynamic>> _disposalPoints = [];
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _pointsSub;

  // Icon & color ikut category pertama
  static const Map<String, Map<String, dynamic>> _styleByCategory = {
    'Recyclable': {
      'icon': Icons.recycling,
      'color': Color(0xFF059669),
      'bg': Color(0xFFDCF5E8),
    },
    'Domestic': {
      'icon': Icons.delete_outline,
      'color': Color(0xFF374151),
      'bg': Color(0xFFE5E7EB),
    },
    'Bulky': {
      'icon': Icons.weekend_outlined,
      'color': Color(0xFFD97706),
      'bg': Color(0xFFFFF0DB),
    },
    'E-Waste': {
      'icon': Icons.devices_outlined,
      'color': Color(0xFF7C3AED),
      'bg': Color(0xFFECE8FA),
    },
  };

  // Terima juga 'Bulky Waste', 'e-waste' dan seumpamanya
  static Map<String, dynamic> _styleFor(String category) {
    final c = category.toLowerCase();
    if (c.contains('recycl')) return _styleByCategory['Recyclable']!;
    if (c.contains('e-waste') || c.contains('ewaste')) return _styleByCategory['E-Waste']!;
    if (c.contains('bulky')) return _styleByCategory['Bulky']!;
    return _styleByCategory['Domestic']!;
  }

  @override
  void initState() {
    super.initState();
    if (widget.wasteCategory != null && _categories.contains(widget.wasteCategory)) {
      _selectedCategory = widget.wasteCategory!;
    }
    _listenToPoints();
    _getUserLocation();
  }

  @override
  void dispose() {
    _pointsSub?.cancel();
    super.dispose();
  }

  void _listenToPoints() {
    _pointsSub = FirebaseFirestore.instance
        .collection('disposal_points')
        .snapshots()
        .listen((snapshot) {
      final points = snapshot.docs.map((doc) {
        final data = doc.data();
        final categories = List<String>.from(data['categories'] ?? []);
        final style = _styleFor(categories.isNotEmpty ? categories.first : 'Domestic');

        return <String, dynamic>{
          'id': doc.id,
          'name': data['name'] ?? 'Unnamed',
          'address': data['address'] ?? '',
          'lat': (data['lat'] as num?)?.toDouble() ?? 0.0,
          'lng': (data['lng'] as num?)?.toDouble() ?? 0.0,
          'categories': categories,
          'hours': data['hours'] ?? '-',
          'phone': data['phone'] ?? '',
          'icon': style['icon'],
          'color': style['color'],
          'bg': style['bg'],
        };
      }).toList();

      if (mounted) {
        setState(() {
          _disposalPoints = points;
          _loadingPoints = false;
          _dbError = '';
        });
      }
    }, onError: (e) {
      if (mounted) {
        setState(() {
          _dbError = 'Unable to load disposal points. Check your internet or login.';
          _loadingPoints = false;
        });
      }
    });
  }

  Future<void> _getUserLocation() async {
    setState(() {
      _loading = true;
      _errorMessage = '';
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _errorMessage = 'GPS is turned off. Please enable location in Settings.';
          _loading = false;
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() {
            _errorMessage = 'Location permission denied.';
            _loading = false;
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _errorMessage =
              'Location permission permanently denied. Please enable it in Settings.';
          _loading = false;
        });
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );

      setState(() {
        _userPosition = pos;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Unable to get location. Please try again.';
        _loading = false;
      });
    }
  }

  double _distanceTo(double lat, double lng) {
    if (_userPosition == null) return 0;
    const R = 6371.0;
    final dLat = _toRad(lat - _userPosition!.latitude);
    final dLng = _toRad(lng - _userPosition!.longitude);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(_userPosition!.latitude)) *
            cos(_toRad(lat)) *
            sin(dLng / 2) *
            sin(dLng / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return R * c;
  }

  double _toRad(double deg) => deg * pi / 180;

  List<Map<String, dynamic>> get _filtered {
    List<Map<String, dynamic>> list = _selectedCategory == 'All'
        ? List.from(_disposalPoints)
        : _disposalPoints
            .where((p) => (p['categories'] as List<String>).contains(_selectedCategory))
            .toList();

    if (_userPosition != null) {
      list.sort((a, b) =>
          _distanceTo(a['lat'], a['lng']).compareTo(_distanceTo(b['lat'], b['lng'])));
    }
    return list;
  }

  Future<void> _openGoogleMaps(double lat, double lng, String name) async {
    final uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open Google Maps.')),
        );
      }
    }
  }

  Future<void> _callPhone(String phone) async {
    if (phone.isEmpty) return;
    final uri = Uri.parse('tel:${phone.replaceAll(' ', '')}');
    try {
      await launchUrl(uri);
    } catch (_) {}
  }

  Widget _buildList() {
    if (_loading || _loadingPoints) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_dbError.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _dbError,
            textAlign: TextAlign.center,
            style: TextStyle(color: const Color.fromARGB(255, 81, 79, 79)),
          ),
        ),
      );
    }

    final items = _filtered;

    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.location_off, size: 60, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(
              'No disposal points found\nfor $_selectedCategory.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade500),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final point = items[i];
        final dist = _userPosition != null ? _distanceTo(point['lat'], point['lng']) : null;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade100),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: point['bg'],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(point['icon'], color: point['color'], size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            point['name'],
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: Color(0xFF20352B),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            point['address'],
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(Icons.access_time, size: 12, color: Colors.grey.shade400),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  point['hours'],
                                  style: TextStyle(color: Colors.grey.shade500, fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: (point['categories'] as List<String>)
                                .map((cat) => Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: _styleFor(cat)['bg'] as Color,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        cat,
                                        style: TextStyle(
                                          color: _styleFor(cat)['color'] as Color,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ))
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                    if (dist != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFCF33),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          dist < 1
                              ? '${(dist * 1000).toStringAsFixed(0)}m'
                              : '${dist.toStringAsFixed(1)}km',
                          style: const TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        onPressed: (point['phone'] as String).isEmpty
                            ? null
                            : () => _callPhone(point['phone']),
                        icon: const Icon(Icons.phone, size: 16),
                        label: const Text('Call'),
                        style: TextButton.styleFrom(foregroundColor: Colors.black),
                      ),
                    ),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            _openGoogleMaps(point['lat'], point['lng'], point['name']),
                        icon: const Icon(Icons.directions, size: 16),
                        label: const Text('Get Directions'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Disposal Finder'),
        backgroundColor: green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _getUserLocation,
            tooltip: 'Refresh location',
          ),
        ],
      ),
      body: Column(
        children: [
          // Status lokasi (di luar header)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: [
                Icon(
                  _loading
                      ? Icons.location_searching
                      : _errorMessage.isNotEmpty
                          ? Icons.location_off
                          : Icons.my_location,
                  color: Colors.black,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _loading
                        ? 'Getting your location...'
                        : _errorMessage.isNotEmpty
                            ? _errorMessage
                            : _userPosition != null
                                ? 'Showing nearest points based on your location'
                                : 'Tap refresh to get location',
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Category filter
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _categories.map((c) {
                  final selected = _selectedCategory == c;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(c),
                      selected: selected,
                      onSelected: (_) => setState(() => _selectedCategory = c),
                      selectedColor:
                          c == 'All' ? green : _styleFor(c)['color'] as Color,
                      checkmarkColor: Colors.white,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w500,
                      ),
                      backgroundColor: Colors.grey.shade100,
                      side: BorderSide.none,
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          Expanded(child: _buildList()),
        ],
      ),
    );
  }
}