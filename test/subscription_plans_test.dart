import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/features/auth/presentation/admin_screens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SubscriptionPlan & Bus Quota Enforcement', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FirestoreService.instance.clearMemoryCache();
    });

    test('SubscriptionPlan defaultPlans seed 5 tiers with unlimited staff and valid JSON roundtrip', () {
      expect(SubscriptionPlan.defaultPlans.length, equals(5));
      for (final plan in SubscriptionPlan.defaultPlans) {
        expect(plan.unlimitedStaff, isTrue);
        final decoded = SubscriptionPlan.fromJson(plan.toJson());
        expect(decoded, equals(plan));
      }
      final growth = SubscriptionPlan.defaultPlans.firstWhere((p) => p.id == 'growth');
      expect(growth.monthlyPriceInr, equals(1999));
      expect(growth.maxBuses, equals(8));
    });

    test('FirestoreService supports full Plans CRUD with zero-read cache patching', () async {
      final fs = FirestoreService.instance;
      final initial = await fs.getSubscriptionPlans();
      expect(initial.length, greaterThanOrEqualTo(5));

      const created = SubscriptionPlan(
        id: 'seasonal_tour',
        name: 'Seasonal Tour',
        monthlyPriceInr: 4499,
        yearlyPriceInr: 44999,
        maxBuses: 20,
        durationDays: 90,
        badge: 'YATRA',
        description: '20 Buses • Unlimited Crew • 90-Day Yatra Season',
        sortOrder: 9,
      );
      await fs.saveSubscriptionPlan(created);

      final afterCreate = await fs.getSubscriptionPlans();
      expect(afterCreate.any((p) => p.id == 'seasonal_tour' && p.maxBuses == 20), isTrue);

      await fs.saveSubscriptionPlan(created.copyWith(monthlyPriceInr: 4999, maxBuses: 25));
      final afterUpdate = await fs.getSubscriptionPlans();
      final updated = afterUpdate.firstWhere((p) => p.id == 'seasonal_tour');
      expect(updated.monthlyPriceInr, equals(4999));
      expect(updated.maxBuses, equals(25));

      await fs.deleteSubscriptionPlan('seasonal_tour');
      final afterDelete = await fs.getSubscriptionPlans();
      expect(afterDelete.any((p) => p.id == 'seasonal_tour'), isFalse);
    });

    test('Tenant Custom Plan enforces maxBuses & planExpiresAt while allowing edits of existing buses', () async {
      final fs = FirestoreService.instance;
      final customTenant = Tenant(
        id: 'T_PLAN_TEST',
        name: 'Patel Coach Test',
        isActive: true,
        status: 'approved',
        createdAt: DateTime.now(),
        planId: 'custom',
        planName: 'Custom Plan',
        maxBuses: 1,
        planPriceInr: 1499,
        planExpiresAt: DateTime.now().add(const Duration(days: 30)),
      );
      await fs.saveTenant(customTenant);

      // Adding 1st bus succeeds
      const bus1 = Bus(
        id: 'B_PLAN_1',
        busNumber: 'GJ-05-PLAN-0001',
        tenantId: 'T_PLAN_TEST',
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
      );
      await fs.addBus(bus1);

      // Editing existing bus still succeeds even at 1/1 limit
      await fs.addBus(bus1.copyWith(totalSeats: 38));

      // Adding 2nd bus throws Bus limit reached
      const bus2 = Bus(
        id: 'B_PLAN_2',
        busNumber: 'GJ-05-PLAN-0002',
        tenantId: 'T_PLAN_TEST',
        totalSeats: 36,
        layoutType: BusLayoutType.sleeper,
      );
      await expectLater(
        () => fs.addBus(bus2),
        throwsA(isA<Exception>().having((e) => e.toString(), 'message', contains('Bus limit reached'))),
      );

      // Mark plan expired -> blocks adding even after increasing limit
      await fs.updateTenantPlan(
        'T_PLAN_TEST',
        planId: 'custom',
        planName: 'Custom Plan',
        maxBuses: 5,
        planPriceInr: 2999,
        planExpiresAt: DateTime.now().subtract(const Duration(days: 1)),
      );
      await expectLater(
        () => fs.addBus(bus2),
        throwsA(isA<Exception>().having((e) => e.toString(), 'message', contains('expired'))),
      );

      // Cleanup
      await fs.deleteBus('B_PLAN_1', tenantId: 'T_PLAN_TEST');
      await fs.deleteTenant('T_PLAN_TEST');
    });

    testWidgets('Owner Admin sees Plans CRUD tab and creates a plan cleanly',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        BlocProvider<AuthBloc>(
          create: (_) => AuthBloc(
            initialSession: const AuthUserSession(
              uid: 'owner1',
              name: 'App Owner',
              phone: '9999999999',
              role: UserRole.admin,
              tenantId: '',
            ),
          ),
          child: const MaterialApp(home: AdminDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Plans'), findsOneWidget);
      await tester.tap(find.text('Plans'));
      await tester.pumpAndSettle();

      expect(find.text('Subscription Plans (CRUD)'), findsOneWidget);
      expect(find.text('Starter'), findsOneWidget);
      expect(find.text('Growth'), findsOneWidget);
      expect(find.text('Unlimited Drivers & Conductors'), findsAtLeastNWidgets(1));

      // Create a new plan via UI
      await tester.tap(find.text('Add Plan').first);
      await tester.pumpAndSettle();
      expect(find.text('Create Subscription Plan'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Diwali Special');
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Diwali Special'), findsOneWidget);
    });

    testWidgets('Sub-Admin does not see Plans CRUD tab',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        BlocProvider<AuthBloc>(
          create: (_) => AuthBloc(
            initialSession: const AuthUserSession(
              uid: 'sub1',
              name: 'Sub Admin',
              phone: '8888888888',
              role: UserRole.subAdmin,
              tenantId: '',
            ),
          ),
          child: const MaterialApp(home: AdminDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Plans'), findsNothing);
    });
  });
}
