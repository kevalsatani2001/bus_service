import 'dart:convert';
import 'package:bus_service/core/models/route_stop.dart';
import 'package:bus_service/core/services/eta_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/route_discovery_service.dart';
import 'package:bus_service/web_panels/agency_dashboard/presentation/agency_dashboard_screen.dart';
import 'package:bus_service/web_panels/agency_dashboard/widgets/route_builder_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('BusRoute & RouteStop serialization', () {
    test('round-trips dynamic highway fields safely', () {
      const route = BusRoute(
        id: 'RT_SURAT_DHARI',
        tenantId: 'demo_agency_001',
        name: 'Surat - Dhari Express',
        origin: 'Surat',
        destination: 'Dhari',
        totalDistanceKm: 488.0,
        estimatedDurationMinutes: 533,
        polylinePoints: [
          {'lat': 21.1702, 'lng': 72.8311},
          {'lat': 21.7051, 'lng': 72.9959},
          {'lat': 21.3281, 'lng': 71.0262},
        ],
        stops: [
          RouteStop(
            id: 'ST00',
            name: 'Surat',
            nameGuj: 'સુરત',
            latitude: 21.1702,
            longitude: 72.8311,
            orderIndex: 0,
            isBoardingPoint: true,
            isDropPoint: false,
            distanceFromOriginKm: 0.0,
            estimatedMinutesFromOrigin: 0,
          ),
          RouteStop(
            id: 'ST01',
            name: 'Dhari',
            nameGuj: 'ધારી',
            latitude: 21.3281,
            longitude: 71.0262,
            orderIndex: 1,
            isBoardingPoint: false,
            isDropPoint: true,
            distanceFromOriginKm: 488.0,
            estimatedMinutesFromOrigin: 533,
          ),
        ],
      );

      final parsed = BusRoute.fromJson(route.toJson());
      expect(parsed.totalDistanceKm, 488.0);
      expect(parsed.estimatedDurationMinutes, 533);
      expect(parsed.polylinePoints.length, 3);
      expect(parsed.stops.first.estimatedMinutesFromOrigin, 0);
      expect(parsed.stops.last.distanceFromOriginKm, 488.0);
      expect(parsed.stops.last.estimatedMinutesFromOrigin, 533);
    });
  });

  group('RouteDiscoveryService unit logic & API parsing', () {
    test('busDurationFromOsrm adds realistic bus pacing margin', () {
      final mins = RouteDiscoveryService.busDurationFromOsrm(488.0, 352.0);
      expect(mins, greaterThanOrEqualTo(485));
      expect(mins, lessThanOrEqualTo(600));
    });

    test('discoverRoute parses OSRM + BigDataCloud and orders stops cleanly', () async {
      final mockClient = MockClient((req) async {
        if (req.url.host == 'router.project-osrm.org') {
          return http.Response(
            jsonEncode({
              'routes': [
                {
                  'distance': 488000,
                  'duration': 21120, // 352 min
                  'geometry': {
                    'coordinates': [
                      [72.8311, 21.1702], // Surat
                      [72.9500, 21.3500], // Kamrej / Ankleshwar area
                      [72.9959, 21.7051], // Bharuch
                      [72.2100, 22.1500], // Tarapur / Dholera area
                      [71.8200, 21.7600], // Bhavnagar
                      [71.2203, 21.6015], // Amreli
                      [71.0262, 21.3281], // Dhari
                    ],
                  },
                }
              ]
            }),
            200,
          );
        }
        if (req.url.host == 'api.bigdatacloud.net') {
          final lat = double.parse(req.url.queryParameters['latitude']!);
          String city = 'Tarapur';
          if (lat < 21.45 && lat > 21.30) city = 'Kamrej';
          if ((lat - 21.70).abs() < 0.05) city = 'Bharuch';
          if ((lat - 21.76).abs() < 0.05) city = 'Bhavnagar';
          if ((lat - 21.60).abs() < 0.05) city = 'Amreli';
          return http.Response(
            jsonEncode({
              'city': city,
              'locality': city,
              'principalSubdivision': 'Gujarat',
            }),
            200,
          );
        }
        if (req.url.host == 'photon.komoot.io') {
          return http.Response(
            jsonEncode({
              'features': [
                {
                  'properties': {
                    'name': 'Dhari',
                    'state': 'Gujarat',
                    'country': 'India',
                  },
                  'geometry': {
                    'coordinates': [71.0262, 21.3281],
                  },
                }
              ],
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final service = RouteDiscoveryService(client: mockClient);

      final places = await service.searchPlaces('Dhari');
      expect(places, isNotEmpty);
      expect(places.first.name, 'Dhari');

      final route = await service.discoverRoute(
        origin: const RoutePlace(
          name: 'Surat',
          subtitle: 'Gujarat',
          latitude: 21.1702,
          longitude: 72.8311,
        ),
        destination: places.first,
      );

      expect(route.totalDistanceKm, closeTo(488.0, 0.5));
      expect(route.stops.first.name, 'Surat');
      expect(route.stops.first.isBoardingPoint, isTrue);
      expect(route.stops.first.isDropPoint, isFalse);
      expect(route.stops.last.name, 'Dhari');
      expect(route.stops.last.isDropPoint, isTrue);
      expect(route.stops.length, greaterThanOrEqualTo(4));

      // Verify monotonic progression along route & timing consistency
      for (var i = 1; i < route.stops.length; i++) {
        expect(
          route.stops[i].estimatedMinutesFromOrigin!,
          greaterThanOrEqualTo(route.stops[i - 1].estimatedMinutesFromOrigin!),
        );
      }
    });

    test('recalculateStopTimings updates distance and minutes cleanly after reorder', () {
      const polyline = [
        LatLng(21.1702, 72.8311),
        LatLng(21.7051, 72.9959),
        LatLng(21.3281, 71.0262),
      ];
      final stops = const [
        RouteStop(
          id: 'S0',
          name: 'Surat',
          nameGuj: 'સુરત',
          latitude: 21.1702,
          longitude: 72.8311,
          orderIndex: 0,
          isBoardingPoint: true,
        ),
        RouteStop(
          id: 'S1',
          name: 'Bharuch',
          nameGuj: 'ભરૂચ',
          latitude: 21.7051,
          longitude: 72.9959,
          orderIndex: 1,
          isBoardingPoint: true,
          isDropPoint: true,
        ),
        RouteStop(
          id: 'S2',
          name: 'Dhari',
          nameGuj: 'ધારી',
          latitude: 21.3281,
          longitude: 71.0262,
          orderIndex: 2,
          isDropPoint: true,
        ),
      ];

      final updated = RouteDiscoveryService.recalculateStopTimings(
        stops,
        polyline: polyline,
        totalDistanceKm: 488.0,
        totalDurationMinutes: 540,
      );

      expect(updated[0].estimatedMinutesFromOrigin, 0);
      expect(updated[1].estimatedMinutesFromOrigin, greaterThan(20));
      expect(updated[1].estimatedMinutesFromOrigin, lessThan(540));
      expect(updated[2].estimatedMinutesFromOrigin, 540);
      expect(updated[2].distanceFromOriginKm, 488.0);
    });

    test('EtaService pre-departure prediction respects route stop estimatedMinutesFromOrigin', () {
      final dep = DateTime(2026, 12, 2, 20, 0);
      final stops = const [
        RouteStop(
          id: 'ST0',
          name: 'Surat',
          nameGuj: 'સુરત',
          latitude: 21.1702,
          longitude: 72.8311,
          orderIndex: 0,
          estimatedMinutesFromOrigin: 0,
        ),
        RouteStop(
          id: 'ST1',
          name: 'Dhari',
          nameGuj: 'ધારી',
          latitude: 21.3281,
          longitude: 71.0262,
          orderIndex: 1,
          estimatedMinutesFromOrigin: 540,
        ),
      ];

      final preds = EtaService.predictStopEtas(
        route: BusRoute(
          id: 'RT_DHARI',
          tenantId: 'demo_agency_001',
          name: 'Surat - Dhari',
          origin: 'Surat',
          destination: 'Dhari',
          stops: stops,
        ),
        referenceStartTime: dep,
        now: dep.subtract(const Duration(hours: 2)),
      );
      expect(preds.first.estimatedArrivalTime, dep);
      expect(preds.last.etaMinutes, 540);
      expect(preds.last.estimatedArrivalTime, dep.add(const Duration(minutes: 540)));
    });
  });

  group('FirestoreService custom routes persistence & Agency UI', () {
    test('saveRoute and getRoutes persist custom route in test cache', () async {
      const customRoute = BusRoute(
        id: 'RT_SURAT_DHARI',
        tenantId: 'demo_agency_001',
        name: 'Surat - Dhari Test Express',
        origin: 'Surat',
        destination: 'Dhari',
        stops: [
          RouteStop(
            id: 'ST00',
            name: 'Surat',
            nameGuj: 'Surat',
            latitude: 21.1702,
            longitude: 72.8311,
            orderIndex: 0,
            isBoardingPoint: true,
          ),
          RouteStop(
            id: 'ST01',
            name: 'Dhari',
            nameGuj: 'Dhari',
            latitude: 21.3281,
            longitude: 71.0262,
            orderIndex: 1,
            isDropPoint: true,
          ),
        ],
      );

      await FirestoreService.instance.saveRoute(customRoute);
      final routes = await FirestoreService.instance.getRoutes('demo_agency_001');
      expect(routes.any((r) => r.id == 'RT_SURAT_DHARI'), isTrue);

      final loaded = await FirestoreService.instance.getRoute('RT_SURAT_DHARI');
      expect(loaded?.name, 'Surat - Dhari Test Express');

      await FirestoreService.instance.deleteRoute('RT_SURAT_DHARI');
    });

    testWidgets('AgencyDashboardScreen navigates to Routes tab and opens RouteBuilderSheet',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final mockClient = MockClient((req) async {
        if (req.url.host == 'router.project-osrm.org') {
          return http.Response(
            jsonEncode({
              'routes': [
                {
                  'distance': 488000,
                  'duration': 21000,
                  'geometry': {
                    'coordinates': [
                      [72.8311, 21.1702],
                      [72.9959, 21.7051],
                      [71.0262, 21.3281],
                    ],
                  },
                }
              ]
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({'city': 'Bharuch', 'principalSubdivision': 'Gujarat'}),
          200,
        );
      });

      await tester.pumpWidget(const MaterialApp(home: AgencyDashboardScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Routes'));
      await tester.pumpAndSettle();
      expect(find.text('Bus Routes & Auto-Detected Stops'), findsOneWidget);
      expect(find.text('Create Route with Map'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: RouteBuilderSheet(
            tenantId: 'demo_agency_001',
            themeColor: Colors.indigo,
            discoveryService: RouteDiscoveryService(client: mockClient),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Surat → Dhari'));
      await tester.pumpAndSettle();

      expect(find.textContaining('stops across 488 km'), findsOneWidget);
      expect(find.text('Bharuch'), findsAtLeastNWidgets(1));
    });
  });
}
