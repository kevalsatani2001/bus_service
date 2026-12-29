import 'dart:async';
import 'dart:io' show Platform;
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/route_stop.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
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
  final _viaCtrl = TextEditingController();
  final _addStopCtrl = TextEditingController();
  final _stopFilterCtrl = TextEditingController();

  RoutePlace? _selectedOrigin;
  RoutePlace? _selectedDest;
  List<RoutePlace> _viaStops = [];

  List<RoutePlace> _originSuggestions = const [];
  List<RoutePlace> _destSuggestions = const [];
  List<RoutePlace> _viaSuggestions = const [];
  List<RoutePlace> _addStopSuggestions = const [];

  final Map<String, Timer?> _targetDebounces = {};
  final Map<String, int> _targetSeq = {};
  final Set<String> _searchingTargets = {};
  final Set<String> _emptySearchTargets = {};

  bool _discovering = false;
  bool _addingPin = false;
  bool _saving = false;
  bool _isFullScreenMap = false;
  String? _statusMessage;
  String? _errorText;

  List<DiscoveredRoute> _routeOptions = const [];
  int _selectedOptionIndex = 0;
  bool _showAllVillages = true;
  bool _mapTapAddsVia = false;
  String _stopFilterQuery = '';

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
    for (final t in _targetDebounces.values) {
      t?.cancel();
    }
    _routeNameCtrl.dispose();
    _originCtrl.dispose();
    _destCtrl.dispose();
    _viaCtrl.dispose();
    _addStopCtrl.dispose();
    _stopFilterCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query, String target) {
    _targetDebounces[target]?.cancel();
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      _targetSeq[target] = (_targetSeq[target] ?? 0) + 1;
      setState(() {
        _searchingTargets.remove(target);
        _emptySearchTargets.remove(target);
        if (target == 'origin') _originSuggestions = const [];
        if (target == 'dest') _destSuggestions = const [];
        if (target == 'via') _viaSuggestions = const [];
        if (target == 'stop') _addStopSuggestions = const [];
      });
      return;
    }

    final seq = (_targetSeq[target] ?? 0) + 1;
    _targetSeq[target] = seq;
    setState(() {
      _searchingTargets.add(target);
      _emptySearchTargets.remove(target);
    });

    _targetDebounces[target] = Timer(const Duration(milliseconds: 180), () async {
      final hits = await _discovery.searchPlaces(trimmed);
      if (!mounted || _targetSeq[target] != seq) return;
      setState(() {
        _searchingTargets.remove(target);
        if (hits.isEmpty) {
          _emptySearchTargets.add(target);
        } else {
          _emptySearchTargets.remove(target);
        }
        if (target == 'origin') _originSuggestions = hits;
        if (target == 'dest') _destSuggestions = hits;
        if (target == 'via') _viaSuggestions = hits;
        if (target == 'stop') _addStopSuggestions = hits;
      });
    });
  }

  Future<void> _submitPlaceQuery(
    String query,
    String target,
    List<RoutePlace> currentSuggestions,
    ValueChanged<RoutePlace> onSelected,
  ) async {
    if (currentSuggestions.isNotEmpty) {
      onSelected(currentSuggestions.first);
      return;
    }
    final trimmed = query.trim();
    if (trimmed.length < 2) return;
    setState(() => _searchingTargets.add(target));
    final hits = await _discovery.searchPlaces(trimmed);
    if (!mounted) return;
    setState(() => _searchingTargets.remove(target));
    if (hits.isNotEmpty) {
      onSelected(hits.first);
    } else {
      setState(() => _emptySearchTargets.add(target));
    }
  }

  Future<void> _applyPreset({
    required RoutePlace origin,
    required RoutePlace dest,
    required String routeName,
    List<RoutePlace> viaStops = const [],
  }) async {
    setState(() {
      _selectedOrigin = origin;
      _selectedDest = dest;
      _viaStops = List<RoutePlace>.from(viaStops);
      _originCtrl.text = origin.name;
      _destCtrl.text = dest.name;
      _viaCtrl.clear();
      _routeNameCtrl.text = routeName;
      _originSuggestions = const [];
      _destSuggestions = const [];
      _viaSuggestions = const [];
    });
    await _autoDetectRoute();
  }

  void _selectRouteOption(int idx) {
    if (idx < 0 || idx >= _routeOptions.length) return;
    final opt = _routeOptions[idx];
    final chosenStops = (_showAllVillages || opt.majorStops.isEmpty)
        ? opt.stops
        : opt.majorStops;
    setState(() {
      _selectedOptionIndex = idx;
      _polyline = opt.polylinePoints;
      _stops = List<RouteStop>.from(chosenStops);
      _totalDistanceKm = opt.totalDistanceKm;
      _estimatedDurationMinutes = opt.estimatedDurationMinutes;
      _statusMessage = context.l10n.stopsCorridorKm(
        _stops.length,
        opt.corridorSummary,
        _totalDistanceKm.toStringAsFixed(0),
      );
    });
    _fitMapToRoute();
  }

  Future<void> _autoDetectRoute() async {
    final l10n = context.l10n;
    setState(() {
      _discovering = true;
      _errorText = null;
      _statusMessage = _viaStops.isEmpty
          ? l10n.findingHighwayStopsMsg
          : l10n.routingViaMsg(_viaStops.map((v) => v.name).join(' → '));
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
          _errorText = l10n.selectValidCitiesError;
        });
        return;
      }

      if (_routeNameCtrl.text.trim().isEmpty) {
        final viaTag = _viaStops.isNotEmpty
            ? ' (Via ${_viaStops.first.name})'
            : '';
        _routeNameCtrl.text =
            '${_selectedOrigin!.name} - ${_selectedDest!.name}$viaTag';
      }

      final options = await _discovery.discoverRouteOptions(
        origin: _selectedOrigin!,
        destination: _selectedDest!,
        viaStops: _viaStops,
      );

      if (!mounted) return;
      setState(() {
        _routeOptions = options;
        _discovering = false;
      });
      _selectRouteOption(0);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _discovering = false;
        _statusMessage = null;
        _errorText = l10n.couldNotDetectHighwayError(e);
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
    final picked = RoutePlace(
      name: stopName,
      subtitle: place?.subtitle ?? '',
      latitude: latLng.latitude,
      longitude: latLng.longitude,
    );

    if (_mapTapAddsVia) {
      setState(() {
        _viaStops = [..._viaStops, picked];
        _addingPin = false;
      });
      if (_selectedOrigin != null && _selectedDest != null) {
        await _autoDetectRoute();
      }
      return;
    }

    _insertCustomStop(picked);
    setState(() {
      _addingPin = false;
      _statusMessage = context.l10n.addedCustomStopMapSnack(stopName);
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
    final l10n = context.l10n;
    final name = _routeNameCtrl.text.trim();
    if (name.isEmpty || _stops.length < 2) {
      setState(() {
        _errorText = l10n.addOriginDestStopsError;
      });
      return;
    }
    if (!_stops.any((s) => s.isBoardingPoint) ||
        !_stops.any((s) => s.isDropPoint)) {
      setState(() {
        _errorText = l10n.needBoardingAndDropError;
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
        _errorText = l10n.failedSaveRouteError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isWide = size.width >= 820;
    final border = AppDesign.borderOf(context);

    return Scaffold(
      backgroundColor: AppDesign.canvasOf(context),
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: _isFullScreenMap
                ? _buildMapPanel()
                : (isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 440,
                            child: _buildScrollableControlsAndStops(),
                          ),
                          VerticalDivider(width: 1, color: border),
                          Expanded(child: _buildMapPanel()),
                        ],
                      )
                    : _buildScrollableControlsAndStops(
                        headerMap: SizedBox(
                          height: 280,
                          child: _buildMapPanel(),
                        ),
                      )),
          ),
          _buildFooter(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final isWide = MediaQuery.sizeOf(context).width >= 720;
    return Container(
      decoration: AppDesign.obsidianHeroDecoration(
        accent: widget.themeColor,
        borderRadius: BorderRadius.zero,
      ),
      child: Stack(
        children: [
          Positioned(
            right: -28,
            top: -28,
            child: AppDesign.ambientOrb(
              color: widget.themeColor,
              size: 165,
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                isWide ? 24 : 14,
                12,
                isWide ? 24 : 14,
                16,
              ),
              child: Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _saving ? null : () => Navigator.of(context).pop(),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  AppDesign.glowingIconBox(
                    icon: Icons.alt_route_rounded,
                    color: widget.themeColor,
                    size: 44,
                    iconSize: 22,
                    radius: 14,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.initialRoute != null
                              ? context.l10n.editBusRouteStopsTitle
                              : context.l10n.dynamicRouteBuilderTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          context.l10n.routeBuilderSubtitle,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScrollableControlsAndStops({Widget? headerMap}) {
    final l10n = context.l10n;
    final filteredStops =
        _stops.isNotEmpty ? _filteredStopEntries() : const <(int, RouteStop)>[];

    return CustomScrollView(
      slivers: [
        if (headerMap != null) SliverToBoxAdapter(child: headerMap),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          // Quick Gujarat Presets
          Text(
            l10n.quickPresetsLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppDesign.inkMutedOf(context),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _presetChip(
                'Surat → Babra (Via Limbdi, Dhasa)',
                const RoutePlace(
                    name: 'Surat',
                    subtitle: 'Gujarat, India',
                    latitude: 21.1702,
                    longitude: 72.8311),
                const RoutePlace(
                    name: 'Babra',
                    subtitle: 'Amreli, Gujarat',
                    latitude: 21.8458,
                    longitude: 71.3054),
                'Surat - Babra (Via Limbdi, Dhasa)',
                viaStops: const [
                  RoutePlace(name: 'Limbdi', subtitle: 'Surendranagar', latitude: 22.5651, longitude: 71.8108),
                  RoutePlace(name: 'Dhasa', subtitle: 'Botad', latitude: 21.8049, longitude: 71.5159),
                  RoutePlace(name: 'Chavand', subtitle: 'Amreli', latitude: 21.8081, longitude: 71.3978),
                ],
              ),
              _presetChip(
                'Surat → Babra (Via Ranpur, Jasdan)',
                const RoutePlace(
                    name: 'Surat',
                    subtitle: 'Gujarat, India',
                    latitude: 21.1702,
                    longitude: 72.8311),
                const RoutePlace(
                    name: 'Babra',
                    subtitle: 'Amreli, Gujarat',
                    latitude: 21.8458,
                    longitude: 71.3054),
                'Surat - Babra (Via Ranpur, Jasdan)',
                viaStops: const [
                  RoutePlace(name: 'Ranpur', subtitle: 'Botad', latitude: 22.3516, longitude: 71.7118),
                  RoutePlace(name: 'Paliyad', subtitle: 'Botad', latitude: 22.2576, longitude: 71.5602),
                  RoutePlace(name: 'Vinchhiya', subtitle: 'Rajkot', latitude: 22.2103, longitude: 71.3797),
                  RoutePlace(name: 'Jasdan', subtitle: 'Rajkot', latitude: 22.0371, longitude: 71.2079),
                  RoutePlace(name: 'Atkot', subtitle: 'Rajkot', latitude: 22.0103, longitude: 71.1485),
                  RoutePlace(name: 'Kotda Pitha', subtitle: 'Amreli', latitude: 21.9564, longitude: 71.2040),
                  RoutePlace(name: 'Untvad', subtitle: 'Amreli', latitude: 21.9202, longitude: 71.2222),
                ],
              ),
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
            ],
          ),
          const SizedBox(height: 12),

          TextField(
            controller: _routeNameCtrl,
            decoration: InputDecoration(
              labelText: l10n.routeNameHintLabel,
              prefixIcon: const Icon(Icons.label_outline, size: 18),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),

          _buildPlaceSearchField(
            target: 'origin',
            controller: _originCtrl,
            label: l10n.originCityLabel,
            icon: Icons.trip_origin,
            iconColor: Colors.green,
            isConfirmed: _selectedOrigin != null,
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
                _emptySearchTargets.remove('origin');
              });
            },
          ),
          const SizedBox(height: 10),

          _buildPlaceSearchField(
            target: 'dest',
            controller: _destCtrl,
            label: l10n.destinationCityLabel,
            icon: Icons.flag_rounded,
            iconColor: Colors.redAccent,
            isConfirmed: _selectedDest != null,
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
                _emptySearchTargets.remove('dest');
              });
            },
          ),
          const SizedBox(height: 10),

          _buildViaSection(),
          const SizedBox(height: 12),

          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.themeColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: widget.themeColor.withValues(alpha: 0.78),
                disabledForegroundColor: Colors.white,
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
                    ? l10n.findingHighwayAllStops
                    : (_viaStops.isEmpty
                        ? l10n.findRouteOptionsAllStops
                        : l10n.routingViaNPoints(_viaStops.length)),
              ),
            ),
          ),

          if (_routeOptions.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildRouteOptionsSection(),
          ],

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
            if (_routeOptions.isNotEmpty) _buildStopDetailToggle(),
            _buildPlaceSearchField(
              target: 'stop',
              controller: _addStopCtrl,
              label: l10n.addCustomStopManualLabel,
              icon: Icons.add_location_alt_outlined,
              iconColor: widget.themeColor,
              suggestions: _addStopSuggestions,
              onChanged: (v) => _onQueryChanged(v, 'stop'),
              onSelected: (place) {
                _emptySearchTargets.remove('stop');
                _insertCustomStop(place);
                setState(() {
                  _statusMessage = l10n.addedStopSnack(place.name);
                });
              },
            ),
            const SizedBox(height: 12),
            if (widget.initialRoute != null && _routeOptions.isEmpty) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.auto_fix_high,
                        size: 16, color: Colors.amber.shade900),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.cleanRedetectHint,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                    TextButton(
                      onPressed: _discovering ? null : _autoDetectRoute,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        l10n.cleanRedetectBtn,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.routeStopsTimelineTitle(_stops.length),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              l10n.toggleBoardingDropHint,
              style: TextStyle(
                color: AppDesign.inkMutedOf(context),
                fontSize: 11.5,
              ),
            ),
            if (_stops.length > 10) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _stopFilterCtrl,
                onChanged: (v) => setState(() => _stopFilterQuery = v.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: l10n.filterStopsHint,
                  prefixIcon: const Icon(Icons.search, size: 17),
                  isDense: true,
                  suffixIcon: _stopFilterQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () {
                            _stopFilterCtrl.clear();
                            setState(() => _stopFilterQuery = '');
                          },
                        )
                      : null,
                ),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ],
      ),
    ),
        ),
        if (_stops.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            sliver: SliverList.builder(
              itemCount: filteredStops.length,
              itemBuilder: (context, idx) =>
                  _buildStopCard(filteredStops[idx].$1),
            ),
          ),
      ],
    );
  }

  Widget _presetChip(
    String label,
    RoutePlace origin,
    RoutePlace dest,
    String routeName, {
    List<RoutePlace> viaStops = const [],
  }) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      avatar: Icon(Icons.route, size: 14, color: widget.themeColor),
      visualDensity: VisualDensity.compact,
      onPressed: _discovering
          ? null
          : () => _applyPreset(
                origin: origin,
                dest: dest,
                routeName: routeName,
                viaStops: viaStops,
              ),
    );
  }

  List<(int, RouteStop)> _filteredStopEntries() {
    final indexed = _stops.asMap().entries.map((e) => (e.key, e.value));
    if (_stopFilterQuery.isEmpty) return indexed.toList();
    return indexed
        .where((e) =>
            e.$2.name.toLowerCase().contains(_stopFilterQuery) ||
            e.$2.nameGuj.toLowerCase().contains(_stopFilterQuery))
        .toList();
  }

  Widget _buildViaSection() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.purple.shade50.withOpacity(0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purple.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.turn_right, size: 16, color: Colors.deepPurple),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.l10n.viaPointsCorridorLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.deepPurple,
                  ),
                ),
              ),
              if (_viaStops.isNotEmpty)
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () {
                    setState(() => _viaStops = []);
                    if (_selectedOrigin != null && _selectedDest != null) {
                      _autoDetectRoute();
                    }
                  },
                  child: Text(
                    context.l10n.clearBtn,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          _buildPlaceSearchField(
            target: 'via',
            controller: _viaCtrl,
            label: context.l10n.addViaCityHint,
            icon: Icons.alt_route,
            iconColor: Colors.deepPurple,
            suggestions: _viaSuggestions,
            onChanged: (v) => _onQueryChanged(v, 'via'),
            onSelected: (place) {
              setState(() {
                _viaStops = [..._viaStops, place];
                _viaCtrl.clear();
                _viaSuggestions = const [];
                _emptySearchTargets.remove('via');
              });
              if (_selectedOrigin != null &&
                  _selectedDest != null &&
                  (_routeOptions.isNotEmpty || _stops.isNotEmpty)) {
                _autoDetectRoute();
              }
            },
          ),
          if (_viaStops.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _viaStops.asMap().entries.map((entry) {
                final i = entry.key;
                final v = entry.value;
                return InputChip(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: Colors.white,
                  avatar: CircleAvatar(
                    radius: 10,
                    backgroundColor: Colors.deepPurple,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
                  label: Text(v.name, style: const TextStyle(fontSize: 11.5)),
                  onDeleted: () {
                    setState(() {
                      _viaStops = List<RoutePlace>.from(_viaStops)..removeAt(i);
                    });
                    if (_selectedOrigin != null &&
                        _selectedDest != null &&
                        (_routeOptions.isNotEmpty || _stops.isNotEmpty)) {
                      _autoDetectRoute();
                    }
                  },
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRouteOptionsSection() {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.highwayOptionsFound(_routeOptions.length),
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppDesign.inkOf(context)),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _routeOptions.asMap().entries.map((entry) {
            final idx = entry.key;
            final opt = entry.value;
            final selected = idx == _selectedOptionIndex;
            final accentFg = AppDesign.adaptiveAccent(context, widget.themeColor);
            return ChoiceChip(
              selected: selected,
              selectedColor: accentFg.withValues(alpha: 0.18),
              label: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.optionSummary(
                      idx + 1,
                      opt.totalDistanceKm.toStringAsFixed(0),
                      RouteDiscoveryService.formatDuration(
                        opt.estimatedDurationMinutes,
                      ),
                    ),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: selected ? accentFg : AppDesign.inkOf(context),
                    ),
                  ),
                  Text(
                    l10n.corridorStopsSummary(
                      opt.corridorSummary,
                      opt.stops.length,
                    ),
                    style: TextStyle(
                        fontSize: 10.5, color: AppDesign.inkMutedOf(context)),
                  ),
                ],
              ),
              onSelected: (_) => _selectRouteOption(idx),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildStopDetailToggle() {
    final l10n = context.l10n;
    final currentOpt = _selectedOptionIndex < _routeOptions.length
        ? _routeOptions[_selectedOptionIndex]
        : null;
    if (currentOpt == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            l10n.stopsDetailLabel,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          ChoiceChip(
            label: Text(
              l10n.allStopsChip(currentOpt.stops.length),
              style: const TextStyle(fontSize: 11.5),
            ),
            selected: _showAllVillages,
            visualDensity: VisualDensity.compact,
            onSelected: (_) {
              setState(() {
                _showAllVillages = true;
                _stops = List<RouteStop>.from(currentOpt.stops);
              });
            },
          ),
          if (currentOpt.majorStops.isNotEmpty)
            ChoiceChip(
              label: Text(
                l10n.majorTownsChip(currentOpt.majorStops.length),
                style: const TextStyle(fontSize: 11.5),
              ),
              selected: !_showAllVillages,
              visualDensity: VisualDensity.compact,
              onSelected: (_) {
                setState(() {
                  _showAllVillages = false;
                  _stops = List<RouteStop>.from(currentOpt.majorStops);
                });
              },
            ),
        ],
      ),
    );
  }

  Widget _buildPlaceSearchField({
    required String target,
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required Color iconColor,
    required List<RoutePlace> suggestions,
    required ValueChanged<String> onChanged,
    required ValueChanged<RoutePlace> onSelected,
    bool isConfirmed = false,
  }) {
    final isSearching = _searchingTargets.contains(target);
    final isEmpty = _emptySearchTargets.contains(target);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          onChanged: onChanged,
          onSubmitted: (v) => _submitPlaceQuery(v, target, suggestions, onSelected),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: label,
            isDense: true,
            prefixIcon: Icon(icon, size: 18, color: iconColor),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSearching)
                  const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (isConfirmed)
                  const Padding(
                    padding: EdgeInsets.only(right: 2),
                    child: Icon(Icons.check_circle, size: 16, color: Colors.green),
                  ),
                if (controller.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear, size: 16),
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  ),
              ],
            ),
          ),
        ),
        if (isEmpty && !isSearching && suggestions.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 6),
            child: Text(
              context.l10n.noExactMatchPlaceMsg(controller.text.trim()),
              style: TextStyle(
                fontSize: 11,
                color: AppDesign.adaptiveAccent(context, Colors.orange.shade800),
              ),
            ),
          ),
        if (suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 190),
            decoration: BoxDecoration(
              color: AppDesign.surfaceOf(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppDesign.borderOf(context)),
              boxShadow: const [
                BoxShadow(color: Colors.black12, blurRadius: 6)
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: suggestions.length,
              separatorBuilder: (_, __) =>
                  Divider(height: 1, color: AppDesign.borderOf(context)),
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
              Text(
                context.l10n.sampleDeparturePreview,
                style: TextStyle(
                  fontSize: 12,
                  color: AppDesign.inkMutedOf(context),
                ),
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

  Widget _stopTogglePill({
    required String label,
    required bool selected,
    required Color activeBg,
    required Color activeBorder,
    required Color activeFg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? activeBg : AppDesign.surfaceSubtleOf(context),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? activeBorder : AppDesign.borderOf(context),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check, size: 13, color: activeFg),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                color: selected ? activeFg : AppDesign.inkOf(context),
              ),
            ),
          ],
        ),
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
    final isDark = AppDesign.isDark(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppDesign.surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppDesign.borderOf(context)),
      ),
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
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          color: AppDesign.inkOf(context)),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${_formatClockOffset(mins)}  •  +${RouteDiscoveryService.formatDuration(mins)}  •  ${km.toStringAsFixed(0)} km',
                      style: TextStyle(
                          fontSize: 11, color: AppDesign.inkMutedOf(context)),
                    ),
                  ],
                ),
              ),
              if (!isFirst)
                IconButton(
                  icon: const Icon(Icons.arrow_upward, size: 16),
                  visualDensity: VisualDensity.compact,
                  tooltip: context.l10n.moveUpTooltip,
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
                  tooltip: context.l10n.moveDownTooltip,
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
                  tooltip: context.l10n.removeStopTooltip,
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
            runSpacing: 4,
            children: [
              _stopTogglePill(
                label: context.l10n.boardingToggleLabel,
                selected: stop.isBoardingPoint,
                activeBg: isDark
                    ? AppDesign.emerald.withValues(alpha: 0.22)
                    : Colors.green.shade100,
                activeBorder: isDark
                    ? AppDesign.emerald.withValues(alpha: 0.65)
                    : Colors.green.shade400,
                activeFg: isDark
                    ? const Color(0xFF6EE7B7)
                    : Colors.green.shade900,
                onTap: () {
                  final copy = List<RouteStop>.from(_stops);
                  copy[index] =
                      stop.copyWith(isBoardingPoint: !stop.isBoardingPoint);
                  setState(() => _stops = copy);
                },
              ),
              _stopTogglePill(
                label: context.l10n.dropHaltToggleLabel,
                selected: stop.isDropPoint,
                activeBg: isDark
                    ? AppDesign.amber.withValues(alpha: 0.22)
                    : Colors.orange.shade100,
                activeBorder: isDark
                    ? AppDesign.amber.withValues(alpha: 0.65)
                    : Colors.orange.shade400,
                activeFg: isDark
                    ? const Color(0xFFFCD34D)
                    : Colors.orange.shade900,
                onTap: () {
                  final copy = List<RouteStop>.from(_stops);
                  copy[index] = stop.copyWith(isDropPoint: !stop.isDropPoint);
                  setState(() => _stops = copy);
                },
              ),
            ],
          ),
        ],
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
              AppDesign.adaptiveMapTileLayer(
                context,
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
            if (_stops.isNotEmpty)
              CircleLayer(
                circles: [
                  for (var idx = 0; idx < _stops.length; idx++)
                    CircleMarker(
                      point: LatLng(
                        _stops[idx].latitude,
                        _stops[idx].longitude,
                      ),
                      radius: (idx == 0 || idx == _stops.length - 1) ? 7.0 : 4.5,
                      color: _stops[idx].isBoardingPoint &&
                              !_stops[idx].isDropPoint
                          ? Colors.green.shade700
                          : (!_stops[idx].isBoardingPoint &&
                                  _stops[idx].isDropPoint
                              ? Colors.red.shade700
                              : Colors.orange.shade700),
                      borderColor: Colors.white,
                      borderStrokeWidth: 1.8,
                    ),
                ],
              ),
            MarkerLayer(
              markers: [
                ...() {
                  // Only render text label badges on Origin, Destination & up to ~12 key stops
                  // so FlutterMap pan/zoom runs at 60 FPS even on 100+ stop routes.
                  final labelIndices = <int>{};
                  if (_stops.isNotEmpty) {
                    labelIndices.add(0);
                    labelIndices.add(_stops.length - 1);
                    final step = (_stops.length / 12).ceil().clamp(1, 50);
                    for (var i = 0; i < _stops.length; i += step) {
                      labelIndices.add(i);
                    }
                  }
                  return labelIndices.map((idx) {
                    final s = _stops[idx];
                    return Marker(
                      point: LatLng(s.latitude, s.longitude),
                      width: 112,
                      height: 30,
                      alignment: Alignment.topCenter,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppDesign.surfaceOf(context),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppDesign.borderOf(context)),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 3)
                          ],
                        ),
                        child: Text(
                          '${idx + 1}. ${s.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppDesign.inkOf(context)),
                        ),
                      ),
                    );
                  });
                }(),
                ..._viaStops.map((v) => Marker(
                      point: LatLng(v.latitude, v.longitude),
                      width: 96,
                      height: 46,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.deepPurple,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'VIA: ${v.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold),
                            ),
                          ),
                          const Icon(Icons.push_pin,
                              size: 16, color: Colors.deepPurple),
                        ],
                      ),
                    )),
              ],
            ),
          ],
        ),
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppDesign.surfaceOf(context).withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppDesign.borderOf(context)),
                  boxShadow: const [
                    BoxShadow(color: Colors.black12, blurRadius: 6)
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _addingPin
                          ? Icons.hourglass_top
                          : (_mapTapAddsVia ? Icons.turn_right : Icons.touch_app),
                      size: 15,
                      color: _mapTapAddsVia
                          ? AppDesign.adaptiveAccent(context, Colors.deepPurple)
                          : AppDesign.adaptiveAccent(context, widget.themeColor),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _addingPin
                            ? context.l10n.detectingTappedPlace
                            : (_mapTapAddsVia
                                ? context.l10n.tapMapAddVia
                                : context.l10n.tapMapAddStop),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppDesign.inkOf(context)),
                      ),
                    ),
                  ],
                ),
              ),
              ChoiceChip(
                label: Text(
                  _mapTapAddsVia
                      ? context.l10n.modePlusViaPoint
                      : context.l10n.modePlusStop,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                selected: _mapTapAddsVia,
                selectedColor: Colors.deepPurple.withValues(alpha: 0.22),
                backgroundColor: AppDesign.surfaceOf(context),
                visualDensity: VisualDensity.compact,
                onSelected: (v) => setState(() => _mapTapAddsVia = v),
              ),
            ],
          ),
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: FloatingActionButton.small(
            heroTag: 'route_builder_fullscreen_fab',
            tooltip: _isFullScreenMap
                ? context.l10n.exitFullscreenMapTooltip
                : context.l10n.fullscreenMapTooltip,
            backgroundColor: AppDesign.surfaceOf(context),
            foregroundColor: widget.themeColor,
            onPressed: () =>
                setState(() => _isFullScreenMap = !_isFullScreenMap),
            child: Icon(
              _isFullScreenMap
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    final l10n = context.l10n;
    final isWide = MediaQuery.sizeOf(context).width >= 720;
    final border = AppDesign.borderOf(context);
    final dark = AppDesign.isDark(context);

    return Container(
      decoration: BoxDecoration(
        color: AppDesign.surfaceOf(context),
        border: Border(top: BorderSide(color: border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.32 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(isWide ? 24 : 16, 12, isWide ? 24 : 16, 12),
          child: Row(
            children: [
              OutlinedButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppDesign.inkMutedOf(context),
                  side: BorderSide(color: border, width: 1.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                ),
                child: Text(
                  l10n.cancel,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppDesign.primaryButton(
                  label: _saving ? l10n.savingRouteBtn : l10n.saveRouteBtn,
                  color: widget.themeColor,
                  icon: Icons.save_outlined,
                  loading: _saving,
                  height: 48,
                  onPressed: _saving ? null : _saveRoute,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
