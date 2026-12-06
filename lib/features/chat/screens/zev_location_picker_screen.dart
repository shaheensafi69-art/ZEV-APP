import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../../../core/services/theme_service.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../core/widgets/zev_web_shell.dart';

/// WhatsApp-style Dedicated Location Picker Screen for ZEV.
/// Features resilient fast GPS acquisition, reverse geocoding, and live OpenStreetMap
/// registered nearby venues (POIs) with distance indicators and proximity search.
class ZevLocationPickerScreen extends StatefulWidget {
  const ZevLocationPickerScreen({super.key});

  static Future<Map<String, dynamic>?> pickLocation(BuildContext context) {
    HapticFeedback.lightImpact();
    return Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/send-location'),
        builder: (_) => const ZevLocationPickerScreen(),
      ),
    );
  }

  @override
  State<ZevLocationPickerScreen> createState() => _ZevLocationPickerScreenState();
}

class _ZevLocationPickerScreenState extends State<ZevLocationPickerScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchCtrl = TextEditingController();
  Position? _currentPosition;
  String? _currentAddress;
  bool _isLoading = true;
  bool _isFetchingPlaces = false;
  bool _isSearching = false;
  bool _serviceDisabled = false;
  LocationPermission? _permission;
  String? _errorMessage;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  List<Map<String, dynamic>> _nearbyPlaces = [];
  List<Map<String, dynamic>> _filteredPlaces = [];
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.92, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _fetchLocation();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchCtrl.text.trim();
    _searchDebounce?.cancel();

    if (query.isEmpty) {
      setState(() {
        _filteredPlaces = _nearbyPlaces;
        _isSearching = false;
      });
      return;
    }

    // Instantly filter already loaded nearby places
    final lowerQ = query.toLowerCase();
    final localMatches = _nearbyPlaces.where((p) {
      final t = (p['title'] as String).toLowerCase();
      final a = (p['address'] as String).toLowerCase();
      return t.contains(lowerQ) || a.contains(lowerQ);
    }).toList();

    setState(() {
      _filteredPlaces = localMatches;
    });

    // Remote proximity search debounced by 350ms
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      _performRemoteSearch(query);
    });
  }

  /// High-reliability location fetcher with multi-stage fallbacks:
  /// Stage 1: Last Known Position (instant < 50ms)
  /// Stage 2: Balanced Accuracy Current Position (1-3s)
  /// Stage 3: Low Accuracy Fallback (Wi-Fi / Cell)
  /// Stage 4: IP Geolocation Fallback (Graceful safety net)
  Future<void> _fetchLocation() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _serviceDisabled = false;
      _errorMessage = null;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _serviceDisabled = true;
            _isLoading = false;
          });
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            setState(() {
              _permission = permission;
              _isLoading = false;
            });
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _permission = permission;
            _isLoading = false;
          });
        }
        return;
      }

      // Stage 1: Fast Last Known Position
      try {
        final lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null && mounted) {
          setState(() {
            _currentPosition = lastKnown;
            _isLoading = false;
          });
          _fetchAddressAndNearby(lastKnown.latitude, lastKnown.longitude);
        }
      } catch (e) {
        debugPrint('[ZevLocationPicker] Last known position error: $e');
      }

      // Stage 2: Medium accuracy position (locks quickly indoors & outdoors via Wi-Fi/Cell/GPS)
      try {
        final freshPosition = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 8),
          ),
        );

        if (mounted) {
          setState(() {
            _currentPosition = freshPosition;
            _isLoading = false;
            _errorMessage = null;
          });
          _fetchAddressAndNearby(freshPosition.latitude, freshPosition.longitude);
        }
      } catch (freshErr) {
        debugPrint('[ZevLocationPicker] Balanced GPS timeout/error: $freshErr');

        // Stage 3: If no position yet, try low accuracy
        if (_currentPosition == null) {
          try {
            final lowPosition = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.low,
                timeLimit: Duration(seconds: 6),
              ),
            );
            if (mounted) {
              setState(() {
                _currentPosition = lowPosition;
                _isLoading = false;
                _errorMessage = null;
              });
              _fetchAddressAndNearby(lowPosition.latitude, lowPosition.longitude);
            }
          } catch (_) {
            // Stage 4: IP Geolocation fallback
            await _fallbackToIpLocation();
          }
        } else {
          if (mounted) setState(() => _isLoading = false);
        }
      }
    } catch (e) {
      debugPrint('[ZevLocationPicker] Location acquisition error: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_currentPosition == null) {
            _errorMessage = 'GPS signal is taking longer than usual. Please ensure location services are enabled or tap Retry GPS.';
          }
        });
      }
    }
  }

  Future<void> _fallbackToIpLocation() async {
    try {
      final res = await http.get(
        Uri.parse('http://ip-api.com/json'),
      ).timeout(const Duration(seconds: 4));

      if (res.statusCode == 200) {
        final data = json.decode(utf8.decode(res.bodyBytes));
        if (data['status'] == 'success') {
          final lat = (data['lat'] as num).toDouble();
          final lon = (data['lon'] as num).toDouble();
          final city = data['city'] ?? '';
          final country = data['country'] ?? '';

          final pos = Position(
            latitude: lat,
            longitude: lon,
            timestamp: DateTime.now(),
            accuracy: 800.0,
            altitude: 0.0,
            heading: 0.0,
            speed: 0.0,
            speedAccuracy: 0.0,
            altitudeAccuracy: 0.0,
            headingAccuracy: 0.0,
          );

          if (mounted) {
            setState(() {
              _currentPosition = pos;
              _currentAddress = [city, country].where((s) => s.toString().isNotEmpty).join(', ');
              _isLoading = false;
              _errorMessage = null;
            });
            _fetchNearbyPlaces(lat, lon);
          }
          return;
        }
      }
    } catch (e) {
      debugPrint('[ZevLocationPicker] IP fallback error: $e');
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'GPS signal is taking longer than usual. Please check location permissions or tap Retry GPS.';
      });
    }
  }

  Future<void> _fetchAddressAndNearby(double lat, double lon) async {
    _fetchReverseAddress(lat, lon);
    _fetchNearbyPlaces(lat, lon);
  }

  /// Reverse geocode user coordinates to get human-readable street/city
  Future<void> _fetchReverseAddress(double lat, double lon) async {
    try {
      final url = 'https://photon.komoot.io/reverse?lat=$lat&lon=$lon&limit=1';
      final res = await http.get(
        Uri.parse(url),
        headers: {'User-Agent': 'ZEV-App/1.0 (contact@zevapp.com)'},
      ).timeout(const Duration(seconds: 4));

      if (res.statusCode == 200) {
        final data = json.decode(utf8.decode(res.bodyBytes));
        final features = data['features'] as List?;
        if (features != null && features.isNotEmpty) {
          final props = features.first['properties'] as Map<String, dynamic>?;
          if (props != null) {
            final street = (props['street'] ?? props['name'] ?? '').toString().trim();
            final district = (props['district'] ?? props['locality'] ?? '').toString().trim();
            final city = (props['city'] ?? '').toString().trim();
            final parts = [street, district, city].where((p) => p.isNotEmpty).toList();
            if (parts.isNotEmpty && mounted) {
              setState(() {
                _currentAddress = parts.join(', ');
              });
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[ZevLocationPicker] Reverse address error: $e');
    }
  }

  /// Query real nearby POIs/Venues registered on OpenStreetMap around (lat, lon)
  Future<void> _fetchNearbyPlaces(double lat, double lon) async {
    if (_isFetchingPlaces) return;
    if (mounted) setState(() => _isFetchingPlaces = true);

    try {
      final url = 'https://photon.komoot.io/reverse?lat=$lat&lon=$lon&radius=2.0&limit=30';
      final res = await http.get(
        Uri.parse(url),
        headers: {'User-Agent': 'ZEV-App/1.0 (contact@zevapp.com)'},
      ).timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final data = json.decode(utf8.decode(res.bodyBytes));
        final features = data['features'] as List? ?? [];
        final List<Map<String, dynamic>> places = [];
        final Set<String> seenNames = {};

        for (final f in features) {
          final p = f['properties'] as Map<String, dynamic>? ?? {};
          final coords = (f['geometry']?['coordinates'] as List?) ?? [];
          if (coords.length < 2) continue;

          final pLng = (coords[0] as num).toDouble();
          final pLat = (coords[1] as num).toDouble();

          String name = (p['name'] ?? p['street'] ?? '').toString().trim();
          if (name.isEmpty) continue;
          final nameKey = name.toLowerCase();
          if (seenNames.contains(nameKey)) continue;
          seenNames.add(nameKey);

          final street = (p['street'] ?? '').toString().trim();
          final district = (p['district'] ?? p['locality'] ?? '').toString().trim();
          final city = (p['city'] ?? '').toString().trim();

          final addrParts = [
            if (street.isNotEmpty && street != name) street,
            if (district.isNotEmpty) district,
            if (city.isNotEmpty) city,
          ];
          final rawAddress = addrParts.isNotEmpty ? addrParts.join(', ') : city;

          final distMeters = Geolocator.distanceBetween(lat, lon, pLat, pLng);
          final distText = distMeters < 1000
              ? '${distMeters.round()} m away'
              : '${(distMeters / 1000).toStringAsFixed(1)} km away';

          final osmKey = (p['osm_key'] ?? '').toString().toLowerCase();
          final osmVal = (p['osm_value'] ?? '').toString().toLowerCase();
          final icon = _resolvePoiIcon(osmKey, osmVal);

          places.add({
            'title': name,
            'address': rawAddress.isNotEmpty ? '$rawAddress • $distText' : distText,
            'pureAddress': rawAddress.isNotEmpty ? rawAddress : name,
            'lat': pLat,
            'lng': pLng,
            'distance': distMeters,
            'icon': icon,
          });
        }

        places.sort((a, b) => (a['distance'] as double).compareTo(b['distance'] as double));

        if (mounted) {
          setState(() {
            _nearbyPlaces = places;
            if (_searchCtrl.text.trim().isEmpty) {
              _filteredPlaces = places;
            }
          });
        }
      }
    } catch (e) {
      debugPrint('[ZevLocationPicker] Error fetching nearby places: $e');
    } finally {
      if (mounted) setState(() => _isFetchingPlaces = false);
    }
  }

  /// Live remote search using OpenStreetMap Photon with proximity bias to user's location
  Future<void> _performRemoteSearch(String query) async {
    if (query.trim().isEmpty) return;
    if (mounted) setState(() => _isSearching = true);

    try {
      final lat = _currentPosition?.latitude;
      final lng = _currentPosition?.longitude;
      final locParam = (lat != null && lng != null) ? '&lat=$lat&lon=$lng' : '';
      final url = 'https://photon.komoot.io/api/?q=${Uri.encodeComponent(query)}$locParam&limit=25';

      final res = await http.get(
        Uri.parse(url),
        headers: {'User-Agent': 'ZEV-App/1.0 (contact@zevapp.com)'},
      ).timeout(const Duration(seconds: 4));

      if (res.statusCode == 200 && mounted && _searchCtrl.text.trim() == query) {
        final data = json.decode(utf8.decode(res.bodyBytes));
        final features = data['features'] as List? ?? [];
        final List<Map<String, dynamic>> searchResults = [];
        final Set<String> seen = {};

        for (final f in features) {
          final p = f['properties'] as Map<String, dynamic>? ?? {};
          final coords = (f['geometry']?['coordinates'] as List?) ?? [];
          if (coords.length < 2) continue;

          final pLng = (coords[0] as num).toDouble();
          final pLat = (coords[1] as num).toDouble();

          String name = (p['name'] ?? p['street'] ?? '').toString().trim();
          if (name.isEmpty) continue;
          if (seen.contains(name.toLowerCase())) continue;
          seen.add(name.toLowerCase());

          final street = (p['street'] ?? '').toString().trim();
          final district = (p['district'] ?? p['locality'] ?? '').toString().trim();
          final city = (p['city'] ?? '').toString().trim();
          final country = (p['country'] ?? '').toString().trim();

          final addrParts = [
            if (street.isNotEmpty && street != name) street,
            if (district.isNotEmpty) district,
            if (city.isNotEmpty) city,
            if (country.isNotEmpty) country,
          ];
          final rawAddress = addrParts.join(', ');

          String distText = '';
          double distMeters = 0.0;
          if (lat != null && lng != null) {
            distMeters = Geolocator.distanceBetween(lat, lng, pLat, pLng);
            distText = distMeters < 1000
                ? '${distMeters.round()} m away'
                : '${(distMeters / 1000).toStringAsFixed(1)} km away';
          }

          final osmKey = (p['osm_key'] ?? '').toString().toLowerCase();
          final osmVal = (p['osm_value'] ?? '').toString().toLowerCase();

          searchResults.add({
            'title': name,
            'address': distText.isNotEmpty ? (rawAddress.isNotEmpty ? '$rawAddress • $distText' : distText) : rawAddress,
            'pureAddress': rawAddress.isNotEmpty ? rawAddress : name,
            'lat': pLat,
            'lng': pLng,
            'distance': distMeters,
            'icon': _resolvePoiIcon(osmKey, osmVal),
          });
        }

        if (searchResults.isNotEmpty && mounted) {
          setState(() {
            _filteredPlaces = searchResults;
          });
        }
      }
    } catch (e) {
      debugPrint('[ZevLocationPicker] Error searching places: $e');
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  IconData _resolvePoiIcon(String key, String value) {
    if (value.contains('restaurant') || value.contains('fast_food') || value.contains('food')) {
      return Icons.restaurant_rounded;
    }
    if (value.contains('cafe') || value.contains('bakery') || value.contains('coffee')) {
      return Icons.local_cafe_rounded;
    }
    if (value.contains('hotel') || value.contains('guest_house') || value.contains('motel')) {
      return Icons.hotel_rounded;
    }
    if (value.contains('atm') || value.contains('bank')) {
      return Icons.account_balance_rounded;
    }
    if (value.contains('shop') || value.contains('supermarket') || value.contains('mall') || key == 'shop') {
      return Icons.shopping_bag_rounded;
    }
    if (value.contains('hospital') || value.contains('pharmacy') || value.contains('clinic')) {
      return Icons.local_hospital_rounded;
    }
    if (value.contains('mosque') || value.contains('place_of_worship')) {
      return Icons.mosque_rounded;
    }
    if (value.contains('park') || value.contains('garden')) {
      return Icons.park_rounded;
    }
    if (value.contains('gym') || value.contains('fitness') || value.contains('sport') || key == 'club') {
      return Icons.fitness_center_rounded;
    }
    if (value.contains('school') || value.contains('university') || value.contains('college')) {
      return Icons.school_rounded;
    }
    if (key == 'highway') {
      return Icons.navigation_rounded;
    }
    return Icons.place_rounded;
  }

  void _sendCurrentLocation() {
    if (_currentPosition == null) return;
    HapticFeedback.mediumImpact();
    final lat = _currentPosition!.latitude;
    final lng = _currentPosition!.longitude;
    final acc = _currentPosition!.accuracy;

    Navigator.of(context).pop({
      'title': _currentAddress != null && _currentAddress!.isNotEmpty
          ? _currentAddress!
          : 'Current Location',
      'address': 'Accurate to ${acc.round()} meters • Lat: ${lat.toStringAsFixed(4)}, Lng: ${lng.toStringAsFixed(4)}',
      'latitude': lat,
      'longitude': lng,
      'isLive': false,
      'liveDurationMinutes': null,
      'accuracy': acc,
      'url': 'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    });
  }

  void _showLiveLocationDurationSheet() {
    if (_currentPosition == null) return;
    HapticFeedback.lightImpact();
    final isDark = ThemeService.instance.isDarkMode || Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (bCtx) {
        int selectedMinutes = 60; // 1 hour default
        final noteCtrl = TextEditingController();

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: MediaQuery.of(bCtx).viewInsets.bottom + 24,
              ),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.sensors_rounded,
                            color: Color(0xFF10B981),
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Share Live Location',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : ZevColors.deepNavy,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Participants in this chat will see your real-time location',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: isDark ? Colors.white60 : ZevColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Sharing Duration',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white70 : ZevColors.deepNavy,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _buildDurationPill(
                          label: '15 Minutes',
                          minutes: 15,
                          isSelected: selectedMinutes == 15,
                          isDark: isDark,
                          onTap: () => setSheetState(() => selectedMinutes = 15),
                        ),
                        const SizedBox(width: 8),
                        _buildDurationPill(
                          label: '1 Hour',
                          minutes: 60,
                          isSelected: selectedMinutes == 60,
                          isDark: isDark,
                          onTap: () => setSheetState(() => selectedMinutes = 60),
                        ),
                        const SizedBox(width: 8),
                        _buildDurationPill(
                          label: '8 Hours',
                          minutes: 480,
                          isSelected: selectedMinutes == 480,
                          isDark: isDark,
                          onTap: () => setSheetState(() => selectedMinutes = 480),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: noteCtrl,
                      style: TextStyle(
                        color: isDark ? Colors.white : ZevColors.deepNavy,
                        fontSize: 14,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Add an optional comment...',
                        hintStyle: TextStyle(
                          color: isDark ? Colors.white38 : ZevColors.textMuted,
                          fontSize: 13.5,
                        ),
                        filled: true,
                        fillColor: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.send_rounded, size: 18),
                        label: Text(
                          'Share for ${selectedMinutes >= 60 ? "${selectedMinutes ~/ 60}h" : "${selectedMinutes}m"}',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () {
                          Navigator.pop(bCtx);
                          final lat = _currentPosition!.latitude;
                          final lng = _currentPosition!.longitude;
                          final note = noteCtrl.text.trim();

                          Navigator.of(context).pop({
                            'title': 'Live Location (${selectedMinutes >= 60 ? "${selectedMinutes ~/ 60} Hour${selectedMinutes > 60 ? "s" : ""}" : "$selectedMinutes Minutes"})',
                            'address': note.isNotEmpty
                                ? note
                                : 'Live Location tracking active for $selectedMinutes min',
                            'latitude': lat,
                            'longitude': lng,
                            'isLive': true,
                            'liveDurationMinutes': selectedMinutes,
                            'accuracy': _currentPosition!.accuracy,
                            'url': 'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDurationPill({
    required String label,
    required int minutes,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF10B981)
                : (isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF10B981)
                  : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white70 : ZevColors.deepNavy),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _sendCustomPlace(Map<String, dynamic> place) {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop({
      'title': place['title'],
      'address': place['pureAddress'] ?? place['address'],
      'latitude': place['lat'],
      'longitude': place['lng'],
      'isLive': false,
      'liveDurationMinutes': null,
      'accuracy': null,
      'url': 'https://www.google.com/maps/search/?api=1&query=${place['lat']},${place['lng']}',
    });
  }

  void _sendSearchedQuery(String query) {
    if (query.trim().isEmpty) return;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop({
      'title': query.trim(),
      'address': 'Custom location search',
      'latitude': _currentPosition?.latitude ?? 0.0,
      'longitude': _currentPosition?.longitude ?? 0.0,
      'isLive': false,
      'liveDurationMinutes': null,
      'accuracy': null,
      'url': 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query.trim())}',
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService.instance.isDarkMode || Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0B0F19) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF131B2E) : Colors.white;
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);

    return ZevWebShell(
      activeIndex: 5,
      child: Scaffold(
        backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        foregroundColor: isDark ? Colors.white : ZevColors.deepNavy,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Send Location',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.white : ZevColors.deepNavy,
          ),
        ),
        actions: [
          IconButton(
            icon: _isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00D4FF)),
                  )
                : const Icon(Icons.my_location_rounded, size: 22),
            tooltip: 'Refresh GPS',
            onPressed: _isLoading ? null : _fetchLocation,
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          // Visual Map Preview Header
          _buildMapRadarHeader(isDark),

          // Search Field
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: TextField(
              controller: _searchCtrl,
              style: TextStyle(
                color: isDark ? Colors.white : ZevColors.deepNavy,
                fontSize: 14.5,
              ),
              onSubmitted: _sendSearchedQuery,
              decoration: InputDecoration(
                hintText: 'Search or enter address / place...',
                hintStyle: TextStyle(
                  color: isDark ? Colors.white38 : ZevColors.textMuted,
                  fontSize: 13.5,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: isDark ? Colors.white54 : ZevColors.textMuted,
                ),
                suffixIcon: _isSearching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00D4FF)),
                        ),
                      )
                    : (_searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () => _searchCtrl.clear(),
                          )
                        : null),
                filled: true,
                fillColor: cardBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: borderColor),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Color(0xFF00D4FF), width: 1.5),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
          ),

          // Core Location Actions and Real Places List
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              children: [
                // Status / Error alerts
                if (_serviceDisabled)
                  _buildAlertCard(
                    icon: Icons.location_off_rounded,
                    color: const Color(0xFFEF4444),
                    title: 'Location Services Disabled',
                    subtitle: 'Please turn on GPS location services in your device settings to share live or current location.',
                    actionLabel: 'Open Settings',
                    onAction: () => Geolocator.openLocationSettings(),
                    isDark: isDark,
                  ),

                if (_permission == LocationPermission.denied ||
                    _permission == LocationPermission.deniedForever)
                  _buildAlertCard(
                    icon: Icons.lock_rounded,
                    color: const Color(0xFFF59E0B),
                    title: 'Location Permission Denied',
                    subtitle: 'Grant location permission to enable WhatsApp-style real-time location sharing.',
                    actionLabel: 'Grant Access',
                    onAction: () async {
                      if (_permission == LocationPermission.deniedForever) {
                        await Geolocator.openAppSettings();
                      } else {
                        _fetchLocation();
                      }
                    },
                    isDark: isDark,
                  ),

                if (_errorMessage != null && _currentPosition == null)
                  _buildAlertCard(
                    icon: Icons.error_outline_rounded,
                    color: const Color(0xFFEF4444),
                    title: 'GPS Signal Issue',
                    subtitle: _errorMessage!,
                    actionLabel: 'Retry GPS',
                    onAction: _fetchLocation,
                    isDark: isDark,
                  ),

                // Primary WhatsApp-Style Action 1: Share Live Location
                _buildActionCard(
                  icon: Icons.sensors_rounded,
                  iconBg: const Color(0xFF10B981).withValues(alpha: 0.15),
                  iconColor: const Color(0xFF10B981),
                  title: 'Share Live Location',
                  subtitle: 'Updated in real-time as you move',
                  isLivePulse: true,
                  isDark: isDark,
                  cardBg: cardBg,
                  borderColor: borderColor,
                  onTap: _showLiveLocationDurationSheet,
                ),

                const SizedBox(height: 10),

                // Primary WhatsApp-Style Action 2: Send Current Location
                _buildActionCard(
                  icon: Icons.my_location_rounded,
                  iconBg: const Color(0xFF00D4FF).withValues(alpha: 0.15),
                  iconColor: const Color(0xFF00D4FF),
                  title: 'Send Your Current Location',
                  subtitle: _isLoading
                      ? 'Acquiring high accuracy GPS coordinates...'
                      : _currentPosition != null
                          ? (_currentAddress != null
                              ? '$_currentAddress • Accurate to ${_currentPosition!.accuracy.round()}m'
                              : 'Accurate to ${_currentPosition!.accuracy.round()} meters')
                          : 'Tap to retry GPS acquisition',
                  trailing: _isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00D4FF)),
                        )
                      : null,
                  isDark: isDark,
                  cardBg: cardBg,
                  borderColor: borderColor,
                  onTap: _currentPosition != null ? _sendCurrentLocation : _fetchLocation,
                ),

                const SizedBox(height: 22),

                // Places Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    children: [
                      Text(
                        _searchCtrl.text.isEmpty ? 'Nearby Places on Map' : 'Search Results',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                          color: isDark ? Colors.white60 : ZevColors.textMuted,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_isFetchingPlaces)
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 1.8, color: Color(0xFF00D4FF)),
                        ),
                      const Spacer(),
                      if (_filteredPlaces.isNotEmpty)
                        Text(
                          '${_filteredPlaces.length} places',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white38 : ZevColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // Real Places List
                if (_filteredPlaces.isEmpty && !_isFetchingPlaces && !_isSearching)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.place_outlined,
                            size: 42,
                            color: isDark ? Colors.white24 : Colors.black26,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _searchCtrl.text.isNotEmpty
                                ? 'No places found for "${_searchCtrl.text}"'
                                : 'Locating registered places nearby...',
                            style: TextStyle(
                              fontSize: 14,
                              color: isDark ? Colors.white60 : ZevColors.textMuted,
                            ),
                          ),
                          if (_searchCtrl.text.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            TextButton.icon(
                              icon: const Icon(Icons.send_rounded, size: 16),
                              label: Text('Send "${_searchCtrl.text}" anyway'),
                              onPressed: () => _sendSearchedQuery(_searchCtrl.text),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                else
                  ..._filteredPlaces.map((place) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                      ),
                      child: ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.06)
                                : const Color(0xFFF1F5F9),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            place['icon'] as IconData? ?? Icons.place_rounded,
                            color: const Color(0xFF00D4FF),
                            size: 20,
                          ),
                        ),
                        title: Text(
                          place['title'] as String,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : ZevColors.deepNavy,
                          ),
                        ),
                        subtitle: Text(
                          place['address'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white54 : ZevColors.textMuted,
                          ),
                        ),
                        trailing: Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 14,
                          color: isDark ? Colors.white30 : Colors.black26,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        onTap: () => _sendCustomPlace(place),
                      ),
                    );
                  }),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildMapRadarHeader(bool isDark) {
    return Container(
      width: double.infinity,
      height: 160,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
              : [const Color(0xFFE0F2FE), const Color(0xFFBAE6FD)],
        ),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFBFDBFE),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Radar Background Rings
            ScaleTransition(
              scale: _pulseAnimation,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF00D4FF).withValues(alpha: 0.08),
                  border: Border.all(
                    color: const Color(0xFF00D4FF).withValues(alpha: 0.25),
                    width: 1.5,
                  ),
                ),
              ),
            ),
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF00D4FF).withValues(alpha: 0.15),
                border: Border.all(
                  color: const Color(0xFF00D4FF).withValues(alpha: 0.45),
                  width: 2,
                ),
              ),
            ),
            // Center Pin with glowing shadow
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF00D4FF),
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFF00D4FF),
                    blurRadius: 16,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: const Icon(
                Icons.person_pin_circle_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),

            // Top Status Badge
            Positioned(
              top: 12,
              left: 14,
              right: 14,
              child: Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.black54 : Colors.white.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _currentPosition != null
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFF59E0B),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _currentPosition != null
                                  ? (_currentAddress != null
                                      ? 'GPS Active • $_currentAddress'
                                      : 'GPS Active • ${_currentPosition!.latitude.toStringAsFixed(3)}, ${_currentPosition!.longitude.toStringAsFixed(3)}')
                                  : 'Locating...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : ZevColors.deepNavy,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Map Brand Indicator
            Positioned(
              bottom: 12,
              right: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? Colors.black45 : Colors.white70,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'ZEV Maps Live',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white60 : ZevColors.deepNavy,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required VoidCallback onTap,
    Widget? trailing,
    bool isLivePulse = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: iconBg,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: iconColor, size: 24),
                    ),
                    if (isLivePulse)
                      Positioned(
                        right: 2,
                        top: 2,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF10B981),
                            border: Border.all(
                              color: cardBg,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : ZevColors.deepNavy,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark ? Colors.white60 : ZevColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                trailing ??
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 14,
                      color: isDark ? Colors.white30 : Colors.black26,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAlertCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
    required bool isDark,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : ZevColors.deepNavy,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white70 : ZevColors.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: onAction,
                  child: Text(
                    actionLabel,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
