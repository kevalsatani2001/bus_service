import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/seed_data_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FirestoreService.instance.clearMemoryCache();
    FirestoreService.metrics.reset();
  });

  group('FirestoreService cost optimization (TTL cache & request coalescing)', () {
    test('populates per-item cache from list fetches & increments cacheHits', () async {
      final fs = FirestoreService.instance;
      const tenantId = SeedDataService.defaultTenantId;

      final routes = await fs.getRoutes(tenantId);
      expect(routes, isNotEmpty);
      expect(FirestoreService.metrics.cacheHits, 0);

      // Second getRoutes call & getRoute call hit cache
      final routesAgain = await fs.getRoutes(tenantId);
      final singleRoute = await fs.getRoute(routes.first.id);
      expect(routesAgain.length, routes.length);
      expect(singleRoute?.id, routes.first.id);
      expect(FirestoreService.metrics.cacheHits, 2);

      // getBuses populates single getBus cache
      final buses = await fs.getBuses(tenantId);
      expect(buses, isNotEmpty);
      final singleBus = await fs.getBus(buses.first.id);
      expect(singleBus?.id, buses.first.id);
      expect(FirestoreService.metrics.cacheHits, 3);

      // getTenants populates single getTenant cache
      final tenants = await fs.getTenants();
      expect(tenants, isNotEmpty);
      final singleTenant = await fs.getTenant(tenants.first.id);
      expect(singleTenant?.id, tenants.first.id);
      expect(FirestoreService.metrics.cacheHits, 4);
    });

    test('coalesces simultaneous identical requests into a single loader flight', () async {
      final fs = FirestoreService.instance;
      const tenantId = SeedDataService.defaultTenantId;

      final results = await Future.wait([
        fs.getTrips(tenantId),
        fs.getTrips(tenantId),
        fs.getTrips(tenantId),
      ]);

      expect(results[0].length, results[1].length);
      expect(results[1].length, results[2].length);
      expect(FirestoreService.metrics.coalescedRequests, greaterThanOrEqualTo(2));
    });

    test('invalidates affected caches immediately on saveTicket & getTicketCount stays accurate', () async {
      final fs = FirestoreService.instance;
      final beforeCount = await fs.getTicketCount();
      final initialSeats = await fs.getBookedSeats('TR_COST_CHECK');
      expect(initialSeats, isEmpty);

      await fs.saveTicket(
        Ticket(
          id: 'TICK-COST-1',
          tenantId: SeedDataService.defaultTenantId,
          tripId: 'TR_COST_CHECK',
          passengerName: 'Kishan Patel',
          passengerPhone: '9876543210',
          seatNumber: 'L1, L2',
          boardingPoint: 'Surat',
          dropPoint: 'Dhari',
          qrHash: 'https://building-guard-app.web.app/track.html?ticket=TICK-COST-1',
          isScanned: false,
          bookedAt: DateTime.now(),
        ),
      );

      final afterSeats = await fs.getBookedSeats('TR_COST_CHECK');
      expect(afterSeats, containsAll(['L1', 'L2']));

      final afterCount = await fs.getTicketCount();
      expect(afterCount, greaterThanOrEqualTo(beforeCount + 1));

      await fs.markTicketScanned('TICK-COST-1');
      final scannedTicket = await fs.getTicket('TICK-COST-1');
      expect(scannedTicket?.isScanned, isTrue);
    });

    test('caches trip/tenant tickets with Smart TTL and deletes ticket/bus/trip/staff cleanly',
        () async {
      final fs = FirestoreService.instance;
      const tenantId = SeedDataService.defaultTenantId;
      const tripId = 'TR_MEMO_TTL';

      await fs.saveTicket(
        Ticket(
          id: 'TICK-MEMO-1',
          tenantId: tenantId,
          tripId: tripId,
          passengerName: 'Harshbhai Desai',
          passengerPhone: '9876500011',
          seatNumber: 'L4, L5',
          boardingPoint: 'Kamrej',
          dropPoint: 'Dhari',
          qrHash: 'https://building-guard-app.web.app/track.html?ticket=TICK-MEMO-1',
          isScanned: false,
          bookedAt: DateTime.now(),
        ),
      );

      final memo1 = await fs.getTicketsForTrip(tripId);
      expect(memo1.map((t) => t.id), contains('TICK-MEMO-1'));
      final hitsBefore = FirestoreService.metrics.cacheHits;
      final memo2 = await fs.getTicketsForTrip(tripId);
      expect(memo2.length, memo1.length);
      expect(FirestoreService.metrics.cacheHits, hitsBefore + 1);

      final tenantTickets1 = await fs.getTenantTickets(tenantId);
      expect(tenantTickets1.map((t) => t.id), contains('TICK-MEMO-1'));
      await fs.getTenantTickets(tenantId);
      expect(FirestoreService.metrics.cacheHits, hitsBefore + 2);

      // Cancel ticket releases seats & updates memo immediately
      await fs.deleteTicket('TICK-MEMO-1', tripId: tripId, tenantId: tenantId);
      final memoAfterDelete = await fs.getTicketsForTrip(tripId);
      expect(memoAfterDelete.map((t) => t.id), isNot(contains('TICK-MEMO-1')));
      final seatsAfterDelete = await fs.getBookedSeats(tripId);
      expect(seatsAfterDelete, isNot(contains('L4')));
      expect(seatsAfterDelete, isNot(contains('L5')));

      // Bus & Trip & Staff CRUD update/delete
      final bus = Bus(
        id: 'B_CRUD_1',
        busNumber: 'GJ-05-ZZ-9999',
        tenantId: tenantId,
        totalSeats: 40,
        layoutType: BusLayoutType.seater,
      );
      await fs.addBus(bus);
      expect((await fs.getBuses(tenantId)).any((b) => b.id == 'B_CRUD_1'), isTrue);
      await fs.deleteBus('B_CRUD_1', tenantId: tenantId);
      expect((await fs.getBuses(tenantId)).any((b) => b.id == 'B_CRUD_1'), isFalse);

      final conductor = UserStaff(
        uid: 'COND_CRUD_1',
        name: 'Mahesh Conductor',
        phone: '9825011223',
        role: UserRole.conductor,
        tenantId: tenantId,
        status: 'approved',
      );
      await fs.saveStaffWithPin(conductor, '123456');
      await fs.updateStaffProfile(conductor.copyWith(name: 'Maheshbhai Updated'));
      final updatedStaff = await fs.getStaffById('COND_CRUD_1');
      expect(updatedStaff?.name, 'Maheshbhai Updated');
      await fs.deleteStaff('COND_CRUD_1');

      final trip = Trip(
        id: 'TR_CRUD_1',
        tenantId: tenantId,
        busId: 'B1',
        driverId: 'S1',
        conductorId: 'COND_CRUD_1',
        routeId: 'RT001',
        status: TripStatus.scheduled,
        startDateTime: DateTime.now().add(const Duration(hours: 2)),
      );
      await fs.addTrip(trip);
      expect((await fs.getTrips(tenantId)).any((t) => t.id == 'TR_CRUD_1'), isTrue);
      await fs.deleteTrip('TR_CRUD_1', tenantId: tenantId);
      expect((await fs.getTrips(tenantId)).any((t) => t.id == 'TR_CRUD_1'), isFalse);
    });
  });
}
