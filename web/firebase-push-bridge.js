/*
 * 브라우저 API와 Dart 사이의 작은 연결 계층입니다.
 * Firebase 발송/등록 자체는 FlutterFire SDK가 담당합니다.
 * 이 파일은 웹 설정 읽기, Worker 준비, 웹 알림 클릭의 전달만 담당합니다.
 */
(() => {
  const openChannel = 'chagok.push.open';
  let openListener = null;
  let pendingOpen = null;

  // SDK의 getInitialMessage()는 웹에서 null을 반환하므로 새 탭으로 열린 알림은
  // URL의 제한된 표식으로 전달합니다. 임의 이동 주소나 JWT를 URL에 넣지 않습니다.
  const pageUrl = new URL(window.location.href);
  if (pageUrl.searchParams.get('chagok_push_type') === 'TEST') {
    pendingOpen = {
      type: 'TEST',
      id: pageUrl.searchParams.get('chagok_push_id'),
    };
    pageUrl.searchParams.delete('chagok_push_type');
    pageUrl.searchParams.delete('chagok_push_id');
    window.history.replaceState(window.history.state, '', pageUrl.href);
  }

  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.addEventListener('message', (event) => {
      // 같은 origin의 전용 Worker가 보내는 TEST 열기 신호만 받습니다.
      // 알림의 데이터로 DOM을 만들거나 코드를 실행하지 않습니다.
      if (event.origin && event.origin !== window.location.origin) return;
      const sourceUrl = event.source?.scriptURL;
      if (!sourceUrl || new URL(sourceUrl).pathname !== '/firebase-messaging-sw.js') return;
      const envelope = event.data;
      if (envelope?.channel !== openChannel || envelope.message?.type !== 'TEST') return;
      const message = envelope.message;
      const safeMessage = {
        type: 'TEST',
        id: typeof message.id === 'string' ? message.id : null,
        title: typeof message.title === 'string' ? message.title : null,
        body: typeof message.body === 'string' ? message.body : null,
      };
      if (openListener) openListener(JSON.stringify(safeMessage));
      else pendingOpen = safeMessage; // Flutter 시작/로그인 전이라면 한 번 보관합니다.
    });
  }

  globalThis.chagokWebPush = Object.freeze({
    configJson() {
      return JSON.stringify(globalThis.chagokFirebaseWebConfig ?? {});
    },

    environmentError() {
      if (!window.isSecureContext) {
        return '웹 푸시는 localhost 또는 HTTPS에서 실행해야 합니다.';
      }
      // 하나로 묶은 '지원하지 않음' 안내만으로는 미리보기 창인지 특정 API가
      // 제한된 환경인지 구분할 수 없습니다. 실제로 없는 기능의 이름을 표시합니다.
      // 화면 폭이나 사용자 에이전트만 보고 모바일/Chrome 여부를 단정하지 않습니다.
      const missing = [];
      if (!('Notification' in window)) missing.push('브라우저 알림(Notification)');
      if (!('PushManager' in window)) missing.push('푸시 구독(PushManager)');
      if (!('serviceWorker' in navigator)) missing.push('백그라운드 수신(Service Worker)');
      if (missing.length > 0) {
        const guidance = window.top !== window
          ? '현재 페이지가 다른 화면 안에 삽입되어 있습니다. PC Chrome의 새 일반 탭에서 http://localhost:64017/를 직접 열어주세요.'
          : 'PC Chrome의 새 일반 탭에서 http://localhost:64017/를 직접 열어주세요. 기기 에뮬레이션을 사용 중이면 끈 뒤 전체 새로고침해주세요.';
        return `현재 창에서 사용할 수 없는 기능: ${missing.join(', ')}. ${guidance}`;
      }
      return null;
    },

    permissionGranted() {
      return 'Notification' in window && Notification.permission === 'granted';
    },

    async prepareWorker() {
      // FCM 전용 scope를 사용해 Flutter의 앱 캐시 Worker와 충돌하지 않게 합니다.
      // 아래 경로/scope는 Firebase JS SDK의 기본 FCM Worker 경로와 같습니다.
      // 요청한 localhost:64017/ 루트 경로 실행을 기준으로 합니다.
      const registration = await navigator.serviceWorker.register('/firebase-messaging-sw.js', {
        scope: '/firebase-cloud-messaging-push-scope',
        updateViaCache: 'none',
      });

      // ready는 현재 페이지를 제어하는 Worker를 기다리므로 전용 scope에서는 쓰지 않습니다.
      // 최초 설치라면 이 등록의 Worker가 activated가 되는 시점만 기다립니다.
      if (registration.active?.state === 'activated') return;
      const worker = registration.installing ?? registration.waiting ?? registration.active;
      if (!worker) throw new Error('FCM Service Worker를 준비하지 못했습니다.');
      if (worker.state === 'activated') return;
      await new Promise((resolve, reject) => {
        const timer = setTimeout(() => {
          cleanup();
          reject(new Error('FCM Service Worker 활성화 응답이 늦어지고 있습니다.'));
        }, 15000);
        function cleanup() {
          clearTimeout(timer);
          worker.removeEventListener('statechange', changed);
        }
        function changed() {
          if (worker.state === 'activated') {
            cleanup();
            resolve();
          } else if (worker.state === 'redundant') {
            cleanup();
            reject(new Error('FCM Service Worker 설치에 실패했습니다.'));
          }
        }
        worker.addEventListener('statechange', changed);
        changed();
      });
    },

    listenForOpen(listener) {
      // Dart의 모든 구독이 공유하는 한 개의 콜백입니다.
      // 다시 초기화해도 오래된 리스너를 쌓지 않고 교체합니다.
      openListener = listener;
    },

    takeInitialOpenJson() {
      const message = pendingOpen;
      pendingOpen = null;
      return message ? JSON.stringify(message) : null;
    },
  });
})();
