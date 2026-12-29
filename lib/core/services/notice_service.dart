import 'dart:async';
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, kIsWeb, visibleForTesting;
import 'package:bus_service/core/config/app_config.dart';
import 'package:bus_service/core/models/auth_session.dart';
import 'package:bus_service/core/models/models.dart';
import 'package:bus_service/core/services/auto_translate_service.dart';
import 'package:bus_service/core/services/firestore_service.dart';
import 'package:bus_service/features/driver/services/crew_stop_alert_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Minimum-quota two-way notice & support service between App Owner and Agencies.
///
/// Uses lightweight RTDB `noticePing/{scope}` triggers (~80 bytes) so idle sessions
/// consume ZERO Firestore reads until a new notice arrives or the user opens Notices.
class NoticeService {
  NoticeService._();
  static final NoticeService instance = NoticeService._();

  static const Duration _cacheTtl = Duration(minutes: 5);

  final ValueNotifier<List<PlatformNotice>> noticesNotifier =
      ValueNotifier<List<PlatformNotice>>(const []);
  final ValueNotifier<int> unreadCountNotifier = ValueNotifier<int>(0);

  StreamSubscription<DatabaseEvent>? _primaryPingSub;
  StreamSubscription<DatabaseEvent>? _broadcastPingSub;
  String? _listeningUid;
  String? _lastPingId;
  DateTime? _lastFetchAt;
  final List<PlatformNotice> _localNotices = [];
  final Map<String, Set<String>> _hiddenIdsByUid = {};
  final Set<String> _presentedNoticeIds = {};

  /// Synchronous dedup slot so RTDB ping and FCM foreground push never double-notify.
  @visibleForTesting
  bool claimNotificationSlot(String noticeId) {
    final cleanId = noticeId.trim();
    if (cleanId.isEmpty) return false;
    if (_presentedNoticeIds.contains(cleanId)) return false;
    if (_presentedNoticeIds.length > 120) {
      _presentedNoticeIds.remove(_presentedNoticeIds.first);
    }
    _presentedNoticeIds.add(cleanId);
    return true;
  }

  /// Displays at most one translated OS notification for [noticeId], suppressing self-sent notices.
  Future<void> presentNotificationOnce({
    required String noticeId,
    required String title,
    required String body,
    String senderUid = '',
  }) async {
    if (noticeId.trim().isEmpty || title.trim().isEmpty) return;
    if (senderUid.isNotEmpty && senderUid == _listeningUid) return;
    if (!claimNotificationSlot(noticeId)) return;

    final txTitle = await AutoTranslateService.instance.translate(
      title,
      timeout: const Duration(milliseconds: 1500),
    );
    final txBody = body.trim().isEmpty
        ? ''
        : await AutoTranslateService.instance.translate(
            body,
            timeout: const Duration(milliseconds: 1500),
          );
    await CrewStopAlertService.instance.showNoticeLocalNotification(
      noticeId: noticeId,
      title: txTitle,
      body: txBody,
    );
  }

  bool get _isTesting =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  String _hiddenPrefsKey(String uid) => 'yp_hidden_notices_v1_$uid';

  Future<Set<String>> _loadHiddenIds(String uid) async {
    if (uid.isEmpty) return const {};
    final cached = _hiddenIdsByUid[uid];
    if (cached != null) return cached;
    if (_isTesting) {
      return _hiddenIdsByUid.putIfAbsent(uid, () => <String>{});
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_hiddenPrefsKey(uid)) ?? const [];
      return _hiddenIdsByUid.putIfAbsent(uid, () => list.toSet());
    } catch (_) {
      return _hiddenIdsByUid.putIfAbsent(uid, () => <String>{});
    }
  }

  Future<void> _addHiddenIds(String uid, Iterable<String> ids) async {
    if (uid.isEmpty) return;
    final set = await _loadHiddenIds(uid);
    final before = set.length;
    set.addAll(ids);
    if (set.length == before || _isTesting) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_hiddenPrefsKey(uid), set.toList());
    } catch (_) {}
  }

  void startListening(AuthUserSession session) {
    if (_isTesting) return;
    final canReceive = session.role == UserRole.admin ||
        session.role == UserRole.subAdmin ||
        session.role == UserRole.agent;
    if (!canReceive) {
      stopListening();
      return;
    }
    if (_listeningUid == session.uid && _primaryPingSub != null) return;

    stopListening();
    _listeningUid = session.uid;

    void handlePing(DatabaseEvent event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return;
      final id = raw['latestId']?.toString() ?? '';
      final title = raw['title']?.toString() ?? '';
      final senderUid = raw['senderUid']?.toString() ?? '';
      if (id.isEmpty) return;

      final isFirstAttach = _lastPingId == null;
      if (_lastPingId != id) {
        _lastPingId = id;
        _lastFetchAt = null; // invalidate cache on new remote notice
        if (!isFirstAttach && title.isNotEmpty) {
          final preview = raw['preview']?.toString() ?? '';
          unawaited(
            presentNotificationOnce(
              noticeId: id,
              title: title,
              body: preview,
              senderUid: senderUid,
            ),
          );
        }
        unawaited(loadNoticesForSession(session, forceRefresh: true));
      }
    }

    try {
      if (session.role == UserRole.admin || session.role == UserRole.subAdmin) {
        _primaryPingSub = FirebaseDatabase.instance
            .ref('noticePing/__OWNER__')
            .onValue
            .listen(handlePing, onError: (_) {});
      } else if (session.tenantId.isNotEmpty) {
        _primaryPingSub = FirebaseDatabase.instance
            .ref('noticePing/${session.tenantId}')
            .onValue
            .listen(handlePing, onError: (_) {});
        _broadcastPingSub = FirebaseDatabase.instance
            .ref('noticePing/__ALL__')
            .onValue
            .listen(handlePing, onError: (_) {});
      }
    } catch (_) {}
  }

  void stopListening() {
    _primaryPingSub?.cancel();
    _primaryPingSub = null;
    _broadcastPingSub?.cancel();
    _broadcastPingSub = null;
    _listeningUid = null;
    _lastPingId = null;
    _lastFetchAt = null;
    _presentedNoticeIds.clear();
    noticesNotifier.value = const [];
    unreadCountNotifier.value = 0;
  }

  void clearLocalForTest() {
    stopListening();
    _localNotices.clear();
    _hiddenIdsByUid.clear();
  }

  Future<List<PlatformNotice>> loadNoticesForSession(
    AuthUserSession session, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _lastFetchAt != null &&
        DateTime.now().difference(_lastFetchAt!) < _cacheTtl &&
        noticesNotifier.value.isNotEmpty) {
      return noticesNotifier.value;
    }

    if (_isTesting) {
      final hidden = await _loadHiddenIds(session.uid);
      final filtered = _filterForSession(session, _localNotices, hiddenIds: hidden);
      noticesNotifier.value = filtered;
      _recomputeUnread(session, filtered);
      return filtered;
    }

    try {
      final db = FirestoreService.database;
      final hidden = await _loadHiddenIds(session.uid);
      final List<PlatformNotice> loaded = [];
      if (session.role == UserRole.admin || session.role == UserRole.subAdmin) {
        final snap = await db
            .collection('notices')
            .orderBy('createdAt', descending: true)
            .limit(40)
            .get();
        for (final doc in snap.docs) {
          loaded.add(PlatformNotice.fromJson({...doc.data(), 'id': doc.id}));
        }
      } else if (session.role == UserRole.agent && session.tenantId.isNotEmpty) {
        final snap = await db
            .collection('notices')
            .where('tenantId', whereIn: [session.tenantId, '__ALL__'])
            .limit(35)
            .get();
        for (final doc in snap.docs) {
          if (!hidden.contains(doc.id)) {
            loaded.add(PlatformNotice.fromJson({...doc.data(), 'id': doc.id}));
          }
        }
        loaded.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      }

      _lastFetchAt = DateTime.now();
      noticesNotifier.value = List.unmodifiable(loaded);
      _recomputeUnread(session, loaded);
      return loaded;
    } catch (_) {
      return noticesNotifier.value;
    }
  }

  List<PlatformNotice> _filterForSession(
    AuthUserSession session,
    List<PlatformNotice> source, {
    Set<String> hiddenIds = const {},
  }) {
    final list = source.where((n) {
      if (session.role == UserRole.admin || session.role == UserRole.subAdmin) {
        return true;
      }
      if (hiddenIds.contains(n.id)) return false;
      return n.tenantId == session.tenantId || n.tenantId == '__ALL__';
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(list);
  }

  void _recomputeUnread(AuthUserSession session, List<PlatformNotice> list) {
    final isOwner =
        session.role == UserRole.admin || session.role == UserRole.subAdmin;
    final count = list.where((n) {
      if (isOwner) {
        return n.direction == NoticeDirection.agencyToOwner && !n.isRead && !n.resolved;
      }
      return n.direction == NoticeDirection.ownerToAgency && !n.isRead;
    }).length;
    unreadCountNotifier.value = count;
  }

  Future<PlatformNotice> sendNotice({
    required AuthUserSession session,
    required NoticeDirection direction,
    required String targetTenantId,
    required String agencyName,
    required NoticeCategory category,
    required String title,
    required String message,
  }) async {
    final now = DateTime.now();
    final scopeId = direction == NoticeDirection.agencyToOwner
        ? '__OWNER__'
        : (targetTenantId.isEmpty ? '__ALL__' : targetTenantId);
    final noticeId =
        'N_${now.millisecondsSinceEpoch}_${scopeId.replaceAll(RegExp(r"[^A-Za-z0-9_]"), "")}';

    final notice = PlatformNotice(
      id: noticeId,
      direction: direction,
      tenantId: direction == NoticeDirection.agencyToOwner
          ? session.tenantId
          : (targetTenantId.isEmpty ? '__ALL__' : targetTenantId),
      agencyName: agencyName,
      senderUid: session.uid,
      senderName: session.name,
      senderRole: session.role.name,
      category: category,
      title: title.trim(),
      message: message.trim(),
      createdAt: now,
    );

    _presentedNoticeIds.add(notice.id);
    _localNotices.insert(0, notice);
    final nextList = [notice, ...noticesNotifier.value];
    noticesNotifier.value = List.unmodifiable(nextList);

    if (!_isTesting) {
      final (_, noticeDays) =
          FirestoreService.instance.retentionForTenant(notice.tenantId);
      await FirestoreService.database
          .collection('notices')
          .doc(notice.id)
          .set({
            ...notice.toJson(),
            'expireAt': Timestamp.fromDate(
              AppConfig.resolveNoticeExpireAt(now, retentionDays: noticeDays),
            ),
          });
      try {
        await FirebaseDatabase.instance.ref('noticePing/$scopeId').set({
          'latestId': notice.id,
          'title': notice.title,
          'preview': notice.message.length > 90
              ? notice.message.substring(0, 90)
              : notice.message,
          'senderUid': session.uid,
          'updatedAt': now.toIso8601String(),
        });
      } catch (_) {}
    }

    return notice;
  }

  Future<void> markRead(
    AuthUserSession session,
    PlatformNotice notice,
  ) async {
    if (notice.isRead) return;
    final updated = notice.copyWith(isRead: true);
    _replaceInLists(session, updated);
    if (!_isTesting) {
      try {
        await FirestoreService.database
            .collection('notices')
            .doc(notice.id)
            .update({'isRead': true});
      } catch (_) {}
    }
  }

  Future<void> markResolved(
    AuthUserSession session,
    PlatformNotice notice,
  ) async {
    final updated = notice.copyWith(isRead: true, resolved: true);
    _replaceInLists(session, updated);
    if (!_isTesting) {
      try {
        await FirestoreService.database
            .collection('notices')
            .doc(notice.id)
            .update({'isRead': true, 'resolved': true});
      } catch (_) {}
    }
  }

  /// Deletes a single notice (removes Firestore doc for owner/direct notices,
  /// or locally hides global `__ALL__` broadcasts for the current agency).
  Future<void> deleteNotice(
    AuthUserSession session,
    PlatformNotice notice,
  ) async {
    await clearNoticesByIds(session, [notice]);
  }

  /// Clears either read/resolved notices or all visible notices for [session].
  /// Returns the number of notices removed from view.
  Future<int> clearNotices(
    AuthUserSession session, {
    bool onlyReadOrResolved = false,
  }) async {
    final current = noticesNotifier.value;
    final targets = onlyReadOrResolved
        ? current.where((n) => n.isRead || n.resolved).toList()
        : List<PlatformNotice>.from(current);
    if (targets.isEmpty) return 0;
    await clearNoticesByIds(session, targets);
    return targets.length;
  }

  Future<void> clearNoticesByIds(
    AuthUserSession session,
    List<PlatformNotice> targets,
  ) async {
    if (targets.isEmpty) return;
    final isOwner =
        session.role == UserRole.admin || session.role == UserRole.subAdmin;
    final targetIds = targets.map((n) => n.id).toSet();
    final directDeletes = <PlatformNotice>[];
    final localHideIds = <String>[];

    for (final n in targets) {
      if (isOwner || n.tenantId != '__ALL__') {
        directDeletes.add(n);
      } else {
        localHideIds.add(n.id);
      }
    }

    if (directDeletes.isNotEmpty) {
      final delIds = directDeletes.map((n) => n.id).toSet();
      _localNotices.removeWhere((n) => delIds.contains(n.id));
    }
    if (localHideIds.isNotEmpty) {
      await _addHiddenIds(session.uid, localHideIds);
    }

    final remaining = noticesNotifier.value
        .where((n) => !targetIds.contains(n.id))
        .toList();
    noticesNotifier.value = List.unmodifiable(remaining);
    _recomputeUnread(session, remaining);

    if (!_isTesting && directDeletes.isNotEmpty) {
      try {
        final db = FirestoreService.database;
        final batch = db.batch();
        for (final n in directDeletes) {
          batch.delete(db.collection('notices').doc(n.id));
        }
        await batch.commit();
      } catch (_) {}
    }
  }

  void _replaceInLists(AuthUserSession session, PlatformNotice updated) {
    final lIdx = _localNotices.indexWhere((n) => n.id == updated.id);
    if (lIdx != -1) _localNotices[lIdx] = updated;
    final next = noticesNotifier.value
        .map((n) => n.id == updated.id ? updated : n)
        .toList();
    noticesNotifier.value = List.unmodifiable(next);
    _recomputeUnread(session, next);
  }
}
