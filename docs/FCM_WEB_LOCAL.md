# localhost:64017 웹 FCM 설정과 직접 확인 방법

## 구현된 흐름

브라우저에서 Flutter 회원 앱을 실행하고, React 관리자가 발송한 FCM 알림을 받는 기능입니다.
서버를 외부에 배포하거나 Android 기기를 준비할 필요는 없습니다. Firebase와 통신할 인터넷은 필요합니다.
이번 변경에서는 서버·앱·브라우저를 실행하지 않았고, 빌드·자동 테스트·실제 발송도 수행하지 않았습니다.

```text
Flutter 웹(localhost:64017)에서 회원 로그인
  → 알림 탭에서 '브라우저 알림 허용 및 등록' 클릭
  → 브라우저 권한 허용
  → Firebase register(vapidKey) → onRegistered(FID)
  → 회원 JWT로 PUT /api/me/push-installations/{설치 UUID}, platform=WEB
  → React(localhost:5173)에서 WEB 대상 선택 후 발송
  → Spring이 FID로 발송
  → 전면: Flutter 안내 / 후면: Service Worker의 브라우저 알림
```

서버의 `TEST_PUSH_INSTALLATION_ID`는 선택 발송에 필요하지 않습니다.
회원가입을 다시 할 필요도 없습니다. 기존 회원 계정으로 로그인하면 됩니다.

## 1. Firebase 콘솔에서 웹 앱 등록

1. [Firebase 콘솔](https://console.firebase.google.com/)에서 기존 Spring/Android와 **동일한 프로젝트**를 선택합니다.
   현재 저장소의 Android 설정은 `chagok-5d7fd` 프로젝트입니다. 서버의 `FCM_PROJECT_ID`도 비교하세요.
2. **프로젝트 설정 → 일반 → 내 앱**에서 웹 아이콘 `</>`을 선택합니다.
   이미 웹 앱이 있다면 해당 앱을 선택해도 됩니다.
3. 앱 이름을 정해 등록합니다. 예를 들어 `chagok-local-web`을 사용할 수 있습니다.
   이 로컬 테스트를 위해 Firebase Hosting을 설정할 필요는 없습니다.
4. **SDK 설정 및 구성**에서 `firebaseConfig` 객체의 값을 확인합니다.
5. 저장소의 **`web/firebase-push-config.js`**를 열고 `firebase` 객체의 빈 문자열에 복사합니다.

| 파일의 항목 | Firebase 콘솔에서 복사할 값 |
| --- | --- |
| `firebase.apiKey` | 웹 앱 `apiKey` |
| `firebase.authDomain` | 웹 앱 `authDomain` |
| `firebase.projectId` | 웹 앱 `projectId` = Spring의 `FCM_PROJECT_ID` |
| `firebase.storageBucket` | 웹 앱 `storageBucket`. 없는 프로젝트라면 비워 둘 수 있습니다. |
| `firebase.messagingSenderId` | 웹 앱 `messagingSenderId` |
| `firebase.appId` | `:web:`이 포함된 **웹 앱 appId** |

Android 설정의 `:android:` appId를 복사하지 않습니다.
`lib/firebase_options.dart`는 기존 Android용 파일을 유지하고, 웹에서는 새 JS 설정을 읽습니다.
따라서 이번 방식에서는 FlutterFire CLI로 해당 파일을 다시 생성할 필요가 없습니다.
앱 화면과 Service Worker 모두 같은 `firebase-push-config.js`를 읽습니다.

이 파일에는 공개 클라이언트 설정만 넣습니다. 서비스 계정 JSON/private_key와 회원 JWT는 넣지 않습니다.
회원 인증은 기존 Spring 로그인을 사용하므로 웹 푸시 때문에 Firebase Authentication을 켤 필요는 없습니다.

## 2. VAPID 공개키 생성 또는 기존 키 사용

1. 같은 프로젝트의 **프로젝트 설정 → 클라우드 메시징 → 웹 구성**으로 이동합니다.
2. **웹 푸시 인증서(Web Push certificates)**에서 **키 쌍 생성(Generate key pair)**을 누릅니다.
   이미 키가 있다면 테스트를 위해 새로 만들지 않고 기존 공개키를 사용할 수 있습니다.
3. 표시되는 공개키 문자열을 `web/firebase-push-config.js`의 **`vapidKey`**에 복사합니다.

VAPID 공개키와 `firebase.apiKey`는 서로 다른 항목입니다.
파일의 `firebaseJsSdkVersion: '13.4.0'`은 현재 설치된 FlutterFire의 지원 버전과 맞춰 두었습니다.
Firebase SDK 라이브러리를 업그레이드할 때 이 값도 함께 검토합니다.

## 3. API 활성화와 서버 설정 확인

- Firebase/Google Cloud의 같은 프로젝트에서 **Firebase Cloud Messaging API**를 활성화합니다.
  서버 서비스 계정에는 기존과 같이 FCM 발송 권한이 필요합니다.
- 웹 등록에서 API 비활성화 오류가 나오면 **FCM Registration API**도 확인합니다.
  새 프로젝트는 기본 활성화되어 있을 수 있습니다.
- API 키에 HTTP referrer 제한을 별도로 설정했다면 `http://localhost:64017/*`에서
  Firebase Installations/FCM 등록 요청이 허용되는지도 확인합니다.
- Spring의 기존 `FCM_PROJECT_ID`와 ADC 인증 설정을 사용합니다. 웹에 서버 인증 키를 복사하지 않습니다.
- 관리자 테스트 API를 쓰려면 Spring 프로필은 **`local`**이어야 합니다.
- 서버는 이미 `APP_CORS_ALLOW_LOCALHOST=true`일 때 localhost의 개발 포트를 허용합니다.
  CORS 오류가 나면 `.env`에서 이 값을 확인하고 서버를 재시작합니다.
  웹 앱의 API 주소는 계속 `http://localhost:8080`입니다.

필요한 설정의 역할은 다음과 같습니다.

| 위치 | 설정 | 역할 |
| --- | --- | --- |
| Spring 실행 환경 | `FCM_PROJECT_ID`, ADC | 서버가 Firebase에 발송하도록 인증 |
| `web/firebase-push-config.js` | 웹 앱 설정, VAPID 공개키 | 이 브라우저를 Firebase 수신 대상으로 등록 |
| 앱 내부 저장소 | 설치 UUID | DB에서 이 브라우저 설치를 구분 |
| Firebase 콜백 | FID | 서버가 실제 발송 대상으로 사용 |

## 4. localhost:64017로 실행

설정을 저장한 뒤 실행 중인 Flutter 웹을 완전히 종료하고 다시 시작하세요.
웹 JS 설정을 바꾼 경우 Dart Hot Reload만으로는 페이지에서 다시 읽히지 않을 수 있습니다.

VS Code에서는 **실행 및 디버그 → `차곡 웹 FCM (localhost:64017)`** 구성을 선택합니다.
기존 `localhost:3000` 실행 구성도 그대로 남겨 두었습니다.

터미널에서 직접 시작하려면 `chagok_app` 폴더에서 다음 명령을 사용합니다.

```powershell
.\flutter\bin\flutter.bat run -d chrome --web-hostname=localhost --web-port=64017 --dart-define=API_BASE_URL=http://localhost:8080
```

- Chrome 일반 창에서 `http://localhost:64017/`로 접속합니다.
- 포트/호스트를 고정하세요. `localhost:64017`, `localhost:3000`, `127.0.0.1:64017`은
  서로 다른 origin이므로 브라우저 권한·설치 UUID·Worker 등록이 공유되지 않습니다.
- HTTP localhost는 로컬 개발용 secure context로 인정됩니다. 외부 HTTP IP로 접속할 때는 같지 않습니다.
  실제 배포에서는 HTTPS가 필요합니다.
- `64017`은 Flutter 웹 포트, `8080`은 Spring API 포트입니다. 서로 바꿔 입력하지 않습니다.

## 5. 회원 브라우저 등록

1. Flutter 웹에서 **회원 계정**으로 로그인합니다. 기존 회원도 사용할 수 있습니다.
2. 하단 **알림** 탭에서 **브라우저 알림 허용 및 등록**을 누릅니다.
3. Chrome 권한 창에서 알림을 허용합니다.
4. **푸시 기기 등록이 완료되었습니다.**와 **설치 UUID**가 표시되는지 확인합니다.

최초 웹 권한 요청은 로그인 직후 자동으로 띄우지 않고 버튼 클릭으로 실행합니다.
이미 브라우저 알림을 허용했다면 다음 로그인부터 자동으로 서버 등록을 갱신합니다.
설치 UUID는 같은 origin의 브라우저 저장소에서 유지되며, FID가 바뀌어도 같은 UUID의 행을 갱신합니다.
등록 실패 시에는 **푸시 기기 다시 등록**으로 재시도할 수 있습니다.
설정이 빠졌다면 알림 탭에 어떤 설정값이 필요한지 표시되며 로그인 자체는 계속 사용할 수 있습니다.

브라우저 설정값을 수정한 뒤에는 페이지 전체 새로고침(Ctrl+F5)을 해주세요.
권한을 거부했다면 주소창 왼쪽 사이트 설정에서 알림을 허용한 뒤 다시 등록합니다.

## 6. React 관리자 발송과 수신 확인

1. React 관리자 웹 `http://localhost:5173`에서 관리자 계정으로 로그인합니다.
2. **대시보드 → 메시지 보내기 → 기기 목록 새로고침**을 누릅니다.
3. `WEB`으로 표시된 행 중 Flutter 알림 탭과 **설치 UUID가 같은 대상**을 선택합니다.
4. **선택 기기로 발송**을 누릅니다.

| 수신 브라우저 상태 | 직접 확인할 내용 |
| --- | --- |
| Flutter 앱을 보고 있음 | 앱 안 수신 안내와 알림 탭의 **앱 사용 중 최근 수신**에 제목·본문·시간이 표시됩니다. |
| 다른 탭으로 전환/브라우저 최소화 | OS/Chrome 알림에 `차곡 테스트 / 버튼 연결 성공`이 표시됩니다. |
| 백그라운드 알림을 클릭 | 기존 앱 탭에 포커스를 주고 알림 탭으로 이동합니다. |
| 앱 탭을 닫은 뒤 알림 클릭 | 같은 localhost의 앱을 새로 열고, 필요하면 회원 로그인 후 알림 탭으로 이동합니다. |

브라우저 전체 종료·OS 알림 차단·집중 지원 모드에서는 수신/표시가 제한될 수 있습니다.
처음에는 Flutter 앱 탭을 열어 둔 상태와 다른 탭으로 전환한 상태를 각각 확인하세요.
`앱 사용 중 최근 수신`은 메모리에서 마지막 전면 수신만 보여 줍니다. 새로고침·로그아웃 후 보존되는 알림 이력은 아닙니다.
동일 origin의 여러 탭은 같은 브라우저 설치로 취급하므로 처음에는 회원 앱 탭 하나로 확인하는 것이 좋습니다.

HTTP `204`는 Firebase가 발송 요청을 수락했다는 뜻이며, 실제 도착 확인 응답은 아닙니다.
로그아웃/JWT 만료 시에는 회원 세션만 정리하며 서버 기기 해제 API를 호출하지 않습니다.
서버도 `?confirm=true`가 없는 예전 로그아웃 DELETE는 등록을 지우지 않고 204로 처리합니다.
이 보호는 수정한 Java 서버로 재시작한 뒤 적용됩니다. 실제 삭제 원인은 Network/서버 로그로 구분합니다.
같은 UUID/FID 등록은 DB에 유지되고, 고정 TEST 메시지는 로그인 화면에서도 전면 표시합니다.
같은 브라우저 프로필·같은 origin에서 다른 회원으로 로그인하면 기기가 늘어나는 대신 같은 행의 회원 연결을 갱신합니다.
로그아웃 상태의 FID 서버 갱신과 일반 공지 전체 발송은 별도 후속 설계이며 현재 단일 기기 테스트와 구분합니다.

## 7. 문제가 있을 때 확인할 위치

| 증상 | 확인할 내용 |
| --- | --- |
| 알림 탭에 설정값 입력 안내 | `web/firebase-push-config.js`의 빈 항목과 `:web:` appId를 채운 뒤 전체 새로고침합니다. |
| 현재 창에서 사용할 수 없는 기능 안내 | 안내에 표시된 Notification/PushManager/Service Worker를 확인합니다. VS Code 미리보기 대신 PC Chrome의 새 일반 탭에서 localhost:64017을 직접 엽니다. 개발자 도구의 기기 에뮬레이션을 사용 중이라면 끄고 전체 새로고침해 비교합니다. 이 검사는 Firebase 등록 전에 실행됩니다. |
| 브라우저 알림 권한 창이 안 뜸 | 알림 탭 버튼을 직접 누르고, 이미 차단했다면 사이트 설정에서 권한을 변경합니다. |
| 등록 중 실패 | 개발자 도구 Console과 Network에서 Worker 스크립트 로딩/Firebase 등록/회원 PUT 중 어느 단계인지 구분합니다. |
| `firebase-messaging-sw.js` 설치 오류 | 설정 파일이 정상 JS인지, gstatic SDK 파일이 네트워크/확장 프로그램에 차단되지 않았는지 확인합니다. |
| Firebase 등록 403 | 프로젝트 일치, VAPID 공개키, FCM Registration API, API 키 제한을 확인합니다. |
| 회원 PUT CORS 오류 | 요청 Origin이 `http://localhost:64017`인지, Spring의 localhost 개발 CORS 설정이 켜져 있는지 확인합니다. |
| 회원 PUT 401 | 회원 계정으로 다시 로그인합니다. 관리자 쿠키로 회원 기기 등록을 대신할 수 없습니다. |
| 관리자 대상에 WEB가 없음 | 회원 PUT이 204인지 확인하고 기기 목록을 새로고침합니다. |
| 204인데 전면 화면에서 조용함 | 알림 탭의 최근 수신과 Console을 확인합니다. OS 알림은 백그라운드에서 확인합니다. |
| 전면은 수신하지만 후면 알림이 없음 | 수정한 Java 서버로 재시작했는지, Worker 설치 상태, Chrome/Windows의 알림 설정을 확인합니다. |
| Worker를 수정했는데 이전 동작 | 페이지 전체 새로고침 후 다시 등록합니다. 필요하면 개발자 도구 Application → Service Workers에서 이 앱의 FCM Worker만 해제한 뒤 다시 등록합니다. |
| 기기가 여러 개 생김 | 포트/호스트/브라우저 프로필을 바꾸거나 사이트 데이터를 지우면 다른 설치가 될 수 있습니다. 현재 화면의 UUID로 대상을 선택합니다. |

Java 서버는 WEB 대상에 `data.type`, `data.title`, `data.body`를 보내고 Worker가 한 번 표시합니다.
Android에는 기존 `notification` payload를 유지합니다. 따라서 수정한 서버로 재시작해야 웹 후면 알림을
이 구현의 방식으로 확인할 수 있습니다. Firebase 콘솔에서 직접 보낸 일반 notification은 SDK가 표시하며,
차곡의 TEST 클릭 이동 흐름은 React → Spring 발송으로 확인하세요.

## 변경 파일

- `web/firebase-push-config.js`: 사용자가 입력할 공개 Firebase 웹 설정 한 곳.
- `web/firebase-push-bridge.js`: Worker 준비와 브라우저 권한 상태/알림 클릭 전달.
- `web/firebase-messaging-sw.js`: 백그라운드 알림 표시와 클릭 처리.
- `web/index.html`: Flutter 시작 전 설정·연결 스크립트 로딩.
- `lib/data/web_push_configuration.dart`: 웹 설정 검증과 FirebaseOptions 생성.
- `lib/data/web_push_bridge*.dart`: 웹 전용 JS interop와 Android용 분리 구현.
- `lib/data/push_messaging.dart`: 웹 FID 등록, data-only 메시지 변환, 클릭 수신.
- `lib/main.dart`, `lib/state/app_controller.dart`: 웹 초기화, WEB 등록, 권한 버튼/자동 재등록 분기.
- `lib/ui/push_registration_panel.dart`: 설정 오류·권한 안내와 최근 전면 수신 표시.
- `.vscode/launch.json`: localhost:64017 고정 실행 구성.
- Java `MemberPushInstallationService.java`: WEB와 Android 발송 payload 분기.

## 참고 자료

- [Firebase Flutter 웹 FCM 설정과 VAPID](https://firebase.google.com/docs/cloud-messaging/flutter/get-started#web)
- [Firebase FID 등록 콜백](https://firebase.google.com/docs/cloud-messaging/migrate/tokens-to-fids#flutter)
- [웹 FCM Service Worker와 알림 클릭](https://firebase.google.com/docs/cloud-messaging/web/receive-messages)
- [FCM Registration API와 웹 SDK 설정](https://firebase.google.com/docs/cloud-messaging/web/get-started)
- [MDN: localhost에서의 Service Worker](https://developer.mozilla.org/en-US/docs/Web/API/Service_Worker_API#service_worker_concepts_and_usage)
