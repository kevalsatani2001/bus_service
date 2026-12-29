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
import 'package:bus_service/core/services/auto_translate_service.dart';
import 'package:bus_service/core/services/eta_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
import 'package:bus_service/core/theme/app_design.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/widgets/bus_photo_image.dart';
import 'package:bus_service/core/widgets/language_switch_button.dart';
import 'package:bus_service/core/widgets/translated_text.dart';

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
  bool _isFullScreenMap = false;

  Trip? _trip;
  Bus? _bus;
  UserStaff? _driver;
  UserStaff? _conductor;
  BusRoute? _route;
  Tenant? _tenant;
  Ticket? _liveTicket;
  TicketModificationRequest? _latestRequest;
  List<StopEtaPrediction> _stopPredictions = const [];

  Ticket? get _activeTicket => _liveTicket ?? widget.ticket;

  // Live status tracked from stream
  double _speed = 0.0;
  int _activeStopIndex = 0;
  bool _isGpsLost = false;
  TripStatus? _liveStreamStatus;
  DateTime? _liveDepartedAt;
  DateTime? _liveCompletedAt;
  int? _liveDelayMinutes;
  bool _hasEmergencyUpdate = false;
  String _emergencyType = '';
  String _emergencyPublicMessage = '';
  int _emergencyDelayMinutes = 0;
  String? _liveBusNumber;
  bool _isAgencySuspended = false;
  StreamSubscription<DatabaseEvent>? _rtdbSubscription;
  StreamSubscription<DatabaseEvent>? _tenantStatusSubscription;
  StreamSubscription<Ticket?>? _ticketSubscription;
  StreamSubscription<TicketModificationRequest?>? _ticketRequestSubscription;

  @override
  void initState() {
    super.initState();
    _liveTicket = widget.ticket;
    _loadTripData();
    _attachLiveTicketWatchers();
  }

  @override
  void didUpdateWidget(covariant PassengerMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ticket != oldWidget.ticket) {
      _liveTicket = widget.ticket;
    }
    if (widget.ticketHash != oldWidget.ticketHash) {
      _attachLiveTicketWatchers();
    }
  }

  void _attachLiveTicketWatchers() {
    if (_isTesting || widget.ticketHash.trim().isEmpty) return;
    _ticketSubscription?.cancel();
    _ticketSubscription = FirestoreService.instance
        .watchTicket(widget.ticketHash)
        .listen((updatedTicket) {
      if (!mounted || updatedTicket == null) return;
      final prevTripId = _activeTicket?.tripId;
      setState(() => _liveTicket = updatedTicket);
      if (updatedTicket.isCancelled) {
        _rtdbSubscription?.cancel();
        _rtdbSubscription = null;
      } else if (prevTripId != null && prevTripId != updatedTicket.tripId) {
        unawaited(_loadTripData());
      }
      _recalculateEta();
    }, onError: (_) {});

    _ticketRequestSubscription?.cancel();
    _ticketRequestSubscription = FirestoreService.instance
        .watchTicketRequest(widget.ticketHash)
        .listen((req) {
      if (!mounted) return;
      setState(() => _latestRequest = req);
    }, onError: (_) {});
  }

  void _attachRtdbListenerIfNeeded(Trip trip) {
    if (_isTesting) return;
    _attachTenantStatusWatch(_activeTicket?.tenantId ?? trip.tenantId);
    if (_isAgencySuspended ||
        trip.status == TripStatus.completed ||
        _activeTicket?.isCancelled == true) {
      _rtdbSubscription?.cancel();
      _rtdbSubscription = null;
      return;
    }
    if (_rtdbSubscription != null) return;
    try {
      _rtdbSubscription = FirebaseDatabase.instance
          .ref('trips/${widget.tripId}')
          .onValue
          .listen(_handleRtdbEvent, onError: (_) {});
    } catch (e) {
      debugPrint('FirebaseDatabase initialization failed: $e');
    }
  }

  void _attachTenantStatusWatch(String tenantId) {
    if (_isTesting || tenantId.isEmpty || _tenantStatusSubscription != null) {
      return;
    }
    try {
      _tenantStatusSubscription = FirebaseDatabase.instance
          .ref('tenantStatus/$tenantId')
          .onValue
          .listen((event) {
        final raw = event.snapshot.value;
        if (raw is Map && mounted) {
          final st = (raw['status'] as String? ?? '').toLowerCase().trim();
          final active = raw['isActive'] as bool? ?? true;
          final suspended = st == 'blocked' || !active;
          if (suspended != _isAgencySuspended) {
            setState(() => _isAgencySuspended = suspended);
            if (suspended) {
              _rtdbSubscription?.cancel();
              _rtdbSubscription = null;
            } else if (_trip != null) {
              _attachRtdbListenerIfNeeded(_trip!);
            }
          }
        }
      }, onError: (_) {});
    } catch (_) {}
  }

  void _handleRtdbEvent(DatabaseEvent event) {
    final rawVal = event.snapshot.value;
    if (rawVal is! Map || !mounted) return;
    try {
      final data = Map<String, dynamic>.from(rawVal);

      if (data['currentLocation'] != null) {
        final loc = Map<String, dynamic>.from(data['currentLocation'] as Map);
        final lat = (loc['latitude'] ?? loc['lat'] as num).toDouble();
        final lng = (loc['longitude'] ?? loc['lng'] as num).toDouble();

        if (_currentPosition == null ||
            _currentPosition!.latitude != lat ||
            _currentPosition!.longitude != lng) {
          _onLocationUpdate(LatLng(lat, lng));
        }
      }

      final speed = (data['speed'] as num? ?? 0.0).toDouble();
      final stopIdx = data['currentActiveStopIndex'] as int? ?? 0;
      final gpsLost = data['isGpsLost'] as bool? ?? false;
      final statusStr = data['status'] as String?;
      final parsedStatus = statusStr != null ? TripStatus.fromString(statusStr) : null;
      final departedAt = parseDateTime(data['departedAt']);
      final completedAt = parseDateTime(data['completedAt']);
      final delayMin = (data['delayMinutes'] as num?)?.toInt();
      final busNum = data.containsKey('busNumber')
          ? (data['busNumber']?.toString().trim() ?? '')
          : null;

      var hasEmerg = false;
      var emergType = '';
      var emergMsg = '';
      var emergDelay = 0;
      final rawEmerg = data['emergency'];
      if (rawEmerg is Map) {
        final em = Map<String, dynamic>.from(rawEmerg);
        hasEmerg = em['active'] == true;
        emergType = (em['type'] as String? ?? '').trim();
        emergMsg = (em['message'] as String? ?? '').trim();
        emergDelay = (em['delayMinutes'] as num?)?.toInt() ?? 0;
      }

      if (_speed != speed ||
          _activeStopIndex != stopIdx ||
          _isGpsLost != gpsLost ||
          _liveStreamStatus != parsedStatus ||
          _liveDepartedAt != departedAt ||
          _liveCompletedAt != completedAt ||
          _liveDelayMinutes != delayMin ||
          (busNum != null && busNum != _liveBusNumber) ||
          _hasEmergencyUpdate != hasEmerg ||
          _emergencyType != emergType ||
          _emergencyPublicMessage != emergMsg) {
        setState(() {
          _speed = speed;
          _activeStopIndex = stopIdx;
          _isGpsLost = gpsLost;
          _liveStreamStatus = parsedStatus;
          _liveDepartedAt = departedAt ?? _liveDepartedAt;
          _liveCompletedAt = completedAt ?? _liveCompletedAt;
          _liveDelayMinutes = delayMin ?? _liveDelayMinutes;
          if (busNum != null) _liveBusNumber = busNum;
          _hasEmergencyUpdate = hasEmerg;
          _emergencyType = emergType;
          _emergencyPublicMessage = emergMsg;
          _emergencyDelayMinutes = emergDelay;
        });
        _recalculateEta();
      }

      if (parsedStatus == TripStatus.completed) {
        _rtdbSubscription?.cancel();
        _rtdbSubscription = null;
      }
    } catch (_) {}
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

    _attachRtdbListenerIfNeeded(trip);

    final results = await Future.wait([
      fs.getBus(trip.busId),
      fs.getStaffById(trip.driverId),
      trip.conductorId.isNotEmpty ? fs.getStaffById(trip.conductorId) : Future.value(null),
      fs.getRoute(trip.routeId),
      fs.getTenant(_activeTicket?.tenantId ?? trip.tenantId),
      fs.getTicketRequestsForTicket(widget.ticketHash),
    ]);

    final bus = (results[0] as Bus?) ??
        (trip.isBusPendingAssign ? null : SeedDataService.defaultBuses.first);
    final driver = (results[1] as UserStaff?) ??
        SeedDataService.defaultStaff.firstWhere((s) => s.role == UserRole.driver);
    final conductor = results[2] as UserStaff?;
    final route = (results[3] as BusRoute?) ?? SeedDataService.suratBardoliRoute;
    final tenant = results[4] as Tenant?;
    final reqs = results[5] as List<TicketModificationRequest>;

    if (mounted) {
      final suspendedFromTenant =
          tenant != null && (tenant.status == 'blocked' || !tenant.isActive);
      setState(() {
        _trip = trip;
        _bus = bus;
        _driver = driver;
        _conductor = conductor;
        _route = route;
        _tenant = tenant;
        _latestRequest = reqs.firstOrNull;
        if (suspendedFromTenant) {
          _isAgencySuspended = true;
        }
      });
      if (suspendedFromTenant) {
        _rtdbSubscription?.cancel();
        _rtdbSubscription = null;
      }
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

    if (mounted) {
      setState(() {
        _stopPredictions = predictions;
      });
    }
  }

  (String, String) _resolveEtaDisplay(AppL10n l10n) {
    if (_route == null && _stopPredictions.isEmpty) {
      return (l10n.calculatingEta, '');
    }
    final phase = _trackingPhase;
    final predictions = _stopPredictions;
    final dropName = _activeTicket?.dropPoint ?? '';
    final dropPred = predictions
            .where((p) => p.stop.nameGuj == dropName || p.stop.name == dropName)
            .firstOrNull ??
        predictions.where((p) => p.stop.isDropPoint).lastOrNull ??
        predictions.lastOrNull;

    String newEtaText = l10n.calculatingEta;
    String newClockText = '';
    if (phase == TripTrackingPhase.completed) {
      newEtaText = l10n.etaCompleted;
      newClockText = l10n.tripHasCompletedClock;
    } else if (phase == TripTrackingPhase.futureScheduled || phase == TripTrackingPhase.atParking) {
      if (dropPred?.estimatedArrivalTime != null) {
        newEtaText = EtaService.formatClockTime(dropPred!.estimatedArrivalTime!);
        newClockText = l10n.scheduledArrivalClock;
      } else {
        newEtaText = l10n.etaNotStarted;
      }
    } else if (_currentPosition == null) {
      newEtaText = l10n.etaWaitingGps;
      if (dropPred?.estimatedArrivalTime != null) {
        newClockText = l10n.estClockLabel(
          EtaService.formatClockTime(dropPred!.estimatedArrivalTime!),
          approx: true,
        );
      }
    } else if (dropPred != null) {
      if (dropPred.status == StopStatus.passed) {
        newEtaText = l10n.etaPassed;
        newClockText = l10n.yourStopPassed;
      } else if (dropPred.status == StopStatus.current) {
        newEtaText = l10n.etaArrived;
        newClockText = l10n.busAtThisStop;
      } else if (dropPred.etaMinutes != null) {
        newEtaText = EtaService.formatEta(dropPred.etaMinutes!);
        if (dropPred.estimatedArrivalTime != null) {
          newClockText = l10n.estClockLabel(
            EtaService.formatClockTime(dropPred.estimatedArrivalTime!),
          );
        }
      }
    }
    return (newEtaText, newClockText);
  }

  @override
  void dispose() {
    _rtdbSubscription?.cancel();
    _tenantStatusSubscription?.cancel();
    _ticketSubscription?.cancel();
    _ticketRequestSubscription?.cancel();
    _markerAnimationController?.dispose();
    super.dispose();
  }

  Color get _primaryColor => widget.themeColor ?? Colors.indigo;
  String get _seatNumber => _activeTicket?.seatNumber ?? '—';
  String get _driverPhone => _driver?.phone ?? '';
  String get _conductorPhone => _conductor?.phone ?? '';
  String get _trackingUrl =>
      _activeTicket?.trackingUrl.isNotEmpty == true
          ? _activeTicket!.trackingUrl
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
    final l10n = AppL10n.read(context);
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.noPhoneFor(label))));
      return;
    }
    final uri = Uri.parse('tel:${phone.replaceAll(' ', '')}');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.callFailed(phone))));
      }
    }
  }

  Future<void> _shareWhatsApp() async {
    final l10n = AppL10n.read(context);
    final drop = _activeTicket?.dropPoint ?? l10n.destinationFallback;
    final (etaText, _) = _resolveEtaDisplay(l10n);
    final message = l10n.shareLiveWhatsAppMsg(drop, etaText, _trackingUrl);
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
        SnackBar(content: Text(l10n.couldNotOpenWhatsApp)),
      );
    }
  }

  void _showBusGallery() {
    if (_bus == null) return;
    showBusPhotoGallerySheet(context, _bus!);
  }

  Widget _buildStopTimeline(AppL10n l10n) {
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
            StopStatus.passed => l10n.stopPassedShort,
            StopStatus.current => l10n.stopCurrentShort,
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
                TranslatedText(
                  AutoTranslateService.stopLabelSync(
                    stop,
                    AppL10n.of(context).language,
                  ),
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
    if (_isAgencySuspended) {
      final l10n = AppL10n.of(context);
      return Scaffold(
        backgroundColor: AppDesign.canvasOf(context),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: AppDesign.cardDecorationOf(context, radius: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppDesign.iconBadge(
                      icon: Icons.pause_circle_filled_rounded,
                      color: Colors.redAccent,
                      size: 56,
                      iconSize: 30,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n.ticketAgencySuspendedTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: AppDesign.inkOf(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.ticketAgencySuspendedBody,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: AppDesign.inkMutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final media = MediaQuery.sizeOf(context);
    final screenHeight = media.height;
    final isDesktopSplit = media.width >= 900;
    final fabBottom = (screenHeight * 0.44).clamp(220.0, 340.0);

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

          final l10n = AppL10n.of(context);
          final Widget mapView = _isTesting
              ? Container(color: Colors.grey.shade200, child: Center(child: Text(l10n.mapViewTesting)))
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
                    AppDesign.adaptiveMapTileLayer(
                      context,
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
                );

          final followFab = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton(
                heroTag: 'passenger_map_fullscreen_fab',
                mini: !isDesktopSplit,
                tooltip: _isFullScreenMap
                    ? l10n.exitFullscreenMapTooltip
                    : l10n.fullscreenMapTooltip,
                backgroundColor: AppDesign.surfaceOf(context),
                foregroundColor: _primaryColor,
                onPressed: () =>
                    setState(() => _isFullScreenMap = !_isFullScreenMap),
                child: Icon(
                  _isFullScreenMap
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                ),
              ),
              const SizedBox(height: 10),
              FloatingActionButton(
                heroTag: 'passenger_map_follow_fab',
                mini: !isDesktopSplit,
                tooltip: _isFollowingBus
                    ? l10n.followingBusTooltip
                    : l10n.centerOnBusTooltip,
                backgroundColor:
                    _isFollowingBus ? _primaryColor : Colors.white,
                onPressed: () {
                  setState(() => _isFollowingBus = !_isFollowingBus);
                  if (_isFollowingBus) _centerCameraOnBus();
                },
                child: Icon(
                  Icons.navigation,
                  color: _isFollowingBus ? Colors.white : Colors.grey.shade700,
                ),
              ),
            ],
          );

          if (isDesktopSplit) {
            final panelWidth = media.width >= 1240 ? 430.0 : 380.0;
            return Scaffold(
              body: Row(
              children: [
                if (!_isFullScreenMap)
                  Container(
                    width: panelWidth,
                    decoration: BoxDecoration(
                      color: AppDesign.canvasOf(context),
                      border: Border(
                        right: BorderSide(color: AppDesign.borderOf(context)),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 18,
                          offset: const Offset(4, 0),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      right: false,
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildHeaderCard(),
                                if (_buildLifecycleBanner() != null) ...[
                                  const SizedBox(height: 10),
                                  _buildLifecycleBanner()!,
                                ],
                              ],
                            ),
                          ),
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                              decoration: AppDesign.cardDecorationOf(context, radius: 22),
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(18),
                                child: _buildPanelDetails(showHandle: false),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(child: mapView),
                      Positioned(
                        bottom: 22,
                        right: 22,
                        child: followFab,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            );
          }

          return Scaffold(
            body: Stack(
            children: [
              Positioned.fill(child: mapView),
              if (!_isFullScreenMap)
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
                bottom: _isFullScreenMap ? 24 : fabBottom,
                right: 16,
                child: followFab,
              ),
              if (!_isFullScreenMap) _buildBottomPanel(),
            ],
          ),
          );
  }

  Widget _buildHeaderCard() {
    final l10n = AppL10n.of(context);
    final phase = _trackingPhase;
    final delayMin = _effectiveTrip.effectiveDelayMinutes();
    final (badgeText, badgeBg, badgeFg, headerTitle) = switch (phase) {
      TripTrackingPhase.futureScheduled => (
          l10n.badgeUpcoming,
          Colors.indigo.shade50,
          Colors.indigo.shade800,
          l10n.badgeScheduledDesc,
        ),
      TripTrackingPhase.atParking => (
          l10n.badgeAtParking,
          Colors.amber.shade50,
          Colors.amber.shade900,
          l10n.badgeAtParkingDesc,
        ),
      TripTrackingPhase.completed => (
          l10n.badgeCompleted,
          Colors.blueGrey.shade50,
          Colors.blueGrey.shade800,
          l10n.badgeCompletedDesc,
        ),
      TripTrackingPhase.live => _isGpsLost
          ? (
              l10n.badgeGpsLost,
              Colors.red.shade50,
              Colors.red.shade800,
              l10n.liveTrackingActiveDesc,
            )
          : (
              l10n.badgeLive,
              Colors.green.shade50,
              Colors.green.shade800,
              l10n.liveTrackingActiveDesc,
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
                Builder(
                  builder: (_) {
                    final resolvedBus = (_liveBusNumber?.isNotEmpty == true)
                        ? _liveBusNumber!
                        : (_bus != null && _bus!.busNumber.isNotEmpty
                            ? _bus!.busNumber
                            : l10n.busPendingTripDayBadge);
                    return Text(
                      '${l10n.tripIdBadge(widget.tripId)} • 🚌 $resolvedBus',
                      style: TextStyle(
                        color: dark ? Colors.white70 : AppDesign.inkMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    );
                  },
                ),
              ],
            ),
          ),
          LanguageSwitchButton(onDarkSurface: dark, compact: true),
          const SizedBox(width: 6),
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
                l10n.lateBadgeUpper(delayMin),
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
    final l10n = AppL10n.of(context);
    final phase = _trackingPhase;
    final effTrip = _effectiveTrip;
    final delayMin = effTrip.effectiveDelayMinutes();
    final effDep = effTrip.effectiveDepartureTime();
    final formattedScheduled = _trip != null ? EtaService.formatClockTime(_trip!.startDateTime) : '';
    final formattedEffective = EtaService.formatClockTime(effDep);

    if (phase == TripTrackingPhase.live) {
      if (_hasEmergencyUpdate) {
        final calmTitle = l10n.sosPublicUpdateTitle(_emergencyType);
        final calmDesc = _emergencyPublicMessage.isNotEmpty
            ? _emergencyPublicMessage
            : l10n.sosPublicCalmMessage(
                _emergencyType,
                _emergencyDelayMinutes > 0 ? _emergencyDelayMinutes : delayMin,
              );
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB).withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.amber.shade400),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 8)],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, color: Colors.amber.shade900, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      calmTitle,
                      style: TextStyle(
                        color: Colors.amber.shade900,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    TranslatedText(
                      calmDesc,
                      style: TextStyle(
                        color: Colors.amber.shade900.withValues(alpha: 0.88),
                        fontSize: 11.2,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }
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
                l10n.delayBannerText(delayMin, formattedScheduled, formattedEffective),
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
        ? l10n.delayNoteWithTime(delayMin, formattedScheduled, formattedEffective)
        : (formattedScheduled.isNotEmpty ? l10n.departureNoteNormal(formattedStart) : '');

    final (IconData icon, Color bg, Color fg, String title, String desc) = switch (phase) {
      TripTrackingPhase.futureScheduled => (
          Icons.event_available_rounded,
          const Color(0xFFEEF2FF),
          const Color(0xFF312E81),
          l10n.futureTripBannerTitle,
          l10n.futureTripBannerBody(formattedStart, delayNote),
        ),
      TripTrackingPhase.atParking => (
          Icons.local_parking_rounded,
          const Color(0xFFFFFBEB),
          const Color(0xFF92400E),
          l10n.atParkingBannerTitle(delayMin),
          l10n.atParkingBannerBody(delayNote),
        ),
      TripTrackingPhase.completed => (
          Icons.check_circle_rounded,
          const Color(0xFFF1F5F9),
          const Color(0xFF334155),
          l10n.completedBannerTitle,
          l10n.completedBannerBody,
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
            child: _buildPanelDetails(showHandle: true),
          ),
        );
      },
    );
  }

  Widget _buildPanelDetails({required bool showHandle}) {
    final l10n = AppL10n.of(context);
    final (etaText, etaClockText) = _resolveEtaDisplay(l10n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHandle) ...[
          Center(
            child: Container(
              width: 40, height: 5,
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
            ),
          ),
          const SizedBox(height: 14),
        ],
        Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.estimatedArrivalUpper, style: const TextStyle(color: Colors.grey, fontSize: 9, fontWeight: FontWeight.bold)),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  etaText.split(' ').first,
                                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: _primaryColor),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  etaText.contains(' ') ? etaText.substring(etaText.indexOf(' ') + 1) : '',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          if (_activeTicket?.dropPoint.isNotEmpty == true)
                            TranslatedText(
                              _activeTicket!.dropPoint,
                              formatter: (tx) => l10n.toDropPointLine(tx, etaClockText),
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            )
                          else if (etaClockText.isNotEmpty)
                            Text(
                              etaClockText,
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
                                Text(l10n.speedUpper, style: const TextStyle(color: Colors.indigo, fontSize: 8, fontWeight: FontWeight.bold)),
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
                              Text(l10n.seatUpper, style: const TextStyle(color: Colors.white70, fontSize: 8.5, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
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
                Builder(
                  builder: (_) {
                    final resolvedBus = (_liveBusNumber?.isNotEmpty == true)
                        ? _liveBusNumber!
                        : (_bus != null && _bus!.busNumber.isNotEmpty
                            ? _bus!.busNumber
                            : '');
                    final hasTicketFare =
                        _activeTicket != null && _activeTicket!.effectiveTotalFare > 0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          AppDesign.statusBadge(
                            label: resolvedBus.isNotEmpty
                                ? '🚌 $resolvedBus'
                                : '🚌 ${l10n.busPendingTripDayBadge}',
                            color: resolvedBus.isNotEmpty
                                ? _primaryColor
                                : Colors.amber.shade800,
                          ),
                          if (hasTicketFare)
                            AppDesign.statusBadge(
                              label: _activeTicket!.isFullyPaid
                                  ? '${l10n.paidBadgeWord} ₹${_activeTicket!.paidAmount.toStringAsFixed(0)}'
                                  : l10n.paidVsDueSummary(
                                      _activeTicket!.effectiveTotalFare,
                                      _activeTicket!.paidAmount,
                                      _activeTicket!.balanceDue,
                                    ),
                              color: _activeTicket!.isFullyPaid
                                  ? AppDesign.emerald
                                  : Colors.deepOrange.shade700,
                            ),
                          if (_activeTicket != null && _activeTicket!.discountAmount > 0)
                            AppDesign.statusBadge(
                              label: l10n.discountBadgeText(
                                _activeTicket!.discountAmount,
                                _activeTicket!.discountLabel,
                              ),
                              color: AppDesign.emerald,
                            ),
                        ],
                      ),
                    );
                  },
                ),
                if (_activeTicket?.isCancelled == true) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppDesign.coral.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppDesign.coral.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.ticketCancelledBannerTitle,
                          style: const TextStyle(
                            color: AppDesign.coral,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          l10n.ticketCancelledBannerDesc(
                            _activeTicket!.cancellationFee,
                            _activeTicket!.refundAmount,
                            _activeTicket!.refundStatus == RefundStatus.refunded
                                ? l10n.refundPaidChip(_activeTicket!.refundMethod)
                                : l10n.refundPendingChip,
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppDesign.inkOf(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (_latestRequest != null) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppDesign.amber.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppDesign.amber.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              l10n.requestStatusLine(
                                _latestRequest!.type.name,
                                _latestRequest!.status.name.toUpperCase(),
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (_latestRequest!.isLimitReached
                                        ? AppDesign.coral
                                        : AppDesign.royalIndigo)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                l10n.requestAttemptsChip(
                                  _latestRequest!.requestCount,
                                  TicketModificationRequest
                                      .maxRequestsPerTicket,
                                ),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: _latestRequest!.isLimitReached
                                      ? AppDesign.coral
                                      : AppDesign.royalIndigo,
                                ),
                              ),
                            ),
                            if (_latestRequest!.requestsLocked)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      AppDesign.coral.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  l10n.requestsLockedBadge,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppDesign.coral,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (_latestRequest!.requestsLocked) ...[
                          const SizedBox(height: 3),
                          Text(
                            l10n.passengerReqLockedMsg,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppDesign.coral,
                            ),
                          ),
                        ] else if (_latestRequest!.isLimitReached) ...[
                          const SizedBox(height: 3),
                          Text(
                            l10n.passengerReqLimitReachedMsg,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppDesign.coral,
                            ),
                          ),
                        ],
                        if ((_latestRequest!.resolutionNote.isNotEmpty
                                ? _latestRequest!.resolutionNote
                                : _latestRequest!.reason)
                            .trim()
                            .isNotEmpty) ...[
                          const SizedBox(height: 2),
                          TranslatedText(
                            _latestRequest!.resolutionNote.isNotEmpty
                                ? _latestRequest!.resolutionNote
                                : _latestRequest!.reason,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppDesign.inkMutedOf(context),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                Text(l10n.routeTimelineLabel, style: TextStyle(fontWeight: FontWeight.bold, color: _primaryColor, fontSize: 12)),
                const SizedBox(height: 8),
                _buildStopTimeline(l10n),
                const Divider(height: 20),
                Row(
                  children: [
                    Expanded(child: _crewTile(_driver?.name ?? l10n.driverRole, l10n.driverRole, _driverPhone)),
                    const SizedBox(width: 10),
                    Expanded(child: _crewTile(_conductor?.name ?? l10n.conductorRole, l10n.conductorRole, _conductorPhone)),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.photo_library_outlined, size: 17),
                        label: Text(l10n.busPhotosBtn, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                        onPressed: _showBusGallery,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppDesign.primaryButton(
                        label: l10n.shareLiveLinkBtn,
                        color: const Color(0xFF16A34A),
                        icon: Icons.share_rounded,
                        height: 46,
                        onPressed: _shareWhatsApp,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.directions_rounded, size: 17),
                    label: Text(
                      l10n.navigateToPickupBtn,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: _openPickupDirections,
                  ),
                ),
                if (_activeTicket != null &&
                    !_activeTicket!.isCancelled &&
                    (_tenant?.cancellationPolicy.allowPassengerRequests ??
                        true) &&
                    !(_latestRequest?.requestsLocked ?? false) &&
                    !(_latestRequest?.isLimitReached ?? false)) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_calendar_rounded, size: 17),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppDesign.coral,
                        side: BorderSide(
                          color: AppDesign.coral.withValues(alpha: 0.38),
                        ),
                      ),
                      label: Text(
                        l10n.cancelOrModifyBtn,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: _showModifyOrCancelSheet,
                    ),
                  ),
                ],
              ],
            );
  }

  Widget _crewTile(String name, String role, String phone) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppDesign.surfaceSubtleOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppDesign.borderOf(context)),
      ),
      child: Row(
        children: [
          AppDesign.iconBadge(icon: Icons.person_rounded, color: _primaryColor, size: 34, iconSize: 17, radius: 10),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: AppDesign.inkOf(context)), overflow: TextOverflow.ellipsis),
                Text(role, style: TextStyle(color: AppDesign.inkMutedOf(context), fontSize: 10.5, fontWeight: FontWeight.w600)),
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

  Future<void> _openPickupDirections() async {
    final route = _route ?? SeedDataService.suratRirampurRoute;
    final bLower = (_activeTicket?.boardingPoint ?? '').trim().toLowerCase();
    RouteStop? matched;
    if (bLower.isNotEmpty) {
      for (final s in route.stops) {
        if (s.name.trim().toLowerCase() == bLower ||
            s.nameGuj.trim().toLowerCase() == bLower ||
            s.name.toLowerCase().contains(bLower)) {
          matched = s;
          break;
        }
      }
    }
    matched ??= route.stops.isNotEmpty ? route.stops.first : null;
    final uri = matched != null &&
            (matched.latitude != 0 || matched.longitude != 0)
        ? Uri.parse(
            'https://www.google.com/maps/dir/?api=1&destination=${matched.latitude},${matched.longitude}',
          )
        : Uri.parse(
            'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(_activeTicket?.boardingPoint ?? route.origin)}',
          );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Future<void> _showModifyOrCancelSheet() async {
    final ticket = _activeTicket;
    if (ticket == null) return;
    final latest = _latestRequest;
    final l10n = AppL10n.read(context);
    if (latest != null) {
      if (latest.requestsLocked) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.passengerReqLockedMsg)),
        );
        return;
      }
      if (latest.isLimitReached) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.passengerReqLimitReachedMsg)),
        );
        return;
      }
      final remSec = latest.cooldownRemainingSeconds();
      if (remSec > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.passengerReqCooldownMsg(remSec ~/ 60, remSec % 60),
            ),
          ),
        );
        return;
      }
    }
    final policy =
        _tenant?.cancellationPolicy ?? const CancellationPolicy();
    final dep = _effectiveTrip.effectiveDepartureTime();

    final submitted = await showModalBottomSheet<TicketModificationRequest>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ModifyCancelSheet(
        ticket: ticket,
        policy: policy,
        departureTime: dep,
        primaryColor: _primaryColor,
        latestRequest: latest,
      ),
    );

    if (submitted != null && mounted) {
      setState(() => _latestRequest = submitted);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppDesign.emerald,
          content: Text(AppL10n.read(context).requestSentSuccessSnack),
        ),
      );
    }
  }
}

class _ModifyCancelSheet extends StatefulWidget {
  final Ticket ticket;
  final CancellationPolicy policy;
  final DateTime departureTime;
  final Color primaryColor;
  final TicketModificationRequest? latestRequest;

  const _ModifyCancelSheet({
    required this.ticket,
    required this.policy,
    required this.departureTime,
    required this.primaryColor,
    this.latestRequest,
  });

  @override
  State<_ModifyCancelSheet> createState() => _ModifyCancelSheetState();
}

class _ModifyCancelSheetState extends State<_ModifyCancelSheet> {
  TicketRequestType _selectedType = TicketRequestType.cancel;
  final _seatCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _seatCtrl.dispose();
    _dateCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final quote = widget.policy.calculateQuote(
      fareAmount: widget.ticket.fareAmount,
      departureTime: widget.departureTime,
      isScanned: widget.ticket.isScanned,
    );
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.requestModifyCancelTitle,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppDesign.coral.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.slabTierLabel(quote.tier.name, quote.hoursRemaining),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppDesign.coral,
                    ),
                  ),
                  if (widget.ticket.fareAmount > 0)
                    Text(
                      '${l10n.cancellationFeePctLabel(quote.feePercent)}: ₹${quote.cancellationFee.toStringAsFixed(0)} • ${l10n.refundAmountLabel}: ₹${quote.refundAmount.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  selected: _selectedType == TicketRequestType.cancel,
                  label: Text(l10n.reqCancelOpt),
                  onSelected: (_) =>
                      setState(() => _selectedType = TicketRequestType.cancel),
                ),
                ChoiceChip(
                  selected: _selectedType == TicketRequestType.seatChange,
                  label: Text(l10n.reqSeatChangeOpt),
                  onSelected: (_) => setState(
                      () => _selectedType = TicketRequestType.seatChange),
                ),
                ChoiceChip(
                  selected: _selectedType == TicketRequestType.reschedule,
                  label: Text(l10n.reqRescheduleOpt),
                  onSelected: (_) => setState(
                      () => _selectedType = TicketRequestType.reschedule),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_selectedType == TicketRequestType.seatChange) ...[
              TextField(
                controller: _seatCtrl,
                decoration: InputDecoration(
                  labelText: l10n.preferredSeatsFieldLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_selectedType == TicketRequestType.reschedule) ...[
              TextField(
                controller: _dateCtrl,
                decoration: InputDecoration(
                  labelText: l10n.preferredDateTripFieldLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _reasonCtrl,
              decoration: InputDecoration(
                labelText: l10n.passengerReasonFieldLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            AppDesign.primaryButton(
              label: l10n.submitRequestToAgencyBtn,
              color: widget.primaryColor,
              loading: _submitting,
              onPressed: () async {
                setState(() => _submitting = true);
                final req = TicketModificationRequest(
                  id: 'REQ_${widget.ticket.id}',
                  ticketId: widget.ticket.id,
                  tenantId: widget.ticket.tenantId,
                  tripId: widget.ticket.tripId,
                  type: _selectedType,
                  passengerName: widget.ticket.passengerName,
                  passengerPhone: widget.ticket.passengerPhone,
                  currentSeat: widget.ticket.seatNumber,
                  requestedSeats: _seatCtrl.text.trim(),
                  requestedDateOrTrip: _dateCtrl.text.trim(),
                  reason: _reasonCtrl.text.trim(),
                  estimatedFee: quote.cancellationFee,
                  estimatedRefund: quote.refundAmount,
                  createdAt: DateTime.now(),
                );
                try {
                  final saved =
                      await FirestoreService.instance.submitTicketRequest(req);
                  if (context.mounted) Navigator.pop(context, saved);
                } catch (e) {
                  if (mounted) {
                    setState(() => _submitting = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to submit request: $e')),
                    );
                  }
                }
              },
            ),
          ],
        ),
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
