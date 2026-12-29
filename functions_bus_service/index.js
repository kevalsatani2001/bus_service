const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');

initializeApp();

const BUS_DB = getFirestore('bus-service');

const EMERGENCY_LABELS = {
  breakdown: 'Bus Breakdown / Mechanical Issue',
  accident: 'Highway Accident / Urgent Help',
  medical: 'Medical Emergency Onboard',
  traffic: 'Heavy Highway Block / Delay',
};

/**
 * Isolated Cloud Function for YatraPulse (`bus-service` database ONLY).
 * Triggered strictly on document creation (`sosAlerts/{alertId}`) — acknowledge/resolve
 * updates do NOT invoke this function, keeping Cloud Function invocations minimal.
 */
exports.busServiceSosPushAlert = onDocumentCreated(
  {
    document: 'sosAlerts/{alertId}',
    database: 'bus-service',
    region: 'us-central1',
    memory: '256MiB',
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const alert = snap.data() || {};
    if (alert.status && alert.status !== 'active') return;

    const tenantId = String(alert.tenantId || '').trim();
    const tripId = String(alert.tripId || '').trim();
    if (!tenantId || !tripId) return;

    const emergencyType = String(alert.type || 'breakdown').toLowerCase();
    const busNumber = String(alert.busNumber || 'Bus').trim();
    const routeName = String(alert.routeName || '').trim();
    const driverName = String(alert.driverName || 'Crew').trim();
    const driverPhone = String(alert.driverPhone || '').trim();
    const note = String(alert.note || '').trim();
    const lat = typeof alert.latitude === 'number' ? alert.latitude : null;
    const lng = typeof alert.longitude === 'number' ? alert.longitude : null;
    const mapsUrl =
      lat !== null && lng !== null && (lat !== 0 || lng !== 0)
        ? `https://maps.google.com/?q=${lat},${lng}`
        : '';

    const typeTitle = EMERGENCY_LABELS[emergencyType] || 'Bus SOS Emergency';
    const title = `🚨 SOS: ${busNumber} — ${typeTitle}`;
    const bodyParts = [
      routeName ? `${routeName} (${tripId})` : `Trip ${tripId}`,
      driverPhone ? `${driverName} (${driverPhone})` : driverName,
      note || null,
    ].filter(Boolean);
    const body = bodyParts.join(' • ');

    // Single bounded read targeting only registered Agency + Owner FCM devices
    const targetScopes = tenantId === '__OWNER__' ? ['__OWNER__'] : [tenantId, '__OWNER__'];
    const tokenSnap = await BUS_DB.collection('fcmTokens')
      .where('tenantId', 'in', targetScopes)
      .limit(30)
      .get();

    if (tokenSnap.empty) {
      console.log(`busServiceSosPushAlert: no FCM tokens for tenant ${tenantId}`);
      return;
    }

    const tokenDocs = [];
    const tokens = [];
    const seenTokens = new Set();
    for (const doc of tokenSnap.docs) {
      const token = doc.get('token');
      if (typeof token === 'string' && token.length > 10 && !seenTokens.has(token)) {
        seenTokens.add(token);
        tokens.push(token);
        tokenDocs.push(doc);
      }
    }

    if (tokens.length === 0) return;

    const dataPayload = {
      kind: 'sos_alert',
      alertId: snap.id,
      tenantId,
      tripId,
      type: emergencyType,
      busNumber,
      driverPhone,
      mapsUrl,
    };

    const response = await getMessaging().sendEachForMulticast({
      tokens,
      notification: {
        title,
        body,
      },
      data: dataPayload,
      android: {
        priority: 'high',
        notification: {
          channelId: 'sos_emergency_alerts_v1',
          priority: 'max',
          defaultSound: true,
          defaultVibrateTimings: true,
          visibility: 'public',
        },
      },
      apns: {
        headers: {
          'apns-priority': '10',
        },
        payload: {
          aps: {
            sound: 'default',
            'interruption-level': 'critical',
          },
        },
      },
      webpush: {
        headers: {
          Urgency: 'high',
        },
        notification: {
          title,
          body,
          icon: '/icons/Icon-192.png',
          requireInteraction: true,
          tag: `sos-${tripId}`,
        },
        fcmOptions: {
          link: '/agency/dashboard',
        },
      },
    });

    // Clean up expired/unregistered tokens so we don't pay for retries later
    const staleRefs = [];
    response.responses.forEach((res, idx) => {
      if (!res.success && res.error) {
        const code = res.error.code || '';
        if (
          code === 'messaging/registration-token-not-registered' ||
          code === 'messaging/invalid-registration-token'
        ) {
          staleRefs.push(tokenDocs[idx].ref);
        }
      }
    });

    if (staleRefs.length > 0) {
      const batch = BUS_DB.batch();
      staleRefs.forEach((ref) => batch.delete(ref));
      await batch.commit();
    }
  }
);

/**
 * Isolated Cloud Function for Two-way Owner <-> Agency Notices (`bus-service` DB ONLY).
 * Triggers only on creation of a document in `notices/{noticeId}`.
 */
exports.busServiceNoticePushAlert = onDocumentCreated(
  {
    document: 'notices/{noticeId}',
    database: 'bus-service',
    region: 'us-central1',
    memory: '256MiB',
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const notice = snap.data() || {};
    const direction = String(notice.direction || '').trim();
    const tenantId = String(notice.tenantId || '').trim();
    const title = String(notice.title || '').trim() || 'YatraPulse Notice';
    const message = String(notice.message || '').trim();
    const agencyName = String(notice.agencyName || '').trim();
    const senderUid = String(notice.senderUid || '').trim();

    if (!direction || !tenantId) return;

    let tokenQuery;
    if (direction === 'agency_to_owner') {
      tokenQuery = BUS_DB.collection('fcmTokens')
        .where('tenantId', '==', '__OWNER__')
        .limit(30);
    } else if (tenantId === '__ALL__') {
      tokenQuery = BUS_DB.collection('fcmTokens')
        .where('role', '==', 'agent')
        .limit(400);
    } else {
      tokenQuery = BUS_DB.collection('fcmTokens')
        .where('tenantId', '==', tenantId)
        .limit(30);
    }

    const tokenSnap = await tokenQuery.get();
    if (tokenSnap.empty) return;

    const tokens = [];
    const tokenDocs = [];
    const seenTokens = new Set();
    for (const doc of tokenSnap.docs) {
      if (senderUid && String(doc.get('uid') || '').trim() === senderUid) continue;
      const token = doc.get('token');
      if (typeof token === 'string' && token.length > 10 && !seenTokens.has(token)) {
        seenTokens.add(token);
        tokens.push(token);
        tokenDocs.push(doc);
      }
    }
    if (tokens.length === 0) return;

    const pushTitle =
      direction === 'agency_to_owner'
        ? `📩 ${agencyName || tenantId}: ${title}`
        : `📢 Admin Notice: ${title}`;
    const targetRoute =
      direction === 'agency_to_owner' ? '/admin/dashboard' : '/agency/dashboard';

    const chunkSize = 500;
    const staleRefs = [];
    for (let i = 0; i < tokens.length; i += chunkSize) {
      const chunkTokens = tokens.slice(i, i + chunkSize);
      const chunkDocs = tokenDocs.slice(i, i + chunkSize);
      const res = await getMessaging().sendEachForMulticast({
        tokens: chunkTokens,
        notification: {
          title: pushTitle,
          body: message.slice(0, 180),
        },
        data: {
          kind: 'notice_alert',
          noticeId: snap.id,
          direction,
          tenantId,
          senderUid,
        },
        android: {
          priority: 'high',
          notification: {
            channelId: 'platform_notices_v1',
            defaultSound: true,
          },
        },
        webpush: {
          headers: { Urgency: 'high' },
          notification: {
            title: pushTitle,
            body: message.slice(0, 180),
            icon: '/icons/Icon-192.png',
            tag: `notice-${snap.id}`,
          },
          fcmOptions: { link: targetRoute },
        },
      });
      res.responses.forEach((r, idx) => {
        if (!r.success && r.error) {
          const code = r.error.code || '';
          if (
            code === 'messaging/registration-token-not-registered' ||
            code === 'messaging/invalid-registration-token'
          ) {
            staleRefs.push(chunkDocs[idx].ref);
          }
        }
      });
    }

    if (staleRefs.length > 0) {
      const batch = BUS_DB.batch();
      staleRefs.forEach((ref) => batch.delete(ref));
      await batch.commit();
    }
  }
);
