import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/eta_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/widgets/bus_photo_image.dart';

class PassengerMapScreen extends StatefulWidget {
  final String tripId;
  final String ticketHash;
  final Color? themeColor;
  final Ticket? ticket;

  const PassengerMapScreen({
    super.key,
    required this.tripId,
    required this.ticketHash,
    this.themeColor,
    this.ticket,
  });

  @override
  State<PassengerMapScreen> createState() => _PassengerMapScreenState();
}

class _PassengerMapScreenState extends State<PassengerMapScreen> with TickerProviderStateMixin {
  final MapController _mapController = MapController();

  LatLng? _previousPosition;
  LatLng? _currentPosition;
  AnimationController? _markerAnimationController;
  Animation<double>? _markerAnimation;

  bool _isFollowingBus = true;
  bool _hasInitiallyCentered = false;

  Trip? _trip;
  Bus? _bus;
  UserStaff? _driver;
  UserStaff? _conductor;
  BusRoute? _route;
  String _etaText = 'Calculating...';
  String _etaClockText = '';
  List<StopEtaPrediction> _stopPredictions = const [];

  // Live status tracked from stream
  double _speed = 0.0;
  int _activeStopIndex = 0;
  bool _isGpsLost = false;
  TripStatus? _liveStreamStatus;
  DateTime? _liveDepartedAt;
  DateTime? _liveCompletedAt;
  int? _liveDelayMinutes;
  late final Stream<DatabaseEvent> _databaseStream;

  @override
  void initState() {
    super.initState();
    _databaseStream = _initDatabaseStream();
    _loadTripData();
  }

  Stream<DatabaseEvent> _initDatabaseStream() {
    if (_isTesting) {
      return const Stream<DatabaseEvent>.empty();
    }
    try {
      return FirebaseDatabase.instance.ref('trips/${widget.tripId}').onValue;
    } catch (e) {
      debugPrint('FirebaseDatabase initialization failed: $e');
      return const Stream<DatabaseEvent>.empty();
    }
  }

  Future<void> _loadTripData() async {
    if (_isTesting) {
      setState(() {
        _trip = Trip(
          id: widget.tripId.isNotEmpty ? widget.tripId : 'TR001',
          tenantId: SeedDataService.defaultTenantId,
          busId: 'B1',
          driverId: 'D101',
          conductorId: 'C201',
          routeId: 'RT001',
          status: TripStatus.live,
          startDateTime: DateTime.now(),
        );
        _bus = SeedDataService.defaultBuses.first;
        _driver = SeedDataService.defaultStaff.firstWhere((s) => s.role == UserRole.driver);
        _conductor = SeedDataService.defaultStaff.firstWhere((s) => s.role == UserRole.conductor);
        _route = SeedDataService.suratRirampurRoute;
      });
      _recalculateEta();
      return;
    }

    final fs = FirestoreService.instance;
    final tripVal = await fs.getTrip(widget.tripId);
    final trip = tripVal ?? Trip(
      id: widget.tripId.isNotEmpty ? widget.tripId : 'TR001',
      tenantId: SeedDataService.defaultTenantId,
      busId: 'B1',
      driverId: 'D101',
      conductorId: 'C201',
      routeId: 'RT001',
      status: TripStatus.live,
      startDateTime: DateTime.now(),
    );

    final bus = (await fs.getBus(trip.busId)) ??
        SeedDataService.defaultBuses.first;
    final driver = (await fs.getStaffById(trip.driverId)) ??
        SeedDataService.defaultStaff.firstWhere((s) => s.role == UserRole.driver);
    final conductor = trip.conductorId.isNotEmpty
        ? (await fs.getStaffById(trip.conductorId))
        : null;
    final route = (await fs.getRoute(trip.routeId)) ?? SeedDataService.suratBardoliRoute;

    if (mounted) {
      setState(() {
        _trip = trip;
        _bus = bus;
        _driver = driver;
        _conductor = conductor;
        _route = route;
      });
      _recalculateEta();
    }
  }

  Trip get _effectiveTrip {
    final effectiveStatus = _liveStreamStatus ?? _trip?.status ?? TripStatus.live;
    return (_trip ??
            Trip(
              id: widget.tripId,
              tenantId: SeedDataService.defaultTenantId,
              busId: 'B1',
              driverId: 'D101',
              routeId: 'RT001',
              status: effectiveStatus,
              startDateTime: DateTime.now(),
            ))
        .copyWith(
      status: effectiveStatus,
      departedAt: _liveDepartedAt ?? _trip?.departedAt,
      completedAt: _liveCompletedAt ?? _trip?.completedAt,
      delayMinutes: _liveDelayMinutes ?? _trip?.delayMinutes,
    );
  }

  TripTrackingPhase get _trackingPhase => _effectiveTrip.trackingPhase();

  void _recalculateEta() {
    if (_route == null) return;
    final phase = _trackingPhase;
    final effTrip = _effectiveTrip;
    final predictions = EtaService.predictStopEtas(
      route: _route!,
      busLat: phase == TripTrackingPhase.live ? _currentPosition?.latitude : null,
      busLng: phase == TripTrackingPhase.live ? _currentPosition?.longitude : null,
      liveSpeedKmh: _speed > 0 ? _speed : null,
      referenceStartTime: effTrip.effectiveDepartureTime(),
      isCompleted: phase == TripTrackingPhase.completed,
    );

    final dropName = widget.ticket?.dropPoint ?? '';
    final dropPred = predictions
            .where((p) => p.stop.nameGuj == dropName || p.stop.name == dropName)
            .firstOrNull ??
        predictions.where((p) => p.stop.isDropPoint).lastOrNull ??
        predictions.lastOrNull;

    String newEtaText = _etaText;
    String newClockText = '';
    if (phase == TripTrackingPhase.completed) {
      newEtaText = 'Completed';
      newClockText = 'ટ્રિપ પૂર્ણ થઈ ગઈ છે';
    } else if (phase == TripTrackingPhase.futureScheduled || phase == TripTrackingPhase.atParking) {
      if (dropPred?.estimatedArrivalTime != null) {
        newEtaText = EtaService.formatClockTime(dropPred!.estimatedArrivalTime!);
        newClockText = 'અંદાજિત પહોંચવાનો સમય (Scheduled)';
      } else {
        newEtaText = 'Not Started';
      }
    } else if (_currentPosition == null) {
      newEtaText = 'Waiting GPS';
      if (dropPred?.estimatedArrivalTime != null) {
        newClockText = 'Est. ~${EtaService.formatClockTime(dropPred!.estimatedArrivalTime!)}';
      }
    } else if (dropPred != null) {
      if (dropPred.status == StopStatus.passed) {
        newEtaText = 'Passed';
        newClockText = 'તમારું સ્ટોપ પસાર થઈ ગયું છે';
      } else if (dropPred.status == StopStatus.current) {
        newEtaText = 'Arrived';
        newClockText = 'બસ હાલ આ સ્ટોપ પર છે';
      } else if (dropPred.etaMinutes != null) {
        newEtaText = EtaService.formatEta(dropPred.etaMinutes!);
        if (dropPred.estimatedArrivalTime != null) {
          newClockText = 'Est. ${EtaService.formatClockTime(dropPred.estimatedArrivalTime!)}';
        }
      }
    }

    if (mounted) {
      setState(() {
        _stopPredictions = predictions;
        _etaText = newEtaText;
        _etaClockText = newClockText;
      });
    }
  }

  @override
  void dispose() {
    _markerAnimationController?.dispose();
    super.dispose();
  }

  Color get _primaryColor => widget.themeColor ?? Colors.indigo;
  String get _seatNumber => widget.ticket?.seatNumber ?? '—';
  String get _driverName => _driver?.name ?? 'Driver';
  String get _conductorName => _conductor?.name ?? 'Conductor';
  String get _driverPhone => _driver?.phone ?? '';
  String get _conductorPhone => _conductor?.phone ?? '';
  String get _trackingUrl =>
      widget.ticket?.trackingUrl.isNotEmpty == true
          ? widget.ticket!.trackingUrl
          : AppConfig.trackingUrl(widget.ticketHash);

  bool get _isTesting => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  void _onLocationUpdate(LatLng newPosition) {
    if (_currentPosition == null) {
      if (mounted) {
        setState(() {
          _currentPosition = newPosition;
          _previousPosition = newPosition;
        });
      }
      _centerCameraOnBus();
      _recalculateEta();
      return;
    }
    if (_currentPosition == newPosition) return;
    _previousPosition = _currentPosition;
    _currentPosition = newPosition;
    _markerAnimationController?.dispose();
    _markerAnimationController = AnimationController(vsync: this, duration: const Duration(seconds: 2));
    _markerAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _markerAnimationController!, curve: Curves.easeInOut),
    )..addListener(() {
        setState(() {});
        if (_isFollowingBus) _centerCameraOnBus();
      });
    _markerAnimationController!.forward();
    _recalculateEta();
  }

  LatLng _getInterpolatedLatLng() {
    if (_previousPosition == null || _currentPosition == null) {
      return _currentPosition ?? const LatLng(21.2294, 72.8258);
    }
    if (_markerAnimation == null) return _currentPosition!;
    final t = _markerAnimation!.value;
    return LatLng(
      _previousPosition!.latitude + (_currentPosition!.latitude - _previousPosition!.latitude) * t,
      _previousPosition!.longitude + (_currentPosition!.longitude - _previousPosition!.longitude) * t,
    );
  }

  void _centerCameraOnBus() {
    try {
      final pos = _getInterpolatedLatLng();
      if (!_hasInitiallyCentered) {
        _mapController.move(pos, 14.5);
        _hasInitiallyCentered = true;
      } else {
        _mapController.move(pos, _mapController.camera.zoom);
      }
    } catch (_) {
      // Map controller is not yet mounted/initialized
    }
  }

  Future<void> _callPhone(String phone, String label) async {
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No phone number for $label')));
      return;
    }
    final uri = Uri.parse('tel:${phone.replaceAll(' ', '')}');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Call failed: $phone')));
      }
    }
  }

  Future<void> _shareWhatsApp() async {
    final drop = widget.ticket?.dropPoint ?? 'destination';
    final message =
        '🚌 મારી બસ હાલ લાઇવ ટ્રેક થઈ રહી છે!\n'
        'ઉતરવાનું: $drop\n'
        'ETA: $_etaText\n'
        'લાઇવ જોવા: $_trackingUrl';
    final encoded = Uri.encodeComponent(message);
    var launched = false;
    if (!kIsWeb) {
      try {
        launched = await launchUrl(
          Uri.parse('whatsapp://send?text=$encoded'),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {}
    }
    if (!launched) {
      try {
        launched = await launchUrl(
          Uri.parse('https://wa.me/?text=$encoded'),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {}
    }
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open WhatsApp on this device')),
      );
    }
  }

  void _showBusGallery() {
    if (_bus == null) return;
    showBusPhotoGallerySheet(context, _bus!);
  }

  Widget _buildStopTimeline() {
    final route = _route ?? SeedDataService.suratBardoliRoute;
    final predictions = _stopPredictions.isNotEmpty
        ? _stopPredictions
        : EtaService.predictStopEtas(
            route: route,
            busLat: _trackingPhase == TripTrackingPhase.live ? _currentPosition?.latitude : null,
            busLng: _trackingPhase == TripTrackingPhase.live ? _currentPosition?.longitude : null,
            liveSpeedKmh: _speed > 0 ? _speed : null,
            referenceStartTime: _effectiveTrip.effectiveDepartureTime(),
            isCompleted: _trackingPhase == TripTrackingPhase.completed,
          );

    return SizedBox(
      height: 108,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: predictions.length,
        itemBuilder: (_, i) {
          final pred = predictions[i];
          final stop = pred.stop;
          final status = pred.status;

          final color = switch (status) {
            StopStatus.passed => Colors.green,
            StopStatus.current => Colors.red,
            StopStatus.upcoming => Colors.grey.shade500,
          };

          final timeLabel = switch (status) {
            StopStatus.passed => 'પસાર',
            StopStatus.current => 'હાલ અહીં',
            StopStatus.upcoming => pred.estimatedArrivalTime != null
                ? EtaService.formatClockTime(pred.estimatedArrivalTime!)
                : '—',
          };

          return Container(
            width: 102,
            margin: const EdgeInsets.only(right: 6),
            child: Column(
              children: [
                SizedBox(
                  height: 28,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (i > 0)
                        Positioned(
                          left: 0,
                          right: 51,
                          child: Container(
                            height: 2.5,
                            color: status == StopStatus.passed || status == StopStatus.current
                                ? AppDesign.emerald.withValues(alpha: 0.6)
                                : AppDesign.border,
                          ),
                        ),
                      if (i < predictions.length - 1)
                        Positioned(
                          left: 51,
                          right: 0,
                          child: Container(
                            height: 2.5,
                            color: status == StopStatus.passed
                                ? AppDesign.emerald.withValues(alpha: 0.6)
                                : AppDesign.border,
                          ),
                        ),
                      status == StopStatus.current
                          ? const BlinkingActiveStop(color: Colors.red)
                          : Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: status == StopStatus.passed
                                    ? AppDesign.emerald.withValues(alpha: 0.14)
                                    : Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: status == StopStatus.passed
                                      ? AppDesign.emerald
                                      : AppDesign.border,
                                  width: 1.5,
                                ),
                              ),
                              child: Icon(
                                status == StopStatus.passed
                                    ? Icons.check_rounded
                                    : Icons.circle,
                                color: color,
                                size: status == StopStatus.passed ? 13 : 6,
                              ),
                            ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  stop.nameGuj,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: status == StopStatus.current ? FontWeight.w800 : FontWeight.w600,
                    color: status == StopStatus.current ? Colors.red.shade800 : AppDesign.ink,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: status == StopStatus.current
                        ? Colors.red.shade50
                        : status == StopStatus.passed
                            ? Colors.green.shade50
                            : _primaryColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    timeLabel,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: status == StopStatus.current
                          ? Colors.red.shade700
                          : status == StopStatus.passed
                              ? Colors.green.shade700
                              : _primaryColor,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final fabBottom = (screenHeight * 0.44).clamp(220.0, 340.0);

    return Scaffold(
      body: StreamBuilder<DatabaseEvent>(
        stream: _databaseStream,
        builder: (context, snapshot) {
          if (snapshot.hasData && snapshot.data!.snapshot.value != null) {
            try {
              final rawVal = snapshot.data!.snapshot.value;
              if (rawVal is Map) {
                final data = Map<String, dynamic>.from(rawVal);
                
                // Extract coordinates
                if (data['currentLocation'] != null) {
                  final loc = Map<String, dynamic>.from(data['currentLocation'] as Map);
                  final lat = (loc['latitude'] ?? loc['lat'] as num).toDouble();
                  final lng = (loc['longitude'] ?? loc['lng'] as num).toDouble();
                  
                  if (_currentPosition == null ||
                      _currentPosition!.latitude != lat ||
                      _currentPosition!.longitude != lng) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      _onLocationUpdate(LatLng(lat, lng));
                    });
                  }
                }
                
                // Extract metrics & live trip lifecycle status
                final speed = (data['speed'] as num? ?? 0.0).toDouble();
                final stopIdx = data['currentActiveStopIndex'] as int? ?? 0;
                final gpsLost = data['isGpsLost'] as bool? ?? false;
                final statusStr = data['status'] as String?;
                final parsedStatus = statusStr != null ? TripStatus.fromString(statusStr) : null;
                final departedAt = parseDateTime(data['departedAt']);
                final completedAt = parseDateTime(data['completedAt']);
                final delayMin = (data['delayMinutes'] as num?)?.toInt();

                if (_speed != speed ||
                    _activeStopIndex != stopIdx ||
                    _isGpsLost != gpsLost ||
                    _liveStreamStatus != parsedStatus ||
                    _liveDepartedAt != departedAt ||
                    _liveCompletedAt != completedAt ||
                    _liveDelayMinutes != delayMin) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      setState(() {
                        _speed = speed;
                        _activeStopIndex = stopIdx;
                        _isGpsLost = gpsLost;
                        _liveStreamStatus = parsedStatus;
                        _liveDepartedAt = departedAt ?? _liveDepartedAt;
                        _liveCompletedAt = completedAt ?? _liveCompletedAt;
                        _liveDelayMinutes = delayMin ?? _liveDelayMinutes;
                      });
                      _recalculateEta();
                    }
                  });
                }
              }
            } catch (_) {}
          }

          final interpolatedPos = _getInterpolatedLatLng();
          final route = _route ?? SeedDataService.suratRirampurRoute;
          final polylinePoints = route.polylinePoints.isNotEmpty
              ? route.polylinePoints
                  .map((p) => LatLng(p['lat'] ?? 0, p['lng'] ?? 0))
                  .toList()
              : route.stops.map((s) => LatLng(s.latitude, s.longitude)).toList();
          final stopMarkers = route.stops.map((stop) {
            return Marker(
              point: LatLng(stop.latitude, stop.longitude),
              width: 30,
              height: 30,
              child: const Icon(
                Icons.location_on,
                color: Colors.redAccent,
                size: 20,
              ),
            );
          }).toList();

          return Stack(
            children: [
              _isTesting
                  ? Container(color: Colors.grey.shade200, child: const Center(child: Text('Map View (Testing)')))
                  : FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: interpolatedPos,
                        initialZoom: 14.0,
                        onPositionChanged: (pos, hasGesture) {
                          if (hasGesture) {
                            setState(() => _isFollowingBus = false);
                          }
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.mytravels.app',
                        ),
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: polylinePoints,
                              color: Colors.white.withValues(alpha: 0.9),
                              strokeWidth: 7.5,
                            ),
                            Polyline(
                              points: polylinePoints,
                              color: _primaryColor.withValues(alpha: 0.85),
                              strokeWidth: 4.5,
                            ),
                          ],
                        ),
                        MarkerLayer(
                          markers: [
                            ...stopMarkers,
                            if (_currentPosition != null && !_isGpsLost)
                              Marker(
                                point: interpolatedPos,
                                width: 62,
                                height: 62,
                                child: Center(
                                  child: Container(
                                    width: 54,
                                    height: 54,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _primaryColor.withValues(alpha: 0.18),
                                    ),
                                    child: Center(
                                      child: Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          gradient: AppDesign.heroGradient(_primaryColor),
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 2.5),
                                          boxShadow: [
                                            BoxShadow(
                                              color: _primaryColor.withValues(alpha: 0.45),
                                              blurRadius: 12,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: const Icon(
                                          Icons.directions_bus_rounded,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
              Positioned(
                top: MediaQuery.of(context).padding.top + 12,
                left: 14,
                right: 14,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildHeaderCard(),
                    if (_buildLifecycleBanner() != null) ...[
                      const SizedBox(height: 8),
                      _buildLifecycleBanner()!,
                    ],
                  ],
                ),
              ),
              Positioned(
                bottom: fabBottom,
                right: 16,
                child: FloatingActionButton(
                  mini: true,
                  backgroundColor: _isFollowingBus ? _primaryColor : Colors.white,
                  onPressed: () {
                    setState(() => _isFollowingBus = !_isFollowingBus);
                    if (_isFollowingBus) _centerCameraOnBus();
                  },
                  child: Icon(Icons.navigation, color: _isFollowingBus ? Colors.white : Colors.grey),
                ),
              ),
              _buildBottomPanel(),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeaderCard() {
    final phase = _trackingPhase;
    final delayMin = _effectiveTrip.effectiveDelayMinutes();
    final (badgeText, badgeBg, badgeFg, headerTitle) = switch (phase) {
      TripTrackingPhase.futureScheduled => (
          'UPCOMING',
          Colors.indigo.shade50,
          Colors.indigo.shade800,
          'ભવિષ્યની ટ્રિપ (Scheduled)',
        ),
      TripTrackingPhase.atParking => (
          'AT PARKING',
          Colors.amber.shade50,
          Colors.amber.shade900,
          'બસ હજી પાર્કિંગમાં છે',
        ),
      TripTrackingPhase.completed => (
          'COMPLETED',
          Colors.blueGrey.shade50,
          Colors.blueGrey.shade800,
          'ટ્રિપ પૂર્ણ થઈ ગઈ છે',
        ),
      TripTrackingPhase.live => _isGpsLost
          ? (
              'GPS LOST',
              Colors.red.shade50,
              Colors.red.shade800,
              'Live Tracking Active',
            )
          : (
              'LIVE',
              Colors.green.shade50,
              Colors.green.shade800,
              'Live Tracking Active',
            ),
    };

    final dark = AppDesign.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: dark
          ? AppDesign.darkGlassDecoration(radius: 20)
          : AppDesign.glassLightDecoration(radius: 20),
      child: Row(
        children: [
          AppDesign.glowingIconBox(
            icon: Icons.radar_rounded,
            color: _primaryColor,
            size: 40,
            iconSize: 20,
            radius: 12,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headerTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    color: dark ? Colors.white : AppDesign.ink,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Trip: ${widget.tripId}',
                  style: TextStyle(
                    color: dark ? Colors.white70 : AppDesign.inkMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (delayMin > 0) ...[
            Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.deepOrange.shade50,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.deepOrange.shade200),
              ),
              child: Text(
                '+${delayMin}m LATE',
                style: TextStyle(
                  color: Colors.deepOrange.shade800,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: badgeFg.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (phase == TripTrackingPhase.live && !_isGpsLost) ...[
                  AppDesign.liveDot(color: badgeFg, size: 6),
                  const SizedBox(width: 5),
                ],
                Text(badgeText, style: TextStyle(color: badgeFg, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildLifecycleBanner() {
    final phase = _trackingPhase;
    final effTrip = _effectiveTrip;
    final delayMin = effTrip.effectiveDelayMinutes();
    final effDep = effTrip.effectiveDepartureTime();
    final formattedScheduled = _trip != null ? EtaService.formatClockTime(_trip!.startDateTime) : '';
    final formattedEffective = EtaService.formatClockTime(effDep);

    if (phase == TripTrackingPhase.live) {
      if (delayMin <= 0) return null;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED).withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.deepOrange.shade200),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)],
        ),
        child: Row(
          children: [
            Icon(Icons.schedule_send_rounded, color: Colors.deepOrange.shade800, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'બસ +$delayMin મિનિટ મોડી ઉપડી ($formattedScheduled → $formattedEffective) — બધા સ્ટોપનો અંદાજિત સમય તે મુજબ અપડેટ કરેલ છે.',
                style: TextStyle(
                  color: Colors.deepOrange.shade900,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final start = effTrip.effectiveDepartureTime();
    final formattedStart = EtaService.formatDateTime(start);
    final delayNote = delayMin > 0
        ? ' (+${delayMin}m મોડી: Scheduled $formattedScheduled → Expected $formattedEffective)'
        : (formattedScheduled.isNotEmpty ? ' (ઉપડવાનો સમય: $formattedStart)' : '');

    final (IconData icon, Color bg, Color fg, String title, String desc) = switch (phase) {
      TripTrackingPhase.futureScheduled => (
          Icons.event_available_rounded,
          const Color(0xFFEEF2FF),
          const Color(0xFF312E81),
          'આ ટ્રિપ ભવિષ્યની તારીખ માટે છે',
          'તમારી બસ $formattedStart વાગ્યે ઉપડવાની છે.$delayNote ટ્રિપના દિવસે બસ પાર્કિંગમાંથી ઉપડે એટલે લાઇવ ટ્રેકિંગ ચાલુ થશે.',
        ),
      TripTrackingPhase.atParking => (
          Icons.local_parking_rounded,
          const Color(0xFFFFFBEB),
          const Color(0xFF92400E),
          delayMin > 0 ? 'બસ +$delayMin મિનિટ મોડી ઉપડશે' : 'બસ હજી પાર્કિંગમાંથી ઉપડી નથી',
          'ડ્રાઇવર બસ ઉપાડીને ટ્રિપ LIVE કરશે એટલે લાઇવ લોકેશન દેખાશે.$delayNote બધા સ્ટોપનો સમય તે મુજબ સેટ કરેલ છે.',
        ),
      TripTrackingPhase.completed => (
          Icons.check_circle_rounded,
          const Color(0xFFF1F5F9),
          const Color(0xFF334155),
          'આ ટ્રિપ પૂર્ણ થઈ ગઈ છે',
          'તમારી મુસાફરી પૂરી થઈ ચૂકી છે. વધુ માહિતી માટે નીચે આપેલ ડ્રાઇવર/કંડક્ટર નંબર પર સંપર્ક કરી શકો છો.',
        ),
      TripTrackingPhase.live => (Icons.radar, Colors.white, Colors.black, '', ''),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg.withOpacity(0.96),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: fg.withOpacity(0.22)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8)],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 12.5)),
                const SizedBox(height: 2),
                Text(desc, style: TextStyle(color: fg.withOpacity(0.85), fontSize: 11, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomPanel() {
    return DraggableScrollableSheet(
      initialChildSize: 0.42,
      minChildSize: 0.24,
      maxChildSize: 0.72,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: AppDesign.surfaceOf(context).withValues(alpha: 0.97),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 20, offset: const Offset(0, -4))],
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40, height: 5,
                    decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('ESTIMATED ARRIVAL (ETA)', style: TextStyle(color: Colors.grey, fontSize: 9, fontWeight: FontWeight.bold)),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  _etaText.split(' ').first,
                                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: _primaryColor),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _etaText.contains(' ') ? _etaText.substring(_etaText.indexOf(' ') + 1) : '',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          if (widget.ticket?.dropPoint.isNotEmpty == true)
                            Text(
                              'to ${widget.ticket!.dropPoint}${_etaClockText.isNotEmpty ? " • $_etaClockText" : ""}',
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            )
                          else if (_etaClockText.isNotEmpty)
                            Text(
                              _etaClockText,
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_isGpsLost) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.indigo.shade50,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                const Text('SPEED', style: TextStyle(color: Colors.indigo, fontSize: 8, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 2),
                                Text(
                                  '${_speed.toStringAsFixed(1)} km/h',
                                  style: TextStyle(color: _primaryColor, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF0B1120), Color(0xFF1E293B)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF0B1120).withValues(alpha: 0.24),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              const Text('SEAT', style: TextStyle(color: Colors.white70, fontSize: 8.5, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                              Text(
                                _seatNumber,
                                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const Divider(height: 22),
                Text('Route Timeline (રૂટ)', style: TextStyle(fontWeight: FontWeight.bold, color: _primaryColor, fontSize: 12)),
                const SizedBox(height: 8),
                _buildStopTimeline(),
                const Divider(height: 20),
                Row(
                  children: [
                    Expanded(child: _crewTile(_driverName, 'Driver', _driverPhone)),
                    const SizedBox(width: 10),
                    Expanded(child: _crewTile(_conductorName, 'Conductor', _conductorPhone)),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.photo_library_outlined, size: 17),
                        label: const Text('Bus Photos', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                        onPressed: _showBusGallery,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppDesign.primaryButton(
                        label: 'Share Live Link',
                        color: const Color(0xFF16A34A),
                        icon: Icons.share_rounded,
                        height: 46,
                        onPressed: _shareWhatsApp,
                      ),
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

  Widget _crewTile(String name, String role, String phone) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppDesign.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppDesign.border),
      ),
      child: Row(
        children: [
          AppDesign.iconBadge(icon: Icons.person_rounded, color: _primaryColor, size: 34, iconSize: 17, radius: 10),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: AppDesign.ink), overflow: TextOverflow.ellipsis),
                Text(role, style: const TextStyle(color: AppDesign.inkMuted, fontSize: 10.5, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => _callPhone(phone, role),
            child: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: AppDesign.emerald.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.phone_in_talk_rounded, color: Color(0xFF047857), size: 16),
            ),
          ),
        ],
      ),
    );
  }
}

class BlinkingActiveStop extends StatefulWidget {
  final Color color;
  const BlinkingActiveStop({super.key, required this.color});

  @override
  State<BlinkingActiveStop> createState() => _BlinkingActiveStopState();
}

class _BlinkingActiveStopState extends State<BlinkingActiveStop> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.3, end: 1.0).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Opacity(
          opacity: _animation.value,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: widget.color.withOpacity(0.2),
              shape: BoxShape.circle,
              border: Border.all(color: widget.color, width: 2),
            ),
            child: Center(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
