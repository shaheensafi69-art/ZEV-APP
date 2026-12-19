// ZEV Firebase Cloud Messaging Service Worker for Web Push Notifications
// Project: zev-app-844ef (Sender ID: 557150004230)

importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.14.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyC93RFaZP68rcX_5GxRT4HY8a02XlviKpE',
  authDomain: 'zev-app-844ef.firebaseapp.com',
  projectId: 'zev-app-844ef',
  storageBucket: 'zev-app-844ef.firebasestorage.app',
  messagingSenderId: '557150004230',
  appId: '1:557150004230:web:bac688ed8bf4f51d33cf87',
  measurementId: 'G-6CB58SB5EL',
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const title = payload?.notification?.title || payload?.data?.title || 'ZEV';
  const body = payload?.notification?.body || payload?.data?.body || '';
  const icon = payload?.notification?.icon || '/icons/Icon-192.png';

  self.registration.showNotification(title, {
    body,
    icon,
    badge: '/icons/Icon-192.png',
    data: payload?.data || {},
  });
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const targetUrl = event.notification?.data?.url || '/';
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      for (const client of clientList) {
        if ('focus' in client) {
          return client.focus();
        }
      }
      if (clients.openWindow) {
        return clients.openWindow(targetUrl);
      }
    })
  );
});
