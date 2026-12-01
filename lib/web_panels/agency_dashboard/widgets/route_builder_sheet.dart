import 'dart:async';
import 'dart:io' show Platform;
import 'package:bus_service/core/models/route_stop.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Interactive dynamic bus route & stop builder with OSRM/OSM auto-detection.
class RouteBuilderSheet extends StatefulWidget {
  final String tenantId;
  final Color themeColor;
  final BusRoute? initialRoute;
  final RouteDiscoveryService? discoveryService;

  const RouteBuilderSheet({
    super.key,
    required this.tenantId,
    required this.themeColor,
    this.initialRoute,
    this.discoveryService,
  });

  @override
  State<RouteBuilderSheet> createState() => _RouteBuilderSheetState();
}

class _RouteBuilderSheetState extends State<RouteBuilderSheet> {
  late final RouteDiscoveryService _discovery;
  final MapController _mapController = MapController();

  final _routeNameCtrl = TextEditingController();
  final _originCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  final _addStopCtrl = TextEditingController();

  RoutePlace? _selectedOrigin;
  RoutePlace? _selectedDest;

  List<RoutePlace> _originSuggestions = const [];
  List<RoutePlace> _destSuggestions = const [];
  List<RoutePlace> _addStopSuggestions = const [];

  Timer? _debounce;
  bool _discovering = false;
  bool _addingPin = false;
  bool _saving = false;
  String? _statusMessage;
  String? _errorText;

  List<LatLng> _polyline = const [];
  List<RouteStop> _stops = [];
  double _totalDistanceKm = 0;
  int _estimatedDurationMinutes = 0;
  TimeOfDay _previewDeparture = const TimeOfDay(hour: 20, minute: 0);

  @override
  void initState() {
    super.initState();
    _discovery = widget.discoveryService ?? RouteDiscoveryService();
    final initial = widget.initialRoute;
    if (initial != null) {
      _routeNameCtrl.text = initial.name;
      _originCtrl.text = initial.origin;
      _destCtrl.text = initial.destination;
      _stops = List<RouteStop>.from(initial.stops);
      _totalDistanceKm = initial.totalDistanceKm ?? 0;
      _estimatedDurationMinutes = initial.estimatedDurationMinutes ??
          (initial.stops.isNotEmpty
              ? (initial.stops.last.estimatedMinutesFromOrigin ?? 60)
              : 60);
      if (initial.polylinePoints.isNotEmpty) {
        _polyline = initial.polylinePoints
            .map((p) => LatLng(p['lat'] ?? 0, p['lng'] ?? 0))
            .toList();
      } else {
        _polyline = _stops
            .map((s) => LatLng(s.latitude, s.longitude))
            .toList();
      }
      if (_stops.isNotEmpty) {
        _selectedOrigin = RoutePlace(
          name: _stops.first.name,
          subtitle: '',
          latitude: _stops.first.latitude,
          longitude: _stops.first.longitude,
          nameGuj: _stops.first.nameGuj,
        );
        _selectedDest = RoutePlace(
          name: _stops.last.name,
          subtitle: '',
          latitude: _stops.last.latitude,
          longitude: _stops.last.longitude,
          nameGuj: _stops.last.nameGuj,
        );
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _routeNameCtrl.dispose();
    _originCtrl.dispose();
    _destCtrl.dispose();
    _addStopCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query, String target) {
    _debounce?.cancel();
    if (query.trim().length < 2) {
      setState(() {
        if (target == 'origin') _originSuggestions = const [];
        if (target == 'dest') _destSuggestions = const [];
        if (target == 'stop') _addStopSuggestions = const [];
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final hits = await _discovery.searchPlaces(query);
      if (!mounted) return;
      setState(() {
        if (target == 'origin') _originSuggestions = hits;
        if (target == 'dest') _destSuggestions = hits;
        if (target == 'stop') _addStopSuggestions = hits;
      });
    });
  }

  Future<void> _applyPreset({
    required RoutePlace origin,
    required RoutePlace dest,
    required String routeName,
  }) async {
    setState(() {
      _selectedOrigin = origin;
      _selectedDest = dest;
      _originCtrl.text = origin.name;
      _destCtrl.text = dest.name;
      _routeNameCtrl.text = routeName;
      _originSuggestions = const [];
      _destSuggestions = const [];
    });
    await _autoDetectRoute();
  }

  Future<void> _autoDetectRoute() async {
    setState(() {
      _discovering = true;
      _errorText = null;
      _statusMessage = 'Finding highway path & intermediate cities...';
    });

    try {
      // Resolve text inputs if user typed without clicking dropdown
      _selectedOrigin ??=
          (await _discovery.searchPlaces(_originCtrl.text)).firstOrNull;
      _selectedDest ??=
          (await _discovery.searchPlaces(_destCtrl.text)).firstOrNull;

      if (_selectedOrigin == null || _selectedDest == null) {
        setState(() {
          _discovering = false;
          _statusMessage = null;
          _errorText =
              'Please select valid Origin & Destination cities first.';
        });
        return;
      }

      if (_routeNameCtrl.text.trim().isEmpty) {
        _routeNameCtrl.text =
            '${_selectedOrigin!.name} - ${_selectedDest!.name} Express';
      }

      final discovered = await _discovery.discoverRoute(
        origin: _selectedOrigin!,
        destination: _selectedDest!,
      );

      if (!mounted) return;
      setState(() {
        _polyline = discovered.polylinePoints;
        _stops = List<RouteStop>.from(discovered.stops);
        _totalDistanceKm = discovered.totalDistanceKm;
        _estimatedDurationMinutes = discovered.estimatedDurationMinutes;
        _discovering = false;
        _statusMessage =
            'Auto-detected ${_stops.length} stops across ${_totalDistanceKm.toStringAsFixed(0)} km!';
      });

      _fitMapToRoute();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _discovering = false;
        _statusMessage = null;
        _errorText = 'Could not auto-detect highway route: $e';
      });
    }
  }

  void _fitMapToRoute() {
    if (_polyline.isEmpty && _stops.isEmpty) return;
    final pts = _polyline.isNotEmpty
        ? _polyline
        : _stops.map((s) => LatLng(s.latitude, s.longitude)).toList();
    if (pts.length == 1) {
      _mapController.move(pts.first, 11);
      return;
    }
    try {
      final bounds = LatLngBounds.fromPoints(pts);
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(36)),
      );
    } catch (_) {}
  }

  Future<void> _onMapTap(LatLng latLng) async {
    if (_addingPin) return;
    setState(() {
      _addingPin = true;
      _errorText = null;
    });
    final place = await _discovery.reversePlace(latLng.latitude, latLng.longitude);
    if (!mounted) return;
    final stopName = place?.name ??
        'Stop @ ${latLng.latitude.toStringAsFixed(3)}, ${latLng.longitude.toStringAsFixed(3)}';
    _insertCustomStop(
      RoutePlace(
        name: stopName,
        subtitle: place?.subtitle ?? '',
        latitude: latLng.latitude,
        longitude: latLng.longitude,
      ),
    );
    setState(() {
      _addingPin = false;
      _statusMessage = 'Added custom stop "$stopName" from map!';
    });
  }

  void _insertCustomStop(RoutePlace place) {
    final cumKm = RouteDiscoveryService.cumulativeKmAlong(_polyline);
    var insertIdx = _stops.length > 1 ? _stops.length - 1 : _stops.length;

    if (_polyline.length >= 2 && _stops.length >= 2) {
      final proj = RouteDiscoveryService.projectOntoPolyline(
        _polyline,
        cumKm,
        place.latitude,
        place.longitude,
      );
      for (var i = 1; i < _stops.length; i++) {
        final stopDist = _stops[i].distanceFromOriginKm ??
            RouteDiscoveryService.projectOntoPolyline(
              _polyline,
              cumKm,
              _stops[i].latitude,
              _stops[i].longitude,
            ).alongKm;
        if (proj.alongKm <= stopDist) {
          insertIdx = i;
          break;
        }
      }
    }

    final newStop = RouteStop(
      id: 'CUSTOM',
      name: place.name,
      nameGuj: place.nameGuj ?? place.name,
      latitude: place.latitude,
      longitude: place.longitude,
      orderIndex: insertIdx,
      isBoardingPoint: true,
      isDropPoint: insertIdx > 0,
    );

    final updated = List<RouteStop>.from(_stops)..insert(insertIdx, newStop);
    _recalculateStops(updated);
  }

  void _recalculateStops(List<RouteStop> updated) {
    setState(() {
      _stops = RouteDiscoveryService.recalculateStopTimings(
        updated,
        polyline: _polyline,
        totalDistanceKm: _totalDistanceKm,
        totalDurationMinutes: _estimatedDurationMinutes,
      );
      _addStopSuggestions = const [];
      _addStopCtrl.clear();
    });
  }

  void _adjustDuration(int deltaMinutes) {
    final next = (_estimatedDurationMinutes + deltaMinutes).clamp(15, 2880);
    setState(() {
      _estimatedDurationMinutes = next;
      _stops = RouteDiscoveryService.recalculateStopTimings(
        _stops,
        polyline: _polyline,
        totalDistanceKm: _totalDistanceKm,
        totalDurationMinutes: _estimatedDurationMinutes,
      );
    });
  }

  String _formatClockOffset(int offsetMinutes) {
    final totalMin =
        (_previewDeparture.hour * 60 + _previewDeparture.minute + offsetMinutes) %
            (24 * 60);
    final h24 = totalMin ~/ 60;
    final m = totalMin % 60;
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final period = h24 >= 12 ? 'PM' : 'AM';
    final dayPlus =
        (_previewDeparture.hour * 60 + _previewDeparture.minute + offsetMinutes) >=
                24 * 60
            ? ' (+1d)'
            : '';
    return '$h12:${m.toString().padLeft(2, '0')} $period$dayPlus';
  }

  List<Map<String, double>> _compactPolylineForStorage() {
    if (_polyline.isEmpty) return const [];
    const maxPts = 100;
    if (_polyline.length <= maxPts) {
      return _polyline
          .map((p) => {'lat': p.latitude, 'lng': p.longitude})
          .toList();
    }
    final step = (_polyline.length - 1) / (maxPts - 1);
    return List<Map<String, double>>.generate(maxPts, (i) {
      final pt = _polyline[(i * step).round().clamp(0, _polyline.length - 1)];
      return {'lat': pt.latitude, 'lng': pt.longitude};
    });
  }

  Future<void> _saveRoute() async {
    final name = _routeNameCtrl.text.trim();
    if (name.isEmpty || _stops.length < 2) {
      setState(() {
        _errorText =
            'Please auto-detect or add at least Origin and Destination stops.';
      });
      return;
    }
    if (!_stops.any((s) => s.isBoardingPoint) ||
        !_stops.any((s) => s.isDropPoint)) {
      setState(() {
        _errorText =
            'At least one Boarding point and one Drop point must be enabled.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      final id = widget.initialRoute?.id ??
          'RT_${DateTime.now().millisecondsSinceEpoch % 100000}';
      final route = BusRoute(
        id: id,
        tenantId: widget.tenantId,
        name: name,
        origin: _stops.first.name,
        destination: _stops.last.name,
        stops: _stops,
        totalDistanceKm:
            _totalDistanceKm > 0 ? _totalDistanceKm : null,
        estimatedDurationMinutes: _estimatedDurationMinutes > 0
            ? _estimatedDurationMinutes
            : null,
        polylinePoints: _compactPolylineForStorage(),
      );
      await FirestoreService.instance.saveRoute(route);
      if (mounted) Navigator.of(context).pop(route);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = 'Failed to save route: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isWide = size.width >= 820;

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isWide ? 28 : 10,
        vertical: isWide ? 24 : 16,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 1120,
          maxHeight: size.height * 0.92,
        ),
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 440, child: _buildLeftPanel()),
                        VerticalDivider(width: 1, color: Colors.grey.shade200),
                        Expanded(child: _buildMapPanel()),
                      ],
                    )
                  : SingleChildScrollView(
                      child: Column(
                        children: [
                          SizedBox(height: 280, child: _buildMapPanel()),
                          _buildLeftPanel(shrinkWrap: true),
                        ],
                      ),
                    ),
            ),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: widget.themeColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Row(
        children: [
          const Icon(Icons.alt_route_rounded, color: Colors.white),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.initialRoute != null
                      ? 'Edit Bus Route & Stops'
                      : 'Dynamic Bus Route & Stop Builder',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Search cities or tap map to auto-detect highway stops & arrival timings',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.88),
                    fontSize: 11.5,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftPanel({bool shrinkWrap = false}) {
    final content = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Quick Gujarat Presets
          const Text(
            'Quick Presets',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.black54,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _presetChip(
                'Surat → Dhari',
                const RoutePlace(
                    name: 'Surat',
                    subtitle: 'Gujarat, India',
                    latitude: 21.1702,
                    longitude: 72.8311),
                const RoutePlace(
                    name: 'Dhari',
                    subtitle: 'Amreli, Gujarat',
                    latitude: 21.3281,
                    longitude: 71.0262),
                'Surat - Dhari (Saurashtra) Express',
              ),
              _presetChip(
                'Surat → Rajkot',
                const RoutePlace(
                    name: 'Surat',
                    subtitle: 'Gujarat, India',
                    latitude: 21.1702,
                    longitude: 72.8311),
                const RoutePlace(
                    name: 'Rajkot',
                    subtitle: 'Gujarat, India',
                    latitude: 22.3039,
                    longitude: 70.8022),
                'Surat - Rajkot Express',
              ),
              _presetChip(
                'Surat → Ahmedabad',
                const RoutePlace(
                    name: 'Surat',
                    subtitle: 'Gujarat, India',
                    latitude: 21.1702,
                    longitude: 72.8311),
                const RoutePlace(
                    name: 'Ahmedabad',
                    subtitle: 'Gujarat, India',
                    latitude: 23.0225,
                    longitude: 72.5714),
                'Surat - Ahmedabad Highway',
              ),
            ],
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _routeNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Route Name (e.g. Surat - Dhari Express)',
              prefixIcon: Icon(Icons.label_outline, size: 18),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),

          _buildPlaceSearchField(
            controller: _originCtrl,
            label: 'Origin City (જ્યાંથી બસ ઉપડે)',
            icon: Icons.trip_origin,
            iconColor: Colors.green,
            suggestions: _originSuggestions,
            onChanged: (v) {
              _selectedOrigin = null;
              _onQueryChanged(v, 'origin');
            },
            onSelected: (place) {
              setState(() {
                _selectedOrigin = place;
                _originCtrl.text = place.name;
                _originSuggestions = const [];
              });
            },
          ),
          const SizedBox(height: 10),

          _buildPlaceSearchField(
            controller: _destCtrl,
            label: 'Destination City (જ્યાં બસ પહોંચે)',
            icon: Icons.flag_rounded,
            iconColor: Colors.redAccent,
            suggestions: _destSuggestions,
            onChanged: (v) {
              _selectedDest = null;
              _onQueryChanged(v, 'dest');
            },
            onSelected: (place) {
              setState(() {
                _selectedDest = place;
                _destCtrl.text = place.name;
                _destSuggestions = const [];
              });
            },
          ),
          const SizedBox(height: 12),

          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.themeColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _discovering ? null : _autoDetectRoute,
              icon: _discovering
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.auto_awesome, size: 18),
              label: Text(
                _discovering
                    ? 'Auto-Detecting Highway & Stops...'
                    : 'Auto-Detect Route & Highway Stops',
              ),
            ),
          ),

          if (_errorText != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Text(_errorText!,
                  style: TextStyle(color: Colors.red.shade800, fontSize: 12)),
            ),
          ],
          if (_statusMessage != null) ...[
            const SizedBox(height: 8),
            Text(_statusMessage!,
                style: TextStyle(
                    color: Colors.green.shade700,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
          ],

          if (_stops.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildSummaryStrip(),
            const SizedBox(height: 10),
            _buildPlaceSearchField(
              controller: _addStopCtrl,
              label: 'Add Pickup/Drop Stop manually (or tap Map)',
              icon: Icons.add_location_alt_outlined,
              iconColor: widget.themeColor,
              suggestions: _addStopSuggestions,
              onChanged: (v) => _onQueryChanged(v, 'stop'),
              onSelected: (place) {
                _insertCustomStop(place);
                setState(() {
                  _statusMessage = 'Added stop "${place.name}"';
                });
              },
            ),
            const SizedBox(height: 12),
            Text(
              'Route Stops Timeline (${_stops.length} stops)',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Toggle Boarding (ઉપડે/બેસાડે) or Drop (ઉભી રહે/ઉતારે) for each stop.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 11.5),
            ),
            const SizedBox(height: 8),
            ...List.generate(_stops.length, (i) => _buildStopCard(i)),
          ],
        ],
      ),
    );

    if (shrinkWrap) return content;
    return SingleChildScrollView(child: content);
  }

  Widget _presetChip(
    String label,
    RoutePlace origin,
    RoutePlace dest,
    String routeName,
  ) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      avatar: Icon(Icons.route, size: 14, color: widget.themeColor),
      visualDensity: VisualDensity.compact,
      onPressed: _discovering
          ? null
          : () => _applyPreset(origin: origin, dest: dest, routeName: routeName),
    );
  }

  Widget _buildPlaceSearchField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required Color iconColor,
    required List<RoutePlace> suggestions,
    required ValueChanged<String> onChanged,
    required ValueChanged<RoutePlace> onSelected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          onChanged: onChanged,
          decoration: InputDecoration(
            labelText: label,
            isDense: true,
            prefixIcon: Icon(icon, size: 18, color: iconColor),
            suffixIcon: controller.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 16),
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  )
                : null,
          ),
        ),
        if (suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 165),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade300),
              boxShadow: const [
                BoxShadow(color: Colors.black12, blurRadius: 6)
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: suggestions.length,
              separatorBuilder: (_, __) =>
                  Divider(height: 1, color: Colors.grey.shade100),
              itemBuilder: (_, idx) {
                final place = suggestions[idx];
                return ListTile(
                  dense: true,
                  leading: Icon(Icons.place_outlined,
                      size: 18, color: widget.themeColor),
                  title: Text(place.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 13)),
                  subtitle: place.subtitle.isNotEmpty
                      ? Text(place.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11))
                      : null,
                  onTap: () => onSelected(place),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildSummaryStrip() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.themeColor.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: widget.themeColor.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.straighten, size: 16, color: widget.themeColor),
                  const SizedBox(width: 4),
                  Text(
                    '${_totalDistanceKm.toStringAsFixed(0)} km',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.schedule, size: 16, color: widget.themeColor),
                  const SizedBox(width: 4),
                  Text(
                    RouteDiscoveryService.formatDuration(
                        _estimatedDurationMinutes),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                    tooltip: '-15 mins',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _adjustDuration(-15),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    tooltip: '+15 mins',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _adjustDuration(15),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Sample Departure Preview:',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
                icon: const Icon(Icons.access_time, size: 14),
                label: Text(_formatClockOffset(0),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _previewDeparture,
                  );
                  if (picked != null) {
                    setState(() => _previewDeparture = picked);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStopCard(int index) {
    final stop = _stops[index];
    final mins = stop.estimatedMinutesFromOrigin ?? 0;
    final km = stop.distanceFromOriginKm ?? 0;
    final isFirst = index == 0;
    final isLast = index == _stops.length - 1;
    final dotColor = stop.isBoardingPoint && !stop.isDropPoint
        ? Colors.green
        : (!stop.isBoardingPoint && stop.isDropPoint
            ? Colors.red
            : Colors.orange.shade700);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: dotColor,
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stop.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13.5),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${_formatClockOffset(mins)}  •  +${RouteDiscoveryService.formatDuration(mins)}  •  ${km.toStringAsFixed(0)} km',
                        style: TextStyle(
                            fontSize: 11, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
                if (!isFirst)
                  IconButton(
                    icon: const Icon(Icons.arrow_upward, size: 16),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Move up',
                    onPressed: () {
                      final copy = List<RouteStop>.from(_stops);
                      final item = copy.removeAt(index);
                      copy.insert(index - 1, item);
                      _recalculateStops(copy);
                    },
                  ),
                if (!isLast)
                  IconButton(
                    icon: const Icon(Icons.arrow_downward, size: 16),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Move down',
                    onPressed: () {
                      final copy = List<RouteStop>.from(_stops);
                      final item = copy.removeAt(index);
                      copy.insert(index + 1, item);
                      _recalculateStops(copy);
                    },
                  ),
                if (_stops.length > 2)
                  IconButton(
                    icon: const Icon(Icons.delete_outline,
                        size: 17, color: Colors.redAccent),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Remove stop',
                    onPressed: () {
                      final copy = List<RouteStop>.from(_stops)..removeAt(index);
                      _recalculateStops(copy);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                FilterChip(
                  label: const Text('Boarding (ઉપડે)',
                      style: TextStyle(fontSize: 11)),
                  selected: stop.isBoardingPoint,
                  selectedColor: Colors.green.shade100,
                  visualDensity: VisualDensity.compact,
                  onSelected: (val) {
                    final copy = List<RouteStop>.from(_stops);
                    copy[index] = stop.copyWith(isBoardingPoint: val);
                    setState(() => _stops = copy);
                  },
                ),
                FilterChip(
                  label: const Text('Drop / Halt (ઉભી રહે)',
                      style: TextStyle(fontSize: 11)),
                  selected: stop.isDropPoint,
                  selectedColor: Colors.orange.shade100,
                  visualDensity: VisualDensity.compact,
                  onSelected: (val) {
                    final copy = List<RouteStop>.from(_stops);
                    copy[index] = stop.copyWith(isDropPoint: val);
                    setState(() => _stops = copy);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapPanel() {
    final center = _stops.isNotEmpty
        ? LatLng(_stops.first.latitude, _stops.first.longitude)
        : const LatLng(21.75, 71.9);

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: center,
            initialZoom: 7.4,
            onTap: (_, latLng) => _onMapTap(latLng),
          ),
          children: [
            if (kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST'))
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.busservice.app',
              ),
            if (_polyline.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: _polyline,
                    strokeWidth: 4.5,
                    color: widget.themeColor,
                  ),
                ],
              ),
            MarkerLayer(
              markers: _stops.asMap().entries.map((entry) {
                final idx = entry.key;
                final s = entry.value;
                final color = s.isBoardingPoint && !s.isDropPoint
                    ? Colors.green.shade700
                    : (!s.isBoardingPoint && s.isDropPoint
                        ? Colors.red.shade700
                        : Colors.orange.shade700);
                return Marker(
                  point: LatLng(s.latitude, s.longitude),
                  width: 110,
                  height: 54,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 3)
                          ],
                        ),
                        child: Text(
                          '${idx + 1}. ${s.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: Align(
            alignment: Alignment.topLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.94),
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [
                  BoxShadow(color: Colors.black12, blurRadius: 6)
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _addingPin ? Icons.hourglass_top : Icons.touch_app,
                    size: 15,
                    color: widget.themeColor,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _addingPin
                          ? 'Detecting tapped place...'
                          : 'Tap anywhere on map to add a pickup or halt stop',
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 10),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.themeColor,
              foregroundColor: Colors.white,
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _saving ? null : _saveRoute,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.save_outlined, size: 18),
            label: Text(_saving ? 'Saving Route...' : 'Save Route'),
          ),
        ],
      ),
    );
  }
}
