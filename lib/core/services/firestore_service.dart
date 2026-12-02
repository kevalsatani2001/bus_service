import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/seed_data_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

/// Central Firestore data access with seed-data fallback.
class FirestoreService {
  FirestoreService._();
  static final FirestoreService instance = FirestoreService._();

  static FirebaseFirestore get database {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return FirebaseFirestore.instance;
    }
    try {
      return FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'bus-service');
    } catch (_) {
      return FirebaseFirestore.instance;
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

  // Local persistence cache
  static List<Tenant> _localTenants = [];
  static List<UserStaff> _localStaff = [];
  static Map<String, String> _localPins = {};
  static List<Bus> _localBuses = [];
  static List<Trip> _localTrips = [];
  static List<BusRoute> _localRoutes = [];
  static List<Ticket> _localTickets = [];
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
      _localDbInitialized = true;
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();

      // Load Tenants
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

      // Load Staff
      final staffJson = prefs.getString('local_staff');
      if (staffJson != null) {
        final List<dynamic> list = jsonDecode(staffJson);
        _localStaff = list.map((item) => UserStaff.fromJson(item)).toList();
      } else {
        _localStaff = List.from(SeedDataService.defaultStaff);
      }

      // Load Pins
      final pinsJson = prefs.getString('local_pins');
      if (pinsJson != null) {
        final Map<String, dynamic> map = jsonDecode(pinsJson);
        _localPins = map.map((k, v) => MapEntry(k, v as String));
      } else {
        _localPins = {
          'D101': '1234',
          'C201': '1234',
          'D102': '1234',
          'C202': '1234',
        };
      }

      // Load Buses
      final busesJson = prefs.getString('local_buses');
      if (busesJson != null) {
        final List<dynamic> list = jsonDecode(busesJson);
        _localBuses = list.map((item) => Bus.fromJson(item)).toList();
      } else {
        _localBuses = List.from(SeedDataService.defaultBuses);
      }

      // Load Trips
      final tripsJson = prefs.getString('local_trips');
      if (tripsJson != null) {
        final List<dynamic> list = jsonDecode(tripsJson);
        _localTrips = list.map((item) => Trip.fromJson(item)).toList();
      } else {
        _localTrips = List.from(SeedDataService.defaultTrips);
      }

      // Load Routes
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

      // Load Tickets
      final ticketsJson = prefs.getString('local_tickets');
      if (ticketsJson != null) {
        final List<dynamic> list = jsonDecode(ticketsJson);
        _localTickets = list.map((item) => Ticket.fromJson(item)).toList();
      } else {
        _localTickets = [];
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
      if (_localPins.isEmpty) {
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
      _localDbInitialized = true;
    }
  }

  Future<void> _saveLocalTenants() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('local_tenants', jsonEncode(_localTenants.map((t) => t.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> _saveLocalStaff() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('local_staff', jsonEncode(_localStaff.map((s) => s.toJson()).toList()));
      await prefs.setString('local_pins', jsonEncode(_localPins));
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

  Future<List<Bus>> getBuses(String tenantId) async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final snap = await db.collection('buses').where('tenantId', isEqualTo: tenantId).get();
        final list = snap.docs.map((d) => Bus.fromJson({...d.data(), 'id': d.id})).toList();
        if (list.isNotEmpty) {
          _localBuses.removeWhere((b) => b.tenantId == tenantId);
          _localBuses.addAll(list);
          await _saveLocalBuses();
          return list;
        }
      } catch (_) {}
    }
    return _localBuses.where((b) => b.tenantId == tenantId).toList();
  }

  Future<void> addBus(Bus bus) async {
    await _ensureLocalDbInitialized();
    _localBuses.removeWhere((b) => b.id == bus.id);
    _localBuses.add(bus);
    await _saveLocalBuses();
    final db = _db;
    if (db != null) {
      await db.collection('buses').doc(bus.id).set(bus.toJson());
    }
  }

  Future<List<UserStaff>> getStaff(String tenantId) async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final snap = await db.collection('staff').where('tenantId', isEqualTo: tenantId).get();
        final list = snap.docs.map((d) => UserStaff.fromJson({...d.data(), 'uid': d.id})).toList();
        if (list.isNotEmpty) {
          _localStaff.removeWhere((s) => s.tenantId == tenantId);
          _localStaff.addAll(list);
          await _saveLocalStaff();
          return list;
        }
      } catch (_) {}
    }
    return _localStaff.where((s) => s.tenantId == tenantId).toList();
  }

  Future<UserStaff?> getStaffById(String uid) async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final doc = await db.collection('staff').doc(uid).get();
        if (doc.exists && doc.data() != null) {
          final staff = UserStaff.fromJson({...doc.data()!, 'uid': doc.id});
          _localStaff.removeWhere((s) => s.uid == uid);
          _localStaff.add(staff);
          await _saveLocalStaff();
          return staff;
        }
      } catch (_) {}
    }
    return _localStaff.where((s) => s.uid == uid).firstOrNull;
  }

  Future<BusRoute?> getRoute(String routeId) async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final doc = await db.collection('routes').doc(routeId).get();
        if (doc.exists && doc.data() != null) {
          final route = BusRoute.fromJson({...doc.data()!, 'id': doc.id});
          _localRoutes.removeWhere((r) => r.id == route.id);
          _localRoutes.add(route);
          await _saveLocalRoutes();
          return route;
        }
      } catch (_) {}
    }
    final cached = _localRoutes.where((r) => r.id == routeId).firstOrNull;
    if (cached != null) return cached;
    if (routeId == 'RT001') return SeedDataService.suratBardoliRoute;
    if (routeId == 'SURAT_RIRAMPUR') return SeedDataService.suratRirampurRoute;
    return null;
  }

  Future<List<BusRoute>> getRoutes(String tenantId) async {
    await _ensureLocalDbInitialized();
    final db = _db;
    final seedDefaults = <BusRoute>[
      if (tenantId == SeedDataService.defaultTenantId) ...[
        SeedDataService.suratBardoliRoute,
        SeedDataService.suratRirampurRoute,
      ],
    ];
    if (db != null) {
      try {
        final snap = await db
            .collection('routes')
            .where('tenantId', isEqualTo: tenantId)
            .get();
        final remote = snap.docs
            .map((d) => BusRoute.fromJson({...d.data(), 'id': d.id}))
            .toList();
        if (remote.isNotEmpty) {
          final byId = <String, BusRoute>{
            for (final r in seedDefaults) r.id: r,
            for (final r in remote) r.id: r,
          };
          final merged = byId.values.toList();
          _localRoutes.removeWhere((r) => r.tenantId == tenantId);
          _localRoutes.addAll(merged);
          await _saveLocalRoutes();
          return merged;
        }
      } catch (_) {}
    }
    final localForTenant =
        _localRoutes.where((r) => r.tenantId == tenantId).toList();
    if (localForTenant.isNotEmpty) {
      final byId = <String, BusRoute>{
        for (final r in seedDefaults) r.id: r,
        for (final r in localForTenant) r.id: r,
      };
      return byId.values.toList();
    }
    return seedDefaults;
  }

  Future<void> saveRoute(BusRoute route) async {
    await _ensureLocalDbInitialized();
    _localRoutes.removeWhere((r) => r.id == route.id);
    _localRoutes.add(route);
    await _saveLocalRoutes();
    final db = _db;
    if (db != null) {
      await db.collection('routes').doc(route.id).set(route.toJson());
    }
  }

  Future<void> deleteRoute(String routeId) async {
    await _ensureLocalDbInitialized();
    _localRoutes.removeWhere((r) => r.id == routeId);
    await _saveLocalRoutes();
    final db = _db;
    if (db != null) {
      await db.collection('routes').doc(routeId).delete();
    }
  }

  Future<List<Trip>> getTrips(String tenantId) async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final snap = await db.collection('trips').where('tenantId', isEqualTo: tenantId).get();
        final list = snap.docs.map((d) => Trip.fromJson({...d.data(), 'id': d.id})).toList();
        if (list.isNotEmpty) {
          _localTrips.removeWhere((t) => t.tenantId == tenantId);
          _localTrips.addAll(list);
          await _saveLocalTrips();
          return list;
        }
      } catch (_) {}
    }
    return _localTrips.where((t) => t.tenantId == tenantId).toList();
  }

  Future<Trip?> getTrip(String tripId) async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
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
      _localTrips[idx] = trip.copyWith(
        status: status,
        departedAt: effectiveDepartedAt ?? trip.departedAt,
        completedAt: effectiveCompletedAt ?? trip.completedAt,
        delayMinutes: computedDelayMinutes ?? trip.delayMinutes,
      );
      await _saveLocalTrips();
    }

    final payload = <String, dynamic>{
      'status': status.toJson(),
      if (effectiveDepartedAt != null) 'departedAt': effectiveDepartedAt.toIso8601String(),
      if (effectiveCompletedAt != null) 'completedAt': effectiveCompletedAt.toIso8601String(),
      if (computedDelayMinutes != null) 'delayMinutes': computedDelayMinutes,
    };

    final db = _db;
    if (db != null) {
      await db.collection('trips').doc(tripId).set(payload, SetOptions(merge: true));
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
      _localTrips[idx] = _localTrips[idx].copyWith(
        delayMinutes: safeDelay,
        startDateTime: startDateTime ?? _localTrips[idx].startDateTime,
      );
      await _saveLocalTrips();
    }

    final payload = <String, dynamic>{
      'delayMinutes': safeDelay,
      if (startDateTime != null) 'startDateTime': startDateTime.toIso8601String(),
    };

    final db = _db;
    if (db != null) {
      await db.collection('trips').doc(tripId).set(payload, SetOptions(merge: true));
    }

    if (!_isTesting) {
      try {
        await FirebaseDatabase.instance.ref('trips/$tripId').update(payload);
      } catch (_) {}
    }
  }

  Future<void> addTrip(Trip trip) async {
    await _ensureLocalDbInitialized();
    _localTrips.removeWhere((t) => t.id == trip.id);
    _localTrips.add(trip);
    await _saveLocalTrips();
    final db = _db;
    if (db != null) {
      await db.collection('trips').doc(trip.id).set(trip.toJson());
    }
  }

  Future<void> saveTicket(Ticket ticket) async {
    await _ensureLocalDbInitialized();
    _localTickets.removeWhere((t) => t.id == ticket.id);
    _localTickets.add(ticket);
    await _saveLocalTickets();
    final db = _db;
    if (db != null) {
      await db.collection('tickets').doc(ticket.id).set(ticket.toJson());
    }
  }

  Future<Ticket?> getTicket(String ticketId) async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final doc = await db.collection('tickets').doc(ticketId).get();
        if (doc.exists && doc.data() != null) {
          final ticket = Ticket.fromJson({...doc.data()!, 'id': doc.id});
          _localTickets.removeWhere((t) => t.id == ticketId);
          _localTickets.add(ticket);
          await _saveLocalTickets();
          return ticket;
        }
      } catch (_) {}
    }
    return _localTickets.where((t) => t.id == ticketId).firstOrNull;
  }

  static List<String> _expandSeatTokens(String rawSeatNumber) {
    return rawSeatNumber
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  Future<List<String>> getBookedSeats(String tripId) async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final snap = await db.collection('tickets').where('tripId', isEqualTo: tripId).get();
        return snap.docs
            .expand((d) => _expandSeatTokens(d.data()['seatNumber'] as String? ?? ''))
            .toList();
      } catch (_) {}
    }
    return _localTickets
        .where((t) => t.tripId == tripId)
        .expand((t) => _expandSeatTokens(t.seatNumber))
        .toList();
  }

  Stream<List<Ticket>> watchTripTickets(String tripId) {
    final db = _db;
    if (db != null) {
      try {
        return db
            .collection('tickets')
            .where('tripId', isEqualTo: tripId)
            .snapshots()
            .map((snap) => snap.docs.map((d) => Ticket.fromJson({...d.data(), 'id': d.id})).toList());
      } catch (_) {}
    }
    return Stream.value(_localTickets.where((t) => t.tripId == tripId).toList());
  }

  Future<String> generateTicketId() async {
    final db = _db;
    if (db != null) {
      try {
        final counterRef = db.collection('counters').doc('tickets');
        return await db.runTransaction<String>((tx) async {
          final snap = await tx.get(counterRef);
          final current = (snap.data()?['last'] as int?) ?? 1041;
          final next = current + 1;
          tx.set(counterRef, {'last': next}, SetOptions(merge: true));
          return 'TICK-$next';
        });
      } catch (_) {}
    }
    return 'TICK-${DateTime.now().millisecondsSinceEpoch % 100000}';
  }

  // ── Tenants / Agencies ─────────────────────────────────────────────

  Future<List<Tenant>> getTenants() async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final snap = await db.collection('agencies').get();
        final list = snap.docs.map((d) => Tenant.fromJson({...d.data(), 'id': d.id})).toList();
        if (list.isNotEmpty) {
          _localTenants = list;
          await _saveLocalTenants();
          return list;
        }
      } catch (_) {}
    }
    return _localTenants;
  }

  Future<Tenant?> getTenant(String id) async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final doc = await db.collection('agencies').doc(id).get();
        if (doc.exists && doc.data() != null) {
          final tenant = Tenant.fromJson({...doc.data()!, 'id': doc.id});
          _localTenants.removeWhere((t) => t.id == id);
          _localTenants.add(tenant);
          await _saveLocalTenants();
          return tenant;
        }
      } catch (_) {}
    }
    return _localTenants.where((t) => t.id == id).firstOrNull;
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
    final db = _db;
    if (db != null) {
      try {
        await db.collection('agencies').doc(normalizedTenant.id).set(normalizedTenant.toJson());
      } catch (e) {
        print("FIRESTORE ERROR in saveTenant: $e");
      }
    }
  }

  Future<void> deleteTenant(String tenantId) async {
    await _ensureLocalDbInitialized();
    _localTenants.removeWhere((t) => t.id == tenantId);
    // Also delete agency staff
    _localStaff.removeWhere((s) => s.tenantId == tenantId);
    await _saveLocalTenants();
    await _saveLocalStaff();
    final db = _db;
    if (db != null) {
      try {
        await db.collection('agencies').doc(tenantId).delete();
        final staffSnap = await db.collection('staff').where('tenantId', isEqualTo: tenantId).get();
        for (final doc in staffSnap.docs) {
          await doc.reference.delete();
        }
      } catch (_) {}
    }
  }

  Future<void> updateTenantStatus(String tenantId, String status) async {
    await _ensureLocalDbInitialized();
    final idx = _localTenants.indexWhere((t) => t.id == tenantId);
    if (idx != -1) {
      final updated = _localTenants[idx].copyWith(status: status, isActive: status == 'approved');
      _localTenants[idx] = updated;
      await _saveLocalTenants();
    }
    final db = _db;
    if (db != null) {
      try {
        await db.collection('agencies').doc(tenantId).update({
          'status': status,
          'isActive': status == 'approved',
        });
      } catch (_) {}
    }
  }

  Future<List<UserStaff>> getAllStaff() async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final snap = await db.collection('staff').get();
        final list = snap.docs.map((d) => UserStaff.fromJson({...d.data(), 'uid': d.id})).toList();
        if (list.isNotEmpty) {
          _localStaff = list;
          await _saveLocalStaff();
          return list;
        }
      } catch (_) {}
    }
    return _localStaff;
  }

  Future<void> saveStaffWithPin(UserStaff staff, String pin) async {
    await _ensureLocalDbInitialized();
    final digits = staff.phone.replaceAll(RegExp(r'[^0-9]'), '');
    final normalizedPhone = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;

    String uid = staff.uid;
    FirebaseFirestore? authWriteDb = _db;
    FirebaseAuth? authToSignOut;

    if (!_isTesting) {
      try {
        final authEmail = '$normalizedPhone@mytravels.com';
        // Use a secondary FirebaseApp when creating users so an already logged-in Admin/Agency stays signed in.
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
        final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
        final cred = await secondaryAuth.createUserWithEmailAndPassword(
          email: authEmail,
          password: pin,
        );
        if (cred.user != null) {
          uid = cred.user!.uid;
        }
        // Write staff document using the authenticated secondary app so self-registration also has request.auth != null.
        authWriteDb = FirebaseFirestore.instanceFor(app: secondaryApp, databaseId: 'bus-service');
        authToSignOut = secondaryAuth;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          throw Exception('આ મોબાઈલ નંબર પહેલેથી રજીસ્ટર થયેલ છે (This phone number is already registered)');
        } else if (e.code == 'weak-password') {
          throw Exception('પાસવર્ડ ઓછામાં ઓછો ૬ અંકનો હોવો જોઈએ (Password must be at least 6 characters)');
        } else {
          throw Exception('Authentication error: ${e.message ?? e.code}');
        }
      }
    }

    final normalizedStaff = staff.copyWith(uid: uid, phone: normalizedPhone);

    _localStaff.removeWhere((s) => s.uid == normalizedStaff.uid);
    _localStaff.add(normalizedStaff);
    _localPins[normalizedStaff.uid] = pin;
    await _saveLocalStaff();
    try {
      if (authWriteDb != null) {
        await authWriteDb.collection('staff').doc(normalizedStaff.uid).set({
          ...normalizedStaff.toJson(),
          'pin': pin,
        });
      }
    } finally {
      if (authToSignOut != null) {
        try {
          await authToSignOut.signOut();
        } catch (_) {}
      }
    }
  }

  Future<void> deleteStaff(String uid) async {
    await _ensureLocalDbInitialized();
    _localStaff.removeWhere((s) => s.uid == uid);
    _localPins.remove(uid);
    await _saveLocalStaff();
    final db = _db;
    if (db != null) {
      try {
        await db.collection('staff').doc(uid).delete();
      } catch (_) {}
    }
  }

  Future<AuthUserSession?> authenticate(String phone, String pin) async {
    await _ensureLocalDbInitialized();
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final lookupPhone = digits.length >= 10 ? digits.substring(digits.length - 10) : digits;

    final db = _db;
    if (db != null) {
      try {
        final snap = await db
            .collection('staff')
            .where('phone', isEqualTo: lookupPhone)
            .limit(1)
            .get();
        if (snap.docs.isNotEmpty) {
          final doc = snap.docs.first;
          final data = doc.data();
          if ((data['pin'] as String? ?? '') == pin) {
            final staff = UserStaff.fromJson({...data, 'uid': doc.id});
            return AuthUserSession(
              uid: staff.uid,
              name: staff.name,
              phone: staff.phone,
              role: staff.role,
              tenantId: staff.tenantId,
            );
          }
        }
      } catch (_) {}
    }

    // Fallback local auth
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
          );
        }
      }
    }
    return null;
  }

  Future<List<Ticket>> getAllTickets() async {
    await _ensureLocalDbInitialized();
    final db = _db;
    if (db != null) {
      try {
        final snap = await db.collection('tickets').get();
        final list = snap.docs.map((d) => Ticket.fromJson({...d.data(), 'id': d.id})).toList();
        if (list.isNotEmpty) {
          _localTickets = list;
          await _saveLocalTickets();
          return list;
        }
      } catch (_) {}
    }
    return _localTickets;
  }
}

/// Offline GPS coordinate queue — saves locally when network drops, syncs on reconnect.
class OfflineLocationQueue {
  OfflineLocationQueue._();
  static final OfflineLocationQueue instance = OfflineLocationQueue._();

  static const _prefsKey = 'offline_location_queue';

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
      await prefs.setStringList(_prefsKey, existing);
    } catch (_) {}
  }

  Future<void> syncPending() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.getStringList(_prefsKey) ?? [];
      if (pending.isEmpty) return;

      final remaining = <String>[];
      for (final entry in pending) {
        try {
          final data = jsonDecode(entry) as Map<String, dynamic>;
          final tripId = data['tripId'] as String;
          await FirebaseDatabase.instance.ref('trips/$tripId/currentLocation').set({
            'latitude': data['lat'],
            'longitude': data['lng'],
            'lat': data['lat'],
            'lng': data['lng'],
            'lastUpdated': data['timestamp'],
          });
        } catch (_) {
          remaining.add(entry);
        }
      }
      await prefs.setStringList(_prefsKey, remaining);
    } catch (_) {}
  }

  Future<int> pendingCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_prefsKey) ?? []).length;
    } catch (_) {
      return 0;
    }
  }
}
