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
            discoveryService: RouteDiscoveryService(
              client: mockClient,
              customPlacesIndex: const [
                IndexedPlace(
                  name: 'Bharuch',
                  latitude: 21.7051,
                  longitude: 72.9959,
                  population: 169007,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Surat → Dhari'));
      await tester.pumpAndSettle();

      expect(find.textContaining('488 km'), findsAtLeastNWidgets(1));
      await tester.scrollUntilVisible(
        find.text('Bharuch'),
        240,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      expect(find.text('Bharuch'), findsAtLeastNWidgets(1));
    });

    test('discoverRouteOptions returns route alternatives & extracts dense Saurashtra gamda', () async {
      final saurashtraIndex = const [
        IndexedPlace(name: 'Bharuch', latitude: 21.7051, longitude: 72.9959, population: 169007),
        IndexedPlace(name: 'Ranpur', latitude: 22.3516, longitude: 71.7118, population: 16944),
        IndexedPlace(name: 'Paliyad', latitude: 22.2576, longitude: 71.5602, population: 10862),
        IndexedPlace(name: 'Vinchhiya', latitude: 22.2103, longitude: 71.3797, population: 12355),
        IndexedPlace(name: 'Jasdan', latitude: 22.0371, longitude: 71.2079, population: 48483),
        IndexedPlace(name: 'Atkot', latitude: 22.0103, longitude: 71.1485, population: 0),
        IndexedPlace(name: 'Untvad', latitude: 21.9202, longitude: 71.2222, population: 2500),
        IndexedPlace(name: 'Kotda Pitha', latitude: 21.9564, longitude: 71.2040, population: 4000),
      ];

      final mockClient = MockClient((req) async {
        if (req.url.host == 'router.project-osrm.org') {
          return http.Response(
            jsonEncode({
              'routes': [
                {
                  'distance': 435000,
                  'duration': 21000,
                  'geometry': {
                    'coordinates': [
                      [72.8311, 21.1702],
                      [72.9959, 21.7051],
                      [71.7118, 22.3516],
                      [71.5602, 22.2576],
                      [71.3797, 22.2103],
                      [71.2079, 22.0371],
                      [71.1485, 22.0103],
                      [71.2040, 21.9564],
                      [71.2222, 21.9202],
                      [71.3054, 21.8458],
                    ],
                  },
                },
                {
                  'distance': 422000,
                  'duration': 18500,
                  'geometry': {
                    'coordinates': [
                      [72.8311, 21.1702],
                      [72.9959, 21.7051],
                      [71.3054, 21.8458],
                    ],
                  },
                }
              ]
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'city': 'Bharuch'}), 200);
      });

      final service = RouteDiscoveryService(
        client: mockClient,
        customPlacesIndex: saurashtraIndex,
      );

      final gamdaHits = await service.searchPlaces('Kotda');
      expect(gamdaHits.any((p) => p.name == 'Kotda Pitha'), isTrue);

      final options = await service.discoverRouteOptions(
        origin: const RoutePlace(name: 'Surat', subtitle: 'GJ', latitude: 21.1702, longitude: 72.8311),
        destination: const RoutePlace(name: 'Babra', subtitle: 'GJ', latitude: 21.8458, longitude: 71.3054),
      );
      expect(options.length, 2);

      final stopNames = options.first.stops.map((s) => s.name).toList();
      for (final expected in ['Ranpur', 'Paliyad', 'Vinchhiya', 'Jasdan', 'Atkot', 'Untvad', 'Kotda Pitha', 'Babra']) {
        expect(stopNames, contains(expected));
      }
      expect(options.first.majorStops.length, lessThanOrEqualTo(options.first.stops.length));
    });

    testWidgets('RouteBuilderSheet renders Surat -> Babra via preset on mobile width without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final mockClient = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'routes': [
              {
                'distance': 435000,
                'duration': 21000,
                'geometry': {
                  'coordinates': [
                    [72.8311, 21.1702],
                    [71.7118, 22.3516],
                    [71.5602, 22.2576],
                    [71.2079, 22.0371],
                    [71.3054, 21.8458],
                  ],
                },
              }
            ]
          }),
          200,
        );
      });

      final discovery = RouteDiscoveryService(
        client: mockClient,
        customPlacesIndex: const [
          IndexedPlace(name: 'Ranpur', latitude: 22.3516, longitude: 71.7118, population: 16944),
          IndexedPlace(name: 'Paliyad', latitude: 22.2576, longitude: 71.5602, population: 10862),
          IndexedPlace(name: 'Jasdan', latitude: 22.0371, longitude: 71.2079, population: 48483),
          IndexedPlace(name: 'Atkot', latitude: 22.0103, longitude: 71.1485, population: 0),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: RouteBuilderSheet(
            tenantId: 'demo_agency_001',
            themeColor: Colors.indigo,
            discoveryService: discovery,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Surat → Babra (Via Ranpur, Jasdan)'));
      await tester.pumpAndSettle();

      expect(find.textContaining('435 km'), findsAtLeastNWidgets(1));
      expect(find.textContaining('All Gamda'), findsOneWidget);
      expect(find.text('Atkot'), findsAtLeastNWidgets(1));
    });

    test('rankLocalPlaces handles Gujarati phonetic typos, aliases, and district queries', () {
      final index = const [
        IndexedPlace(
          name: 'Vallabhipur',
          latitude: 21.8887,
          longitude: 71.8794,
          population: 18663,
          district: 'Bhavnagar',
          aliases: ['Valabhipur', 'Vala'],
        ),
        IndexedPlace(
          name: 'Paliyad',
          latitude: 23.3805,
          longitude: 72.5537,
          population: 0,
          district: 'Gandhinagar',
        ),
        IndexedPlace(
          name: 'Paliyad',
          latitude: 22.2576,
          longitude: 71.5602,
          population: 10862,
          district: 'Botad',
          aliases: ['Paliad'],
        ),
        IndexedPlace(
          name: 'Kotda Pitha',
          latitude: 21.9564,
          longitude: 71.2040,
          population: 4000,
          district: 'Amreli',
          aliases: ['Kotra Pitha', 'Kotdapitha'],
        ),
        IndexedPlace(
          name: 'Devaliya Mota',
          latitude: 21.8060,
          longitude: 71.1257,
          population: 100,
          district: 'Amreli',
          aliases: ['Mota Devaliya'],
        ),
      ];

      final valHits = RouteDiscoveryService.rankLocalPlaces('valabipur', index);
      expect(valHits, isNotEmpty);
      expect(valHits.first.name, 'Vallabhipur');
      expect(valHits.first.subtitle, contains('Bhavnagar'));

      final paliHits = RouteDiscoveryService.rankLocalPlaces('Paliyad Botad', index);
      expect(paliHits, isNotEmpty);
      expect(paliHits.first.subtitle, contains('Botad'));

      final kotdaHits = RouteDiscoveryService.rankLocalPlaces('kotdapitha', index);
      expect(kotdaHits, isNotEmpty);
      expect(kotdaHits.first.name, 'Kotda Pitha');

      final motaHits = RouteDiscoveryService.rankLocalPlaces('Mota Devaliya', index);
      expect(motaHits, isNotEmpty);
      expect(motaHits.first.name, 'Devaliya Mota');
      expect(motaHits.first.subtitle, contains('Amreli'));
    });

    test('Kotda Pitha to Devaliya Mota corridor extracts all intermediate villages cleanly', () {
      const polyline = [
        LatLng(21.9564, 71.2040), // Kotda Pitha
        LatLng(21.9202, 71.2222), // Untvad
        LatLng(21.8431, 71.2377), // Chamardi area
        LatLng(21.8060, 71.1257), // Devaliya Mota
      ];
      final cumKm = RouteDiscoveryService.cumulativeKmAlong(polyline);
      const index = [
        IndexedPlace(name: 'Untvad', latitude: 21.9202, longitude: 71.2222, population: 2500, district: 'Amreli'),
        IndexedPlace(name: 'Charkha', latitude: 21.8820, longitude: 71.2320, population: 100, district: 'Amreli'),
        IndexedPlace(name: 'Chamardi', latitude: 21.8431, longitude: 71.2377, population: 100, district: 'Amreli'),
        IndexedPlace(name: 'Vavdi', latitude: 21.8250, longitude: 71.1850, population: 100, district: 'Amreli'),
        IndexedPlace(name: 'Dharai', latitude: 21.8140, longitude: 71.1500, population: 100, district: 'Amreli'),
      ];
      final extracted = RouteDiscoveryService.extractCorridorPlaces(
        polyline: polyline,
        cumKm: cumKm,
        index: index,
      );
      final stops = RouteDiscoveryService.buildOrderedStops(
        origin: const RoutePlace(name: 'Kotda Pitha', subtitle: 'Amreli', latitude: 21.9564, longitude: 71.2040),
        destination: const RoutePlace(name: 'Devaliya Mota', subtitle: 'Amreli', latitude: 21.8060, longitude: 71.1257),
        sampledIntermediate: extracted,
        totalDistanceKm: 26.0,
        polyTotalKm: cumKm.last,
        totalDurationMinutes: 35,
        minSpacingKm: 1.8,
      );
      final names = stops.map((s) => s.name).toList();
      for (final expected in ['Kotda Pitha', 'Untvad', 'Charkha', 'Chamardi', 'Vavdi', 'Dharai', 'Devaliya Mota']) {
        expect(names, contains(expected));
      }
    });

    test('tight 1.15km highway corridor rejects 3.2km off-highway villages while spatial grid keeps on-road order', () {
      const polyline = [
        LatLng(21.9564, 71.2040), // Kotda Pitha
        LatLng(21.9202, 71.2222), // Untvad
        LatLng(21.8431, 71.2377), // Chamardi area
        LatLng(21.8060, 71.1257), // Devaliya Mota
      ];
      final cumKm = RouteDiscoveryService.cumulativeKmAlong(polyline);

      // Build > 400 places so spatial grid path is exercised too.
      final largeIndex = <IndexedPlace>[
        const IndexedPlace(name: 'Untvad', latitude: 21.9202, longitude: 71.2222, population: 2500, district: 'Amreli'),
        const IndexedPlace(name: 'Charkha', latitude: 21.8820, longitude: 71.2320, population: 1200, district: 'Amreli'),
        // ~3.3 km off the Chamardi -> Devaliya Mota highway segment
        const IndexedPlace(name: 'OffHighwaySideVillage', latitude: 21.8550, longitude: 71.1800, population: 1400, district: 'Amreli'),
        for (var i = 0; i < 420; i++)
          IndexedPlace(
            name: 'RemotePlace$i',
            latitude: 23.0 + (i % 20) * 0.05,
            longitude: 72.0 + (i ~/ 20) * 0.05,
            population: 500,
          ),
      ];

      final extracted = RouteDiscoveryService.extractCorridorPlaces(
        polyline: polyline,
        cumKm: cumKm,
        index: largeIndex,
      );
      final extractedNames = extracted.map((e) => e.place.name).toList();
      expect(extractedNames, containsAllInOrder(['Untvad', 'Charkha']));
      expect(extractedNames, isNot(contains('OffHighwaySideVillage')));
    });

    test('long highway (>=60km) uses 0.75km threshold & picks prominent on-road stop over nearby side hamlet', () async {
      // Simulate ~85km straight highway east-to-west at lat=21.80, lon=71.80 -> 71.00
      final mockClient = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'routes': [
              {
                'distance': 85000,
                'duration': 4800,
                'geometry': {
                  'coordinates': [
                    [71.8000, 21.8000],
                    [71.5159, 21.8049], // passes directly through Dhasa
                    [71.0000, 21.8000],
                  ],
                },
              }
            ]
          }),
          200,
        );
      });

      final service = RouteDiscoveryService(
        client: mockClient,
        customPlacesIndex: const [
          // Side hamlet projecting slightly earlier along highway, ~0.5km south of Dhasa
          IndexedPlace(name: 'Dhasa Vishi', latitude: 21.8003, longitude: 71.5165, population: 100),
          // Actual highway town right on the line
          IndexedPlace(name: 'Dhasa', latitude: 21.8049, longitude: 71.5159, population: 14448),
          // Side-road village ~0.95km off highway (> 0.75km on >=60km highway)
          IndexedPlace(name: 'SideRoadGamdu', latitude: 21.8105, longitude: 71.3000, population: 200),
          // Directly on highway
          IndexedPlace(name: 'OnHighwayGamdu', latitude: 21.8020, longitude: 71.2500, population: 400),
        ],
      );

      final route = await service.discoverRoute(
        origin: const RoutePlace(name: 'Start', subtitle: 'GJ', latitude: 21.8000, longitude: 71.8000),
        destination: const RoutePlace(name: 'End', subtitle: 'GJ', latitude: 21.8000, longitude: 71.0000),
      );
      final names = route.stops.map((s) => s.name).toList();
      expect(names, contains('Dhasa'));
      expect(names, isNot(contains('Dhasa Vishi')));
      expect(names, contains('OnHighwayGamdu'));
      expect(names, isNot(contains('SideRoadGamdu')));
    });

    test('filters noise outposts, excludes pop=0 from majorStops, and snaps stop pins onto highway',
        () async {
      final mockClient = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'routes': [
              {
                'distance': 85000,
                'duration': 4800,
                'geometry': {
                  'coordinates': [
                    [71.8000, 21.8000],
                    [71.0000, 21.8000],
                  ],
                },
              }
            ]
          }),
          200,
        );
      });

      final service = RouteDiscoveryService(
        client: mockClient,
        customPlacesIndex: const [
          IndexedPlace(name: 'Abkari Outpost', latitude: 21.8005, longitude: 71.6000, population: 0),
          IndexedPlace(name: 'HighwayTown', latitude: 21.8025, longitude: 71.5000, population: 25000),
          IndexedPlace(name: 'SmallOnRoadGam', latitude: 21.8015, longitude: 71.3000, population: 0),
          IndexedPlace(name: 'OffHighwayBypassTown', latitude: 21.8110, longitude: 71.2000, population: 20000),
        ],
      );

      final route = await service.discoverRoute(
        origin: const RoutePlace(name: 'Start', subtitle: 'GJ', latitude: 21.8000, longitude: 71.8000),
        destination: const RoutePlace(name: 'End', subtitle: 'GJ', latitude: 21.8000, longitude: 71.0000),
      );

      final allNames = route.stops.map((s) => s.name).toList();
      expect(allNames, isNot(contains('Abkari Outpost')));
      expect(allNames, isNot(contains('OffHighwayBypassTown')));
      expect(allNames, contains('HighwayTown'));
      expect(allNames, contains('SmallOnRoadGam'));

      // HighwayTown was 0.28km north of lat=21.8000 -> snapped cleanly onto the highway line!
      final townStop = route.stops.firstWhere((s) => s.name == 'HighwayTown');
      expect(townStop.latitude, closeTo(21.8000, 0.0002));

      // majorStops includes HighwayTown (>=10k) and excludes pop=0 SmallOnRoadGam
      final majorNames = route.majorStops.map((s) => s.name).toList();
      expect(majorNames, contains('HighwayTown'));
      expect(majorNames, isNot(contains('SmallOnRoadGam')));
    });

    test('rankLocalPlaces & matchesRouteQuery resolve single districts, aliases, and Village + District disambiguation', () {
      const customIndex = [
        IndexedPlace(
          name: 'Mahuva',
          latitude: 21.09,
          longitude: 71.76,
          population: 98000,
          district: 'Bhavnagar',
        ),
        IndexedPlace(
          name: 'Mahuva',
          latitude: 21.00,
          longitude: 73.15,
          population: 45000,
          district: 'Surat',
        ),
        IndexedPlace(
          name: 'Mandvi',
          latitude: 22.83,
          longitude: 69.35,
          population: 52000,
          district: 'Kutch',
        ),
        IndexedPlace(
          name: 'Mandvi',
          latitude: 21.25,
          longitude: 73.30,
          population: 19000,
          district: 'Surat',
        ),
        IndexedPlace(
          name: 'Palanpur',
          latitude: 24.17,
          longitude: 72.43,
          population: 140000,
          district: 'Banaskantha',
        ),
        IndexedPlace(
          name: 'Savarkundla',
          latitude: 21.33,
          longitude: 71.31,
          population: 80000,
          district: 'Amreli',
        ),
      ];

      // 1. Disambiguating duplicate town names by District
      final bhavMahuva =
          RouteDiscoveryService.rankLocalPlaces('Mahuva Bhavnagar', customIndex);
      expect(bhavMahuva, isNotEmpty);
      expect(bhavMahuva.first.subtitle, contains('Bhavnagar'));

      final suratMahuva =
          RouteDiscoveryService.rankLocalPlaces('Surat Mahuva', customIndex);
      expect(suratMahuva, isNotEmpty);
      expect(suratMahuva.first.subtitle, contains('Surat'));

      // 2. Canonical synonym Kachchh -> Kutch + District + Town
      final kutchMandvi =
          RouteDiscoveryService.rankLocalPlaces('Kachchh Mandvi', customIndex);
      expect(kutchMandvi, isNotEmpty);
      expect(kutchMandvi.first.name, 'Mandvi');
      expect(kutchMandvi.first.subtitle, contains('Kutch'));

      // 3. Single-word District-only query ("Banaskantha" -> returns Palanpur!)
      final banasHits =
          RouteDiscoveryService.rankLocalPlaces('Banaskantha', customIndex);
      expect(banasHits.map((e) => e.name), contains('Palanpur'));

      // 4. matchesRouteQuery matches intermediate stop OR its district!
      final amreliMatch = RouteDiscoveryService.matchesRouteQuery(
        'Amreli',
        routeName: 'Surat - Una Express',
        origin: 'Surat',
        destination: 'Una',
        stops: const [
          (name: 'Savarkundla', nameGuj: 'સાવરકુંડલા'),
        ],
        placeIndex: customIndex,
      );
      expect(amreliMatch, isTrue);

      final gujMatch = RouteDiscoveryService.matchesRouteQuery(
        'સાવરકુંડલા',
        routeName: 'Surat - Una Express',
        origin: 'Surat',
        destination: 'Una',
        stops: const [
          (name: 'Savarkundla', nameGuj: 'સાવરકુંડલા'),
        ],
        placeIndex: customIndex,
      );
      expect(gujMatch, isTrue);
    });
  });
}
