/* eslint-disable no-undef */
importScripts(
  "https://www.gstatic.com/firebasejs/11.0.0/firebase-app-compat.js",
  "https://www.gstatic.com/firebasejs/11.0.0/firebase-messaging-compat.js",
);

const params = new URL(self.location.href).searchParams;

firebase.initializeApp({
  apiKey: params.get("apiKey") || "__FIREBASE_API_KEY__",
  authDomain: params.get("authDomain") || "__FIREBASE_AUTH_DOMAIN__",
  projectId: params.get("projectId") || "__FIREBASE_PROJECT_ID__",
  storageBucket: params.get("storageBucket") || "__FIREBASE_STORAGE_BUCKET__",
  messagingSenderId: params.get("messagingSenderId") || "__FIREBASE_MESSAGING_SENDER_ID__",
  appId: params.get("appId") || "__FIREBASE_APP_ID__",
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const title = payload.notification?.title || "FRMS Alert";
  const options = {
    body: payload.notification?.body || "",
    icon: "/frms-logo.png",
    badge: "/frms-logo.png",
    data: payload.data,
  };
  self.registration.showNotification(title, options);
});
