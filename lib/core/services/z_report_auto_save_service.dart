import 'dart:io' show Platform;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/z_report_io.dart' as zio;
import 'package:bus_service/web_panels/agency_dashboard/widgets/z_report_pdf_builder.dart';

class ZReportSettings {
  final bool enabled;
  final String directoryPath;

  const ZReportSettings({
    this.enabled = true,
    this.directoryPath = '',
  });
}

/// Manages Agency preferences and automatic one-time Trip Z-Report PDF saving
/// into the user's chosen device/PC folder when any trip completes.
class ZReportAutoSaveService {
  ZReportAutoSaveService._();
  static final ZReportAutoSaveService instance = ZReportAutoSaveService._();

  static const String _enabledPrefix = 'yp_zrep_enabled_v1_';
  static const String _dirPrefix = 'yp_zrep_dir_v1_';
  static const String _exportedPrefix = 'yp_zrep_exported_v1_';

  final Set<String> _inFlightTrips = {};
  final Map<String, Set<String>> _memoryExportedByTenant = {};
  final Map<String, ZReportSettings> _memorySettingsByTenant = {};

  bool get _isTesting =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Future<ZReportSettings> loadSettings(String tenantId) async {
    if (tenantId.isEmpty) {
      return const ZReportSettings();
    }
    if (_isTesting) {
      return _memorySettingsByTenant[tenantId] ?? const ZReportSettings();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool('$_enabledPrefix$tenantId') ?? true;
      String dir = prefs.getString('$_dirPrefix$tenantId') ?? '';
      if (dir.isEmpty) {
        dir = (await zio.resolveDefaultZReportDirectory()) ?? '';
      }
      return ZReportSettings(enabled: enabled, directoryPath: dir);
    } catch (_) {
      return const ZReportSettings();
    }
  }

  Future<void> saveSettings(
    String tenantId, {
    required bool enabled,
    required String directoryPath,
  }) async {
    if (tenantId.isEmpty) return;
    if (_isTesting) {
      _memorySettingsByTenant[tenantId] = ZReportSettings(
        enabled: enabled,
        directoryPath: directoryPath.trim(),
      );
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('$_enabledPrefix$tenantId', enabled);
      await prefs.setString('$_dirPrefix$tenantId', directoryPath.trim());
    } catch (_) {}
  }

  void resetForTest() {
    _inFlightTrips.clear();
    _memoryExportedByTenant.clear();
    _memorySettingsByTenant.clear();
  }

  Future<String?> pickDirectoryPath({String? initialDirectory}) async {
    if (_isTesting || kIsWeb) return null;
    try {
      return await getDirectoryPath(initialDirectory: initialDirectory);
    } catch (_) {
      return null;
    }
  }

  Future<Set<String>> _loadExportedSet(String tenantId) async {
    final mem = _memoryExportedByTenant[tenantId];
    if (mem != null) return mem;
    final set = <String>{};
    if (!_isTesting) {
      try {
        final prefs = await SharedPreferences.getInstance();
        set.addAll(prefs.getStringList('$_exportedPrefix$tenantId') ?? const []);
      } catch (_) {}
    }
    _memoryExportedByTenant[tenantId] = set;
    return set;
  }

  Future<void> _markExported(String tenantId, String tripId) async {
    final set = await _loadExportedSet(tenantId);
    set.add(tripId);
    if (!_isTesting) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList('$_exportedPrefix$tenantId', set.toList());
      } catch (_) {}
    }
  }

  static String buildFilename(Trip trip) {
    final dt = trip.completedAt ?? DateTime.now();
    final dateTag =
        '${dt.year}${dt.month.toString().padLeft(2, '0')}${dt.day.toString().padLeft(2, '0')}';
    final cleanId = trip.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return 'ZReport_${cleanId}_$dateTag.pdf';
  }

  /// Exports a single trip's Z-Report PDF immediately (manual button OR auto-trigger).
  Future<String> exportTripZReport({
    required String tenantId,
    required String agencyName,
    required Trip trip,
    Bus? bus,
    BusRoute? route,
    UserStaff? driver,
    UserStaff? conductor,
    List<Ticket>? preloadedTickets,
    String? overrideDirectory,
  }) async {
    final settings = await loadSettings(tenantId);
    final tickets = preloadedTickets ??
        await FirestoreService.instance.getTicketsForTrip(
          trip.id,
          tenantId: tenantId,
        );

    final bytes = await ZReportPdfBuilder.buildZReportPdf(
      agencyName: agencyName,
      trip: trip,
      bus: bus,
      route: route,
      driver: driver,
      conductor: conductor,
      tickets: tickets,
    );

    final filename = buildFilename(trip);
    final savedLocation = await zio.saveZReportBytes(
      bytes: bytes,
      filename: filename,
      preferredDirectory: overrideDirectory ?? settings.directoryPath,
    );
    await _markExported(tenantId, trip.id);
    return savedLocation;
  }

  /// Checks all completed trips for [tenantId] and automatically exports any
  /// newly completed trip once when Auto Z-Report is enabled.
  Future<List<String>> checkAndExportCompletedTrips({
    required String tenantId,
    required String agencyName,
    required List<Trip> trips,
    required List<Bus> buses,
    required List<BusRoute> routes,
    required List<UserStaff> staff,
    Map<String, List<Ticket>>? preloadedTicketsByTrip,
  }) async {
    if (tenantId.isEmpty) return const [];
    final settings = await loadSettings(tenantId);
    if (!settings.enabled) return const [];

    final exported = await _loadExportedSet(tenantId);
    final savedLocations = <String>[];

    for (final trip in trips) {
      if (trip.status != TripStatus.completed) continue;
      if (exported.contains(trip.id) || _inFlightTrips.contains(trip.id)) {
        continue;
      }
      _inFlightTrips.add(trip.id);
      try {
        final bus = buses.where((b) => b.id == trip.busId).firstOrNull;
        final route = routes.where((r) => r.id == trip.routeId).firstOrNull;
        final driver = staff.where((s) => s.uid == trip.driverId).firstOrNull;
        final conductor =
            staff.where((s) => s.uid == trip.conductorId).firstOrNull;

        final loc = await exportTripZReport(
          tenantId: tenantId,
          agencyName: agencyName,
          trip: trip,
          bus: bus,
          route: route,
          driver: driver,
          conductor: conductor,
          preloadedTickets: preloadedTicketsByTrip?[trip.id],
          overrideDirectory: settings.directoryPath,
        );
        savedLocations.add(loc);
      } catch (_) {
        // Ignore transient write errors; allows retry on next refresh
      } finally {
        _inFlightTrips.remove(trip.id);
      }
    }

    return savedLocations;
  }
}
