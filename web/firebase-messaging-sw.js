/*
 * 웹 FCM 백그라운드 알림 처리.
 * CD에서는 chagokAppBasePath를 "/app/"로 지정합니다.
 * 로컬 개발에서는 기본값 "/"를 사용합니다.
 */

function appUrl() {
  var path = self.chagokAppBasePath === "/app/" ? "/app/" : "/";
  return new URL(path, self.location.origin);
}

// Firebase SDK보다 먼저 클릭 리스너를 등록합니다.
self.addEventListener("notificationclick", (event) => {
  const message = event.notification.data?.chagokPush;
  if (message?.type !== "TEST") return;

  event.stopImmediatePropagation();
  event.notification.close();

  event.waitUntil((async () => {
    const target = appUrl();
    const windows = await self.clients.matchAll({
      type: "window",
      includeUncontrolled: true,
    });

    const existing = windows.find((client) => {
      const url = new URL(client.url);
      return url.origin === target.origin &&
        url.pathname === target.pathname;
    });

    if (existing) {
      existing.postMessage({
        channel: "chagok.push.open",
        message,
      });
      await existing.focus();
      return;
    }

    target.searchParams.set("chagok_push_type", "TEST");
    if (typeof message.id === "string") {
      target.searchParams.set("chagok_push_id", message.id);
    }

    await self.clients.openWindow(target.href);
  })());
});

self.addEventListener("install", (event) => {
  event.waitUntil(self.skipWaiting());
});

self.addEventListener("activate", (event) => {
  event.waitUntil(self.clients.claim());
});

// SDK의 기본 Worker 경로와 함께 사용하는 공개 설정입니다.
// CloudFront가 이 요청을 Flutter S3의 app/ 파일로 연결합니다.
importScripts("/firebase-push-config.js");

const config = self.chagokFirebaseWebConfig;
const required = [
  "apiKey",
  "authDomain",
  "projectId",
  "messagingSenderId",
  "appId",
];

if (
  !config?.firebase ||
  required.some((key) => !config.firebase[key]?.trim()) ||
  !config.firebase.appId.includes(":web:") ||
  !config.vapidKey?.trim()
) {
  throw new Error("Firebase 웹 설정과 VAPID 공개키를 확인해주세요.");
}

const sdkVersion = config.firebaseJsSdkVersion;
if (!/^\d+\.\d+\.\d+$/.test(sdkVersion)) {
  throw new Error("Firebase JS SDK 버전을 확인해주세요.");
}

importScripts(
  `https://www.gstatic.com/firebasejs/${sdkVersion}/firebase-app-compat.js`
);
importScripts(
  `https://www.gstatic.com/firebasejs/${sdkVersion}/firebase-messaging-compat.js`
);

firebase.initializeApp(config.firebase);
const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  if (payload.notification) return;

  const data = payload.data ?? {};
  if (data.type !== "TEST") return;

  const message = {
    type: "TEST",
    id: payload.messageId ?? null,
    title: typeof data.title === "string"
      ? data.title
      : "차곡 테스트",
    body: typeof data.body === "string" ? data.body : "",
  };

  return self.registration.showNotification(message.title, {
    body: message.body,
    icon: new URL("icons/Icon-192.png", appUrl()).href,
    tag: message.id ?? undefined,
    data: { chagokPush: message },
  });
});
