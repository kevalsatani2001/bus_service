/* eslint-disable no-undef */
importScripts('https://www.gstatic.com/firebasejs/11.6.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/11.6.0/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyDTwJc24_jqSQ_Q3H8y8ToOv7e4WcrGHvA',
  authDomain: 'building-guard-app.firebaseapp.com',
  databaseURL: 'https://building-guard-app-default-rtdb.firebaseio.com',
  projectId: 'building-guard-app',
  storageBucket: 'building-guard-app.firebasestorage.app',
  messagingSenderId: '692713078513',
  appId: '1:692713078513:web:997a3b7ef1bc532310b350',
  measurementId: 'G-Y7VNBYJHYV',
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const notif = payload.notification || {};
  const data = payload.data || {};
  const title = notif.title || 'Yatra Pulse SOS Emergency';
  const options = {
    body: notif.body || 'Tap to view live bus SOS location.',
    icon: '/icons/Icon-192.png',
    badge: '/favicon.png',
    requireInteraction: true,
    tag: data.tripId ? `sos-${data.tripId}` : 'yatrapulse-sos',
    data,
  };
  self.registration.showNotification(title, options);
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const targetUrl = '/agency/dashboard';
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
      for (const client of list) {
        if ('focus' in client) {
          client.navigate(targetUrl).catch(() => {});
          return client.focus();
        }
      }
      if (clients.openWindow) {
        return clients.openWindow(targetUrl);
      }
    })
  );
});
