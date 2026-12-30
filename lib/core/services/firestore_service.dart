import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' show Random;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting, VoidCallback;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart' show FirebaseDatabase;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

class _CacheEntry<T> {
  final T value;
  final DateTime expiresAt;

  const _CacheEntry(this.value, this.expiresAt);

  bool get isValid => DateTime.now().isBefore(expiresAt);
}

/// Lightweight client-side counters tracking Firestore/RTDB optimization savings.
class FirebaseQueryMetrics {
  int cacheHits = 0;
  int coalescedRequests = 0;
  int networkQueries = 0;
  int rtdbWritesSaved = 0;

  void reset() {
    cacheHits = 0;
    coalescedRequests = 0;
    networkQueries = 0;
    rtdbWritesSaved = 0;
  }
}

/// Central Firestore data access with TTL caching, in-flight request deduplication,
/// server-side count aggregations, and offline persistence fallback.
class FirestoreService {
  FirestoreService._();
  static final FirestoreService instance = FirestoreService._();

  static final FirebaseQueryMetrics metrics = FirebaseQueryMetrics();
  static bool _persistenceConfigured = false;

  static FirebaseFirestore get database {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return FirebaseFirestore.instance;
    }
    try {
      final instance = FirebaseFirestore.instanceFor(
        app: Firebase.app(),
        databaseId: 'bus-service',
      );
      _configurePersistenceOnce(instance);
      return instance;
    } catch (_) {
      final instance = FirebaseFirestore.instance;
      _configurePersistenceOnce(instance);
      return instance;
    }
  }

  static void _configurePersistenceOnce(FirebaseFirestore db) {
    if (_persistenceConfigured) return;
    _persistenceConfigured = true;
    try {
      db.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
    } catch (_) {
      // Ignore if Firestore already started or Web persistence is already active
    }
  }

  FirebaseFirestore? get _db {
    if (_isTesting) return null;
    try {
      return FirestoreService.database;
    } catch (_) {
      return null;
    }
  }

  bool get _isTesting => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  // Cost-saving TTL cache & in-flight request deduplication
  static const Duration _staticDataTtl = Duration(minutes: 20);
  static const Duration _staffTtl = Duration(minutes: 10);
  static const Duration _dynamicTripTtl = Duration(seconds: 60);
  static const Duration _ticketTtl = Duration(seconds: 45);

  final Map<String, _CacheEntry<dynamic>> _ttlCache = {};
  final Map<String, Future<dynamic>> _inFlight = {};
  final Map<String, int> _persistentExpiries = {};
  final Map<String, _SharedTripTicketStream> _sharedTicketStreams = {};
  final Map<String, _SharedTenantRequestsStream> _sharedRequestStreams = {};
  String? _sessionTenantId;

  /// Binds the active authenticated user's tenantId so tenant-scoped Firestore rules
  /// are satisfied automatically on trip-level ticket queries.
  void setSessionTenantId(String? tenantId) {
    final cleaned = tenantId?.trim();
    _sessionTenantId = (cleaned == null || cleaned.isEmpty) ? null : cleaned;
  }

  String? _resolveTenantIdForTrip(String tripId, String? explicitTenantId) {
    if (explicitTenantId != null && explicitTenantId.trim().isNotEmpty) {
      return explicitTenantId.trim();
    }
    final localTrip = _localTrips.where((t) => t.id == tripId).firstOrNull;
    if (localTrip != null && localTrip.tenantId.isNotEmpty) {
      return localTrip.tenantId;
    }
    return _sessionTenantId;
  }
  static const String _persistentTtlPrefsKey = 'firestore_persistent_ttl_v1';
  static const Duration _persistentStaticTtl = Duration(minutes: 15);
  static const Duration _persistentTenantDocTtl = Duration(minutes: 5);
  static const Duration _persistentStaffTtl = Duration(minutes: 10);

  @visibleForTesting
  void clearMemoryCache({bool clearPersistent = true}) {
    _ttlCache.clear();
    _inFlight.clear();
    for (final s in _sharedTicketStreams.values) {
      s.dispose();
    }
    _sharedTicketStreams.clear();
    if (clearPersistent) {
      _persistentExpiries.clear();
      unawaited(
        SharedPreferences.getInstance()
            .then((p) => p.remove(_persistentTtlPrefsKey))
            .catchError((_) => false),
      );
    }
  }

  bool _isPersistentFresh(String key) {
    final expMs = _persistentExpiries[key];
    if (expMs == null) return false;
    if (DateTime.now().millisecondsSinceEpoch < expMs) {
      return true;
    }
    _persistentExpiries.remove(key);
    return false;
  }

  Future<void> _markPersistentFresh(
    String key,
    Duration ttl, {
    bool save = true,
  }) async {
    _persistentExpiries[key] = DateTime.now().add(ttl).millisecondsSinceEpoch;
    if (save) await _savePersistentExpiries();
  }

  Future<void> _savePersistentExpiries() async {
    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      _persistentExpiries.removeWhere((_, exp) => exp <= nowMs);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_persistentTtlPrefsKey, jsonEncode(_persistentExpiries));
    } catch (_) {}
  }

  @visibleForTesting
  Future<void> markPersistentFreshForTest(String key, Duration ttl) async {
    await _ensureLocalDbInitialized();
    await _markPersistentFresh(key, ttl);
  }

  Future<T> _cachedFetch<T>({
    required String key,
    required Duration ttl,
    required Future<T> Function() loader,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final hit = _ttlCache[key];
      if (hit != null && hit.isValid && hit.value is T) {
        metrics.cacheHits++;
        return hit.value as T;
      }
      final existingFlight = _inFlight[key];
      if (existingFlight != null) {
        metrics.coalescedRequests++;
        return (await existingFlight) as T;
      }
    }

    final future = loader();
    _inFlight[key] = future;
    try {
      final result = await future;
      _ttlCache[key] = _CacheEntry<T>(result, DateTime.now().add(ttl));
      return result;
    } finally {
      _inFlight.remove(key);
    }
  }

  void _invalidatePrefix(String prefix) {
    _ttlCache.removeWhere((k, _) => k.startsWith(prefix));
  }

  /// Patches an already-valid cached list in-place while preserving remaining TTL.
  /// Avoids wiping the cache on single-item writes so subsequent UI reloads cost 0 reads.
  void _patchListCache<T>(String key, List<T> Function(List<T> current) updater) {
    final entry = _ttlCache[key];
    if (entry != null && entry.isValid && entry.value is List<T>) {
      _ttlCache[key] = _CacheEntry<List<T>>(
        updater(List<T>.from(entry.value as List<T>)),
        entry.expiresAt,
      );
    }
  }

  /// Patches all valid cached lists matching [prefix] in-place.
  void _patchPrefixListCache<T>(
    String prefix,
    List<T> Function(List<T> current) updater,
  ) {
    final matchingKeys = _ttlCache.keys.where((k) => k.startsWith(prefix)).toList();
    for (final key in matchingKeys) {
      _patchListCache<T>(key, updater);
    }
  }

  /// Adjusts cached ticket count in-place when valid to avoid extra `count()` queries.
  void _adjustTicketCountCache(int delta) {
    if (delta == 0) return;
    final entry = _ttlCache['tickets:count'];
    if (entry != null && entry.isValid && entry.value is int) {
      final next = (entry.value as int) + delta;
      _ttlCache['tickets:count'] = _CacheEntry<int>(
        next < 0 ? 0 : next,
        entry.expiresAt,
      );
    }
  }

  // Local persistence cache
  static List<Tenant> _localTenants = [];
  static List<UserStaff> _localStaff = [];
  static Map<String, String> _localPins = {};
  static List<Bus> _localBuses = [];
  static List<Trip> _localTrips = [];
  static List<BusRoute> _localRoutes = [];
  static List<Ticket> _localTickets = [];
  static List<TicketModificationRequest> _localTicketRequests = [];
  static List<SubscriptionPlan> _localPlans = [];
  static bool _localDbInitialized = false;

  Future<void> _ensureLocalDbInitialized() async {
    if (_localDbInitialized) return;

    if (_isTesting) {
      _localTenants = [
        Tenant(
          id: SeedDataService.defaultTenantId,
          name: 'Demo Travel Agency (Surat)',
          themeColorHex: '#3F51B5',
          isActive: true,
          createdAt: DateTime.now(),
          status: 'approved',
        ),
      ];
      _localStaff = List.from(SeedDataService.defaultStaff);
      _localPins = {
        'D101': '1234',
        'C201': '1234',
        'D102': '1234',
        'C202': '1234',
      };
      _localBuses = List.from(SeedDataService.defaultBuses);
      _localTrips = List.from(SeedDataService.defaultTrips);
      _localRoutes = [
        SeedDataService.suratBardoliRoute,
        SeedDataService.suratRirampurRoute,
      ];
      _localTickets = [];
      _localTicketRequests = [];
      _localPlans = List.from(SubscriptionPlan.defaultPlans);
      _localDbInitialized = true;
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();

      final tenantsJson = prefs.getString('local_tenants');
      if (tenantsJson != null) {
        final List<dynamic> list = jsonDecode(tenantsJson);
        _localTenants = list.map((item) => Tenant.fromJson(item)).toList();
      } else {
        _localTenants = [
          Tenant(
            id: SeedDataService.defaultTenantId,
            name: 'Demo Travel Agency (Surat)',
            themeColorHex: '#3F51B5',
            isActive: true,
            createdAt: DateTime.now(),
            status: 'approved',
          ),
        ];
      }

      final staffJson = prefs.getString('local_staff');
      if (staffJson != null) {
        final List<dynamic> list = jsonDecode(staffJson);
        _localStaff = list.map((item) => UserStaff.fromJson(item)).toList();
      } else {
        _localStaff = List.from(SeedDataService.defaultStaff);
      }

      if (_isTesting) {
        _localPins = {
          'D101': '1234',
          'C201': '1234',
          'D102': '1234',
          'C202': '1234',
        };
      } else {
        // Never store staff PINs in browser/app storage; scrub any legacy key.
        _localPins = {};
        if (prefs.containsKey('local_pins')) {
          await prefs.remove('local_pins');
        }
      }

      final busesJson = prefs.getString('local_buses');
      if (busesJson != null) {
        final List<dynamic> list = jsonDecode(busesJson);
        _localBuses = list.map((item) => Bus.fromJson(item)).toList();
      } else {
        _localBuses = List.from(SeedDataService.defaultBuses);
      }

      final tripsJson = prefs.getString('local_trips');
      if (tripsJson != null) {
        final List<dynamic> list = jsonDecode(tripsJson);
        _localTrips = list.map((item) => Trip.fromJson(item)).toList();
      } else {
        _localTrips = List.from(SeedDataService.defaultTrips);
      }

      final routesJson = prefs.getString('local_routes');
      if (routesJson != null) {
        final List<dynamic> list = jsonDecode(routesJson);
        _localRoutes = list
            .map((item) => BusRoute.fromJson(Map<String, dynamic>.from(item)))
            .toList();
      } else {
        _localRoutes = [
          SeedDataService.suratBardoliRoute,
          SeedDataService.suratRirampurRoute,
        ];
      }

      final ticketsJson = prefs.getString('local_tickets');
      if (ticketsJson != null) {
        final List<dynamic> list = jsonDecode(ticketsJson);
        _localTickets = list.map((item) => Ticket.fromJson(item)).toList();
      } else {
        _localTickets = [];
      }

      final requestsJson = prefs.getString('local_ticket_requests');
      if (requestsJson != null) {
        final List<dynamic> list = jsonDecode(requestsJson);
        _localTicketRequests = list
            .map((item) =>
                TicketModificationRequest.fromJson(Map<String, dynamic>.from(item)))
            .toList();
      } else {
        _localTicketRequests = [];
      }

      final ttlJson = prefs.getString(_persistentTtlPrefsKey);
      if (ttlJson != null) {
        final Map<String, dynamic> map = jsonDecode(ttlJson);
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        map.forEach((k, v) {
          if (v is num && v.toInt() > nowMs) {
            _persistentExpiries[k] = v.toInt();
          }
        });
      }

      final plansJson = prefs.getString('local_plans');
      if (plansJson != null) {
        final List<dynamic> list = jsonDecode(plansJson);
        _localPlans = list
            .map((item) =>
                SubscriptionPlan.fromJson(Map<String, dynamic>.from(item)))
            .toList();
      } else {
        _localPlans = List.from(SubscriptionPlan.defaultPlans);
      }

      _localDbInitialized = true;
    } catch (_) {
      if (_localTenants.isEmpty) {
        _localTenants = [
          Tenant(
            id: SeedDataService.defaultTenantId,
            name: 'Demo Travel Agency (Surat)',
            themeColorHex: '#3F51B5',
            isActive: true,
            createdAt: DateTime.now(),
            status: 'approved',
          ),
        ];
      }
      if (_localStaff.isEmpty) {
        _localStaff = List.from(SeedDataService.defaultStaff);
      }
      if (_isTesting && _localPins.isEmpty) {
        _localPins = {
          'D101': '1234',
          'C201': '1234',
          'D102': '1234',
          'C202': '1234',
        };
      }
      if (_localBuses.isEmpty) {
        _localBuses = List.from(SeedDataService.defaultBuses);
      }
      if (_localTrips.isEmpty) {
        _localTrips = List.from(SeedDataService.defaultTrips);
      }
      if (_localRoutes.isEmpty) {
        _localRoutes = [
          SeedDataService.suratBardoliRoute,
          SeedDataService.suratRirampurRoute,
        ];
      }
      if (_localPlans.isEmpty) {
        _localPlans = List.from(SubscriptionPlan.defaultPlans);
      }
      _localDbInitialized = true;
    }
  }

  Future<void> _saveLocalPlans() async {
    if (_isTesting) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'local_plans',
        jsonEncode(_localPlans.map((p) => p.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _saveLocalTenants() async {
    if (_isTesting) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('local_tenants', jsonEncode(_localTenants.map((t) => t.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> _saveLocalStaff() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('local_staff', jsonEncode(_localStaff.map((s) => s.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> _saveLocalBuses() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('local_buses', jsonEncode(_localBuses.map((b) => b.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> _saveLocalTrips() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('local_trips', jsonEncode(_localTrips.map((t) => t.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> _saveLocalRoutes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('local_routes', jsonEncode(_localRoutes.map((r) => r.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> _saveLocalTickets() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('local_tickets', jsonEncode(_localTickets.map((t) => t.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> _saveLocalTicketRequests() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'local_ticket_requests',
        jsonEncode(_localTicketRequests.map((r) => r.toJson()).toList()),
      );
    } catch (_) {}
  }

  // ── Buses ──────────────────────────────────────────────────────────

  Future<List<Bus>> getBuses(String tenantId, {bool forceRefresh = false}) {
    return _cachedFetch<List<Bus>>(
      key: 'buses:$tenantId',
      ttl: _staticDataTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        if (!forceRefresh && _isPersistentFresh('buses:$tenantId')) {
          metrics.cacheHits++;
          final local = _localBuses.where((b) => b.tenantId == tenantId).toList();
          for (final b in local) {
            _ttlCache['bus:${b.id}'] = _CacheEntry<Bus>(b, DateTime.now().add(_staticDataTtl));
          }
          return local;
        }
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final snap = await db
                .collection('buses')
                .where('tenantId', isEqualTo: tenantId)
                .limit(100)
                .get();
            final list = snap.docs.map((d) => Bus.fromJson({...d.data(), 'id': d.id})).toList();
            _localBuses.removeWhere((b) => b.tenantId == tenantId);
            _localBuses.addAll(list);
            for (final b in list) {
              _ttlCache['bus:${b.id}'] = _CacheEntry<Bus>(b, DateTime.now().add(_staticDataTtl));
              await _markPersistentFresh('bus:${b.id}', _persistentStaticTtl, save: false);
            }
            await _saveLocalBuses();
            await _markPersistentFresh('buses:$tenantId', _persistentStaticTtl);
            if (list.isNotEmpty) return list;
          } catch (_) {}
        }
        final local = _localBuses.where((b) => b.tenantId == tenantId).toList();
        for (final b in local) {
          _ttlCache['bus:${b.id}'] = _CacheEntry<Bus>(b, DateTime.now().add(_staticDataTtl));
        }
        return local;
      },
    );
  }

  /// Single-document bus lookup — avoids scanning an entire agency's fleet.
  Future<Bus?> getBus(String busId, {bool forceRefresh = false}) {
    if (Trip.isTbaBusId(busId)) {
      final isSeater = busId == Trip.tbaSeaterBusId;
      return Future.value(
        Bus(
          id: busId.isEmpty ? Trip.tbaSleeperBusId : busId,
          busNumber: '',
          tenantId: _sessionTenantId ?? '',
          totalSeats: isSeater ? 40 : 36,
          layoutType: isSeater ? BusLayoutType.seater : BusLayoutType.sleeper,
        ),
      );
    }
    return _cachedFetch<Bus?>(
      key: 'bus:$busId',
      ttl: _staticDataTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        if (!forceRefresh && _isPersistentFresh('bus:$busId')) {
          metrics.cacheHits++;
          return _localBuses.where((b) => b.id == busId).firstOrNull;
        }
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final doc = await db.collection('buses').doc(busId).get();
            if (doc.exists && doc.data() != null) {
              final bus = Bus.fromJson({...doc.data()!, 'id': doc.id});
              _localBuses.removeWhere((b) => b.id == busId);
              _localBuses.add(bus);
              await _saveLocalBuses();
              await _markPersistentFresh('bus:$busId', _persistentStaticTtl);
              return bus;
            }
          } catch (_) {}
        }
        return _localBuses.where((b) => b.id == busId).firstOrNull;
      },
    );
  }

  Future<void> addBus(Bus bus) async {
    await _ensureLocalDbInitialized();
    final isExisting = _localBuses.any((b) => b.id == bus.id);
    if (!isExisting) {
      final tenant =
          _localTenants.where((t) => t.id == bus.tenantId).firstOrNull ??
              await getTenant(bus.tenantId);
      if (tenant != null) {
        if (tenant.isPlanExpired) {
          throw Exception(
            'Subscription plan expired (${tenant.planName.isNotEmpty ? tenant.planName : "Agency"}). Please contact App Owner to renew.',
          );
        }
        if (tenant.hasBusLimit) {
          final existingCount =
              _localBuses.where((b) => b.tenantId == bus.tenantId).length;
          if (existingCount >= tenant.maxBuses) {
            throw Exception(
              'Bus limit reached ($existingCount/${tenant.maxBuses} buses on ${tenant.planName.isNotEmpty ? tenant.planName : "current"} plan). Upgrade plan with App Owner to add more buses.',
            );
          }
        }
      }
    }
    _localBuses.removeWhere((b) => b.id == bus.id);
    _localBuses.add(bus);
    await _saveLocalBuses();
    _ttlCache['bus:${bus.id}'] = _CacheEntry<Bus>(bus, DateTime.now().add(_staticDataTtl));
    _patchListCache<Bus>('buses:${bus.tenantId}', (list) {
      list.removeWhere((b) => b.id == bus.id);
      list.add(bus);
      return list;
    });
    final db = _db;
    if (db != null) {
      await db.collection('buses').doc(bus.id).set(bus.toJson());
    }
  }

  /// Deletes a bus from Firestore & local cache and patches tenant bus cache in-place.
  Future<void> deleteBus(String busId, {String? tenantId}) async {
    await _ensureLocalDbInitialized();
    final resolvedTenantId =
        tenantId ?? _localBuses.where((b) => b.id == busId).firstOrNull?.tenantId;
    _localBuses.removeWhere((b) => b.id == busId);
    await _saveLocalBuses();
    _ttlCache.remove('bus:$busId');
    _persistentExpiries.remove('bus:$busId');
    if (resolvedTenantId != null) {
      _patchListCache<Bus>('buses:$resolvedTenantId', (list) {
        list.removeWhere((b) => b.id == busId);
        return list;
      });
    } else {
      _patchPrefixListCache<Bus>('buses:', (list) {
        list.removeWhere((b) => b.id == busId);
        return list;
      });
    }
    final db = _db;
    if (db != null) {
      await db.collection('buses').doc(busId).delete();
    }
  }

  // ── Full-Bus Tour Charter Bookings (0 extra quota) ──────────────────

  Future<Bus?> _findBusForTenant(String tenantId, String busId) async {
    final cachedLocal = _localBuses.where((b) => b.id == busId).firstOrNull;
    if (cachedLocal != null) return cachedLocal;
    final fleet = await getBuses(tenantId);
    return fleet.where((b) => b.id == busId).firstOrNull ?? await getBus(busId);
  }

  Future<Bus> _persistBusCharters(
    Bus bus,
    List<BusCharterBooking> updatedCharters,
  ) async {
    final updatedBus = bus.copyWith(charterBookings: updatedCharters);
    _localBuses.removeWhere((b) => b.id == bus.id);
    _localBuses.add(updatedBus);
    await _saveLocalBuses();
    _ttlCache['bus:${bus.id}'] =
        _CacheEntry<Bus>(updatedBus, DateTime.now().add(_staticDataTtl));
    _patchListCache<Bus>('buses:${bus.tenantId}', (list) {
      list.removeWhere((b) => b.id == bus.id);
      list.add(updatedBus);
      return list;
    });
    await _markPersistentFresh('bus:${bus.id}', _persistentStaticTtl, save: false);
    await _markPersistentFresh('buses:${bus.tenantId}', _persistentStaticTtl);

    final db = _db;
    if (db != null) {
      await db.collection('buses').doc(bus.id).update({
        'charterBookings': updatedCharters.map((c) => c.toJson()).toList(),
      });
    }
    return updatedBus;
  }

  /// Books a full bus for a multi-day or single-day tour charter.
  /// Validates:
  /// 1) Start/End dates and deposit <= total fare.
  /// 2) No overlapping active charter on [busId].
  /// 3) No active scheduled/live trip on [busId] in that date range with booked seats.
  Future<Bus> bookBusCharter({
    required String tenantId,
    required String busId,
    required DateTime startDate,
    required DateTime endDate,
    required String customerName,
    required String customerPhone,
    String origin = '',
    List<String> viaStops = const [],
    required String destination,
    String selectedRoadSummary = '',
    double distanceKm = 0.0,
    int durationMinutes = 0,
    String departureTime = '',
    bool isRoundTrip = false,
    String notes = '',
    required double totalAmount,
    double advancePaid = 0.0,
    double commissionPercent = 0.0,
    String branchId = '',
    String branchName = '',
    bool confirmedWithAgency = false,
  }) async {
    await _ensureLocalDbInitialized();
    final start = BusCharterBooking.dateOnly(startDate);
    final end = BusCharterBooking.dateOnly(endDate);
    if (end.isBefore(start)) {
      throw Exception('End date cannot be before start date.');
    }
    if (totalAmount <= 0) {
      throw Exception('Tour charter amount must be greater than ₹0.');
    }
    if (advancePaid < 0) {
      throw Exception('Advance deposit cannot be negative.');
    }
    if (advancePaid > totalAmount + 0.001) {
      throw Exception(
        'Advance deposit (₹${advancePaid.toStringAsFixed(0)}) cannot exceed total charter fare (₹${totalAmount.toStringAsFixed(0)}).',
      );
    }
    if (Trip.isTbaBusId(busId)) {
      throw Exception('Select an actual bus for full-bus tour charter.');
    }

    final bus = await _findBusForTenant(tenantId, busId);
    if (bus == null) {
      throw Exception('Bus not found.');
    }

    final overlap = bus.charterOverlappingRange(start, end);
    if (overlap != null) {
      throw Exception(
        'Bus ${bus.busNumber} is already booked for tour (${overlap.destination}) from ${BusCharterBooking.dateKey(overlap.startDate)} to ${BusCharterBooking.dateKey(overlap.endDate)}.',
      );
    }

    // Check if any scheduled/live trip using this bus on overlapping dates already has booked seats
    final trips = await getTrips(tenantId);
    for (final trip in trips) {
      if (trip.busId != busId || trip.status == TripStatus.completed) continue;
      final tripDay = BusCharterBooking.dateOnly(trip.startDateTime);
      if (!tripDay.isBefore(start) && !tripDay.isAfter(end)) {
        final seats = await getBookedSeats(trip.id, tenantId: tenantId);
        if (seats.isNotEmpty) {
          throw Exception(
            'Bus ${bus.busNumber} already has ${seats.length} booked seat(s) on ${BusCharterBooking.dateKey(tripDay)} (Trip ${trip.id}). Clear/reassign that trip first.',
          );
        }
      }
    }

    final safePct = commissionPercent.clamp(0.0, 100.0).toDouble();
    final commAmt = (totalAmount * safePct / 100.0).roundToDouble();
    final charter = BusCharterBooking(
      id: 'chr_${DateTime.now().millisecondsSinceEpoch}_${bus.charterBookings.length + 1}',
      busId: busId,
      tenantId: tenantId,
      startDate: start,
      endDate: end,
      customerName: customerName.trim(),
      customerPhone: customerPhone.trim(),
      origin: origin.trim(),
      viaStops:
          viaStops.map((v) => v.trim()).where((v) => v.isNotEmpty).toList(),
      destination: destination.trim(),
      selectedRoadSummary: selectedRoadSummary.trim(),
      distanceKm: distanceKm < 0 ? 0.0 : distanceKm,
      durationMinutes: durationMinutes < 0 ? 0 : durationMinutes,
      departureTime: departureTime.trim(),
      isRoundTrip: isRoundTrip,
      notes: notes.trim(),
      totalAmount: totalAmount,
      advancePaid: advancePaid,
      commissionPercent: safePct,
      commissionAmount: commAmt,
      branchId: branchId,
      branchName: branchName,
      status: 'confirmed',
      confirmedWithAgency: confirmedWithAgency,
      createdAt: DateTime.now(),
    );

    final updated = [...bus.charterBookings, charter];
    return _persistBusCharters(bus, updated);
  }

  /// Collects pending balance on an existing full-bus tour charter (capped at balanceDue).
  Future<Bus> collectCharterBalance({
    required String tenantId,
    required String busId,
    required String charterId,
    required double additionalPaid,
  }) async {
    await _ensureLocalDbInitialized();
    final bus = await _findBusForTenant(tenantId, busId);
    if (bus == null) throw Exception('Bus not found.');
    final idx = bus.charterBookings.indexWhere((c) => c.id == charterId);
    if (idx == -1) throw Exception('Charter booking not found.');

    final existing = bus.charterBookings[idx];
    if (additionalPaid <= 0) {
      throw Exception('Collection amount must be greater than ₹0.');
    }
    if (additionalPaid > existing.balanceDue + 0.001) {
      throw Exception(
        'Collection amount cannot exceed balance due (₹${existing.balanceDue.toStringAsFixed(0)}).',
      );
    }

    final updatedItem = existing.copyWith(
      advancePaid: (existing.advancePaid + additionalPaid)
          .clamp(0.0, existing.totalAmount)
          .toDouble(),
    );
    final updated = List<BusCharterBooking>.from(bus.charterBookings)
      ..[idx] = updatedItem;
    return _persistBusCharters(bus, updated);
  }

  /// Cancels a full-bus tour charter (Main Agency / Admin action), freeing those dates.
  Future<Bus> cancelBusCharter({
    required String tenantId,
    required String busId,
    required String charterId,
  }) async {
    await _ensureLocalDbInitialized();
    final bus = await _findBusForTenant(tenantId, busId);
    if (bus == null) throw Exception('Bus not found.');
    final idx = bus.charterBookings.indexWhere((c) => c.id == charterId);
    if (idx == -1) throw Exception('Charter booking not found.');

    final updatedItem = bus.charterBookings[idx].copyWith(status: 'cancelled');
    final updated = List<BusCharterBooking>.from(bus.charterBookings)
      ..[idx] = updatedItem;
    return _persistBusCharters(bus, updated);
  }

  /// Main Agency / Admin edit: updates a charter's route/via/road/km, bus, dates,
  /// customer info, or fare with full conflict validation.
  Future<Bus> updateBusCharter({
    required String tenantId,
    required String oldBusId,
    required String charterId,
    String? newBusId,
    DateTime? startDate,
    DateTime? endDate,
    String? customerName,
    String? customerPhone,
    String? origin,
    List<String>? viaStops,
    String? destination,
    String? selectedRoadSummary,
    double? distanceKm,
    int? durationMinutes,
    String? departureTime,
    bool? isRoundTrip,
    String? notes,
    double? totalAmount,
    double? advancePaid,
    double? commissionPercent,
  }) async {
    await _ensureLocalDbInitialized();
    final oldBus = await _findBusForTenant(tenantId, oldBusId);
    if (oldBus == null) throw Exception('Bus not found.');
    final oldIdx = oldBus.charterBookings.indexWhere((c) => c.id == charterId);
    if (oldIdx == -1) throw Exception('Charter booking not found.');

    final existing = oldBus.charterBookings[oldIdx];
    final targetBusId = (newBusId != null && newBusId.isNotEmpty) ? newBusId : oldBusId;
    if (Trip.isTbaBusId(targetBusId)) {
      throw Exception('Select an actual bus for full-bus tour charter.');
    }
    final targetBus = targetBusId == oldBusId
        ? oldBus
        : await _findBusForTenant(tenantId, targetBusId);
    if (targetBus == null) throw Exception('Selected new bus not found.');

    final nextStart = BusCharterBooking.dateOnly(startDate ?? existing.startDate);
    final nextEnd = BusCharterBooking.dateOnly(endDate ?? existing.endDate);
    if (nextEnd.isBefore(nextStart)) {
      throw Exception('End date cannot be before start date.');
    }

    final nextTotal = totalAmount ?? existing.totalAmount;
    if (nextTotal <= 0) {
      throw Exception('Tour charter amount must be greater than ₹0.');
    }
    final nextAdvance = advancePaid ?? existing.advancePaid;
    if (nextAdvance < 0) {
      throw Exception('Advance deposit cannot be negative.');
    }
    if (nextAdvance > nextTotal + 0.001) {
      throw Exception(
        'Advance deposit (₹${nextAdvance.toStringAsFixed(0)}) cannot exceed total charter fare (₹${nextTotal.toStringAsFixed(0)}).',
      );
    }

    // Check overlap against OTHER active charters on targetBus
    for (final c in targetBus.activeCharters) {
      if (c.id == charterId) continue;
      if (c.overlapsRange(nextStart, nextEnd)) {
        throw Exception(
          'Bus ${targetBus.busNumber} is already booked for tour (${c.routeDisplayLabel}) from ${BusCharterBooking.dateKey(c.startDate)} to ${BusCharterBooking.dateKey(c.endDate)}.',
        );
      }
    }

    // Check active trips with booked seats on targetBus
    final trips = await getTrips(tenantId);
    for (final trip in trips) {
      if (trip.busId != targetBusId || trip.status == TripStatus.completed) continue;
      final tripDay = BusCharterBooking.dateOnly(trip.startDateTime);
      if (!tripDay.isBefore(nextStart) && !tripDay.isAfter(nextEnd)) {
        final seats = await getBookedSeats(trip.id, tenantId: tenantId);
        if (seats.isNotEmpty) {
          throw Exception(
            'Bus ${targetBus.busNumber} already has ${seats.length} booked seat(s) on ${BusCharterBooking.dateKey(tripDay)} (Trip ${trip.id}).',
          );
        }
      }
    }

    final nextPct =
        (commissionPercent ?? existing.commissionPercent).clamp(0.0, 100.0).toDouble();
    final nextCommAmt = (nextTotal * nextPct / 100.0).roundToDouble();

    final updatedItem = existing.copyWith(
      busId: targetBusId,
      startDate: nextStart,
      endDate: nextEnd,
      customerName: customerName?.trim() ?? existing.customerName,
      customerPhone: customerPhone?.trim() ?? existing.customerPhone,
      origin: origin?.trim() ?? existing.origin,
      viaStops: viaStops == null
          ? existing.viaStops
          : viaStops.map((v) => v.trim()).where((v) => v.isNotEmpty).toList(),
      destination: destination?.trim() ?? existing.destination,
      selectedRoadSummary:
          selectedRoadSummary?.trim() ?? existing.selectedRoadSummary,
      distanceKm: distanceKm ?? existing.distanceKm,
      durationMinutes: durationMinutes ?? existing.durationMinutes,
      departureTime: departureTime?.trim() ?? existing.departureTime,
      isRoundTrip: isRoundTrip ?? existing.isRoundTrip,
      notes: notes?.trim() ?? existing.notes,
      totalAmount: nextTotal,
      advancePaid: nextAdvance,
      commissionPercent: nextPct,
      commissionAmount: nextCommAmt,
    );

    if (targetBusId == oldBusId) {
      final list = List<BusCharterBooking>.from(oldBus.charterBookings)
        ..[oldIdx] = updatedItem;
      return _persistBusCharters(oldBus, list);
    } else {
      final oldUpdated = List<BusCharterBooking>.from(oldBus.charterBookings)
        ..removeAt(oldIdx);
      final targetUpdated = [...targetBus.charterBookings, updatedItem];
      await _persistBusCharters(oldBus, oldUpdated);
      return _persistBusCharters(targetBus, targetUpdated);
    }
  }

  // ── Staff ──────────────────────────────────────────────────────────

  Future<List<UserStaff>> getStaff(String tenantId, {bool forceRefresh = false}) {
    return _cachedFetch<List<UserStaff>>(
      key: 'staff:$tenantId',
      ttl: _staffTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        if (!forceRefresh && _isPersistentFresh('staff:$tenantId')) {
          metrics.cacheHits++;
          final local = _localStaff.where((s) => s.tenantId == tenantId).toList();
          for (final s in local) {
            _ttlCache['staffById:${s.uid}'] = _CacheEntry<UserStaff>(s, DateTime.now().add(_staffTtl));
          }
          return local;
        }
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final snap = await db
                .collection('staff')
                .where('tenantId', isEqualTo: tenantId)
                .limit(250)
                .get();
            final list = snap.docs.map((d) => UserStaff.fromJson({...d.data(), 'uid': d.id})).toList();
            _localStaff.removeWhere((s) => s.tenantId == tenantId);
            _localStaff.addAll(list);
            for (final s in list) {
              _ttlCache['staffById:${s.uid}'] = _CacheEntry<UserStaff>(s, DateTime.now().add(_staffTtl));
              await _markPersistentFresh('staffById:${s.uid}', _persistentStaffTtl, save: false);
            }
            await _saveLocalStaff();
            await _markPersistentFresh('staff:$tenantId', _persistentStaffTtl);
            if (list.isNotEmpty) return list;
          } catch (_) {}
        }
        final local = _localStaff.where((s) => s.tenantId == tenantId).toList();
        for (final s in local) {
          _ttlCache['staffById:${s.uid}'] = _CacheEntry<UserStaff>(s, DateTime.now().add(_staffTtl));
        }
        return local;
      },
    );
  }

  Future<UserStaff?> getStaffById(String uid, {bool forceRefresh = false}) {
    return _cachedFetch<UserStaff?>(
      key: 'staffById:$uid',
      ttl: _staffTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        if (!forceRefresh && _isPersistentFresh('staffById:$uid')) {
          metrics.cacheHits++;
          return _localStaff.where((s) => s.uid == uid).firstOrNull;
        }
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final doc = await db.collection('staff').doc(uid).get();
            if (doc.exists && doc.data() != null) {
              final staff = UserStaff.fromJson({...doc.data()!, 'uid': doc.id});
              _localStaff.removeWhere((s) => s.uid == uid);
              _localStaff.add(staff);
              await _saveLocalStaff();
              await _markPersistentFresh('staffById:$uid', _persistentStaffTtl);
              return staff;
            }
          } catch (_) {}
        }
        return _localStaff.where((s) => s.uid == uid).firstOrNull;
      },
    );
  }

  // ── Routes ─────────────────────────────────────────────────────────

  Future<BusRoute?> getRoute(String routeId, {bool forceRefresh = false}) {
    return _cachedFetch<BusRoute?>(
      key: 'route:$routeId',
      ttl: _staticDataTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        if (!forceRefresh && _isPersistentFresh('route:$routeId')) {
          metrics.cacheHits++;
          final cached = _localRoutes.where((r) => r.id == routeId).firstOrNull;
          if (cached != null) return cached;
          if (routeId == 'RT001') return SeedDataService.suratBardoliRoute;
          if (routeId == 'SURAT_RIRAMPUR') return SeedDataService.suratRirampurRoute;
        }
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final doc = await db.collection('routes').doc(routeId).get();
            if (doc.exists && doc.data() != null) {
              final route = BusRoute.fromJson({...doc.data()!, 'id': doc.id});
              _localRoutes.removeWhere((r) => r.id == route.id);
              _localRoutes.add(route);
              await _saveLocalRoutes();
              await _markPersistentFresh('route:$routeId', _persistentStaticTtl);
              return route;
            }
          } catch (_) {}
        }
        final cached = _localRoutes.where((r) => r.id == routeId).firstOrNull;
        if (cached != null) return cached;
        if (routeId == 'RT001') return SeedDataService.suratBardoliRoute;
        if (routeId == 'SURAT_RIRAMPUR') return SeedDataService.suratRirampurRoute;
        return null;
      },
    );
  }

  Future<List<BusRoute>> getRoutes(String tenantId, {bool forceRefresh = false}) {
    return _cachedFetch<List<BusRoute>>(
      key: 'routes:$tenantId',
      ttl: _staticDataTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        final seedDefaults = <BusRoute>[
          if (tenantId == SeedDataService.defaultTenantId) ...[
            SeedDataService.suratBardoliRoute,
            SeedDataService.suratRirampurRoute,
          ],
        ];
        if (!forceRefresh && _isPersistentFresh('routes:$tenantId')) {
          metrics.cacheHits++;
          final localForTenant =
              _localRoutes.where((r) => r.tenantId == tenantId).toList();
          final byId = <String, BusRoute>{
            for (final r in seedDefaults) r.id: r,
            for (final r in localForTenant) r.id: r,
          };
          final merged = byId.values.toList();
          for (final r in merged) {
            _ttlCache['route:${r.id}'] = _CacheEntry<BusRoute>(r, DateTime.now().add(_staticDataTtl));
          }
          return merged;
        }
        if (db != null) {
          try {
            metrics.networkQueries++;
            final snap = await db
                .collection('routes')
                .where('tenantId', isEqualTo: tenantId)
                .limit(100)
                .get();
            final remote = snap.docs
                .map((d) => BusRoute.fromJson({...d.data(), 'id': d.id}))
                .toList();
            final byId = <String, BusRoute>{
              for (final r in seedDefaults) r.id: r,
              for (final r in remote) r.id: r,
            };
            final merged = byId.values.toList();
            _localRoutes.removeWhere((r) => r.tenantId == tenantId);
            _localRoutes.addAll(merged);
            for (final r in merged) {
              _ttlCache['route:${r.id}'] = _CacheEntry<BusRoute>(r, DateTime.now().add(_staticDataTtl));
              await _markPersistentFresh('route:${r.id}', _persistentStaticTtl, save: false);
            }
            await _saveLocalRoutes();
            await _markPersistentFresh('routes:$tenantId', _persistentStaticTtl);
            if (remote.isNotEmpty) return merged;
          } catch (_) {}
        }
        final localForTenant =
            _localRoutes.where((r) => r.tenantId == tenantId).toList();
        if (localForTenant.isNotEmpty) {
          final byId = <String, BusRoute>{
            for (final r in seedDefaults) r.id: r,
            for (final r in localForTenant) r.id: r,
          };
          final merged = byId.values.toList();
          for (final r in merged) {
            _ttlCache['route:${r.id}'] = _CacheEntry<BusRoute>(r, DateTime.now().add(_staticDataTtl));
          }
          return merged;
        }
        for (final r in seedDefaults) {
          _ttlCache['route:${r.id}'] = _CacheEntry<BusRoute>(r, DateTime.now().add(_staticDataTtl));
        }
        return seedDefaults;
      },
    );
  }

  Future<void> saveRoute(BusRoute route) async {
    await _ensureLocalDbInitialized();
    _localRoutes.removeWhere((r) => r.id == route.id);
    _localRoutes.add(route);
    await _saveLocalRoutes();
    _ttlCache['route:${route.id}'] = _CacheEntry<BusRoute>(route, DateTime.now().add(_staticDataTtl));
    _patchListCache<BusRoute>('routes:${route.tenantId}', (list) {
      list.removeWhere((r) => r.id == route.id);
      list.add(route);
      return list;
    });
    final db = _db;
    if (db != null) {
      await db.collection('routes').doc(route.id).set(route.toJson());
    }
  }

  Future<void> deleteRoute(String routeId) async {
    await _ensureLocalDbInitialized();
    final resolvedTenantId =
        _localRoutes.where((r) => r.id == routeId).firstOrNull?.tenantId;
    _localRoutes.removeWhere((r) => r.id == routeId);
    await _saveLocalRoutes();
    _ttlCache.remove('route:$routeId');
    _persistentExpiries.remove('route:$routeId');
    if (resolvedTenantId != null) {
      _patchListCache<BusRoute>('routes:$resolvedTenantId', (list) {
        list.removeWhere((r) => r.id == routeId);
        return list;
      });
    } else {
      _patchPrefixListCache<BusRoute>('routes:', (list) {
        list.removeWhere((r) => r.id == routeId);
        return list;
      });
    }
    final db = _db;
    if (db != null) {
      await db.collection('routes').doc(routeId).delete();
    }
  }

  // ── Trips ──────────────────────────────────────────────────────────

  Future<List<Trip>> getTrips(String tenantId, {bool forceRefresh = false}) {
    return _cachedFetch<List<Trip>>(
      key: 'trips:$tenantId',
      ttl: _dynamicTripTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final snap = await db
                .collection('trips')
                .where('tenantId', isEqualTo: tenantId)
                .limit(150)
                .get();
            final list = snap.docs.map((d) => Trip.fromJson({...d.data(), 'id': d.id})).toList();
            if (list.isNotEmpty) {
              _localTrips.removeWhere((t) => t.tenantId == tenantId);
              _localTrips.addAll(list);
              for (final t in list) {
                _ttlCache['trip:${t.id}'] = _CacheEntry<Trip>(t, DateTime.now().add(_dynamicTripTtl));
              }
              await _saveLocalTrips();
              return list;
            }
          } catch (_) {}
        }
        final local = _localTrips.where((t) => t.tenantId == tenantId).toList();
        for (final t in local) {
          _ttlCache['trip:${t.id}'] = _CacheEntry<Trip>(t, DateTime.now().add(_dynamicTripTtl));
        }
        return local;
      },
    );
  }

  Future<Trip?> getTrip(String tripId, {bool forceRefresh = false}) {
    return _cachedFetch<Trip?>(
      key: 'trip:$tripId',
      ttl: _dynamicTripTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final doc = await db.collection('trips').doc(tripId).get();
            if (doc.exists && doc.data() != null) {
              final trip = Trip.fromJson({...doc.data()!, 'id': doc.id});
              _localTrips.removeWhere((t) => t.id == tripId);
              _localTrips.add(trip);
              await _saveLocalTrips();
              return trip;
            }
          } catch (_) {}
        }
        return _localTrips.where((t) => t.id == tripId).firstOrNull;
      },
    );
  }

  Future<void> updateTripStatus(
    String tripId,
    TripStatus status, {
    DateTime? departedAt,
    DateTime? completedAt,
  }) async {
    await _ensureLocalDbInitialized();
    final now = DateTime.now();
    final effectiveDepartedAt = status == TripStatus.live ? (departedAt ?? now) : null;
    final effectiveCompletedAt = status == TripStatus.completed ? (completedAt ?? now) : null;

    int? computedDelayMinutes;
    final idx = _localTrips.indexWhere((t) => t.id == tripId);
    if (idx != -1) {
      final trip = _localTrips[idx];
      if (effectiveDepartedAt != null) {
        final diff = effectiveDepartedAt.difference(trip.startDateTime).inMinutes;
        computedDelayMinutes = diff > 0 ? diff : 0;
      }
      final updated = trip.copyWith(
        status: status,
        departedAt: effectiveDepartedAt ?? trip.departedAt,
        completedAt: effectiveCompletedAt ?? trip.completedAt,
        delayMinutes: computedDelayMinutes ?? trip.delayMinutes,
      );
      _localTrips[idx] = updated;
      _ttlCache['trip:$tripId'] = _CacheEntry<Trip>(updated, DateTime.now().add(_dynamicTripTtl));
      _patchListCache<Trip>('trips:${updated.tenantId}', (list) {
        list.removeWhere((t) => t.id == tripId);
        list.add(updated);
        return list;
      });
      await _saveLocalTrips();
    } else {
      _ttlCache.remove('trip:$tripId');
      _invalidatePrefix('trips:');
    }

    final tripTenantId = idx != -1 ? _localTrips[idx].tenantId : _sessionTenantId;
    final payload = <String, dynamic>{
      if (tripTenantId != null && tripTenantId.isNotEmpty) 'tenantId': tripTenantId,
      'status': status.toJson(),
      if (effectiveDepartedAt != null) 'departedAt': effectiveDepartedAt.toIso8601String(),
      if (effectiveCompletedAt != null) 'completedAt': effectiveCompletedAt.toIso8601String(),
      if (computedDelayMinutes != null) 'delayMinutes': computedDelayMinutes,
    };

    final db = _db;
    if (db != null) {
      final (dataDays, _) = retentionForTenant(tripTenantId ?? '');
      final fsPayload = <String, dynamic>{
        ...payload,
        if (effectiveCompletedAt != null)
          'expireAt': Timestamp.fromDate(
            AppConfig.resolveTripExpireAt(
              effectiveCompletedAt,
              retentionDays: dataDays,
            ),
          ),
      };
      await db.collection('trips').doc(tripId).set(fsPayload, SetOptions(merge: true));
    }

    if (!_isTesting) {
      try {
        await FirebaseDatabase.instance.ref('trips/$tripId').update(payload);
      } catch (_) {}
    }
  }

  /// Updates expected delay or rescheduled departure for a trip and syncs to live RTDB.
  Future<void> updateTripScheduleDelay(
    String tripId, {
    required int delayMinutes,
    DateTime? startDateTime,
  }) async {
    await _ensureLocalDbInitialized();
    final safeDelay = delayMinutes < 0 ? 0 : delayMinutes;

    final idx = _localTrips.indexWhere((t) => t.id == tripId);
    if (idx != -1) {
      final updated = _localTrips[idx].copyWith(
        delayMinutes: safeDelay,
        startDateTime: startDateTime ?? _localTrips[idx].startDateTime,
      );
      _localTrips[idx] = updated;
      _ttlCache['trip:$tripId'] = _CacheEntry<Trip>(updated, DateTime.now().add(_dynamicTripTtl));
      _patchListCache<Trip>('trips:${updated.tenantId}', (list) {
        list.removeWhere((t) => t.id == tripId);
        list.add(updated);
        return list;
      });
      await _saveLocalTrips();
    } else {
      _ttlCache.remove('trip:$tripId');
      _invalidatePrefix('trips:');
    }

    final tripTenantId = idx != -1 ? _localTrips[idx].tenantId : _sessionTenantId;
    final payload = <String, dynamic>{
      if (tripTenantId != null && tripTenantId.isNotEmpty) 'tenantId': tripTenantId,
      'delayMinutes': safeDelay,
      if (startDateTime != null) 'startDateTime': startDateTime.toIso8601String(),
    };

    final db = _db;
    if (db != null) {
      final (dataDays, _) = retentionForTenant(tripTenantId ?? '');
      final fsPayload = <String, dynamic>{
        ...payload,
        if (startDateTime != null)
          'expireAt': Timestamp.fromDate(
            AppConfig.resolveTripExpireAt(
              startDateTime,
              retentionDays: dataDays,
            ),
          ),
      };
      await db.collection('trips').doc(tripId).set(fsPayload, SetOptions(merge: true));
    }

    if (!_isTesting) {
      try {
        await FirebaseDatabase.instance.ref('trips/$tripId').update(payload);
      } catch (_) {}
    }
  }

  Future<void> addTrip(Trip trip, {String? busNumber}) async {
    await _ensureLocalDbInitialized();
    if (!Trip.isTbaBusId(trip.busId)) {
      final bus = await _findBusForTenant(trip.tenantId, trip.busId);
      final charter = bus?.activeCharterForDate(trip.startDateTime);
      if (charter != null) {
        throw Exception(
          'Bus ${bus!.busNumber} is booked for Full Tour Charter (${charter.destination}) on ${BusCharterBooking.dateKey(trip.startDateTime)}. Choose another bus or date.',
        );
      }
    }
    _localTrips.removeWhere((t) => t.id == trip.id);
    _localTrips.add(trip);
    await _saveLocalTrips();
    _ttlCache['trip:${trip.id}'] = _CacheEntry<Trip>(trip, DateTime.now().add(_dynamicTripTtl));
    _patchListCache<Trip>('trips:${trip.tenantId}', (list) {
      list.removeWhere((t) => t.id == trip.id);
      list.add(trip);
      return list;
    });
    final db = _db;
    if (db != null) {
      final (dataDays, _) = retentionForTenant(trip.tenantId);
      final expireDate = AppConfig.resolveTripExpireAt(
        trip.completedAt ?? trip.startDateTime,
        retentionDays: dataDays,
      );
      await db.collection('trips').doc(trip.id).set({
        ...trip.toJson(),
        'expireAt': Timestamp.fromDate(expireDate),
      });
    }
    if (!_isTesting) {
      try {
        final resolvedBusNum = busNumber ??
            (trip.isBusPendingAssign
                ? ''
                : (_localBuses.where((b) => b.id == trip.busId).firstOrNull?.busNumber ?? ''));
        await FirebaseDatabase.instance.ref('trips/${trip.id}').update({
          'tenantId': trip.tenantId,
          'busId': trip.busId,
          'busNumber': resolvedBusNum,
          'status': trip.status.name,
          'startDateTime': trip.startDateTime.toIso8601String(),
        });
      } catch (_) {}
    }
  }

  /// Assigns or swaps the physical bus on a scheduled/live trip in a SINGLE Trip write
  /// (plus RTDB live busNumber mirror) so all pre-booked tickets reflect it with 0 ticket writes.
  Future<void> assignTripBus(
    String tripId, {
    required String tenantId,
    required String busId,
    required String busNumber,
  }) async {
    await _ensureLocalDbInitialized();
    final idx = _localTrips.indexWhere((t) => t.id == tripId);
    if (!Trip.isTbaBusId(busId)) {
      final targetTrip =
          idx != -1 ? _localTrips[idx] : await getTrip(tripId);
      if (targetTrip != null) {
        final bus = await _findBusForTenant(tenantId, busId);
        final charter = bus?.activeCharterForDate(targetTrip.startDateTime);
        if (charter != null) {
          throw Exception(
            'Bus ${bus!.busNumber} is booked for Full Tour Charter (${charter.destination}) on ${BusCharterBooking.dateKey(targetTrip.startDateTime)}.',
          );
        }
      }
    }
    if (idx != -1) {
      final updated = _localTrips[idx].copyWith(busId: busId);
      _localTrips[idx] = updated;
      _ttlCache['trip:$tripId'] =
          _CacheEntry<Trip>(updated, DateTime.now().add(_dynamicTripTtl));
      _patchListCache<Trip>('trips:${updated.tenantId}', (list) {
        list.removeWhere((t) => t.id == tripId);
        list.add(updated);
        return list;
      });
      await _saveLocalTrips();
    } else {
      _ttlCache.remove('trip:$tripId');
      _invalidatePrefix('trips:');
    }

    final db = _db;
    if (db != null) {
      await db.collection('trips').doc(tripId).set({
        'tenantId': tenantId,
        'busId': busId,
      }, SetOptions(merge: true));
    }

    if (!_isTesting) {
      try {
        await FirebaseDatabase.instance.ref('trips/$tripId').update({
          'tenantId': tenantId,
          'busId': busId,
          'busNumber': Trip.isTbaBusId(busId) ? '' : busNumber,
        });
      } catch (_) {}
    }
  }

  /// Creates multiple recurring/return trips using a single Firestore [WriteBatch]
  /// and patches local cache in memory (0 extra Firestore reads).
  Future<void> addTripsBatch(List<Trip> trips) async {
    if (trips.isEmpty) return;
    await _ensureLocalDbInitialized();
    for (final trip in trips) {
      if (!Trip.isTbaBusId(trip.busId)) {
        final bus = await _findBusForTenant(trip.tenantId, trip.busId);
        final charter = bus?.activeCharterForDate(trip.startDateTime);
        if (charter != null) {
          throw Exception(
            'Bus ${bus!.busNumber} is booked for Full Tour Charter (${charter.destination}) on ${BusCharterBooking.dateKey(trip.startDateTime)}. Choose another bus or dates.',
          );
        }
      }
    }
    for (final trip in trips) {
      _localTrips.removeWhere((t) => t.id == trip.id);
      _localTrips.add(trip);
      _ttlCache['trip:${trip.id}'] =
          _CacheEntry<Trip>(trip, DateTime.now().add(_dynamicTripTtl));
      _patchListCache<Trip>('trips:${trip.tenantId}', (list) {
        list.removeWhere((t) => t.id == trip.id);
        list.add(trip);
        return list;
      });
    }
    await _saveLocalTrips();

    final db = _db;
    if (db != null) {
      for (var i = 0; i < trips.length; i += 450) {
        final chunk = trips.sublist(
          i,
          i + 450 > trips.length ? trips.length : i + 450,
        );
        final batch = db.batch();
        for (final trip in chunk) {
          final (dataDays, _) = retentionForTenant(trip.tenantId);
          final expireDate = AppConfig.resolveTripExpireAt(
            trip.completedAt ?? trip.startDateTime,
            retentionDays: dataDays,
          );
          batch.set(db.collection('trips').doc(trip.id), {
            ...trip.toJson(),
            'expireAt': Timestamp.fromDate(expireDate),
          });
        }
        await batch.commit();
      }
    }
  }

  Future<Trip?> _updateTripEmbeddedLists(
    String tripId,
    Trip Function(Trip current) mutator, {
    required Map<String, dynamic> Function(Trip next) firestorePatch,
  }) async {
    await _ensureLocalDbInitialized();
    Trip? current =
        _localTrips.where((t) => t.id == tripId).firstOrNull ??
            await getTrip(tripId);
    if (current == null) return null;
    final next = mutator(current);
    _localTrips.removeWhere((t) => t.id == tripId);
    _localTrips.add(next);
    _ttlCache['trip:$tripId'] =
        _CacheEntry<Trip>(next, DateTime.now().add(_dynamicTripTtl));
    _patchListCache<Trip>('trips:${next.tenantId}', (list) {
      list.removeWhere((t) => t.id == tripId);
      list.add(next);
      return list;
    });
    await _saveLocalTrips();

    final db = _db;
    if (db != null) {
      await db.collection('trips').doc(tripId).set(
        {'tenantId': next.tenantId, ...firestorePatch(next)},
        SetOptions(merge: true),
      );
    }
    return next;
  }

  Future<Trip?> addTripExpense(String tripId, TripExpense expense) {
    return _updateTripEmbeddedLists(
      tripId,
      (cur) => cur.copyWith(expenses: [...cur.expenses, expense]),
      firestorePatch: (next) => {
        'expenses': next.expenses.map((e) => e.toJson()).toList(),
      },
    );
  }

  Future<Trip?> removeTripExpense(String tripId, String expenseId) {
    return _updateTripEmbeddedLists(
      tripId,
      (cur) => cur.copyWith(
        expenses: cur.expenses.where((e) => e.id != expenseId).toList(),
      ),
      firestorePatch: (next) => {
        'expenses': next.expenses.map((e) => e.toJson()).toList(),
      },
    );
  }

  Future<Trip?> addTripParcel(String tripId, TripParcel parcel) {
    return _updateTripEmbeddedLists(
      tripId,
      (cur) => cur.copyWith(parcels: [...cur.parcels, parcel]),
      firestorePatch: (next) => {
        'parcels': next.parcels.map((p) => p.toJson()).toList(),
      },
    );
  }

  Future<Trip?> toggleTripParcelDelivered(
    String tripId,
    String parcelId, {
    required bool delivered,
  }) {
    return _updateTripEmbeddedLists(
      tripId,
      (cur) => cur.copyWith(
        parcels: cur.parcels
            .map((p) => p.id == parcelId ? p.copyWith(isDelivered: delivered) : p)
            .toList(),
      ),
      firestorePatch: (next) => {
        'parcels': next.parcels.map((p) => p.toJson()).toList(),
      },
    );
  }

  Future<Trip?> removeTripParcel(String tripId, String parcelId) {
    return _updateTripEmbeddedLists(
      tripId,
      (cur) => cur.copyWith(
        parcels: cur.parcels.where((p) => p.id != parcelId).toList(),
      ),
      firestorePatch: (next) => {
        'parcels': next.parcels.map((p) => p.toJson()).toList(),
      },
    );
  }

  Future<Trip?> holdTripSeats(
    String tripId,
    List<SeatHold> newHolds, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    return _updateTripEmbeddedLists(
      tripId,
      (cur) {
        final newSeatSet = newHolds.map((h) => h.seat).toSet();
        final activeKept = cur.seatHolds
            .where((h) => ref.isBefore(h.heldUntil) && !newSeatSet.contains(h.seat))
            .toList();
        return cur.copyWith(seatHolds: [...activeKept, ...newHolds]);
      },
      firestorePatch: (next) => {
        'seatHolds': next.seatHolds.map((h) => h.toJson()).toList(),
      },
    );
  }

  Future<Trip?> releaseTripSeatHold(String tripId, String seat, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    return _updateTripEmbeddedLists(
      tripId,
      (cur) => cur.copyWith(
        seatHolds: cur.seatHolds
            .where((h) => h.seat != seat.trim() && ref.isBefore(h.heldUntil))
            .toList(),
      ),
      firestorePatch: (next) => {
        'seatHolds': next.seatHolds.map((h) => h.toJson()).toList(),
      },
    );
  }

  /// Deletes a trip from Firestore & local cache and clears related trip/seat caches.
  Future<void> deleteTrip(String tripId, {String? tenantId}) async {
    await _ensureLocalDbInitialized();
    final resolvedTenantId =
        tenantId ?? _localTrips.where((t) => t.id == tripId).firstOrNull?.tenantId;
    _localTrips.removeWhere((t) => t.id == tripId);
    await _saveLocalTrips();
    _ttlCache.remove('trip:$tripId');
    _ttlCache.remove('bookedSeats:$tripId');
    _ttlCache.remove('tripTickets:$tripId');
    if (resolvedTenantId != null) {
      _patchListCache<Trip>('trips:$resolvedTenantId', (list) {
        list.removeWhere((t) => t.id == tripId);
        return list;
      });
    } else {
      _patchPrefixListCache<Trip>('trips:', (list) {
        list.removeWhere((t) => t.id == tripId);
        return list;
      });
    }
    final db = _db;
    if (db != null) {
      await db.collection('trips').doc(tripId).delete();
    }
  }

  // ── Tickets & Counts ───────────────────────────────────────────────

  void _invalidateTicketCaches(
    String ticketId, {
    String? tripId,
    String? secondTripId,
    String? tenantId,
  }) {
    _ttlCache.remove('ticket:$ticketId');
    if (tripId != null && tripId.isNotEmpty) {
      _ttlCache.remove('bookedSeats:$tripId');
      _ttlCache.remove('tripTickets:$tripId');
    } else {
      _invalidatePrefix('bookedSeats:');
      _invalidatePrefix('tripTickets:');
    }
    if (secondTripId != null && secondTripId.isNotEmpty) {
      _ttlCache.remove('bookedSeats:$secondTripId');
      _ttlCache.remove('tripTickets:$secondTripId');
    }
    if (tenantId != null && tenantId.isNotEmpty) {
      _invalidatePrefix('tenantTickets:$tenantId');
    } else {
      _invalidatePrefix('tenantTickets:');
    }
    _invalidatePrefix('tickets:all:');
    _ttlCache.remove('tickets:count');
  }

  void _patchTicketIntoCaches(Ticket ticket) {
    _ttlCache['ticket:${ticket.id}'] =
        _CacheEntry<Ticket>(ticket, DateTime.now().add(_ticketTtl));
    _patchListCache<Ticket>('tripTickets:${ticket.tripId}', (list) {
      list.removeWhere((t) => t.id == ticket.id);
      list.add(ticket);
      list.sort((a, b) => b.bookedAt.compareTo(a.bookedAt));
      return list;
    });
    _patchPrefixListCache<Ticket>('tenantTickets:${ticket.tenantId}:', (list) {
      list.removeWhere((t) => t.id == ticket.id);
      list.add(ticket);
      list.sort((a, b) => b.bookedAt.compareTo(a.bookedAt));
      return list;
    });
    _patchPrefixListCache<Ticket>('tickets:all:', (list) {
      list.removeWhere((t) => t.id == ticket.id);
      list.add(ticket);
      return list;
    });
    // Keep bookedSeats cache synced if tripTickets cache is valid, else remove stale seat list
    final tripTicketsEntry = _ttlCache['tripTickets:${ticket.tripId}'];
    if (tripTicketsEntry != null &&
        tripTicketsEntry.isValid &&
        tripTicketsEntry.value is List<Ticket>) {
      final seats = (tripTicketsEntry.value as List<Ticket>)
          .where((t) => !t.isCancelled)
          .expand((t) => _expandSeatTokens(t.seatNumber))
          .toList();
      _ttlCache['bookedSeats:${ticket.tripId}'] =
          _CacheEntry<List<String>>(seats, tripTicketsEntry.expiresAt);
    } else {
      _ttlCache.remove('bookedSeats:${ticket.tripId}');
    }
  }

  Future<void> saveTicket(Ticket ticket) async {
    await _ensureLocalDbInitialized();
    final existed = _localTickets.any((t) => t.id == ticket.id);
    if (!existed && !ticket.isCancelled) {
      final matchedTrip =
          _localTrips.where((t) => t.id == ticket.tripId).firstOrNull;
      if (matchedTrip != null && !matchedTrip.isBusPendingAssign) {
        final bus = _localBuses
                .where((b) => b.id == matchedTrip.busId)
                .firstOrNull ??
            await getBus(matchedTrip.busId);
        final charter = bus?.activeCharterForDate(matchedTrip.startDateTime);
        if (charter != null) {
          throw Exception(
            'Bus ${bus!.busNumber} is booked for Full Tour Charter (${charter.destination}) on ${BusCharterBooking.dateKey(matchedTrip.startDateTime)}. Individual seat booking is locked.',
          );
        }
      }
    }
    _localTickets.removeWhere((t) => t.id == ticket.id);
    _localTickets.add(ticket);
    await _saveLocalTickets();
    _patchTicketIntoCaches(ticket);
    if (!existed) {
      _adjustTicketCountCache(1);
    }
    final db = _db;
    if (db != null) {
      final (dataDays, _) = retentionForTenant(ticket.tenantId);
      final matchedTripStart =
          _localTrips.where((t) => t.id == ticket.tripId).firstOrNull?.startDateTime;
      final expireDate = AppConfig.resolveTicketExpireAt(
        bookedAt: ticket.bookedAt,
        tripStartTime: matchedTripStart,
        retentionDays: dataDays,
      );
      await db.collection('tickets').doc(ticket.id).set({
        ...ticket.toJson(),
        'expireAt': Timestamp.fromDate(expireDate),
      });
    }
  }

  /// Records a deposit or balance payment received from the passenger on an existing ticket.
  Future<Ticket> collectTicketBalance(
    Ticket ticket, {
    required double additionalPaid,
    String method = 'Cash',
  }) async {
    final now = DateTime.now();
    final safeAdd = additionalPaid < 0 ? 0.0 : additionalPaid;
    final maxAllowed = ticket.effectiveTotalFare;
    final nextPaid = (ticket.paidAmount + safeAdd).clamp(
      0.0,
      maxAllowed > 0 ? maxAllowed : (ticket.paidAmount + safeAdd),
    );
    final actualCollected = (nextPaid - ticket.paidAmount).clamp(0.0, double.infinity);
    final remaining = (maxAllowed - nextPaid).clamp(0.0, double.infinity);
    final normalizedMode = method.trim().toLowerCase();
    final updated = ticket.copyWith(
      paidAmount: nextPaid,
      paymentMode: normalizedMode == 'upi' || normalizedMode == 'card'
          ? normalizedMode
          : ticket.paymentMode,
      modificationHistory: [
        ...ticket.modificationHistory,
        TicketChangeLog(
          timestamp: now,
          action: 'payment',
          summary:
              'Collected ₹${actualCollected.toStringAsFixed(0)} ($method) • Balance ₹${remaining.toStringAsFixed(0)}',
        ),
      ],
    );
    await saveTicket(updated);
    return updated;
  }

  Future<Ticket?> getTicket(
    String ticketId, {
    bool tryUppercaseFallback = false,
    bool forceRefresh = false,
  }) {
    final normalizedKey = tryUppercaseFallback ? ticketId.toUpperCase() : ticketId;
    return _cachedFetch<Ticket?>(
      key: 'ticket:$normalizedKey',
      ttl: _ticketTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            var doc = await db.collection('tickets').doc(ticketId).get();
            if ((!doc.exists || doc.data() == null) &&
                tryUppercaseFallback &&
                ticketId != ticketId.toUpperCase()) {
              metrics.networkQueries++;
              doc = await db.collection('tickets').doc(ticketId.toUpperCase()).get();
            }
            if (doc.exists && doc.data() != null) {
              final ticket = Ticket.fromJson({...doc.data()!, 'id': doc.id});
              _localTickets.removeWhere((t) => t.id == ticket.id);
              _localTickets.add(ticket);
              _ttlCache['ticket:${ticket.id}'] = _CacheEntry<Ticket>(ticket, DateTime.now().add(_ticketTtl));
              await _saveLocalTickets();
              return ticket;
            }
          } catch (_) {}
        }
        return _localTickets
            .where((t) =>
                t.id == ticketId ||
                (tryUppercaseFallback && t.id.toUpperCase() == ticketId.toUpperCase()))
            .firstOrNull;
      },
    );
  }

  /// Marks a ticket scanned in both Firestore & in-memory/local cache.
  /// Skips redundant Firestore write if already marked scanned in cache.
  Future<void> markTicketScanned(String ticketId) async {
    await _ensureLocalDbInitialized();
    final cachedEntry = _ttlCache['ticket:$ticketId'];
    final cachedTicket =
        (cachedEntry != null && cachedEntry.isValid && cachedEntry.value is Ticket)
            ? cachedEntry.value as Ticket
            : null;
    final idx = _localTickets.indexWhere((t) => t.id == ticketId);
    final knownTicket = idx != -1 ? _localTickets[idx] : cachedTicket;
    if (knownTicket != null && knownTicket.isScanned) {
      return;
    }

    if (knownTicket != null) {
      final allSeats = knownTicket.seatList;
      final updated = knownTicket.copyWith(
        isScanned: true,
        pickedSeats: allSeats.isNotEmpty ? allSeats : knownTicket.pickedSeats,
      );
      if (idx != -1) {
        _localTickets[idx] = updated;
      } else {
        _localTickets.add(updated);
      }
      _patchTicketIntoCaches(updated);
      await _saveLocalTickets();
    } else {
      _ttlCache.remove('ticket:$ticketId');
      _invalidatePrefix('tripTickets:');
      _invalidatePrefix('tenantTickets:');
      _invalidatePrefix('tickets:all:');
    }
    final db = _db;
    if (db != null) {
      await db.collection('tickets').doc(ticketId).update({
        'isScanned': true,
        if (knownTicket != null && knownTicket.seatList.isNotEmpty)
          'pickedSeats': knownTicket.seatList,
      });
    }
  }

  /// Marks or unmarks an individual seat on a multi-seat ticket as picked up
  /// by Driver/Conductor in the Trip Memo; sets `isScanned = true` once all
  /// seats on the ticket are picked up.
  Future<void> markSeatPicked(
    String ticketId,
    String seat, {
    bool picked = true,
  }) async {
    await _ensureLocalDbInitialized();
    final trimmedSeat = seat.trim();
    if (trimmedSeat.isEmpty) return;

    final ticket = await getTicket(ticketId);
    if (ticket == null) return;

    final updatedSeats = Set<String>.from(ticket.pickedSeats);
    if (ticket.isScanned && updatedSeats.isEmpty) {
      updatedSeats.addAll(ticket.seatList);
    }
    if (picked) {
      updatedSeats.add(trimmedSeat);
    } else {
      updatedSeats.remove(trimmedSeat);
    }
    final orderedPicked = ticket.seatList.where(updatedSeats.contains).toList();
    for (final s in updatedSeats) {
      if (!orderedPicked.contains(s)) orderedPicked.add(s);
    }
    final fullyPicked =
        ticket.seatList.isNotEmpty && ticket.seatList.every(orderedPicked.contains);

    final updated = ticket.copyWith(
      pickedSeats: orderedPicked,
      isScanned: fullyPicked,
    );
    final idx = _localTickets.indexWhere((t) => t.id == ticketId);
    if (idx != -1) {
      _localTickets[idx] = updated;
    } else {
      _localTickets.add(updated);
    }
    _patchTicketIntoCaches(updated);
    await _saveLocalTickets();

    final db = _db;
    if (db != null) {
      await db.collection('tickets').doc(ticketId).update({
        'pickedSeats': orderedPicked,
        'isScanned': fullyPicked,
      });
    }
  }

  /// Smart TTL cached fetch (45s) for all booked tickets on a single trip (Morning Memo).
  Future<List<Ticket>> getTicketsForTrip(
    String tripId, {
    String? tenantId,
    bool forceRefresh = false,
  }) {
    return _cachedFetch<List<Ticket>>(
      key: 'tripTickets:$tripId',
      ttl: _ticketTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final effectiveTenant = _resolveTenantIdForTrip(tripId, tenantId);
            Query<Map<String, dynamic>> q =
                db.collection('tickets').where('tripId', isEqualTo: tripId);
            if (effectiveTenant != null && effectiveTenant.isNotEmpty) {
              q = q.where('tenantId', isEqualTo: effectiveTenant);
            }
            final snap = await q.limit(200).get();
            final remote = snap.docs
                .map((d) => Ticket.fromJson({...d.data(), 'id': d.id}))
                .toList()
              ..sort((a, b) => b.bookedAt.compareTo(a.bookedAt));
            _localTickets.removeWhere((t) => t.tripId == tripId);
            _localTickets.addAll(remote);
            for (final t in remote) {
              _ttlCache['ticket:${t.id}'] =
                  _CacheEntry<Ticket>(t, DateTime.now().add(_ticketTtl));
            }
            await _saveLocalTickets();
            return remote;
          } catch (_) {}
        }
        final local = _localTickets.where((t) => t.tripId == tripId).toList()
          ..sort((a, b) => b.bookedAt.compareTo(a.bookedAt));
        return local;
      },
    );
  }

  /// Smart TTL cached fetch (60s) of an agency's recent tickets for live Weekly Overview stats.
  Future<List<Ticket>> getTenantTickets(
    String tenantId, {
    int limit = 300,
    bool forceRefresh = false,
  }) {
    return _cachedFetch<List<Ticket>>(
      key: 'tenantTickets:$tenantId:$limit',
      ttl: _dynamicTripTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final snap = await db
                .collection('tickets')
                .where('tenantId', isEqualTo: tenantId)
                .limit(limit)
                .get();
            final remote = snap.docs
                .map((d) => Ticket.fromJson({...d.data(), 'id': d.id}))
                .toList()
              ..sort((a, b) => b.bookedAt.compareTo(a.bookedAt));
            _localTickets.removeWhere((t) => t.tenantId == tenantId);
            _localTickets.addAll(remote);
            final byTrip = <String, List<Ticket>>{};
            for (final t in remote) {
              _ttlCache['ticket:${t.id}'] =
                  _CacheEntry<Ticket>(t, DateTime.now().add(_ticketTtl));
              byTrip.putIfAbsent(t.tripId, () => []).add(t);
            }
            // If fewer than `limit` returned, we hold 100% of this agency's tickets -> seed trip caches!
            if (remote.length < limit) {
              final expiresAt = DateTime.now().add(_ticketTtl);
              for (final entry in byTrip.entries) {
                _ttlCache['tripTickets:${entry.key}'] =
                    _CacheEntry<List<Ticket>>(entry.value, expiresAt);
                _ttlCache['bookedSeats:${entry.key}'] = _CacheEntry<List<String>>(
                  entry.value
                      .where((t) => !t.isCancelled)
                      .expand((t) => _expandSeatTokens(t.seatNumber))
                      .toList(),
                  expiresAt,
                );
              }
            }
            await _saveLocalTickets();
            return remote;
          } catch (_) {}
        }
        final local = _localTickets.where((t) => t.tenantId == tenantId).toList()
          ..sort((a, b) => b.bookedAt.compareTo(a.bookedAt));
        return local;
      },
    );
  }

  /// Cancels/deletes a ticket and immediately frees seats & patches memo/stats TTL caches.
  Future<void> deleteTicket(
    String ticketId, {
    String? tripId,
    String? tenantId,
  }) async {
    await _ensureLocalDbInitialized();
    final existing = _localTickets.where((t) => t.id == ticketId).firstOrNull;
    final resolvedTripId = tripId ?? existing?.tripId;
    final resolvedTenantId = tenantId ?? existing?.tenantId;

    final removedCount = _localTickets.where((t) => t.id == ticketId).length;
    _localTickets.removeWhere((t) => t.id == ticketId);
    await _saveLocalTickets();
    _ttlCache.remove('ticket:$ticketId');

    if (resolvedTripId != null && resolvedTripId.isNotEmpty) {
      _patchListCache<Ticket>('tripTickets:$resolvedTripId', (list) {
        list.removeWhere((t) => t.id == ticketId);
        return list;
      });
      final tripEntry = _ttlCache['tripTickets:$resolvedTripId'];
      if (tripEntry != null && tripEntry.isValid && tripEntry.value is List<Ticket>) {
        final seats = (tripEntry.value as List<Ticket>)
            .where((t) => !t.isCancelled)
            .expand((t) => _expandSeatTokens(t.seatNumber))
            .toList();
        _ttlCache['bookedSeats:$resolvedTripId'] =
            _CacheEntry<List<String>>(seats, tripEntry.expiresAt);
      } else {
        _ttlCache.remove('bookedSeats:$resolvedTripId');
      }
    } else {
      _invalidatePrefix('bookedSeats:');
      _patchPrefixListCache<Ticket>('tripTickets:', (list) {
        list.removeWhere((t) => t.id == ticketId);
        return list;
      });
    }

    if (resolvedTenantId != null && resolvedTenantId.isNotEmpty) {
      _patchPrefixListCache<Ticket>('tenantTickets:$resolvedTenantId:', (list) {
        list.removeWhere((t) => t.id == ticketId);
        return list;
      });
    } else {
      _patchPrefixListCache<Ticket>('tenantTickets:', (list) {
        list.removeWhere((t) => t.id == ticketId);
        return list;
      });
    }
    _patchPrefixListCache<Ticket>('tickets:all:', (list) {
      list.removeWhere((t) => t.id == ticketId);
      return list;
    });
    if (removedCount > 0) {
      _adjustTicketCountCache(-removedCount);
    }

    final db = _db;
    if (db != null) {
      await db.collection('tickets').doc(ticketId).delete();
    }
  }

  /// Cancels an entire ticket OR a subset of seats (partial cancellation).
  /// Preserves audit & refund ledger while immediately freeing cancelled seats.
  Future<CancellationQuote> cancelTicket({
    required Ticket ticket,
    List<String>? seatsToCancel,
    CancellationPolicy policy = const CancellationPolicy(),
    required DateTime departureTime,
    bool busCancelledByAgency = false,
    String reason = '',
    String refundMethod = 'Cash',
    bool markRefundedImmediately = false,
    String actor = 'agency',
    double? overrideFeeAmount,
    double? overrideRefundAmount,
  }) async {
    await _ensureLocalDbInitialized();
    final allSeats = ticket.seatList;
    final targetCancel = (seatsToCancel == null || seatsToCancel.isEmpty)
        ? allSeats
        : allSeats.where((s) => seatsToCancel.contains(s)).toList();
    if (targetCancel.isEmpty) {
      throw StateError('No valid seats selected for cancellation');
    }

    final rawQuote = policy.calculateQuote(
      fareAmount: ticket.fareAmount,
      departureTime: departureTime,
      isScanned: ticket.isScanned,
      busCancelledByAgency: busCancelledByAgency,
      seatsToCancel: targetCancel.length,
      totalSeats: allSeats.isEmpty ? 1 : allSeats.length,
    );
    final fee = overrideFeeAmount ?? rawQuote.cancellationFee;
    final refund = overrideRefundAmount ?? rawQuote.refundAmount;
    final finalQuote = CancellationQuote(
      tier: rawQuote.tier,
      originalFare: rawQuote.originalFare,
      feePercent: rawQuote.feePercent,
      cancellationFee: fee,
      refundAmount: refund,
      hoursRemaining: rawQuote.hoursRemaining,
      canCancel: rawQuote.canCancel,
    );

    final now = DateTime.now();
    final resolvedRefundStatus = refund <= 0
        ? RefundStatus.none
        : (markRefundedImmediately
            ? RefundStatus.refunded
            : RefundStatus.pending);
    final remainingSeats =
        allSeats.where((s) => !targetCancel.contains(s)).toList();

    if (remainingSeats.isNotEmpty) {
      // Partial cancellation: keep active seats on primary ticket & log cancelled ledger entry.
      final activeFare = ((ticket.fareAmount - rawQuote.originalFare)
          .clamp(0.0, ticket.fareAmount));
      final partialLog = TicketChangeLog(
        timestamp: now,
        action: 'partialCancelled',
        summary:
            'Cancelled ${targetCancel.join(", ")} (Fee ₹${fee.toStringAsFixed(0)}, Refund ₹${refund.toStringAsFixed(0)})',
        actor: actor,
        feeAmount: fee,
        refundAmount: refund,
      );
      final updatedPrimary = ticket.copyWith(
        seatNumber: remainingSeats.join(', '),
        fareAmount: activeFare,
        modificationHistory: [...ticket.modificationHistory, partialLog],
      );
      await saveTicket(updatedPrimary);

      final archiveId =
          '${ticket.id}-C${now.millisecondsSinceEpoch % 10000}';
      final archiveTicket = Ticket(
        id: archiveId,
        tenantId: ticket.tenantId,
        tripId: ticket.tripId,
        passengerName: ticket.passengerName,
        passengerPhone: ticket.passengerPhone,
        whatsappPhone: ticket.whatsappPhone,
        seatNumber: targetCancel.join(', '),
        boardingPoint: ticket.boardingPoint,
        dropPoint: ticket.dropPoint,
        qrHash: '${ticket.qrHash}-cancelled',
        trackingUrl: ticket.trackingUrl,
        isScanned: false,
        bookedAt: ticket.bookedAt,
        fareAmount: rawQuote.originalFare,
        status: TicketStatus.cancelled,
        cancellationFee: fee,
        refundAmount: refund,
        refundStatus: resolvedRefundStatus,
        refundMethod: refund > 0 ? refundMethod : '',
        cancellationReason: reason,
        cancelledAt: now,
        modificationHistory: [partialLog],
      );
      await saveTicket(archiveTicket);
      return finalQuote;
    }

    // Full ticket cancellation
    final cancelLog = TicketChangeLog(
      timestamp: now,
      action: 'cancelled',
      summary:
          'Cancelled ${targetCancel.join(", ")} (${rawQuote.feePercent}% fee ₹${fee.toStringAsFixed(0)}, Refund ₹${refund.toStringAsFixed(0)})',
      actor: actor,
      feeAmount: fee,
      refundAmount: refund,
    );
    final updated = ticket.copyWith(
      status: TicketStatus.cancelled,
      cancellationFee: fee,
      refundAmount: refund,
      refundStatus: resolvedRefundStatus,
      refundMethod: refund > 0 ? refundMethod : '',
      cancellationReason: reason,
      cancelledAt: now,
      modificationHistory: [...ticket.modificationHistory, cancelLog],
    );
    await saveTicket(updated);
    return finalQuote;
  }

  /// Changes seat(s) and/or boarding/drop stops within the same trip after conflict validation.
  Future<Ticket> changeTicketSeatsAndStops({
    required Ticket ticket,
    required List<String> newSeats,
    String? newBoardingPoint,
    String? newDropPoint,
    double? newFareAmount,
    double extraAdjustment = 0.0,
    String note = '',
    String actor = 'agency',
  }) async {
    await _ensureLocalDbInitialized();
    final cleanedSeats =
        newSeats.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (cleanedSeats.isEmpty) {
      throw StateError('At least one seat must be selected');
    }
    final effectiveBoarding = newBoardingPoint ?? ticket.boardingPoint;
    final effectiveDrop = newDropPoint ?? ticket.dropPoint;
    final trip = _localTrips.where((t) => t.id == ticket.tripId).firstOrNull;
    final route = trip == null
        ? null
        : (_localRoutes.where((r) => r.id == trip.routeId).firstOrNull ??
            await getRoute(trip.routeId));
    final currentlyBooked = await getBookedSeats(
      ticket.tripId,
      tenantId: ticket.tenantId,
      route: route,
      boardingPoint: effectiveBoarding,
      dropPoint: effectiveDrop,
      forceRefresh: true,
    );
    final ownSeats = ticket.seatList.toSet();
    final conflict = cleanedSeats
        .where((s) => currentlyBooked.contains(s) && !ownSeats.contains(s))
        .toList();
    if (conflict.isNotEmpty) {
      throw StateError('Seat(s) already booked: ${conflict.join(", ")}');
    }

    final boarding = (newBoardingPoint != null && newBoardingPoint.trim().isNotEmpty)
        ? newBoardingPoint.trim()
        : ticket.boardingPoint;
    final drop = (newDropPoint != null && newDropPoint.trim().isNotEmpty)
        ? newDropPoint.trim()
        : ticket.dropPoint;
    final fare = newFareAmount ?? ticket.fareAmount;

    final changes = <String>[];
    if (cleanedSeats.join(', ') != ticket.seatNumber) {
      changes.add('Seat ${ticket.seatNumber} → ${cleanedSeats.join(", ")}');
    }
    if (boarding != ticket.boardingPoint || drop != ticket.dropPoint) {
      changes.add('Stops: $boarding → $drop');
    }
    if (note.trim().isNotEmpty) changes.add(note.trim());

    final log = TicketChangeLog(
      timestamp: DateTime.now(),
      action: cleanedSeats.join(', ') != ticket.seatNumber
          ? 'seatChanged'
          : 'stopChanged',
      summary: changes.isEmpty ? 'Ticket updated' : changes.join(' • '),
      actor: actor,
      adjustmentAmount: extraAdjustment,
    );

    final updated = ticket.copyWith(
      seatNumber: cleanedSeats.join(', '),
      boardingPoint: boarding,
      dropPoint: drop,
      fareAmount: fare,
      adjustmentAmount: ticket.adjustmentAmount + extraAdjustment,
      modificationHistory: [...ticket.modificationHistory, log],
    );
    await saveTicket(updated);
    return updated;
  }

  /// Moves a ticket to another trip/date and seat(s), freeing seats on the old trip.
  Future<Ticket> rescheduleTicket({
    required Ticket ticket,
    required String newTripId,
    required List<String> newSeats,
    String? newBoardingPoint,
    String? newDropPoint,
    double? newFareAmount,
    double rescheduleFee = 0.0,
    String note = '',
    String actor = 'agency',
  }) async {
    await _ensureLocalDbInitialized();
    final cleanedSeats =
        newSeats.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (cleanedSeats.isEmpty) {
      throw StateError('At least one seat must be selected');
    }
    final trip = _localTrips.where((t) => t.id == newTripId).firstOrNull;
    final route = trip == null
        ? null
        : (_localRoutes.where((r) => r.id == trip.routeId).firstOrNull ??
            await getRoute(trip.routeId));
    final currentlyBooked = await getBookedSeats(
      newTripId,
      tenantId: ticket.tenantId,
      route: route,
      boardingPoint: newBoardingPoint ?? ticket.boardingPoint,
      dropPoint: newDropPoint ?? ticket.dropPoint,
      forceRefresh: true,
    );
    final ownSeats = newTripId == ticket.tripId ? ticket.seatList.toSet() : <String>{};
    final conflict = cleanedSeats
        .where((s) => currentlyBooked.contains(s) && !ownSeats.contains(s))
        .toList();
    if (conflict.isNotEmpty) {
      throw StateError('Seat(s) already booked on new trip: ${conflict.join(", ")}');
    }

    final oldTripId = ticket.tripId;
    final boarding = (newBoardingPoint != null && newBoardingPoint.trim().isNotEmpty)
        ? newBoardingPoint.trim()
        : ticket.boardingPoint;
    final drop = (newDropPoint != null && newDropPoint.trim().isNotEmpty)
        ? newDropPoint.trim()
        : ticket.dropPoint;
    final fare = newFareAmount ?? ticket.fareAmount;
    final diff = (fare - ticket.fareAmount) + rescheduleFee;

    final log = TicketChangeLog(
      timestamp: DateTime.now(),
      action: 'rescheduled',
      summary:
          'Trip $oldTripId (${ticket.seatNumber}) → $newTripId (${cleanedSeats.join(", ")})${note.trim().isNotEmpty ? " • ${note.trim()}" : ""}',
      actor: actor,
      feeAmount: rescheduleFee,
      adjustmentAmount: diff,
    );

    final updated = ticket.copyWith(
      tripId: newTripId,
      seatNumber: cleanedSeats.join(', '),
      boardingPoint: boarding,
      dropPoint: drop,
      fareAmount: fare,
      adjustmentAmount: ticket.adjustmentAmount + diff,
      isScanned: false,
      modificationHistory: [...ticket.modificationHistory, log],
    );
    await saveTicket(updated);
    if (oldTripId != newTripId) {
      _patchListCache<Ticket>('tripTickets:$oldTripId', (list) {
        list.removeWhere((t) => t.id == ticket.id);
        return list;
      });
      _ttlCache.remove('bookedSeats:$oldTripId');
    }
    return updated;
  }

  /// Marks a cancelled ticket's pending refund as settled (Cash / UPI / Bank).
  Future<Ticket> markTicketRefunded(
    Ticket ticket, {
    String refundMethod = 'UPI',
  }) async {
    final log = TicketChangeLog(
      timestamp: DateTime.now(),
      action: 'refunded',
      summary: 'Refunded ₹${ticket.refundAmount.toStringAsFixed(0)} via $refundMethod',
      actor: 'agency',
      refundAmount: ticket.refundAmount,
    );
    final updated = ticket.copyWith(
      refundStatus: RefundStatus.refunded,
      refundMethod: refundMethod,
      modificationHistory: [...ticket.modificationHistory, log],
    );
    await saveTicket(updated);
    return updated;
  }

  // ── Passenger Ticket Change / Cancellation Requests ────────────────

  Future<TicketModificationRequest> submitTicketRequest(
    TicketModificationRequest request, {
    DateTime? nowOverride,
  }) async {
    await _ensureLocalDbInitialized();
    final now = nowOverride ?? DateTime.now();
    final existing =
        _localTicketRequests.where((r) => r.id == request.id).firstOrNull;
    if (existing != null) {
      if (existing.requestsLocked) {
        throw StateError(AppL10n.current.passengerReqLockedMsg);
      }
      if (existing.isLimitReached) {
        throw StateError(AppL10n.current.passengerReqLimitReachedMsg);
      }
      final rem = existing.cooldownRemainingSeconds(now: now);
      if (rem > 0) {
        throw StateError(
          AppL10n.current.passengerReqCooldownMsg(rem ~/ 60, rem % 60),
        );
      }
    }

    final nextCount =
        (existing?.requestCount ?? 0) + 1;
    final tracked = request.copyWith(
      submittedAt: now,
      requestCount: nextCount,
      requestsLocked: false,
    );

    _localTicketRequests.removeWhere((r) => r.id == tracked.id);
    _localTicketRequests.insert(0, tracked);
    await _saveLocalTicketRequests();
    _patchListCache<TicketModificationRequest>('ticketRequests:${tracked.tenantId}', (list) {
      list.removeWhere((r) => r.id == tracked.id);
      list.insert(0, tracked);
      return list;
    });
    _ttlCache['ticketRequestsByTicket:${tracked.ticketId}'] =
        _CacheEntry<List<TicketModificationRequest>>(
      [tracked],
      DateTime.now().add(_ticketTtl),
    );
    final db = _db;
    if (db != null) {
      final (_, noticeDays) = retentionForTenant(tracked.tenantId);
      await db
          .collection('ticketRequests')
          .doc(tracked.id)
          .set({
            ...tracked.toJson(),
            'requestsLocked': false,
            'submittedAt': FieldValue.serverTimestamp(),
            'expireAt': Timestamp.fromDate(
              AppConfig.resolveNoticeExpireAt(
                tracked.createdAt,
                retentionDays: noticeDays,
              ),
            ),
          });
    }
    return tracked;
  }

  Future<List<TicketModificationRequest>> getTicketRequestsForTenant(
    String tenantId, {
    bool forceRefresh = false,
  }) {
    return _cachedFetch<List<TicketModificationRequest>>(
      key: 'ticketRequests:$tenantId',
      ttl: _ticketTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final snap = await db
                .collection('ticketRequests')
                .where('tenantId', isEqualTo: tenantId)
                .limit(150)
                .get();
            final remote = snap.docs
                .map((d) => TicketModificationRequest.fromJson(
                    {...d.data(), 'id': d.id}))
                .toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
            _localTicketRequests.removeWhere((r) => r.tenantId == tenantId);
            _localTicketRequests.addAll(remote);
            await _saveLocalTicketRequests();
            return remote;
          } catch (_) {}
        }
        return _localTicketRequests
            .where((r) => r.tenantId == tenantId)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      },
    );
  }

  Future<List<TicketModificationRequest>> getTicketRequestsForTicket(
    String ticketId, {
    bool forceRefresh = false,
  }) {
    return _cachedFetch<List<TicketModificationRequest>>(
      key: 'ticketRequestsByTicket:$ticketId',
      ttl: _ticketTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final doc =
                await db.collection('ticketRequests').doc('REQ_$ticketId').get();
            if (doc.exists && doc.data() != null) {
              final req = TicketModificationRequest.fromJson(
                  {...doc.data()!, 'id': doc.id});
              _localTicketRequests.removeWhere((r) => r.id == req.id);
              _localTicketRequests.add(req);
              await _saveLocalTicketRequests();
              return [req];
            }
          } catch (_) {}
        }
        return _localTicketRequests
            .where((r) => r.ticketId == ticketId)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      },
    );
  }

  Future<void> resolveTicketRequest(
    String requestId, {
    required TicketRequestStatus status,
    String resolutionNote = '',
    bool? lockRequests,
  }) async {
    await _ensureLocalDbInitialized();
    final idx = _localTicketRequests.indexWhere((r) => r.id == requestId);
    final now = DateTime.now();
    if (idx != -1) {
      final current = _localTicketRequests[idx];
      final updated = current.copyWith(
        status: status,
        resolvedAt: now,
        resolutionNote: resolutionNote,
        requestsLocked: lockRequests ?? current.requestsLocked,
      );
      _localTicketRequests[idx] = updated;
      await _saveLocalTicketRequests();
      _patchListCache<TicketModificationRequest>('ticketRequests:${current.tenantId}', (list) {
        list.removeWhere((r) => r.id == requestId);
        list.add(updated);
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      });
      _patchListCache<TicketModificationRequest>('ticketRequestsByTicket:${current.ticketId}', (list) {
        list.removeWhere((r) => r.id == requestId);
        list.add(updated);
        return list;
      });
    } else {
      _patchPrefixListCache<TicketModificationRequest>('ticketRequests:', (list) {
        list.removeWhere((r) => r.id == requestId);
        return list;
      });
      _invalidatePrefix('ticketRequestsByTicket:');
    }
    final db = _db;
    if (db != null) {
      await db.collection('ticketRequests').doc(requestId).update({
        'status': status.toJson(),
        'resolvedAt': now.toIso8601String(),
        if (resolutionNote.isNotEmpty) 'resolutionNote': resolutionNote,
        if (lockRequests != null) 'requestsLocked': lockRequests,
      });
    }
  }

  static List<String> _expandSeatTokens(String rawSeatNumber) {
    return rawSeatNumber
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  /// Resolves a passenger stop label (`name`, `nameGuj`, or phonetic key) to its
  /// ordered index on [route], returning `null` if [route] or label cannot match.
  static int? resolveStopOrderIndex(BusRoute? route, String? stopLabel) {
    if (route == null || route.stops.isEmpty || stopLabel == null) return null;
    final clean = stopLabel.trim().toLowerCase();
    if (clean.isEmpty) return null;
    for (final s in route.stops) {
      if (s.name.trim().toLowerCase() == clean ||
          s.nameGuj.trim().toLowerCase() == clean) {
        return s.orderIndex;
      }
    }
    final targetKey = RouteDiscoveryService.phoneticKey(clean);
    if (targetKey.isEmpty) return null;
    for (final s in route.stops) {
      if (RouteDiscoveryService.phoneticKey(s.name) == targetKey ||
          RouteDiscoveryService.phoneticKey(s.nameGuj) == targetKey) {
        return s.orderIndex;
      }
    }
    return null;
  }

  /// Segment-aware seat conflict engine:
  /// If Ticket A occupies seat `L3` from Surat (0) -> Vadodara (5), then `L3`
  /// is free for Vadodara (5) -> Rajkot (10) (`[0, 5)` and `[5, 10)` do not overlap).
  /// Falls back to blocking the seat whenever [route] or stops are unspecified.
  static List<String> computeBookedSeatsForSegment({
    required List<Ticket> tickets,
    BusRoute? route,
    String? boardingPoint,
    String? dropPoint,
    Map<String, String>? seatBoardings,
    Map<String, String>? seatDrops,
  }) {
    final activeTickets = tickets.where((t) => !t.isCancelled).toList();
    if (route == null ||
        route.stops.isEmpty ||
        (boardingPoint == null && (seatBoardings == null || seatBoardings.isEmpty)) ||
        (dropPoint == null && (seatDrops == null || seatDrops.isEmpty))) {
      return activeTickets.expand((t) => _expandSeatTokens(t.seatNumber)).toList();
    }

    final baseReqB = resolveStopOrderIndex(route, boardingPoint);
    final baseReqD = resolveStopOrderIndex(route, dropPoint);
    final booked = <String>[];

    for (final t in activeTickets) {
      for (final seat in _expandSeatTokens(t.seatNumber)) {
        final reqB = seatBoardings?[seat] != null
            ? resolveStopOrderIndex(route, seatBoardings![seat])
            : baseReqB;
        final reqD = seatDrops?[seat] != null
            ? resolveStopOrderIndex(route, seatDrops![seat])
            : baseReqD;
        final tb = resolveStopOrderIndex(route, t.boardingForSeat(seat));
        final td = resolveStopOrderIndex(route, t.dropForSeat(seat));

        if (reqB == null ||
            reqD == null ||
            tb == null ||
            td == null ||
            reqB >= reqD ||
            tb >= td) {
          booked.add(seat);
          continue;
        }
        // Half-open interval overlap: [tb, td) intersects [reqB, reqD)
        if (tb < reqD && reqB < td) {
          booked.add(seat);
        }
      }
    }
    return booked;
  }

  Future<List<String>> getBookedSeats(
    String tripId, {
    String? tenantId,
    BusRoute? route,
    String? boardingPoint,
    String? dropPoint,
    Map<String, String>? seatBoardings,
    Map<String, String>? seatDrops,
    bool forceRefresh = false,
  }) async {
    final hasSegmentFilter = route != null &&
        boardingPoint != null &&
        boardingPoint.isNotEmpty &&
        dropPoint != null &&
        dropPoint.isNotEmpty;

    if (hasSegmentFilter) {
      final tripTickets = await getTicketsForTrip(
        tripId,
        tenantId: tenantId,
        forceRefresh: forceRefresh,
      );
      return computeBookedSeatsForSegment(
        tickets: tripTickets,
        route: route,
        boardingPoint: boardingPoint,
        dropPoint: dropPoint,
        seatBoardings: seatBoardings,
        seatDrops: seatDrops,
      );
    }

    if (!forceRefresh) {
      final tripTicketsEntry = _ttlCache['tripTickets:$tripId'];
      if (tripTicketsEntry != null &&
          tripTicketsEntry.isValid &&
          tripTicketsEntry.value is List<Ticket>) {
        metrics.cacheHits++;
        final derived = (tripTicketsEntry.value as List<Ticket>)
            .where((t) => !t.isCancelled)
            .expand((t) => _expandSeatTokens(t.seatNumber))
            .toList();
        return derived;
      }
    }
    return _cachedFetch<List<String>>(
      key: 'bookedSeats:$tripId',
      ttl: _ticketTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final effectiveTenant = _resolveTenantIdForTrip(tripId, tenantId);
            Query<Map<String, dynamic>> q =
                db.collection('tickets').where('tripId', isEqualTo: tripId);
            if (effectiveTenant != null && effectiveTenant.isNotEmpty) {
              q = q.where('tenantId', isEqualTo: effectiveTenant);
            }
            final snap = await q.limit(200).get();
            return snap.docs
                .where((d) => (d.data()['status'] as String?) != 'cancelled')
                .expand((d) => _expandSeatTokens(d.data()['seatNumber'] as String? ?? ''))
                .toList();
          } catch (_) {}
        }
        return _localTickets
            .where((t) => t.tripId == tripId && !t.isCancelled)
            .expand((t) => _expandSeatTokens(t.seatNumber))
            .toList();
      },
    );
  }

  /// Shared ref-counted broadcast stream per trip with a 60s linger window.
  /// Switching between Driver Scanner & Passenger Chart reuses the warm listener
  /// with 0 re-attach Firestore reads.
  Stream<List<Ticket>> watchTripTickets(String tripId, {String? tenantId}) {
    final db = _db;
    if (db == null) {
      return Stream.value(_localTickets.where((t) => t.tripId == tripId).toList());
    }

    final effectiveTenant = _resolveTenantIdForTrip(tripId, tenantId);
    final streamKey = (effectiveTenant != null && effectiveTenant.isNotEmpty)
        ? '$effectiveTenant:$tripId'
        : tripId;
    Query<Map<String, dynamic>> query =
        db.collection('tickets').where('tripId', isEqualTo: tripId);
    if (effectiveTenant != null && effectiveTenant.isNotEmpty) {
      query = query.where('tenantId', isEqualTo: effectiveTenant);
    }

    final shared = _sharedTicketStreams.putIfAbsent(
      streamKey,
      () => _SharedTripTicketStream(
        tripId: tripId,
        query: query.limit(200),
        onSnapshot: (tickets) {
          _localTickets.removeWhere((t) => t.tripId == tripId);
          _localTickets.addAll(tickets);
          final expiresAt = DateTime.now().add(_ticketTtl);
          _ttlCache['tripTickets:$tripId'] =
              _CacheEntry<List<Ticket>>(tickets, expiresAt);
          for (final t in tickets) {
            _ttlCache['ticket:${t.id}'] = _CacheEntry<Ticket>(t, expiresAt);
          }
          _ttlCache['bookedSeats:$tripId'] = _CacheEntry<List<String>>(
            tickets
                .where((t) => !t.isCancelled)
                .expand((t) => _expandSeatTokens(t.seatNumber))
                .toList(),
            expiresAt,
          );
        },
        onDispose: () => _sharedTicketStreams.remove(streamKey),
      ),
    );
    return shared.stream;
  }

  /// Shared ref-counted real-time stream for an agency's Passenger Modification/Cancel
  /// requests (`ticketRequests` where `tenantId == tenantId`). 0 polling; updates immediately
  /// when any passenger submits or agency resolves a request.
  Stream<List<TicketModificationRequest>> watchTicketRequestsForTenant(
    String tenantId,
  ) {
    final db = _db;
    if (db == null || tenantId.trim().isEmpty) {
      final filtered = _localTicketRequests
          .where((r) => r.tenantId == tenantId)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Stream.value(filtered);
    }

    final shared = _sharedRequestStreams.putIfAbsent(
      tenantId,
      () => _SharedTenantRequestsStream(
        tenantId: tenantId,
        query: db
            .collection('ticketRequests')
            .where('tenantId', isEqualTo: tenantId)
            .limit(80),
        onSnapshot: (list) {
          _localTicketRequests.removeWhere((r) => r.tenantId == tenantId);
          _localTicketRequests.addAll(list);
          final expiresAt = DateTime.now().add(_ticketTtl);
          _ttlCache['ticketRequests:$tenantId'] =
              _CacheEntry<List<TicketModificationRequest>>(list, expiresAt);
          for (final r in list) {
            _ttlCache['ticketRequestsByTicket:${r.ticketId}'] =
                _CacheEntry<List<TicketModificationRequest>>([r], expiresAt);
          }
        },
        onDispose: () => _sharedRequestStreams.remove(tenantId),
      ),
    );
    return shared.stream;
  }

  /// Single-document real-time stream for a passenger's own ticket (0 polling;
  /// immediately reflects Agency seat/stop/date/cancel/balance updates).
  Stream<Ticket?> watchTicket(String ticketId) {
    final cleanId = ticketId.trim();
    if (cleanId.isEmpty) return Stream.value(null);
    final db = _db;
    if (db == null) {
      return Stream.value(
        _localTickets.where((t) => t.id == cleanId).firstOrNull,
      );
    }
    return db.collection('tickets').doc(cleanId).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      final t = Ticket.fromJson({...snap.data()!, 'id': snap.id});
      _localTickets.removeWhere((x) => x.id == t.id);
      _localTickets.add(t);
      _ttlCache['ticket:${t.id}'] =
          _CacheEntry<Ticket>(t, DateTime.now().add(_ticketTtl));
      return t;
    });
  }

  /// Single-document real-time stream for `ticketRequests/REQ_<ticketId>` so
  /// passenger tracking immediately shows `APPROVED` / `REJECTED` without refresh.
  Stream<TicketModificationRequest?> watchTicketRequest(String ticketId) {
    final cleanId = ticketId.trim();
    if (cleanId.isEmpty) return Stream.value(null);
    final db = _db;
    if (db == null) {
      final found = _localTicketRequests
          .where((r) => r.ticketId == cleanId)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Stream.value(found.firstOrNull);
    }
    return db
        .collection('ticketRequests')
        .doc('REQ_$cleanId')
        .snapshots()
        .map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      final req = TicketModificationRequest.fromJson(
        {...snap.data()!, 'id': snap.id},
      );
      _ttlCache['ticketRequestsByTicket:$cleanId'] =
          _CacheEntry<List<TicketModificationRequest>>(
        [req],
        DateTime.now().add(_ticketTtl),
      );
      return req;
    });
  }

  /// Low-cost Firestore `count()` aggregation (1 read unit per 1,000 tickets instead of N docs).
  Future<int> getTicketCount({bool forceRefresh = false}) {
    return _cachedFetch<int>(
      key: 'tickets:count',
      ttl: _dynamicTripTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final agg = await db.collection('tickets').count().get();
            if (agg.count != null) return agg.count!;
          } catch (_) {}
        }
        return _localTickets.length;
      },
    );
  }

  static const String _ticketIdAlphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  static final Random _secureRng = Random.secure();
  static int _ticketIdLastSecond = -1;
  static int _ticketIdSeq = 0;

  static String _encodeBase32(int value, int length) {
    final chars = List<String>.filled(length, _ticketIdAlphabet[0]);
    var v = value;
    for (var i = length - 1; i >= 0; i--) {
      chars[i] = _ticketIdAlphabet[v & 31];
      v >>= 5;
    }
    return chars.join();
  }

  static int _tenantBucketHash(String? tenantId) {
    final raw = (tenantId ?? '').trim();
    if (raw.isEmpty) return 0;
    var hash = 0x811c9dc5;
    for (final unit in raw.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash & 0x3FF; // 10 bits -> 1,024 agency buckets
  }

  /// Generates a globally unique, contention-free Ticket ID using **0 Firestore reads
  /// and 0 Firestore writes** (scales safely across 50–500+ concurrent agencies).
  ///
  /// Format: `TICK-` + 2-char agency bucket + 5-char epoch seconds (~1 yr window)
  /// + 3-char monotonic-seeded secure entropy (32,768/sec per agency bucket).
  Future<String> generateTicketId({String? tenantId}) async {
    final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    if (nowSec == _ticketIdLastSecond) {
      _ticketIdSeq = (_ticketIdSeq + 1) & 0x7FFF;
    } else {
      _ticketIdLastSecond = nowSec;
      _ticketIdSeq = _secureRng.nextInt(0x8000);
    }

    final agencyCode = _encodeBase32(_tenantBucketHash(tenantId), 2);
    final timeCode = _encodeBase32(nowSec & 0x1FFFFFF, 5);
    final entropyCode = _encodeBase32(_ticketIdSeq, 3);
    return 'TICK-$agencyCode$timeCode$entropyCode';
  }

  // ── Tenants / Agencies ─────────────────────────────────────────────

  Future<List<Tenant>> getTenants({bool forceRefresh = false}) {
    return _cachedFetch<List<Tenant>>(
      key: 'tenants:all',
      ttl: _staticDataTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        if (!forceRefresh && _isPersistentFresh('tenants:all')) {
          metrics.cacheHits++;
          for (final t in _localTenants) {
            _ttlCache['tenant:${t.id}'] = _CacheEntry<Tenant>(t, DateTime.now().add(_staticDataTtl));
          }
          return _localTenants;
        }
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final snap = await db.collection('agencies').limit(250).get();
            final list = snap.docs.map((d) => Tenant.fromJson({...d.data(), 'id': d.id})).toList();
            if (list.isNotEmpty) {
              _localTenants = list;
              for (final t in list) {
                _ttlCache['tenant:${t.id}'] = _CacheEntry<Tenant>(t, DateTime.now().add(_staticDataTtl));
                await _markPersistentFresh('tenant:${t.id}', _persistentTenantDocTtl, save: false);
              }
              await _saveLocalTenants();
              await _markPersistentFresh('tenants:all', _persistentStaticTtl);
              return list;
            }
          } catch (_) {}
        }
        for (final t in _localTenants) {
          _ttlCache['tenant:${t.id}'] = _CacheEntry<Tenant>(t, DateTime.now().add(_staticDataTtl));
        }
        return _localTenants;
      },
    );
  }

  Future<Tenant?> getTenant(String id, {bool forceRefresh = false}) {
    return _cachedFetch<Tenant?>(
      key: 'tenant:$id',
      ttl: _staticDataTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        if (!forceRefresh && _isPersistentFresh('tenant:$id')) {
          metrics.cacheHits++;
          return _localTenants.where((t) => t.id == id).firstOrNull;
        }
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final doc = await db.collection('agencies').doc(id).get();
            if (doc.exists && doc.data() != null) {
              final tenant = Tenant.fromJson({...doc.data()!, 'id': doc.id});
              _localTenants.removeWhere((t) => t.id == id);
              _localTenants.add(tenant);
              await _saveLocalTenants();
              await _markPersistentFresh('tenant:$id', _persistentTenantDocTtl);
              return tenant;
            }
          } catch (_) {}
        }
        return _localTenants.where((t) => t.id == id).firstOrNull;
      },
    );
  }

  Future<void> saveTenant(Tenant tenant) async {
    await _ensureLocalDbInitialized();
    Tenant normalizedTenant = tenant;
    if (tenant.phone != null) {
      final digits = tenant.phone!.replaceAll(RegExp(r'[^0-9]'), '');
      final normalizedPhone = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
      normalizedTenant = tenant.copyWith(phone: normalizedPhone);
    }
    _localTenants.removeWhere((t) => t.id == normalizedTenant.id);
    _localTenants.add(normalizedTenant);
    await _saveLocalTenants();
    _ttlCache['tenant:${normalizedTenant.id}'] =
        _CacheEntry<Tenant>(normalizedTenant, DateTime.now().add(_staticDataTtl));
    _patchListCache<Tenant>('tenants:all', (list) {
      list.removeWhere((t) => t.id == normalizedTenant.id);
      list.add(normalizedTenant);
      return list;
    });
    final db = _db;
    if (db != null) {
      try {
        await db.collection('agencies').doc(normalizedTenant.id).set(normalizedTenant.toJson());
      } catch (e) {
        print("FIRESTORE ERROR in saveTenant: $e");
      }
    }
  }

  Future<void> updateTenantPlan(
    String tenantId, {
    required String planId,
    required String planName,
    required int maxBuses,
    required int planPriceInr,
    DateTime? planExpiresAt,
    bool clearPlanExpiresAt = false,
  }) async {
    await _ensureLocalDbInitialized();
    final idx = _localTenants.indexWhere((t) => t.id == tenantId);
    if (idx != -1) {
      final updated = _localTenants[idx].copyWith(
        planId: planId,
        planName: planName,
        maxBuses: maxBuses,
        planPriceInr: planPriceInr,
        planExpiresAt: planExpiresAt,
        clearPlanExpiresAt: clearPlanExpiresAt,
      );
      _localTenants[idx] = updated;
      _ttlCache['tenant:$tenantId'] =
          _CacheEntry<Tenant>(updated, DateTime.now().add(_staticDataTtl));
      await _saveLocalTenants();
    } else {
      _ttlCache.remove('tenant:$tenantId');
      _persistentExpiries.remove('tenant:$tenantId');
    }
    _patchListCache<Tenant>('tenants:all', (list) {
      final tIdx = list.indexWhere((t) => t.id == tenantId);
      if (tIdx != -1) {
        list[tIdx] = list[tIdx].copyWith(
          planId: planId,
          planName: planName,
          maxBuses: maxBuses,
          planPriceInr: planPriceInr,
          planExpiresAt: planExpiresAt,
          clearPlanExpiresAt: clearPlanExpiresAt,
        );
      }
      return list;
    });
    final db = _db;
    if (db != null) {
      try {
        await db.collection('agencies').doc(tenantId).update({
          'planId': planId,
          'planName': planName,
          'maxBuses': maxBuses,
          'planPriceInr': planPriceInr,
          if (clearPlanExpiresAt)
            'planExpiresAt': FieldValue.delete()
          else if (planExpiresAt != null)
            'planExpiresAt': planExpiresAt.toIso8601String(),
        });
      } catch (e) {
        print("FIRESTORE ERROR in updateTenantPlan: $e");
      }
    }
  }

  // ── Subscription Plans CRUD (Owner Admin) ──────────────────────────

  static List<SubscriptionPlan> _sortPlans(List<SubscriptionPlan> list) {
    final sorted = List<SubscriptionPlan>.from(list);
    sorted.sort((a, b) {
      final cmp = a.sortOrder.compareTo(b.sortOrder);
      return cmp != 0 ? cmp : a.monthlyPriceInr.compareTo(b.monthlyPriceInr);
    });
    return sorted;
  }

  Future<List<SubscriptionPlan>> getSubscriptionPlans({bool forceRefresh = false}) {
    return _cachedFetch<List<SubscriptionPlan>>(
      key: 'plans:all',
      ttl: _staticDataTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        if (!forceRefresh && _isPersistentFresh('plans:all')) {
          metrics.cacheHits++;
          return _sortPlans(_localPlans);
        }
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final snap = await db.collection('plans').limit(100).get();
            final list = snap.docs
                .map((d) => SubscriptionPlan.fromJson({...d.data(), 'id': d.id}))
                .toList();
            if (list.isNotEmpty) {
              _localPlans = _sortPlans(list);
              await _saveLocalPlans();
              await _markPersistentFresh('plans:all', _persistentStaticTtl);
              return _localPlans;
            }
          } catch (_) {}
        }
        return _sortPlans(_localPlans);
      },
    );
  }

  Future<void> saveSubscriptionPlan(SubscriptionPlan plan) async {
    await _ensureLocalDbInitialized();
    _localPlans.removeWhere((p) => p.id == plan.id);
    _localPlans.add(plan);
    _localPlans = _sortPlans(_localPlans);
    await _saveLocalPlans();
    _patchListCache<SubscriptionPlan>('plans:all', (list) {
      list.removeWhere((p) => p.id == plan.id);
      list.add(plan);
      return _sortPlans(list);
    });
    final db = _db;
    if (db != null) {
      try {
        await db.collection('plans').doc(plan.id).set(plan.toJson());
      } catch (e) {
        print("FIRESTORE ERROR in saveSubscriptionPlan: $e");
      }
    }
  }

  Future<void> deleteSubscriptionPlan(String planId) async {
    await _ensureLocalDbInitialized();
    _localPlans.removeWhere((p) => p.id == planId);
    await _saveLocalPlans();
    _patchListCache<SubscriptionPlan>('plans:all', (list) {
      list.removeWhere((p) => p.id == planId);
      return list;
    });
    final db = _db;
    if (db != null) {
      try {
        await db.collection('plans').doc(planId).delete();
      } catch (e) {
        print("FIRESTORE ERROR in deleteSubscriptionPlan: $e");
      }
    }
  }

  Future<void> deleteTenant(String tenantId) async {
    await _ensureLocalDbInitialized();
    _localTenants.removeWhere((t) => t.id == tenantId);
    _localStaff.removeWhere((s) => s.tenantId == tenantId);
    await _saveLocalTenants();
    await _saveLocalStaff();
    _ttlCache.remove('tenant:$tenantId');
    _persistentExpiries.remove('tenant:$tenantId');
    _patchListCache<Tenant>('tenants:all', (list) {
      list.removeWhere((t) => t.id == tenantId);
      return list;
    });
    _patchListCache<UserStaff>('staff:$tenantId', (_) => []);
    _patchListCache<UserStaff>('staff:all', (list) {
      list.removeWhere((s) => s.tenantId == tenantId);
      return list;
    });
    final db = _db;
    if (db != null) {
      try {
        final staffSnap = await db.collection('staff').where('tenantId', isEqualTo: tenantId).get();
        final batch = db.batch();
        batch.delete(db.collection('agencies').doc(tenantId));
        for (final doc in staffSnap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      } catch (_) {}
    }
  }

  Future<void> updateTenantStatus(String tenantId, String status) async {
    await _ensureLocalDbInitialized();
    final idx = _localTenants.indexWhere((t) => t.id == tenantId);
    if (idx != -1) {
      final updated = _localTenants[idx].copyWith(status: status, isActive: status == 'approved');
      _localTenants[idx] = updated;
      _ttlCache['tenant:$tenantId'] = _CacheEntry<Tenant>(updated, DateTime.now().add(_staticDataTtl));
      await _saveLocalTenants();
    } else {
      _ttlCache.remove('tenant:$tenantId');
    _persistentExpiries.remove('tenant:$tenantId');
    }
    _patchListCache<Tenant>('tenants:all', (list) {
      final tIdx = list.indexWhere((t) => t.id == tenantId);
      if (tIdx != -1) {
        list[tIdx] = list[tIdx].copyWith(
          status: status,
          isActive: status == 'approved',
        );
      }
      return list;
    });
    final db = _db;
    if (db != null) {
      try {
        await db.collection('agencies').doc(tenantId).update({
          'status': status,
          'isActive': status == 'approved',
        });
      } catch (_) {}
    }

    if (!_isTesting) {
      try {
        await FirebaseDatabase.instance.ref('tenantStatus/$tenantId').set({
          'status': status,
          'isActive': status == 'approved',
          'updatedAt': DateTime.now().toIso8601String(),
        });
      } catch (_) {}
    }
  }

  /// Resolves cached per-agency retention windows (`dataRetentionDays`, `noticeRetentionDays`)
  /// using in-memory `_localTenants` (0 extra Firestore reads).
  (int dataDays, int noticeDays) retentionForTenant(String tenantId) {
    if (tenantId.isEmpty || tenantId == '__ALL__') {
      return (
        AppConfig.tripAndTicketRetentionDays,
        AppConfig.noticeAndAlertRetentionDays,
      );
    }
    final tenant = _localTenants.where((t) => t.id == tenantId).firstOrNull;
    return (
      tenant?.dataRetentionDays ?? AppConfig.tripAndTicketRetentionDays,
      tenant?.noticeRetentionDays ?? AppConfig.noticeAndAlertRetentionDays,
    );
  }

  /// Admin-only update of per-agency Firestore TTL retention policy (`dataRetentionDays`,
  /// `noticeRetentionDays`) with local & TTL cache sync.
  Future<void> updateAgencyRetention(
    String tenantId, {
    required int dataRetentionDays,
    required int noticeRetentionDays,
  }) async {
    await _ensureLocalDbInitialized();
    final safeData = dataRetentionDays.clamp(1, 365);
    final safeNotice = noticeRetentionDays.clamp(1, 365);

    final idx = _localTenants.indexWhere((t) => t.id == tenantId);
    if (idx != -1) {
      final updated = _localTenants[idx].copyWith(
        dataRetentionDays: safeData,
        noticeRetentionDays: safeNotice,
      );
      _localTenants[idx] = updated;
      _ttlCache['tenant:$tenantId'] =
          _CacheEntry<Tenant>(updated, DateTime.now().add(_staticDataTtl));
      await _saveLocalTenants();
    } else {
      _ttlCache.remove('tenant:$tenantId');
      _persistentExpiries.remove('tenant:$tenantId');
    }
    _patchListCache<Tenant>('tenants:all', (list) {
      final tIdx = list.indexWhere((t) => t.id == tenantId);
      if (tIdx != -1) {
        list[tIdx] = list[tIdx].copyWith(
          dataRetentionDays: safeData,
          noticeRetentionDays: safeNotice,
        );
      }
      return list;
    });

    final db = _db;
    if (db != null) {
      await db.collection('agencies').doc(tenantId).update({
        'dataRetentionDays': safeData,
        'noticeRetentionDays': safeNotice,
      });
    }
  }

  /// Admin immediate cleanup of operational data for a single [tenantId] older than
  /// [dataRetentionDays] (trips/tickets) and [noticeRetentionDays] (requests/notices/SOS).
  /// Never deletes future scheduled trips or tickets belonging to future trips.
  Future<({int trips, int tickets, int requests, int notices, int alerts})>
      purgeAgencyOldOperationalData(
    String tenantId, {
    required int dataRetentionDays,
    required int noticeRetentionDays,
    DateTime? nowOverride,
  }) async {
    await _ensureLocalDbInitialized();
    final now = nowOverride ?? DateTime.now();
    final safeDataDays = dataRetentionDays.clamp(1, 365);
    final safeNoticeDays = noticeRetentionDays.clamp(1, 365);
    final dataCutoff = now.subtract(Duration(days: safeDataDays));
    final noticeCutoff = now.subtract(Duration(days: safeNoticeDays));

    int delTrips = 0;
    int delTickets = 0;
    int delRequests = 0;
    int delNotices = 0;
    int delAlerts = 0;

    final purgedTripIds = <String>{};
    final futureOrKeptTripIds = <String>{};

    // 1. Clean local caches & collect IDs when offline/testing
    _localTrips.removeWhere((trip) {
      if (trip.tenantId != tenantId) return false;
      final refDate = trip.completedAt ?? trip.startDateTime;
      if (trip.startDateTime.isAfter(now)) {
        futureOrKeptTripIds.add(trip.id);
        return false;
      }
      if (refDate.isBefore(dataCutoff)) {
        purgedTripIds.add(trip.id);
        delTrips++;
        return true;
      }
      futureOrKeptTripIds.add(trip.id);
      return false;
    });

    _localTickets.removeWhere((ticket) {
      if (ticket.tenantId != tenantId) return false;
      if (futureOrKeptTripIds.contains(ticket.tripId) &&
          !purgedTripIds.contains(ticket.tripId)) {
        return false;
      }
      final removeByTrip = purgedTripIds.contains(ticket.tripId);
      final removeByAge = !futureOrKeptTripIds.contains(ticket.tripId) &&
          ticket.bookedAt.isBefore(dataCutoff);
      if (removeByTrip || removeByAge) {
        delTickets++;
        return true;
      }
      return false;
    });

    _localTicketRequests.removeWhere((req) {
      if (req.tenantId != tenantId) return false;
      if (req.createdAt.isBefore(noticeCutoff)) {
        delRequests++;
        return true;
      }
      return false;
    });

    await _saveLocalTrips();
    await _saveLocalTickets();
    await _saveLocalTicketRequests();
    _invalidatePrefix('trips:$tenantId');
    _invalidatePrefix('trip:');
    _invalidatePrefix('bookedSeats:');
    _invalidatePrefix('tripTickets:');
    _invalidatePrefix('tenantTickets:$tenantId');
    _invalidatePrefix('tickets:all:');
    _invalidatePrefix('ticketRequests:$tenantId');
    _ttlCache.remove('tickets:count');

    final db = _db;
    if (db == null) {
      return (
        trips: delTrips,
        tickets: delTickets,
        requests: delRequests,
        notices: delNotices,
        alerts: delAlerts,
      );
    }

    // 2. Live Firestore batched cleanup scoped strictly to tenantId
    Future<void> commitDeletes(List<DocumentReference<Map<String, dynamic>>> refs) async {
      for (var i = 0; i < refs.length; i += 400) {
        final chunk = refs.sublist(i, i + 400 > refs.length ? refs.length : i + 400);
        final batch = db.batch();
        for (final r in chunk) {
          batch.delete(r);
        }
        await batch.commit();
      }
    }

    final tripSnap = await db
        .collection('trips')
        .where('tenantId', isEqualTo: tenantId)
        .limit(500)
        .get();
    final remotePurgedTripIds = <String>{};
    final remoteKeptTripIds = <String>{};
    final tripDeletes = <DocumentReference<Map<String, dynamic>>>[];
    for (final doc in tripSnap.docs) {
      final trip = Trip.fromJson({...doc.data(), 'id': doc.id});
      final refDate = trip.completedAt ?? trip.startDateTime;
      if (!trip.startDateTime.isAfter(now) && refDate.isBefore(dataCutoff)) {
        remotePurgedTripIds.add(trip.id);
        tripDeletes.add(doc.reference);
      } else {
        remoteKeptTripIds.add(trip.id);
      }
    }
    await commitDeletes(tripDeletes);
    delTrips = tripDeletes.length;

    // Delete stale RTDB live tracking nodes for purged trips (0 reads, frees RTDB space)
    if (!_isTesting) {
      for (final tid in remotePurgedTripIds) {
        try {
          await FirebaseDatabase.instance.ref('trips/$tid').remove();
        } catch (_) {}
      }
    }

    final ticketSnap = await db
        .collection('tickets')
        .where('tenantId', isEqualTo: tenantId)
        .limit(500)
        .get();
    final ticketDeletes = <DocumentReference<Map<String, dynamic>>>[];
    for (final doc in ticketSnap.docs) {
      final ticket = Ticket.fromJson({...doc.data(), 'id': doc.id});
      if (remoteKeptTripIds.contains(ticket.tripId)) continue;
      if (remotePurgedTripIds.contains(ticket.tripId) ||
          ticket.bookedAt.isBefore(dataCutoff)) {
        ticketDeletes.add(doc.reference);
      }
    }
    await commitDeletes(ticketDeletes);
    delTickets = ticketDeletes.length;

    final reqSnap = await db
        .collection('ticketRequests')
        .where('tenantId', isEqualTo: tenantId)
        .limit(300)
        .get();
    final reqDeletes = <DocumentReference<Map<String, dynamic>>>[];
    for (final doc in reqSnap.docs) {
      final createdAt = parseDateTime(doc.data()['createdAt']);
      if (createdAt != null && createdAt.isBefore(noticeCutoff)) {
        reqDeletes.add(doc.reference);
      }
    }
    await commitDeletes(reqDeletes);
    delRequests = reqDeletes.length;

    final noticeSnap = await db
        .collection('notices')
        .where('tenantId', isEqualTo: tenantId)
        .limit(300)
        .get();
    final noticeDeletes = <DocumentReference<Map<String, dynamic>>>[];
    for (final doc in noticeSnap.docs) {
      final createdAt = parseDateTime(doc.data()['createdAt']);
      if (createdAt != null && createdAt.isBefore(noticeCutoff)) {
        noticeDeletes.add(doc.reference);
      }
    }
    await commitDeletes(noticeDeletes);
    delNotices = noticeDeletes.length;

    final sosSnap = await db
        .collection('sosAlerts')
        .where('tenantId', isEqualTo: tenantId)
        .limit(300)
        .get();
    final sosDeletes = <DocumentReference<Map<String, dynamic>>>[];
    for (final doc in sosSnap.docs) {
      final createdAt = parseDateTime(doc.data()['createdAt']);
      if (createdAt != null && createdAt.isBefore(noticeCutoff)) {
        sosDeletes.add(doc.reference);
      }
    }
    await commitDeletes(sosDeletes);
    delAlerts = sosDeletes.length;

    return (
      trips: delTrips,
      tickets: delTickets,
      requests: delRequests,
      notices: delNotices,
      alerts: delAlerts,
    );
  }

  Future<List<UserStaff>> getAllStaff({bool forceRefresh = false}) {
    return _cachedFetch<List<UserStaff>>(
      key: 'staff:all',
      ttl: _staffTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        if (!forceRefresh && _isPersistentFresh('staff:all')) {
          metrics.cacheHits++;
          for (final s in _localStaff) {
            _ttlCache['staffById:${s.uid}'] = _CacheEntry<UserStaff>(s, DateTime.now().add(_staffTtl));
          }
          return _localStaff;
        }
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final snap = await db.collection('staff').limit(500).get();
            final list = snap.docs.map((d) => UserStaff.fromJson({...d.data(), 'uid': d.id})).toList();
            if (list.isNotEmpty) {
              _localStaff = list;
              for (final s in list) {
                _ttlCache['staffById:${s.uid}'] = _CacheEntry<UserStaff>(s, DateTime.now().add(_staffTtl));
                await _markPersistentFresh('staffById:${s.uid}', _persistentStaffTtl, save: false);
              }
              await _saveLocalStaff();
              await _markPersistentFresh('staff:all', _persistentStaffTtl);
              return list;
            }
          } catch (_) {}
        }
        return _localStaff;
      },
    );
  }

  Future<void> saveStaffWithPin(UserStaff staff, String pin) async {
    await _ensureLocalDbInitialized();
    final digits = staff.phone.replaceAll(RegExp(r'[^0-9]'), '');
    final normalizedPhone = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;

    String uid = staff.uid;

    if (!_isTesting) {
      FirebaseAuth? secondaryAuth;
      try {
        final authEmail = '$normalizedPhone@mytravels.com';
        final primaryApp = Firebase.app();
        late FirebaseApp secondaryApp;
        try {
          secondaryApp = Firebase.app('user_creator');
        } catch (_) {
          secondaryApp = await Firebase.initializeApp(
            name: 'user_creator',
            options: primaryApp.options,
          );
        }
        secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
        final cred = await secondaryAuth.createUserWithEmailAndPassword(
          email: authEmail,
          password: pin,
        );
        if (cred.user != null) {
          uid = cred.user!.uid;
        }
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          throw Exception(AppL10n.current.phoneAlreadyRegisteredErr);
        } else if (e.code == 'weak-password') {
          throw Exception(AppL10n.current.weakPasswordErr);
        } else {
          throw Exception(AppL10n.current.authErrorMsg(e.message ?? e.code));
        }
      } finally {
        if (secondaryAuth != null) {
          try {
            await secondaryAuth.signOut();
          } catch (_) {}
        }
      }
    }

    final normalizedStaff = staff.copyWith(uid: uid, phone: normalizedPhone);

    _localStaff.removeWhere((s) => s.uid == normalizedStaff.uid);
    _localStaff.add(normalizedStaff);
    if (_isTesting) {
      _localPins[normalizedStaff.uid] = pin;
    }
    await _saveLocalStaff();
    _ttlCache['staffById:${normalizedStaff.uid}'] =
        _CacheEntry<UserStaff>(normalizedStaff, DateTime.now().add(_staffTtl));
    _patchListCache<UserStaff>('staff:${normalizedStaff.tenantId}', (list) {
      list.removeWhere((s) => s.uid == normalizedStaff.uid);
      list.add(normalizedStaff);
      return list;
    });
    _patchListCache<UserStaff>('staff:all', (list) {
      list.removeWhere((s) => s.uid == normalizedStaff.uid);
      list.add(normalizedStaff);
      return list;
    });
    final db = _db;
    if (db != null) {
      // Written via primary Admin/Agency session so Firestore rules verify caller role & tenantId.
      // Never store plaintext PIN in Firestore; Firebase Auth owns credentials.
      await db
          .collection('staff')
          .doc(normalizedStaff.uid)
          .set(normalizedStaff.toJson());
    }
  }

  Future<void> deleteStaff(String uid) async {
    await _ensureLocalDbInitialized();
    _localStaff.removeWhere((s) => s.uid == uid);
    _localPins.remove(uid);
    await _saveLocalStaff();
    _ttlCache.remove('staffById:$uid');
    _persistentExpiries.remove('staffById:$uid');
    _patchPrefixListCache<UserStaff>('staff:', (list) {
      list.removeWhere((s) => s.uid == uid);
      return list;
    });
    final db = _db;
    if (db != null) {
      try {
        await db.collection('staff').doc(uid).delete();
      } catch (_) {}
    }
  }

  /// Updates an existing driver/conductor profile without touching their FirebaseAuth credentials.
  Future<void> updateStaffProfile(UserStaff staff) async {
    await _ensureLocalDbInitialized();
    final digits = staff.phone.replaceAll(RegExp(r'[^0-9]'), '');
    final normalizedPhone =
        digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
    final updated = staff.copyWith(phone: normalizedPhone);

    _localStaff.removeWhere((s) => s.uid == updated.uid);
    _localStaff.add(updated);
    await _saveLocalStaff();
    _ttlCache['staffById:${updated.uid}'] =
        _CacheEntry<UserStaff>(updated, DateTime.now().add(_staffTtl));
    _patchListCache<UserStaff>('staff:${updated.tenantId}', (list) {
      list.removeWhere((s) => s.uid == updated.uid);
      list.add(updated);
      return list;
    });
    _patchListCache<UserStaff>('staff:all', (list) {
      list.removeWhere((s) => s.uid == updated.uid);
      list.add(updated);
      return list;
    });

    final db = _db;
    if (db != null) {
      await db.collection('staff').doc(updated.uid).update(updated.toJson());
    }
  }

  /// Offline unit-test authentication helper (production uses Firebase Auth in AuthService).
  Future<AuthUserSession?> authenticate(String phone, String pin) async {
    await _ensureLocalDbInitialized();
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final lookupPhone = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;

    for (final staff in _localStaff) {
      final staffDigits = staff.phone.replaceAll(RegExp(r'[^0-9]'), '');
      final staffPhoneNormalized = staffDigits.length >= 10 ? staffDigits.substring(staffDigits.length - 10) : staffDigits;
      if (staffPhoneNormalized == lookupPhone) {
        final localPin = _localPins[staff.uid];
        if (localPin == pin) {
          return AuthUserSession(
            uid: staff.uid,
            name: staff.name,
            phone: staff.phone,
            role: staff.role,
            tenantId: staff.tenantId,
            branchName: staff.branchName ?? '',
            branchCity: staff.branchCity ?? '',
            branchCommissionPercent: staff.commissionPercent,
            branchCharterCommissionPercent: staff.charterCommissionPercent,
          );
        }
      }
    }
    return null;
  }

  Future<List<Ticket>> getAllTickets({int limit = 200, bool forceRefresh = false}) {
    return _cachedFetch<List<Ticket>>(
      key: 'tickets:all:$limit',
      ttl: _ticketTtl,
      forceRefresh: forceRefresh,
      loader: () async {
        await _ensureLocalDbInitialized();
        final db = _db;
        if (db != null) {
          try {
            metrics.networkQueries++;
            final snap = await db.collection('tickets').limit(limit).get();
            final list = snap.docs.map((d) => Ticket.fromJson({...d.data(), 'id': d.id})).toList();
            if (list.isNotEmpty) {
              _localTickets = list;
              await _saveLocalTickets();
              return list;
            }
          } catch (_) {}
        }
        return _localTickets;
      },
    );
  }
}

/// Offline GPS coordinate queue — capped at 200 latest points to prevent burst uploads.
class OfflineLocationQueue {
  OfflineLocationQueue._();
  static final OfflineLocationQueue instance = OfflineLocationQueue._();

  static const _prefsKey = 'offline_location_queue';
  static const int _maxQueueLength = 200;
  bool? _hasPendingWrites;

  Future<void> enqueue({
    required String tripId,
    required double lat,
    required double lng,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = prefs.getStringList(_prefsKey) ?? [];
      existing.add(jsonEncode({
        'tripId': tripId,
        'lat': lat,
        'lng': lng,
        'timestamp': DateTime.now().toIso8601String(),
      }));
      final trimmed = existing.length > _maxQueueLength
          ? existing.sublist(existing.length - _maxQueueLength)
          : existing;
      await prefs.setStringList(_prefsKey, trimmed);
      _hasPendingWrites = trimmed.isNotEmpty;
    } catch (_) {}
  }

  Future<void> syncPending() async {
    if (_hasPendingWrites == false) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.getStringList(_prefsKey) ?? [];
      if (pending.isEmpty) {
        _hasPendingWrites = false;
        return;
      }

      // Sync only the latest location per tripId so reconnecting doesn't flood RTDB writes.
      final latestByTrip = <String, Map<String, dynamic>>{};
      for (final entry in pending) {
        try {
          final data = jsonDecode(entry) as Map<String, dynamic>;
          final tripId = data['tripId'] as String?;
          if (tripId != null && tripId.isNotEmpty) {
            latestByTrip[tripId] = data;
          }
        } catch (_) {}
      }

      final remaining = <String>[];
      for (final item in latestByTrip.entries) {
        try {
          final tripId = item.key;
          final data = item.value;
          await FirebaseDatabase.instance.ref('trips/$tripId/currentLocation').set({
            'latitude': data['lat'],
            'longitude': data['lng'],
            'lastUpdated': data['timestamp'],
          });
        } catch (_) {
          remaining.add(jsonEncode(item.value));
        }
      }
      await prefs.setStringList(_prefsKey, remaining);
      _hasPendingWrites = remaining.isNotEmpty;
    } catch (_) {}
  }

  Future<int> pendingCount() async {
    if (_hasPendingWrites == false) return 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_prefsKey) ?? [];
      _hasPendingWrites = list.isNotEmpty;
      return list.length;
    } catch (_) {
      return 0;
    }
  }
}

/// Ref-counted shared Firestore snapshot listener with a 60s linger window.
class _SharedTripTicketStream {
  final String tripId;
  final Query<Map<String, dynamic>> query;
  final void Function(List<Ticket> tickets) onSnapshot;
  final VoidCallback onDispose;

  final StreamController<List<Ticket>> _broadcast =
      StreamController<List<Ticket>>.broadcast();
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  Timer? _lingerTimer;
  List<Ticket>? _latest;
  int _listeners = 0;

  _SharedTripTicketStream({
    required this.tripId,
    required this.query,
    required this.onSnapshot,
    required this.onDispose,
  });

  Stream<List<Ticket>> get stream {
    return Stream<List<Ticket>>.multi((controller) {
      _lingerTimer?.cancel();
      _lingerTimer = null;
      _listeners++;
      _ensureAttached();

      if (_latest != null) {
        controller.add(_latest!);
      }

      final sub = _broadcast.stream.listen(
        controller.add,
        onError: controller.addError,
      );

      controller.onCancel = () {
        sub.cancel();
        _listeners--;
        if (_listeners <= 0) {
          _listeners = 0;
          _lingerTimer?.cancel();
          _lingerTimer = Timer(const Duration(seconds: 60), dispose);
        }
      };
    });
  }

  void _ensureAttached() {
    if (_sub != null) return;
    _sub = query.snapshots().listen(
      (snap) {
        final list = snap.docs
            .map((d) => Ticket.fromJson({...d.data(), 'id': d.id}))
            .toList();
        _latest = list;
        onSnapshot(list);
        if (!_broadcast.isClosed) {
          _broadcast.add(list);
        }
      },
      onError: (e, st) {
        if (!_broadcast.isClosed) {
          _broadcast.addError(e, st);
        }
      },
    );
  }

  void dispose() {
    _lingerTimer?.cancel();
    _lingerTimer = null;
    _sub?.cancel();
    _sub = null;
    if (!_broadcast.isClosed) {
      _broadcast.close();
    }
    onDispose();
  }
}

class _SharedTenantRequestsStream {
  final String tenantId;
  final Query<Map<String, dynamic>> query;
  final void Function(List<TicketModificationRequest> requests) onSnapshot;
  final VoidCallback onDispose;

  final StreamController<List<TicketModificationRequest>> _broadcast =
      StreamController<List<TicketModificationRequest>>.broadcast();
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  Timer? _lingerTimer;
  List<TicketModificationRequest>? _latest;
  int _listeners = 0;

  _SharedTenantRequestsStream({
    required this.tenantId,
    required this.query,
    required this.onSnapshot,
    required this.onDispose,
  });

  Stream<List<TicketModificationRequest>> get stream {
    return Stream<List<TicketModificationRequest>>.multi((controller) {
      _lingerTimer?.cancel();
      _lingerTimer = null;
      _listeners++;
      _ensureAttached();

      if (_latest != null) {
        controller.add(_latest!);
      }

      final sub = _broadcast.stream.listen(
        controller.add,
        onError: controller.addError,
      );

      controller.onCancel = () {
        sub.cancel();
        _listeners--;
        if (_listeners <= 0) {
          _listeners = 0;
          _lingerTimer?.cancel();
          _lingerTimer = Timer(const Duration(seconds: 60), dispose);
        }
      };
    });
  }

  void _ensureAttached() {
    if (_sub != null) return;
    _sub = query.snapshots().listen(
      (snap) {
        final list = snap.docs
            .map(
              (d) => TicketModificationRequest.fromJson(
                {...d.data(), 'id': d.id},
              ),
            )
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _latest = list;
        onSnapshot(list);
        if (!_broadcast.isClosed) {
          _broadcast.add(list);
        }
      },
      onError: (e, st) {
        if (!_broadcast.isClosed) {
          _broadcast.addError(e, st);
        }
      },
    );
  }

  void dispose() {
    _lingerTimer?.cancel();
    _lingerTimer = null;
    _sub?.cancel();
    _sub = null;
    if (!_broadcast.isClosed) {
      _broadcast.close();
    }
    onDispose();
  }
}
