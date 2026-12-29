import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:latlong2/latlong.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/auto_translate_service.dart';
import 'package:bus_service/core/services/eta_service.dart';
import 'package:bus_service/core/theme/app_design.dart';

/// Real-time GPS Fleet Monitor for Bus Agencies.
/// Zero paid APIs: streams Driver GPS over Firebase Realtime Database (Spark free tier),
/// renders OpenStreetMap via flutter_map, and projects nearest/next stop locally via EtaService.
class LiveFleetTab extends StatefulWidget {
  final List<Trip> trips;
  final List<Bus> buses;
  final List<BusRoute> routes;
  final List<UserStaff> staff;
  final Color themeColor;
  final String? initialFocusedTripId;
  final VoidCallback? onRefresh;

  const LiveFleetTab({
    super.key,
    required this.trips,
    required this.buses,
    required this.routes,
    required this.staff,
    required this.themeColor,
    this.initialFocusedTripId,
    this.onRefresh,
  });

  @override
  State<LiveFleetTab> createState() => _LiveFleetTabState();
}

class _LiveTelemetry {
  final LatLng? position;
  final double speedKmh;
  final bool isGpsLost;
  final DateTime? lastUpdated;
  final TripStatus? status;
  final DateTime? departedAt;
  final DateTime? completedAt;
  final int? delayMinutes;

  const _LiveTelemetry({
    this.position,
    this.speedKmh = 0.0,
    this.isGpsLost = false,
    this.lastUpdated,
    this.status,
    this.departedAt,
    this.completedAt,
    this.delayMinutes,
  });
}

class _LiveFleetTabState extends State<LiveFleetTab> {
  final MapController _mapController = MapController();
  final Map<String, StreamSubscription<DatabaseEvent>> _subscriptions = {};
  final Set<String> _oneShotFetchedIds = {};
  final Map<String, _LiveTelemetry> _telemetryByTrip = {};
  Timer? _clockTick;

  String? _selectedTripId;
  String _filterMode = 'all'; // 'all', 'live', 'scheduled', 'completed'
  bool _delayedOnly = false;
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();
  bool _isFullScreenMap = false;

  bool get _isTesting =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    _selectedTripId = widget.initialFocusedTripId ??
        widget.trips.where((t) => t.status == TripStatus.live).firstOrNull?.id ??
        widget.trips.firstOrNull?.id;
    _syncStreams();
    if (!_isTesting) {
      _clockTick = Timer.periodic(const Duration(seconds: 10), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didUpdateWidget(covariant LiveFleetTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialFocusedTripId != null &&
        widget.initialFocusedTripId != oldWidget.initialFocusedTripId) {
      _selectedTripId = widget.initialFocusedTripId;
      _focusMapOnTrip(_selectedTripId!);
    }
    _syncStreams();
  }

  @override
  void dispose() {
    _clockTick?.cancel();
    _searchCtrl.dispose();
    for (final sub in _subscriptions.values) {
      sub.cancel();
    }
    _subscriptions.clear();
    super.dispose();
  }

  bool _shouldStreamLive(Trip t) {
    if (t.status == TripStatus.live) return true;
    if (t.status == TripStatus.completed) return false;
    final now = DateTime.now();
    final diffHours = t.effectiveDepartureTime().difference(now).inHours;
    return diffHours >= -2 && diffHours <= 4;
  }

  _LiveTelemetry? _parseTelemetry(Object? raw) {
    if (raw is! Map) return null;
    final data = Map<String, dynamic>.from(raw);
    LatLng? pos;
    DateTime? lastUpdated;
    double speed = (data['speed'] as num? ?? 0.0).toDouble();

    final rawLoc = data['currentLocation'];
    if (rawLoc is Map) {
      final loc = Map<String, dynamic>.from(rawLoc);
      final lat = (loc['latitude'] as num? ?? loc['lat'] as num?)?.toDouble();
      final lng = (loc['longitude'] as num? ?? loc['lng'] as num?)?.toDouble();
      if (lat != null && lng != null && (lat != 0 || lng != 0)) {
        pos = LatLng(lat, lng);
      }
      if (loc['speedKmh'] is num) {
        speed = (loc['speedKmh'] as num).toDouble();
      }
      lastUpdated = parseDateTime(loc['lastUpdated']);
    }

    final statusStr = data['status'] as String?;
    return _LiveTelemetry(
      position: pos,
      speedKmh: speed,
      isGpsLost: data['isGpsLost'] as bool? ?? false,
      lastUpdated: lastUpdated,
      status: statusStr != null ? TripStatus.fromString(statusStr) : null,
      departedAt: parseDateTime(data['departedAt']),
      completedAt: parseDateTime(data['completedAt']),
      delayMinutes: (data['delayMinutes'] as num?)?.toInt(),
    );
  }

  void _syncStreams() {
    if (_isTesting) return;
    final streamableIds =
        widget.trips.where(_shouldStreamLive).map((t) => t.id).toSet();
    final staleIds =
        _subscriptions.keys.where((id) => !streamableIds.contains(id)).toList();
    for (final id in staleIds) {
      _subscriptions.remove(id)?.cancel();
    }
    for (final trip in widget.trips) {
      if (streamableIds.contains(trip.id)) {
        if (_subscriptions.containsKey(trip.id)) continue;
        try {
          final ref = FirebaseDatabase.instance.ref('trips/${trip.id}');
          _subscriptions[trip.id] = ref.onValue.listen((event) {
            final parsed = _parseTelemetry(event.snapshot.value);
            if (parsed != null && mounted) {
              setState(() {
                _telemetryByTrip[trip.id] = parsed;
              });
            }
          }, onError: (_) {});
        } catch (_) {}
      } else if (_selectedTripId == trip.id &&
          !_oneShotFetchedIds.contains(trip.id)) {
        // Low-cost one-shot read for completed/distant trips only when inspected
        _oneShotFetchedIds.add(trip.id);
        try {
          FirebaseDatabase.instance.ref('trips/${trip.id}').get().then((snap) {
            final parsed = _parseTelemetry(snap.value);
            if (parsed != null && mounted) {
              setState(() {
                _telemetryByTrip[trip.id] = parsed;
              });
            }
          }).catchError((_) {});
        } catch (_) {}
      }
    }
  }

  Trip _effectiveTrip(Trip base) {
    final tel = _telemetryByTrip[base.id];
    if (tel == null) return base;
    return base.copyWith(
      status: tel.status ?? base.status,
      departedAt: tel.departedAt ?? base.departedAt,
      completedAt: tel.completedAt ?? base.completedAt,
      delayMinutes: tel.delayMinutes ?? base.delayMinutes,
      currentLocation: tel.position != null
          ? CurrentLocation(
              latitude: tel.position!.latitude,
              longitude: tel.position!.longitude,
              lastUpdated: tel.lastUpdated ?? DateTime.now(),
            )
          : base.currentLocation,
    );
  }

  Bus? _busFor(Trip t) => widget.buses.where((b) => b.id == t.busId).firstOrNull;
  BusRoute? _routeFor(Trip t) =>
      widget.routes.where((r) => r.id == t.routeId).firstOrNull;
  UserStaff? _driverFor(Trip t) =>
      widget.staff.where((s) => s.uid == t.driverId).firstOrNull;

  LatLng? _positionFor(Trip t) {
    final telPos = _telemetryByTrip[t.id]?.position;
    if (telPos != null) return telPos;
    if (t.currentLocation != null &&
        (t.currentLocation!.latitude != 0 || t.currentLocation!.longitude != 0)) {
      return LatLng(t.currentLocation!.latitude, t.currentLocation!.longitude);
    }
    return null;
  }

  DateTime? _lastPingFor(Trip t) =>
      _telemetryByTrip[t.id]?.lastUpdated ?? t.currentLocation?.lastUpdated;

  bool _isStaleSignal(Trip effTrip) {
    if (effTrip.status != TripStatus.live) return false;
    final tel = _telemetryByTrip[effTrip.id];
    if (tel?.isGpsLost == true) return true;
    final last = _lastPingFor(effTrip);
    if (last == null) return true;
    return DateTime.now().difference(last).inSeconds > 120;
  }

  void _focusMapOnTrip(String tripId) {
    final trip = widget.trips.where((t) => t.id == tripId).firstOrNull;
    if (trip == null) return;
    final eff = _effectiveTrip(trip);
    final pos = _positionFor(eff);
    final route = _routeFor(eff);

    if (!_isTesting) {
      try {
        if (pos != null) {
          _mapController.move(pos, 11.5);
          return;
        }
        if (route != null && route.stops.isNotEmpty) {
          final pts = route.polylinePoints.isNotEmpty
              ? route.polylinePoints
                  .map((p) => LatLng(p['lat'] ?? 0, p['lng'] ?? 0))
                  .toList()
              : route.stops.map((s) => LatLng(s.latitude, s.longitude)).toList();
          if (pts.length >= 2) {
            _mapController.fitCamera(
              CameraFit.bounds(
                bounds: LatLngBounds.fromPoints(pts),
                padding: const EdgeInsets.all(42),
              ),
            );
          } else {
            _mapController.move(pts.first, 9.5);
          }
        }
      } catch (_) {}
    }
  }

  String _relativePing(AppL10n l10n, DateTime? lastUpdated) {
    if (lastUpdated == null) return l10n.noGpsPingYet;
    final diff = DateTime.now().difference(lastUpdated);
    if (diff.inSeconds < 10) return l10n.justNow;
    if (diff.inSeconds < 60) return l10n.secondsAgo(diff.inSeconds);
    if (diff.inMinutes < 60) return l10n.minutesAgo(diff.inMinutes);
    return l10n.hoursAgo(diff.inHours);
  }

  void _openStopsTimelineSheet(Trip effTrip, BusRoute? route,
      List<StopEtaPrediction> preds, double speedKmh) {
    final l10n = AppL10n.read(context);
    final bus = _busFor(effTrip);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (_, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
              child: Row(
                children: [
                  Icon(Icons.directions_bus_filled_rounded,
                      color: widget.themeColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${bus?.busNumber ?? effTrip.busId} • ${route?.name ?? effTrip.routeId}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        Text(
                          l10n.speedAndTripSub(speedKmh.toStringAsFixed(1), effTrip.id),
                          style: TextStyle(
                              fontSize: 12, color: AppDesign.inkMutedOf(context)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: preds.isEmpty
                  ? Center(child: Text(l10n.noStopsConfiguredRoute))
                  : ListView.separated(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.all(14),
                      itemCount: preds.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final p = preds[idx];
                        final color = switch (p.status) {
                          StopStatus.passed =>
                            AppDesign.adaptiveAccent(context, Colors.green.shade700),
                          StopStatus.current =>
                            AppDesign.adaptiveAccent(context, Colors.deepOrange.shade700),
                          StopStatus.upcoming =>
                            AppDesign.adaptiveAccent(context, Colors.indigo),
                        };
                        final tag = switch (p.status) {
                          StopStatus.passed => l10n.etaPassed,
                          StopStatus.current => l10n.busHereNow,
                          StopStatus.upcoming => p.estimatedArrivalTime != null
                              ? '${EtaService.formatClockTime(p.estimatedArrivalTime!)} (${p.etaMinutes != null ? EtaService.formatEta(p.etaMinutes!) : ""})'
                              : l10n.upcomingLabel,
                        };
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            p.status == StopStatus.passed
                                ? Icons.check_circle
                                : (p.status == StopStatus.current
                                    ? Icons.directions_bus
                                    : Icons.radio_button_unchecked),
                            color: color,
                            size: 20,
                          ),
                          title: Text(
                            '${idx + 1}. ${AutoTranslateService.stopLabelSync(p.stop, AppL10n.of(context).language)}',
                            style: TextStyle(
                              fontWeight: p.status == StopStatus.current
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                            ),
                          ),
                          subtitle: p.stop.nameGuj != p.stop.name
                              ? Text(
                                  AppL10n.of(context).language == AppLanguage.en
                                      ? p.stop.nameGuj
                                      : p.stop.name,
                                  style: const TextStyle(fontSize: 11),
                                )
                              : null,
                          trailing: AppDesign.statusBadge(label: tag, color: color),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final effectiveTrips = widget.trips.map(_effectiveTrip).toList();
    final liveMovingCount = effectiveTrips
        .where((t) =>
            t.status == TripStatus.live &&
            !_isStaleSignal(t) &&
            (_telemetryByTrip[t.id]?.speedKmh ?? 0.0) >= 5.0)
        .length;
    final liveStoppedCount = effectiveTrips
        .where((t) =>
            t.status == TripStatus.live &&
            !_isStaleSignal(t) &&
            (_telemetryByTrip[t.id]?.speedKmh ?? 0.0) < 5.0)
        .length;
    final gpsAlertCount = effectiveTrips
        .where((t) => t.status == TripStatus.live && _isStaleSignal(t))
        .length;
    final parkedCount =
        effectiveTrips.where((t) => t.status == TripStatus.scheduled).length;

    final q = _searchQuery.trim().toLowerCase();
    final filteredTrips = effectiveTrips.where((t) {
      if (_filterMode == 'live' && t.status != TripStatus.live) return false;
      if (_filterMode == 'scheduled' && t.status != TripStatus.scheduled) {
        return false;
      }
      if (_filterMode == 'completed' && t.status != TripStatus.completed) {
        return false;
      }
      if (_delayedOnly && t.effectiveDelayMinutes() <= 0) return false;
      if (q.isNotEmpty) {
        final bus = _busFor(t);
        final route = _routeFor(t);
        final driver = _driverFor(t);
        final hay = [
          t.id,
          bus?.busNumber ?? t.busId,
          route?.name ?? '',
          route?.origin ?? '',
          route?.destination ?? '',
          driver?.name ?? t.driverId,
          driver?.phone ?? '',
        ].join(' ').toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
    final delayedCount =
        effectiveTrips.where((t) => t.effectiveDelayMinutes() > 0).length;

    final focusedTrip = effectiveTrips
            .where((t) => t.id == _selectedTripId)
            .firstOrNull ??
        filteredTrips.firstOrNull;
    final focusedRoute =
        focusedTrip != null ? _routeFor(focusedTrip) : null;

    final mapWidget = _buildFleetMap(l10n, effectiveTrips, focusedTrip, focusedRoute);
    final listWidget = _buildFleetList(l10n, filteredTrips);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        if (_isFullScreenMap) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: mapWidget,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Live Fleet Counters & Filter Bar
            Container(
              padding: const EdgeInsets.all(14),
              decoration: AppDesign.cardDecorationOf(context, radius: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.radar_rounded, color: widget.themeColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.liveGpsFleetMonitorTitle,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.onRefresh != null)
                        IconButton(
                          tooltip: l10n.refreshTripsRoutesTooltip,
                          onPressed: widget.onRefresh,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _statPill(l10n.movingStatPill, '$liveMovingCount', Colors.green.shade700),
                      _statPill(l10n.haltedStatPill, '$liveStoppedCount', Colors.amber.shade800),
                      _statPill(l10n.badgeAtParking, '$parkedCount', Colors.indigo),
                      _statPill(l10n.gpsAlertStatPill, '$gpsAlertCount', Colors.red.shade700),
                      const SizedBox(width: 4),
                      for (final opt in [
                        ('all', l10n.filterAll),
                        ('live', l10n.statusLiveChip),
                        ('scheduled', l10n.filterParked),
                        ('completed', l10n.statusDoneChip),
                      ])
                        AppDesign.filterChipPill(
                          context,
                          label: opt.$2,
                          selected: _filterMode == opt.$1,
                          accent: widget.themeColor,
                          onTap: () => setState(() => _filterMode = opt.$1),
                        ),
                      if (delayedCount > 0)
                        AppDesign.filterChipPill(
                          context,
                          label: l10n.filterDelayedChip,
                          count: delayedCount,
                          selected: _delayedOnly,
                          accent: Colors.deepOrange,
                          icon: Icons.schedule_rounded,
                          onTap: () =>
                              setState(() => _delayedOnly = !_delayedOnly),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AppDesign.filterSearchField(
                    context,
                    controller: _searchCtrl,
                    query: _searchQuery,
                    hintText: l10n.searchFleetHint,
                    accent: widget.themeColor,
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 2. Map + Live Bus Cards
            Expanded(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 11,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: mapWidget,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(flex: 9, child: listWidget),
                      ],
                    )
                  : Column(
                      children: [
                        SizedBox(
                          height: 240,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: mapWidget,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(child: listWidget),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _statPill(String label, String count, Color color) {
    final fg = AppDesign.adaptiveAccent(context, color);
    final isDark = AppDesign.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: fg.withValues(alpha: isDark ? 0.34 : 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            count,
            style: TextStyle(
                fontWeight: FontWeight.w800, fontSize: 13, color: fg),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
                fontSize: 11.5, fontWeight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    );
  }

  Widget _buildFleetMap(
    AppL10n l10n,
    List<Trip> effectiveTrips,
    Trip? focusedTrip,
    BusRoute? focusedRoute,
  ) {
    if (_isTesting) {
      return Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppDesign.surfaceSubtleOf(context),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Center(
              child: Text(l10n.liveFleetMapTesting,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: FloatingActionButton.small(
              heroTag: 'fleet_map_fullscreen_test_fab',
              tooltip: _isFullScreenMap
                  ? l10n.exitFullscreenMapTooltip
                  : l10n.fullscreenMapTooltip,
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

    final routePts = focusedRoute == null
        ? const <LatLng>[]
        : (focusedRoute.polylinePoints.isNotEmpty
            ? focusedRoute.polylinePoints
                .map((p) => LatLng(p['lat'] ?? 0, p['lng'] ?? 0))
                .toList()
            : focusedRoute.stops
                .map((s) => LatLng(s.latitude, s.longitude))
                .toList());

    final initialCenter = (focusedTrip != null ? _positionFor(focusedTrip) : null) ??
        (routePts.isNotEmpty ? routePts.first : const LatLng(21.75, 71.9));

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: 8.2,
          ),
          children: [
            AppDesign.adaptiveMapTileLayer(
              context,
              userAgentPackageName: 'com.busservice.app',
            ),
            if (routePts.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: routePts,
                    strokeWidth: 4.5,
                    color: widget.themeColor.withValues(alpha: 0.78),
                  ),
                ],
              ),
            if (focusedRoute != null && focusedRoute.stops.isNotEmpty)
              CircleLayer(
                circles: [
                  for (var i = 0; i < focusedRoute.stops.length; i++)
                    CircleMarker(
                      point: LatLng(focusedRoute.stops[i].latitude,
                          focusedRoute.stops[i].longitude),
                      radius: (i == 0 || i == focusedRoute.stops.length - 1)
                          ? 6.5
                          : 4.0,
                      color: i == 0
                          ? Colors.green.shade700
                          : (i == focusedRoute.stops.length - 1
                              ? Colors.red.shade700
                              : widget.themeColor),
                      borderColor: Colors.white,
                      borderStrokeWidth: 1.5,
                    ),
                ],
              ),
            MarkerLayer(
              markers: [
                for (final t in effectiveTrips)
                  if (_positionFor(t) != null)
                    _buildBusMarker(t, _positionFor(t)!),
              ],
            ),
          ],
        ),
        if (focusedRoute != null)
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: Align(
              alignment: Alignment.topLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: AppDesign.surfaceOf(context).withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(color: Colors.black26, blurRadius: 6)
                  ],
                ),
                child: Text(
                  l10n.routePrefix(focusedRoute.name),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: widget.themeColor,
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          right: 12,
          bottom: 12,
          child: FloatingActionButton.small(
            heroTag: 'fleet_map_fullscreen_fab',
            tooltip: _isFullScreenMap
                ? l10n.exitFullscreenMapTooltip
                : l10n.fullscreenMapTooltip,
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

  Marker _buildBusMarker(Trip effTrip, LatLng pos) {
    final bus = _busFor(effTrip);
    final tel = _telemetryByTrip[effTrip.id];
    final speed = tel?.speedKmh ?? 0.0;
    final stale = _isStaleSignal(effTrip);
    final selected = effTrip.id == _selectedTripId;
    final markerColor = stale
        ? Colors.red.shade700
        : (effTrip.status == TripStatus.live
            ? (speed >= 5 ? Colors.green.shade700 : Colors.orange.shade800)
            : Colors.indigo);

    return Marker(
      point: pos,
      width: 120,
      height: 54,
      child: GestureDetector(
        onTap: () {
          setState(() => _selectedTripId = effTrip.id);
          _syncStreams();
          _focusMapOnTrip(effTrip.id);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: selected ? widget.themeColor : const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 4)
                ],
              ),
              child: Text(
                '${bus?.busNumber ?? effTrip.busId} • ${speed.toStringAsFixed(0)} km/h',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: markerColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(Icons.directions_bus,
                  color: Colors.white, size: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFleetList(AppL10n l10n, List<Trip> filteredTrips) {
    if (filteredTrips.isEmpty) {
      return Container(
        decoration: AppDesign.cardDecorationOf(context, radius: 18),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              l10n.noTripsMatchFilter,
              style: const TextStyle(color: AppDesign.inkMuted),
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: filteredTrips.length,
      itemBuilder: (context, idx) {
        final eff = filteredTrips[idx];
        final bus = _busFor(eff);
        final route = _routeFor(eff);
        final driver = _driverFor(eff);
        final pos = _positionFor(eff);
        final tel = _telemetryByTrip[eff.id];
        final speed = tel?.speedKmh ?? 0.0;
        final stale = _isStaleSignal(eff);
        final lastPing = _lastPingFor(eff);
        final selected = eff.id == _selectedTripId;

        final preds = route == null
            ? const <StopEtaPrediction>[]
            : EtaService.predictStopEtas(
                route: route,
                busLat: eff.status == TripStatus.live ? pos?.latitude : null,
                busLng: eff.status == TripStatus.live ? pos?.longitude : null,
                liveSpeedKmh: speed > 0 ? speed : null,
                referenceStartTime: eff.effectiveDepartureTime(),
                isCompleted: eff.status == TripStatus.completed,
              );

        final currentStop = preds
                .where((p) => p.status == StopStatus.current)
                .firstOrNull ??
            preds.where((p) => p.status == StopStatus.passed).lastOrNull;
        final nextStop =
            preds.where((p) => p.status == StopStatus.upcoming).firstOrNull;

        final (statusText, statusColor) = switch (eff.status) {
          TripStatus.completed => (l10n.etaCompleted, Colors.blueGrey),
          TripStatus.scheduled => (l10n.badgeAtParking, Colors.indigo),
          TripStatus.live => stale
              ? (l10n.waitingGpsLost, Colors.red.shade700)
              : (speed >= 5
                  ? (l10n.movingSpeedBadge(speed.toStringAsFixed(0)),
                      Colors.green.shade700)
                  : (l10n.stoppedZeroSpeedBadge, Colors.orange.shade800)),
        };

        final delayMin = eff.effectiveDelayMinutes();

        return GestureDetector(
          onTap: () {
            setState(() => _selectedTripId = eff.id);
            _syncStreams();
            _focusMapOnTrip(eff.id);
          },
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppDesign.surfaceOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? widget.themeColor : AppDesign.borderOf(context),
                width: selected ? 2 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppDesign.iconBadge(
                      icon: Icons.directions_bus_filled_rounded,
                      color: statusColor,
                      size: 38,
                      iconSize: 19,
                      radius: 11,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${bus?.busNumber ?? eff.busId} (${eff.id})',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: AppDesign.inkOf(context),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            route?.name ?? eff.routeId,
                            style: TextStyle(
                                fontSize: 12, color: AppDesign.inkMutedOf(context)),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    AppDesign.statusBadge(label: statusText, color: statusColor),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppDesign.surfaceSubtleOf(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppDesign.borderOf(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (eff.status == TripStatus.live && pos != null) ...[
                        if (currentStop != null)
                          Text(
                            l10n.nearStopLabel(currentStop.stop.name),
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        if (nextStop != null)
                          Text(
                            l10n.nextStopLabel(
                              nextStop.stop.name,
                              nextStop.distanceKm.toStringAsFixed(1),
                              nextStop.estimatedArrivalTime != null
                                  ? ' • ${EtaService.formatClockTime(nextStop.estimatedArrivalTime!)}'
                                  : '',
                            ),
                            style: TextStyle(
                                fontSize: 11.5,
                                color: AppDesign.inkMutedOf(context)),
                          )
                        else
                          Text(
                            l10n.gpsCoordsLabel(
                              pos.latitude.toStringAsFixed(4),
                              pos.longitude.toStringAsFixed(4),
                            ),
                            style: TextStyle(
                                fontSize: 11.5,
                                color: AppDesign.inkMutedOf(context)),
                          ),
                      ] else if (eff.status == TripStatus.scheduled) ...[
                        Text(
                          l10n.scheduledDepParkingLabel(
                            EtaService.formatClockTime(eff.effectiveDepartureTime()),
                            delayMin,
                          ),
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ] else if (eff.status == TripStatus.live && pos == null) ...[
                        Text(
                          l10n.driverStartedWaitingGps,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.deepOrange),
                        ),
                      ] else ...[
                        Text(
                          l10n.tripCompletedBanner,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n.driverAndPingRow(
                        driver?.name ?? eff.driverId,
                        _relativePing(l10n, lastPing),
                      ),
                      style: TextStyle(
                          fontSize: 11, color: AppDesign.inkMutedOf(context)),
                    ),
                    if (delayMin > 0)
                      AppDesign.statusBadge(
                        label: l10n.lateMinsChip(delayMin),
                        color: Colors.deepOrange,
                      ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () =>
                          _openStopsTimelineSheet(eff, route, preds, speed),
                      icon: const Icon(Icons.timeline_rounded, size: 15),
                      label: Text(l10n.stopTimelineBtn,
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
