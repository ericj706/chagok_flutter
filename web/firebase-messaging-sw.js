/*
 * 웹 FCM의 백그라운드 수신 담당 Worker입니다.
 * 앱을 보고 있을 때의 수신은 FlutterFire의 onMessage가 처리합니다.
 * 다른 탭으로 전환하거나 앱 탭을 닫았을 때의 알림 표시는 이 파일이 처리합니다.
 * 브라우저 전체 종료/OS 알림 차단 상태에서의 동작은 브라우저/운영체제 정책을 따릅니다.
 */

// SDK보다 먼저 클릭 리스너를 등록해야 SDK의 기본 클릭 처리와 중복 실행되지 않습니다.
self.addEventListener('notificationclick', (event) => {
  const message = event.notification.data?.chagokPush;
  if (message?.type !== 'TEST') return; // 다른 SDK/알림의 클릭은 가로채지 않습니다.
  event.stopImmediatePropagation();
  event.notification.close();
  event.waitUntil((async () => {
    // 서버가 보내준 외부 URL을 열지 않고, 이 Worker와 같은 origin의 앱 루트만 엽니다.
    const appUrl = new URL('/', self.location.origin);
    const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    const appWindow = windows.find((client) => {
      const url = new URL(client.url);
      return url.origin === appUrl.origin && url.pathname === appUrl.pathname;
    });
    if (appWindow) {
      // 이미 열린 앱에는 다시 로드하지 않고 알림 탭 이동 신호만 보냅니다.
      appWindow.postMessage({ channel: 'chagok.push.open', message });
      await appWindow.focus();
      return;
    }

    // 앱 탭이 없으면 새로 엽니다. 시작 후 로그인해야 한다면 AppController가 이동을 보류합니다.
    appUrl.searchParams.set('chagok_push_type', 'TEST');
    if (typeof message.id === 'string') appUrl.searchParams.set('chagok_push_id', message.id);
    await self.clients.openWindow(appUrl.href);
  })());
});

self.addEventListener('install', (event) => event.waitUntil(self.skipWaiting()));
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

// 페이지와 동일한 공개 설정을 동기적으로 읽고 Firebase SDK를 초기화합니다.
// Worker가 깨어날 때마다 이 파일을 평가하므로 앱 탭이 없어도 설정을 읽을 수 있습니다.
importScripts('/firebase-push-config.js');
const config = self.chagokFirebaseWebConfig;
const requiredFields = ['apiKey', 'authDomain', 'projectId', 'messagingSenderId', 'appId'];
if (!config?.firebase || requiredFields.some((key) => !config.firebase[key]?.trim()) ||
    !config.firebase.appId.includes(':web:') || !config.vapidKey?.trim()) {
  throw new Error('firebase-push-config.js의 Firebase 웹 앱 설정과 VAPID 공개키를 채워주세요.');
}
const sdkVersion = config.firebaseJsSdkVersion;
if (!/^\d+\.\d+\.\d+$/.test(sdkVersion)) throw new Error('Firebase JS SDK 버전 형식이 잘못되었습니다.');
importScripts(`https://www.gstatic.com/firebasejs/${sdkVersion}/firebase-app-compat.js`);
importScripts(`https://www.gstatic.com/firebasejs/${sdkVersion}/firebase-messaging-compat.js`);
firebase.initializeApp(config.firebase);
const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  // 차곡 서버는 WEB 대상에 data-only 메시지를 보냅니다. SDK의 자동 표시와 겹치지 않게
  // 여기에서 제목/본문을 읽어 한 번만 표시하며, 클릭에 필요한 최소 정보만 붙입니다.
  // Firebase 콘솔 등에서 notification 메시지를 보낸 경우 SDK가 표시하므로 중복 생성하지 않습니다.
  if (payload.notification) return;
  const data = payload.data ?? {};
  if (data.type !== 'TEST') return;
  const message = {
    type: 'TEST',
    id: payload.messageId ?? null,
    title: typeof data.title === 'string' ? data.title : '차곡 테스트',
    body: typeof data.body === 'string' ? data.body : '',
  };
  return self.registration.showNotification(message.title, {
    body: message.body,
    icon: '/icons/Icon-192.png',
    tag: message.id ?? undefined,
    data: { chagokPush: message },
  });
});
