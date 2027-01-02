import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import '../widgets/app_back_button.dart';
import '../widgets/info_banner.dart';

class AddEventScreen extends StatefulWidget {
  const AddEventScreen({super.key});

  @override
  State<AddEventScreen> createState() => _AddEventScreenState();
}

class _AddEventScreenState extends State<AddEventScreen> {
  static const Color green = Color(0xFF07875B);
  static const Color dark = Color(0xFF20352B);
  static const List<String> categories = ['Recyclable', 'E-Waste', 'Bulky', 'Domestic'];
  static const int maxPerDay = 3;

  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _organizer = TextEditingController();
  final _location = TextEditingController();

  String _category = categories.first;
  DateTime? _start;
  DateTime? _end;
  double? _lat;
  double? _lng;
  bool _locating = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    _organizer.text = user?.displayName ?? '';
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _organizer.dispose();
    _location.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _fmt(DateTime? d) {
    if (d == null) return 'Select date';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  Future<void> _pickDate({required bool isStart}) async {
    final today = DateTime.now();
    final first = DateTime(today.year, today.month, today.day);
    final initial = isStart ? (_start ?? first) : (_end ?? _start ?? first);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: isStart ? first : (_start ?? first),
      lastDate: DateTime(today.year + 2),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _start = picked;
        if (_end != null && _end!.isBefore(picked)) _end = picked;
      } else {
        _end = picked;
      }
    });
  }

  //  Lokasi: guna lokasi semasa 
  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _snack('Please turn on your location (GPS).');
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _snack('Location permission is required.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
      });

      // Isi nama tempat automatik kalau masih kosong
      if (_location.text.trim().isEmpty) {
        try {
          final places = await placemarkFromCoordinates(pos.latitude, pos.longitude);
          if (places.isNotEmpty) {
            final p = places.first;
            final parts = [p.name, p.street, p.locality]
                .where((s) => s != null && s.trim().isNotEmpty)
                .toSet()
                .join(', ');
            if (parts.isNotEmpty) _location.text = parts;
          }
        } catch (_) {}
      }
      _snack('Location set.');
    } catch (e) {
      _snack('Unable to get your location. Please try again.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  //  Lokasi: cari dari alamat 
  Future<void> _findFromAddress() async {
    final address = _location.text.trim();
    if (address.length < 5) {
      _snack('Type the event address first.');
      return;
    }
    setState(() => _locating = true);
    try {
      final results = await locationFromAddress('$address, Malaysia');
      if (results.isEmpty) {
        _snack('Address not found. Try a more complete address.');
        return;
      }
      setState(() {
        _lat = results.first.latitude;
        _lng = results.first.longitude;
      });
      _snack('Location found.');
    } catch (_) {
      _snack('Address not found. Try a more complete address.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  //  Hantar 
  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    if (_start == null || _end == null) {
      _snack('Please select the start and end date.');
      return;
    }
    if (_lat == null || _lng == null) {
      _snack('Please set the event location.');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _snack('Please log in again.');
      return;
    }

    setState(() => _submitting = true);
    try {
      // Had: max 3 event sehari setiap user (elak spam)
      final mine = await FirebaseFirestore.instance
          .collection('community_alerts')
          .where('submittedBy', isEqualTo: user.uid)
          .get();
      final dayAgo = DateTime.now().subtract(const Duration(hours: 24));
      final today = mine.docs.where((d) {
        final t = d.data()['createdAt'];
        return t is Timestamp && t.toDate().isAfter(dayAgo);
      }).length;
      if (today >= maxPerDay) {
        _snack('You can only submit $maxPerDay events per day.');
        return;
      }

      await FirebaseFirestore.instance.collection('community_alerts').add({
        'title': _title.text.trim(),
        'description': _desc.text.trim(),
        'category': _category,
        'organizer': _organizer.text.trim(),
        'location': _location.text.trim(),
        'lat': _lat,
        'lng': _lng,
        'startDate': Timestamp.fromDate(_start!),
        'endDate': Timestamp.fromDate(_end!),
        'isActive': false,
        'status': 'pending',
        'submittedBy': user.uid,
        'submitterName': user.displayName ?? '',
        'submitterEmail': user.email ?? '',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          icon: const Icon(Icons.event_available, color: green, size: 48),
          title: const Text('Event Submitted'),
          content: const Text(
            'Thank you! Your event will appear in Community Alerts after it is '
            'approved by the SmartWaste admin.',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Submit event error: $e');
      _snack('Failed to submit event. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // UI
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Add Event'),
        backgroundColor: green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'My Events',
            icon: const Icon(Icons.list_alt),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MyEventsScreen()),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const InfoBanner(
              'Promote your waste-related community event (recycling drive, '
              'e-waste collection, gotong-royong, etc). Your event will be '
              'shown after admin approval.',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 18),

                  _label('Event title'),
                  TextFormField(
                    controller: _title,
                    maxLength: 80,
                    decoration: _input('E.g. Recycling Drive Taman Desa'),
                    validator: (v) =>
                        (v == null || v.trim().length < 5) ? 'At least 5 characters' : null,
                  ),

                  _label('Category'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: categories.map((c) {
                      final selected = _category == c;
                      return ChoiceChip(
                        label: Text(c),
                        selected: selected,
                        selectedColor: _categoryColor(c),
                        showCheckmark: false,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFBCDDCC)),
                        labelStyle: TextStyle(color: selected ? Colors.white : dark),
                        onSelected: (_) => setState(() => _category = c),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  _label('Description'),
                  TextFormField(
                    controller: _desc,
                    maxLines: 4,
                    maxLength: 500,
                    decoration: _input('What is the event about? What can people bring?'),
                    validator: (v) =>
                        (v == null || v.trim().length < 20) ? 'At least 20 characters' : null,
                  ),

                  _label('Organizer'),
                  TextFormField(
                    controller: _organizer,
                    maxLength: 80,
                    decoration: _input('E.g. Persatuan Penduduk Taman Desa'),
                    validator: (v) =>
                        (v == null || v.trim().length < 3) ? 'At least 3 characters' : null,
                  ),

                  _label('Date'),
                  Row(
                    children: [
                      Expanded(child: _dateButton('Start', _start, () => _pickDate(isStart: true))),
                      const SizedBox(width: 10),
                      Expanded(child: _dateButton('End', _end, () => _pickDate(isStart: false))),
                    ],
                  ),
                  const SizedBox(height: 16),

                  _label('Location'),
                  TextFormField(
                    controller: _location,
                    maxLength: 150,
                    decoration: _input('E.g. Dewan Orang Ramai Taman Desa, Kuala Lumpur'),
                    validator: (v) =>
                        (v == null || v.trim().length < 5) ? 'Please enter the location' : null,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.black,
                            side: const BorderSide(color: Colors.black),
                          ),
                          onPressed: _locating ? null : _findFromAddress,
                          icon: const Icon(Icons.search, size: 18),
                          label: const Text('Find address'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.black,
                            side: const BorderSide(color: Colors.black),
                          ),
                          onPressed: _locating ? null : _useCurrentLocation,
                          icon: const Icon(Icons.my_location, size: 18),
                          label: const Text('I am here'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (_locating)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: green),
                        )
                      else
                        Icon(
                          _lat != null ? Icons.check_circle : Icons.info_outline,
                          size: 16,
                          color: _lat != null ? green : Colors.grey,
                        ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _locating
                              ? 'Getting location...'
                              : _lat != null
                                  ? 'Location set: ${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)}'
                                  : 'Location not set yet (needed for Get Directions)',
                          style: TextStyle(
                            fontSize: 12,
                            color: _lat != null ? green : Colors.grey.shade600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _submitting ? null : _submit,
                      icon: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.send),
                      label: Text(_submitting ? 'Submitting...' : 'Submit Event'),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Warna kategori sama macam Home
  Color _categoryColor(String category) {
    switch (category) {
      case 'Recyclable':
        return const Color(0xFF059669);
      case 'E-Waste':
        return const Color(0xFF7C3AED);
      case 'Bulky':
        return const Color(0xFFD97706);
      default: // Domestic
        return const Color(0xFF374151);
    }
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.bold, color: dark)),
      );

  InputDecoration _input(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFBCDDCC)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: green, width: 1.5),
        ),
      );

  Widget _dateButton(String label, DateTime? value, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFBCDDCC)),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today, size: 16, color: Colors.black),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                  Text(_fmt(value),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: value == null ? Colors.grey : dark)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Senarai event yang user dah hantar + status
class MyEventsScreen extends StatelessWidget {
  const MyEventsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('My Events'),
        backgroundColor: const Color(0xFF07875B),
        foregroundColor: Colors.white,
      ),
      body: user == null
          ? const Center(child: Text('Please log in.'))
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('community_alerts')
                  .where('submittedBy', isEqualTo: user.uid)
                  .snapshots(),
              builder: (context, snap) {
                if (snap.hasError) {
                  debugPrint('My events error: ${snap.error}');
                  return const Center(child: Text('Unable to load your events.'));
                }
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snap.data!.docs.toList()
                  ..sort((a, b) {
                    final ta = a.data()['createdAt'];
                    final tb = b.data()['createdAt'];
                    final da = ta is Timestamp ? ta.toDate() : DateTime.now();
                    final db = tb is Timestamp ? tb.toDate() : DateTime.now();
                    return db.compareTo(da);
                  });
                if (docs.isEmpty) {
                  return const Center(
                    child: Text('You have not submitted any events yet.',
                        style: TextStyle(color: Colors.grey)),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final d = docs[i].data();
                    final status = (d['status'] as String?) ?? 'pending';
                    final (label, color) = switch (status) {
                      'approved' => ('Approved', const Color(0xFF059669)),
                      'rejected' => ('Rejected', const Color(0xFFDC2626)),
                      _ => ('Waiting Approval', const Color(0xFF0369A1)),
                    };
                    final note = d['rejectNote'] as String?;
                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      child: ListTile(
                        title: Text((d['title'] as String?) ?? '-',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          '${d['location'] ?? '-'}'
                          '${status == 'rejected' && note != null && note.isNotEmpty ? '\nReason: $note' : ''}',
                        ),
                        trailing: Text(label,
                            style: TextStyle(
                                color: color, fontWeight: FontWeight.w600, fontSize: 12)),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}