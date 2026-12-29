import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bus_service/core/blocs/auth_bloc.dart';
import 'package:bus_service/core/l10n/app_l10n.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/core/services/notice_service.dart';
import 'package:bus_service/core/services/sos_service.dart';
import 'package:bus_service/core/widgets/notices_panel.dart';
import 'package:bus_service/features/driver/widgets/driver_sos_sheet.dart';

void main() {
  group('SOS & 24x7 Night Emergency Model + Service', () {
    test('Tenant.effectiveEmergencyPhone prefers nightEmergencyPhone over main phone', () {
      final base = Tenant(
        id: 'T1',
        name: 'Shree Travels',
        phone: '9876543210',
        isActive: true,
        status: 'approved',
        createdAt: DateTime(2026, 12, 1),
      );
      expect(base.effectiveEmergencyPhone, '9876543210');

      final withNight = base.copyWith(
        nightEmergencyPhone: '9998887776',
        backupHelplinePhone: '8887776665',
      );
      expect(withNight.effectiveEmergencyPhone, '9998887776');

      final restored = Tenant.fromJson(withNight.toJson());
      expect(restored.nightEmergencyPhone, '9998887776');
      expect(restored.backupHelplinePhone, '8887776665');
    });

    test('Public trips/{tripId}/emergency payload excludes driverPhone', () {
      final alert = SosAlert(
        id: 'T1_TR1_100',
        tripId: 'TR1',
        tenantId: 'T1',
        busNumber: 'GJ-05-BT-1122',
        routeName: 'Surat - Rajkot',
        driverName: 'Ramesh',
        driverPhone: '9876500001',
        type: SosEmergencyType.breakdown,
        note: 'Rear tyre puncture',
        latitude: 21.1702,
        longitude: 72.8311,
        delayMinutes: 45,
        createdAt: DateTime(2026, 12, 28, 2, 15),
      );

      final publicJson = alert.toPublicTripEmergencyJson(
        active: true,
        calmPublicMessage: 'Technical assistance underway (~45 min).',
      );

      expect(publicJson['active'], isTrue);
      expect(publicJson['type'], 'breakdown');
      expect(publicJson['delayMinutes'], 45);
      expect(publicJson.containsKey('driverPhone'), isFalse);
      expect(publicJson.toString().contains('9876500001'), isFalse);
      expect(alert.googleMapsUrl, 'https://maps.google.com/?q=21.1702,72.8311');
    });

    test('triggerSos, acknowledgeSos, resolveSos update live activeAlertsNotifier', () async {
      final trip = Trip(
        id: 'TR_TEST_SOS',
        tenantId: 'T_TEST',
        busId: 'B1',
        driverId: 'D1',
        routeId: 'R1',
        status: TripStatus.live,
        startDateTime: DateTime(2026, 12, 28, 22, 0),
      );

      final alert = await SosService.instance.triggerSos(
        trip: trip,
        busNumber: 'GJ-05-Z-9001',
        routeName: 'Surat - Ahmedabad',
        driverName: 'Mahesh',
        driverPhone: '9900112233',
        type: SosEmergencyType.traffic,
        note: 'Highway block near Bharuch',
        latitude: 21.7051,
        longitude: 72.9959,
        calmPublicMessage: 'Highway traffic update (~30 min).',
      );

      expect(SosService.instance.activeAlertsNotifier.value.length, 1);
      expect(SosService.instance.activeAlertsNotifier.value.first.isUnacknowledged, isTrue);

      await SosService.instance.acknowledgeSos(alert, byName: 'Night Manager');
      expect(SosService.instance.activeAlertsNotifier.value.first.status, SosAlertStatus.acknowledged);
      expect(SosService.instance.activeAlertsNotifier.value.first.acknowledgedBy, 'Night Manager');

      await SosService.instance.resolveSos(alert);
      expect(SosService.instance.activeAlertsNotifier.value, isEmpty);
    });

    test('WhatsApp & SMS SOS URL builder normalizes Indian numbers & encodes GPS pin', () {
      const l10n = AppL10n(AppLanguage.gu);
      final msg = SosService.buildEmergencyShareText(
        l10n: l10n,
        busNumber: 'GJ-05-BT-4455',
        tripId: 'TR44',
        routeName: 'Surat - Bhavnagar',
        type: SosEmergencyType.accident,
        driverName: 'Kiran',
        driverPhone: '9876512345',
        lat: 21.5,
        lng: 72.1,
      );

      expect(msg, contains('GJ-05-BT-4455'));
      expect(msg, contains('https://maps.google.com/?q=21.5,72.1'));

      final waUri = SosService.buildWhatsAppSosUrl(targetPhone: '9988776655', message: msg);
      expect(waUri.toString(), startsWith('https://wa.me/919988776655?text='));

      final smsUri = SosService.buildSmsSosUrl(targetPhone: '9988776655', message: msg);
      expect(smsUri.scheme, 'sms');
    });

    testWidgets('DriverSosSheet renders localized categories and action buttons', (tester) async {
      final trip = Trip(
        id: 'TR_UI_1',
        tenantId: 'T1',
        busId: 'B1',
        driverId: 'D1',
        routeId: 'R1',
        status: TripStatus.live,
        startDateTime: DateTime(2026, 12, 28, 23, 0),
        currentLocation: CurrentLocation(
          latitude: 21.17,
          longitude: 72.83,
          lastUpdated: DateTime(2026, 12, 28, 23, 5),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DriverSosSheet(
              trip: trip,
              driverName: 'Dinesh',
              driverPhone: '9898012345',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DriverSosSheet), findsOneWidget);
      expect(find.byIcon(Icons.sos_rounded), findsOneWidget);
      expect(find.byIcon(Icons.campaign_rounded), findsOneWidget);
      expect(find.byIcon(Icons.phone_in_talk_rounded), findsOneWidget);
      expect(find.byIcon(Icons.chat_rounded), findsOneWidget);
    });
  });

  group('Two-Way Notices & Agency Block Lockdown', () {
    test('Owner <-> Agency notices route correctly & track unread/resolved', () async {
      const ownerSession = AuthUserSession(
        uid: 'admin1',
        name: 'App Owner',
        phone: '9000000001',
        role: UserRole.admin,
        tenantId: '',
      );
      const agencyASession = AuthUserSession(
        uid: 'agentA',
        name: 'Patel Travels',
        phone: '9111111111',
        role: UserRole.agent,
        tenantId: 'TA',
      );
      const agencyBSession = AuthUserSession(
        uid: 'agentB',
        name: 'Mehta Travels',
        phone: '9222222222',
        role: UserRole.agent,
        tenantId: 'TB',
      );

      await NoticeService.instance.sendNotice(
        session: ownerSession,
        direction: NoticeDirection.ownerToAgency,
        targetTenantId: '__ALL__',
        agencyName: 'All Active Agencies',
        category: NoticeCategory.maintenance,
        title: 'Server Upgrade Tonight',
        message: 'Scheduled maintenance at 1:30 AM for 5 mins.',
      );

      final issue = await NoticeService.instance.sendNotice(
        session: agencyASession,
        direction: NoticeDirection.agencyToOwner,
        targetTenantId: 'TA',
        agencyName: 'Patel Travels',
        category: NoticeCategory.bug,
        title: 'Printer pairing issue',
        message: 'Need help with thermal bill formatting.',
      );

      final ownerList = await NoticeService.instance.loadNoticesForSession(ownerSession);
      expect(ownerList.length, greaterThanOrEqualTo(2));
      expect(NoticeService.instance.unreadCountNotifier.value, 1);

      await NoticeService.instance.markResolved(ownerSession, issue);
      expect(NoticeService.instance.unreadCountNotifier.value, 0);

      // Agency B only sees global broadcast '__ALL__', NOT Agency A's support ticket
      final agencyBList = await NoticeService.instance.loadNoticesForSession(agencyBSession);
      expect(agencyBList.any((n) => n.title == 'Server Upgrade Tonight'), isTrue);
      expect(agencyBList.any((n) => n.title == 'Printer pairing issue'), isFalse);
    });

    test('Blocking and unblocking agency flips status & isActive cleanly', () async {
      final fs = FirestoreService.instance;
      final tenant = Tenant(
        id: 'T_BLOCK_1',
        name: 'Demo Agency',
        phone: '9876501234',
        isActive: true,
        status: 'approved',
        createdAt: DateTime(2026, 12, 1),
      );
      await fs.saveTenant(tenant);

      await fs.updateTenantStatus('T_BLOCK_1', 'blocked');
      final blocked = await fs.getTenant('T_BLOCK_1');
      expect(blocked?.status, 'blocked');
      expect(blocked?.isActive, isFalse);

      await fs.updateTenantStatus('T_BLOCK_1', 'approved');
      final unblocked = await fs.getTenant('T_BLOCK_1');
      expect(unblocked?.status, 'approved');
      expect(unblocked?.isActive, isTrue);
    });

    test('AuthLogoutRequested & unregisterPushOnLogout clear topics, alerts, and notices', () async {
      const agencySession = AuthUserSession(
        uid: 'agentLogout1',
        name: 'Patel Travels',
        phone: '9888888888',
        role: UserRole.agent,
        tenantId: 'T_LOGOUT',
      );
      const ownerSession = AuthUserSession(
        uid: 'adminLogout1',
        name: 'Owner',
        phone: '9777777777',
        role: UserRole.admin,
        tenantId: '',
      );

      expect(
        SosService.topicsForSession(agencySession),
        ['bus_service_agency_T_LOGOUT', 'bus_service_notices_all'],
      );
      expect(
        SosService.topicsForSession(ownerSession),
        ['bus_service_owner_alerts'],
      );

      final trip = Trip(
        id: 'TR_LOGOUT',
        tenantId: 'T_LOGOUT',
        busId: 'B1',
        driverId: 'D1',
        routeId: 'R1',
        status: TripStatus.live,
        startDateTime: DateTime(2026, 12, 29, 9, 0),
      );
      await SosService.instance.triggerSos(
        trip: trip,
        busNumber: 'GJ-05-LOG',
        routeName: 'Surat - Rajkot',
        driverName: 'Ravi',
        driverPhone: '9000011111',
        type: SosEmergencyType.breakdown,
        calmPublicMessage: 'Delay 30m',
      );
      await NoticeService.instance.sendNotice(
        session: ownerSession,
        direction: NoticeDirection.ownerToAgency,
        targetTenantId: 'T_LOGOUT',
        agencyName: 'Patel Travels',
        category: NoticeCategory.announcement,
        title: 'Test Notice',
        message: 'Check logout clear',
      );

      expect(SosService.instance.activeAlertsNotifier.value, isNotEmpty);
      expect(NoticeService.instance.noticesNotifier.value, isNotEmpty);

      final bloc = AuthBloc(initialSession: agencySession);
      bloc.add(AuthLogoutRequested());
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(bloc.state.isAuthenticated, isFalse);
      expect(SosService.instance.activeAlertsNotifier.value, isEmpty);
      expect(SosService.instance.activeTopicsForTest, isEmpty);
      expect(NoticeService.instance.noticesNotifier.value, isEmpty);
      expect(NoticeService.instance.unreadCountNotifier.value, 0);
      await bloc.close();
    });

    testWidgets('PlatformNoticesPanel renders segmented Inbox & Compose cleanly on mobile', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PlatformNoticesPanel(
              isAdminMode: true,
              accentColor: Colors.deepPurple,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.inbox_rounded), findsOneWidget);
      expect(find.byIcon(Icons.edit_note_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_note_rounded));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
      expect(find.byIcon(Icons.campaign_rounded), findsOneWidget);
    });

    test('NoticeService deleteNotice & clearNotices remove direct and locally hide __ALL__ broadcasts', () async {
      NoticeService.instance.clearLocalForTest();
      const ownerSession = AuthUserSession(
        uid: 'adminClean1',
        name: 'Owner',
        phone: '9777777777',
        role: UserRole.admin,
        tenantId: '',
      );
      const agencyA = AuthUserSession(
        uid: 'agentCleanA',
        name: 'Agency A',
        phone: '9111111111',
        role: UserRole.agent,
        tenantId: 'T_CLEAN_A',
      );
      const agencyB = AuthUserSession(
        uid: 'agentCleanB',
        name: 'Agency B',
        phone: '9222222222',
        role: UserRole.agent,
        tenantId: 'T_CLEAN_B',
      );

      final directA = await NoticeService.instance.sendNotice(
        session: ownerSession,
        direction: NoticeDirection.ownerToAgency,
        targetTenantId: 'T_CLEAN_A',
        agencyName: 'Agency A',
        category: NoticeCategory.announcement,
        title: 'Direct Clean',
        message: 'Only for A',
      );
      final broadcast = await NoticeService.instance.sendNotice(
        session: ownerSession,
        direction: NoticeDirection.ownerToAgency,
        targetTenantId: '__ALL__',
        agencyName: 'All Agencies',
        category: NoticeCategory.announcement,
        title: 'Global Clean',
        message: 'For all',
      );

      await NoticeService.instance.loadNoticesForSession(agencyA);
      expect(
        NoticeService.instance.noticesNotifier.value.map((n) => n.id),
        containsAll([directA.id, broadcast.id]),
      );

      // Mark directA read and clear only read/resolved -> broadcast stays!
      await NoticeService.instance.markRead(agencyA, directA);
      final clearedRead = await NoticeService.instance
          .clearNotices(agencyA, onlyReadOrResolved: true);
      expect(clearedRead, 1);
      expect(
        NoticeService.instance.noticesNotifier.value.any((n) => n.id == directA.id),
        isFalse,
      );
      expect(
        NoticeService.instance.noticesNotifier.value.any((n) => n.id == broadcast.id),
        isTrue,
      );

      // Agency A hides broadcast; Agency B still sees broadcast!
      await NoticeService.instance.deleteNotice(agencyA, broadcast);
      expect(NoticeService.instance.noticesNotifier.value, isEmpty);

      await NoticeService.instance.loadNoticesForSession(agencyB);
      expect(
        NoticeService.instance.noticesNotifier.value.any((n) => n.id == broadcast.id),
        isTrue,
      );
      NoticeService.instance.stopListening();
    });

    testWidgets('PlatformNoticesPanel deletes individual notice via delete icon', (tester) async {
      NoticeService.instance.clearLocalForTest();
      const ownerSession = AuthUserSession(
        uid: 'adminWidgetDel',
        name: 'Owner',
        phone: '9777777777',
        role: UserRole.admin,
        tenantId: '',
      );
      await NoticeService.instance.sendNotice(
        session: ownerSession,
        direction: NoticeDirection.ownerToAgency,
        targetTenantId: 'T_WIDGET_DEL',
        agencyName: 'Test Travels',
        category: NoticeCategory.announcement,
        title: 'Deletable Card',
        message: 'Tap delete to remove',
      );

      await tester.pumpWidget(
        BlocProvider<AuthBloc>(
          create: (_) => AuthBloc(initialSession: ownerSession),
          child: const MaterialApp(
            home: Scaffold(
              body: PlatformNoticesPanel(
                isAdminMode: true,
                accentColor: Colors.deepPurple,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Deletable Card'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
      await tester.pumpAndSettle();

      expect(find.text('Deletable Card'), findsNothing);
      NoticeService.instance.stopListening();
    });

    test('NoticeService.claimNotificationSlot deduplicates RTDB + FCM & sender notice', () async {
      NoticeService.instance.clearLocalForTest();
      expect(NoticeService.instance.claimNotificationSlot('N_DUP_1'), isTrue);
      // Second arrival (e.g. RTDB after FCM or vice versa) must be suppressed
      expect(NoticeService.instance.claimNotificationSlot('N_DUP_1'), isFalse);

      // Sender's own sent notice is immediately claimed so it never self-notifies
      const ownerSession = AuthUserSession(
        uid: 'adminSender',
        name: 'Owner',
        phone: '9777777777',
        role: UserRole.admin,
        tenantId: '',
      );
      final sent = await NoticeService.instance.sendNotice(
        session: ownerSession,
        direction: NoticeDirection.ownerToAgency,
        targetTenantId: 'T_1',
        agencyName: 'Agency One',
        category: NoticeCategory.announcement,
        title: 'Self Notice',
        message: 'Should not duplicate',
      );
      expect(NoticeService.instance.claimNotificationSlot(sent.id), isFalse);

      // Foreground FCM routing for kind=notice_alert claims notice slot (not SOS alarm)
      SosService.instance.handleForegroundFcmForTest(
        {
          'kind': 'notice_alert',
          'noticeId': 'N_FCM_NOTICE_99',
          'senderUid': 'agency_other',
        },
        title: 'Test Notice',
        body: 'Test message',
      );
      expect(NoticeService.instance.claimNotificationSlot('N_FCM_NOTICE_99'), isFalse);
      NoticeService.instance.stopListening();
    });
  });
}
