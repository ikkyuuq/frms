/* eslint-disable no-undef */
importScripts(
  "https://www.gstatic.com/firebasejs/11.0.0/firebase-app-compat.js",
  "https://www.gstatic.com/firebasejs/11.0.0/firebase-messaging-compat.js",
);

firebase.initializeApp({
  apiKey: "__FIREBASE_API_KEY__",
  authDomain: "__FIREBASE_AUTH_DOMAIN__",
  projectId: "__FIREBASE_PROJECT_ID__",
  storageBucket: "__FIREBASE_STORAGE_BUCKET__",
  messagingSenderId: "__FIREBASE_MESSAGING_SENDER_ID__",
  appId: "__FIREBASE_APP_ID__",
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const title = payload.notification?.title || "FMS Alert";
  const options = {
    body: payload.notification?.body || "",
    icon: "/vite.svg",
    badge: "/vite.svg",
    data: payload.data,
  };
  self.registration.showNotification(title, options);
});
