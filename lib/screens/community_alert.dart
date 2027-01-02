import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/calendar.dart';
import '../services/favourite.dart';
import '../services/report.dart';
import 'add_event.dart';
import 'admin_events.dart';
import '../widgets/app_back_button.dart';

const String _collection = 'community_alerts';

// Model
class CommunityAlerts {
  final String id;
  final String title;
  final String description;
  final String category;
  final String organizer;
  final String location;
  final double lat;
  final double lng;
  final DateTime? startDate;
  final DateTime? endDate;

  CommunityAlerts({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.organizer,
    required this.location,
    required this.lat,
    required this.lng,
    this.startDate,
    this.endDate,
  });

  factory CommunityAlerts.fromDoc(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;

    // Cari field tanpa kira huruf besar/kecil atau space lebih
    dynamic f(String name) {
      for (final e in d.entries) {
        if (e.key.trim().toLowerCase() == name.toLowerCase()) return e.value;
      }
      return null;
    }

    String s(dynamic v, [String fallback = '']) {
      final t = v?.toString().trim() ?? '';
      return t.isEmpty ? fallback : t;
    }

    return CommunityAlerts(
      id: doc.id,
      title: s(f('title') ?? f('tittle'), 'Untitled'),
      description: s(f('description')),
      category: s(f('category'), 'Domestic'),
      organizer: s(f('organizer'), '-'),
      location: s(f('location'), '-'),
      lat: (f('lat') as num?)?.toDouble() ?? 0,
      lng: (f('lng') as num?)?.toDouble() ?? 0,
      startDate: _parseDate(f('startDate')),
      endDate: _parseDate(f('endDate')),
    );
  }

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    if (v is Timestamp) return v.toDate();
    if (v is String) {
      final parts = v.trim().split('/');
      if (parts.length == 3) {
        final day = int.tryParse(parts[0]);
        final month = int.tryParse(parts[1]);
        final year = int.tryParse(parts[2]);
        if (day != null && month != null && year != null) {
          return DateTime(year, month, day);
        }
      }
      return DateTime.tryParse(v);
    }
    return null;
  }

  String get status {
    final now = DateTime.now();
    if (startDate != null && now.isBefore(startDate!)) return 'Upcoming';
    if (endDate != null) {
      final endOfDay = DateTime(endDate!.year, endDate!.month, endDate!.day, 23, 59, 59);
      if (now.isAfter(endOfDay)) return 'Ended';
    }
    return 'Ongoing';
  }

  bool get hasCoords => lat != 0 && lng != 0;
}

({IconData icon, Color color, Color bg}) _catStyle(String category) {
  // Terima juga 'Bulky Waste', 'e-waste', 'recyclable' dan seumpamanya
  final c = category.toLowerCase();
  if (c.contains('recycl')) {
    return (icon: Icons.recycling, color: const Color(0xFF059669), bg: const Color(0xFFDCF5E8));
  }
  if (c.contains('e-waste') || c.contains('ewaste') || c.contains('electronic')) {
    return (icon: Icons.devices_outlined, color: const Color(0xFF7C3AED), bg: const Color(0xFFECE8FA));
  }
  if (c.contains('bulky')) {
    return (icon: Icons.weekend_outlined, color: const Color(0xFFD97706), bg: const Color(0xFFFFF0DB));
  }
  return (icon: Icons.delete_outline, color: const Color(0xFF374151), bg: const Color(0xFFE5E7EB));
}

Color _statusColor(String status) {
  switch (status) {
    case 'Upcoming':
      return const Color(0xFF2563EB);
    case 'Ongoing':
      return const Color(0xFF07875B);
    default:
      return Colors.grey;
  }
}

String _fmtDate(DateTime? d) {
  if (d == null) return '-';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

class CommunityAlertScreen extends StatefulWidget {
  const CommunityAlertScreen({super.key});

  @override
  State<CommunityAlertScreen> createState() => _CommunityAlertScreenState();
}

class _CommunityAlertScreenState extends State<CommunityAlertScreen> {
  static const Color green = Color(0xFF07875B);

  final Stream<QuerySnapshot> _stream = FirebaseFirestore.instance
      .collection(_collection)
      .where('isActive', isEqualTo: true)
      .snapshots();

  final Future<bool> _isAdminFuture = ReportService.isAdmin();

  Position? _userPos;
  bool _locating = true;
  String _locationError = '';

  // Favourite 
  final ValueNotifier<Set<String>> _favIds = ValueNotifier(<String>{});
  final ValueNotifier<Set<String>> _favBusy = ValueNotifier(<String>{});
  StreamSubscription<Set<String>>? _favSub;

  @override
  void initState() {
    super.initState();
    _getLocation();
    _favSub = FavouriteService.instance
        .favouriteIds()
        .listen((ids) => _favIds.value = ids);
  }

  @override
  void dispose() {
    _favSub?.cancel();
    _favIds.dispose();
    _favBusy.dispose();
    super.dispose();
  }

  // Permission Google Calendar

  /// Dialog untuk first timer. Return true = Allow, false = Not now.
  Future<bool> _askCalendarPermission() async {
    final allow = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.event_available, color: green, size: 40),
        title: const Text(
          'Add to Google Calendar?',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        content: const Text(
          'Allow SmartWaste to add your favourite events to your Google Calendar '
          'so you get reminders 1 day and 1 hour before the event.\n\n'
          'You can change this anytime using the calendar icon at the top.',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Allow'),
          ),
        ],
      ),
    );
    return allow ?? false;
  }

  // Tanya user - kalau Allow, minta permission Google - simpan pilihan.
  Future<bool> _setupCalendarPermission() async {
    final allow = await _askCalendarPermission();
    if (!allow) {
      await FavouriteService.instance.setCalendarPref(false);
      return false;
    }
    final granted = await CalendarService.instance.requestAccess();
    await FavouriteService.instance.setCalendarPref(granted);
    if (!granted) _snack('Google Calendar permission was not granted.');
    return granted;
  }

  //
  Future<void> _openCalendarSetting() async {
    final current = await FavouriteService.instance.getCalendarPref();
    if (!mounted) return;

    if (current == true) {
      final off = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text(
            'Google Calendar sync is ON',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          content: const Text(
            'New favourite events are added to your Google Calendar. Turn it off?',
            textAlign: TextAlign.center,
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep on')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Turn off',
                    style: TextStyle(color: Colors.redAccent))),
          ],
        ),
      );
      if (off == true) {
        await FavouriteService.instance.setCalendarPref(false);
        _snack('Google Calendar sync turned off.');
      }
    } else {
      final granted = await _setupCalendarPermission();
      if (granted) _snack('Google Calendar sync turned on.');
    }
  }

  Future<void> _toggleFavourite(CommunityAlerts a) async {
    if (_favBusy.value.contains(a.id)) return;

    final alreadyFav = _favIds.value.contains(a.id);
    bool addToCalendar = false;

    if (!alreadyFav) {
      final pref = await FavouriteService.instance.getCalendarPref();
      if (!mounted) return;
      if (pref == null) {
        // First timer → tanya permission
        addToCalendar = await _setupCalendarPermission();
        if (!mounted) return;
      } else {
        addToCalendar = pref;
      }
    }

    _favBusy.value = {..._favBusy.value, a.id};

    final result = await FavouriteService.instance.toggle(
      alertId: a.id,
      title: a.title,
      description: a.description,
      location: a.location,
      organizer: a.organizer,
      addToCalendar: addToCalendar,
      start: a.startDate,
      end: a.endDate,
    );

    if (!mounted) return;
    _favBusy.value = {..._favBusy.value}..remove(a.id);

    switch (result) {
      case FavResult.added:
        _snack('❤️ Added to favourites & Google Calendar');
        break;
      case FavResult.addedNoCalendar:
        _snack(addToCalendar
            ? '❤️ Added to favourites (could not add to Google Calendar)'
            : '❤️ Added to favourites');
        break;
      case FavResult.removed:
        _snack('Removed from favourites');
        break;
      case FavResult.notLoggedIn:
        _snack('Please log in to save favourites.');
        break;
      case FavResult.error:
        _snack('Something went wrong. Please try again.');
        break;
    }
  }

  // Butang fav
  Widget _favButton(CommunityAlerts a, {double size = 24}) {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: _favBusy,
      builder: (_, busy, __) => ValueListenableBuilder<Set<String>>(
        valueListenable: _favIds,
        builder: (_, ids, __) {
          if (busy.contains(a.id)) {
            return SizedBox(
              width: size + 16,
              height: size + 16,
              child: const Padding(
                padding: EdgeInsets.all(10),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          final isFav = ids.contains(a.id);
          return IconButton(
            tooltip: isFav ? 'Remove from favourites' : 'Add to favourites',
            iconSize: size,
            onPressed: () => _toggleFavourite(a),
            icon: Icon(
              isFav ? Icons.favorite : Icons.favorite_border,
              color: isFav ? Colors.redAccent : Colors.grey.shade500,
            ),
          );
        },
      ),
    );
  }

  Future<void> _getLocation() async {
    setState(() {
      _locating = true;
      _locationError = '';
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _locationError = 'GPS is off — showing all events. Turn on GPS to see nearest first.';
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _locationError = 'Location permission denied — showing all events.';
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      _userPos = pos;
    } catch (_) {
      _locationError = 'Unable to get location — showing all events.';
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  double? _distanceKm(CommunityAlerts a) {
    if (_userPos == null || !a.hasCoords) return null;
    return Geolocator.distanceBetween(
          _userPos!.latitude, _userPos!.longitude, a.lat, a.lng) /
        1000;
  }

  // Semua event Ongoing + Upcoming, susun dekat - jauh.
  List<CommunityAlerts> _filter(List<CommunityAlerts> all) {
    final list = all.where((a) => a.status != 'Ended').toList();

    if (_userPos != null) {
      list.sort((a, b) {
        final da = _distanceKm(a);
        final db = _distanceKm(b);
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return da.compareTo(db);
      });
    } else {
      list.sort((a, b) =>
          (a.startDate ?? DateTime(2100)).compareTo(b.startDate ?? DateTime(2100)));
    }
    return list;
  }

  Future<void> _openGoogleMaps(CommunityAlerts a) async {
    final Uri uri = a.hasCoords
        ? Uri.parse(
            'https://www.google.com/maps/dir/?api=1&destination=${a.lat},${a.lng}&travelmode=driving')
        : Uri.parse(
            'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(a.location)}');

    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _snack('Could not open Google Maps.');
    } catch (_) {
      _snack('Could not open Google Maps.');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      floatingActionButton: SizedBox(
        height: 42,
        child: FloatingActionButton.extended(
          backgroundColor: const Color(0xFF2563EB),
          foregroundColor: Colors.white,
          elevation: 2,
          extendedPadding: const EdgeInsets.symmetric(horizontal: 14),
          extendedIconLabelSpacing: 6,
          extendedTextStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddEventScreen()),
          ),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add Event'),
        ),
      ),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Community Alerts'),
        backgroundColor: green,
        foregroundColor: Colors.white,
        actions: [
          // Admin sahaja: event menunggu kelulusan
          FutureBuilder<bool>(
            future: _isAdminFuture,
            builder: (context, snap) {
              if (snap.data != true) return const SizedBox.shrink();
              return StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection(_collection)
                    .where('status', isEqualTo: 'pending')
                    .snapshots(),
                builder: (context, s) {
                  final n = s.data?.docs.length ?? 0;
                  return IconButton(
                    tooltip: 'Pending events',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AdminEventsScreen()),
                    ),
                    icon: Badge(
                      isLabelVisible: n > 0,
                      label: Text('$n'),
                      child: const Icon(Icons.admin_panel_settings_outlined),
                    ),
                  );
                },
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.edit_calendar_outlined),
            onPressed: _openCalendarSetting,
            tooltip: 'Google Calendar sync',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _getLocation,
            tooltip: 'Refresh location',
          ),
        ],
      ),
      body: Column(
        children: [
          // Status lokasi (di luar header)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              children: [
                Icon(
                  _locating
                      ? Icons.location_searching
                      : _locationError.isNotEmpty
                          ? Icons.location_off
                          : Icons.my_location,
                  color: Colors.black,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _locating
                        ? 'Getting your location...'
                        : _locationError.isNotEmpty
                            ? _locationError
                            : 'Showing all events near you',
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

          // List
          Expanded(
            child: _locating
                ? const Center(child: CircularProgressIndicator())
                : StreamBuilder<QuerySnapshot>(
                    stream: _stream,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _emptyState(Icons.error_outline, 'Failed to load events.');
                      }
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final all = snapshot.data!.docs
                          .map((d) => CommunityAlerts.fromDoc(d))
                          .toList();
                      final events = _filter(all);

                      if (events.isEmpty) {
                        return _emptyState(
                          Icons.event_busy_outlined,
                          'No upcoming events.',
                        );
                      }

                      return RefreshIndicator(
                        color: green,
                        onRefresh: _getLocation,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
                          itemCount: events.length,
                          itemBuilder: (_, i) => _buildCard(events[i]),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(IconData icon, String text) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 60, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  //  Card 
  Widget _buildCard(CommunityAlerts a) {
    final style = _catStyle(a.category);
    final status = a.status;
    final dist = _distanceKm(a);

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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showDetails(a),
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
                        color: style.bg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(style.icon, color: style.color, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              _badge(a.category, style.color),
                              _badge(status, _statusColor(status)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            a.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: Color(0xFF20352B),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _infoRow(Icons.place_outlined, a.location, maxLines: 1),
                          _infoRow(Icons.event_outlined,
                              '${_fmtDate(a.startDate)} – ${_fmtDate(a.endDate)}'),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (dist != null) _distanceChip(dist),
                        _favButton(a),
                      ],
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
                      child: OutlinedButton.icon(
                        onPressed: () => _showDetails(a),
                        icon: const Icon(Icons.info_outline, size: 16),
                        label: const Text('See more'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.black,
                          side: const BorderSide(color: Colors.black),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _openGoogleMaps(a),
                        icon: const Icon(Icons.directions, size: 16),
                        label: const Text('Go Now'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _distanceChip(double dist) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFCF33),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        dist < 1 ? '${(dist * 1000).toStringAsFixed(0)}m' : '${dist.toStringAsFixed(1)}km',
        style: const TextStyle(
          color: Colors.black,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }

  //  Detail 
  void _showDetails(CommunityAlerts a) {
    final style = _catStyle(a.category);
    final status = a.status;
    final dist = _distanceKm(a);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollController) => SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: style.bg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(style.icon, color: style.color, size: 28),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              _badge(a.category, style.color),
                              _badge(status, _statusColor(status)),
                            ],
                          ),
                        ),
                        if (dist != null) _distanceChip(dist),
                        _favButton(a, size: 28),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      a.title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF20352B),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _detailRow(Icons.groups_outlined, 'Organizer', a.organizer),
                    _detailRow(Icons.place_outlined, 'Location', a.location),
                    _detailRow(Icons.event_outlined, 'Date',
                        '${_fmtDate(a.startDate)} – ${_fmtDate(a.endDate)}'),
                    const SizedBox(height: 8),
                    const Text(
                      'About this event',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF20352B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      a.description.isNotEmpty ? a.description : 'No description provided.',
                      style: TextStyle(
                        color: a.description.isNotEmpty
                            ? Colors.grey.shade700
                            : Colors.grey.shade400,
                        fontSize: 13,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _openGoogleMaps(a),
                    icon: const Icon(Icons.directions, size: 18),
                    label: const Text('Go Now'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: green),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(fontSize: 13, color: Color(0xFF20352B)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Small widgets 
  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text, {int? maxLines}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 13, color: Colors.grey.shade400),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: maxLines,
              overflow: maxLines != null ? TextOverflow.ellipsis : null,
              style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}