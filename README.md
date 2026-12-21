# 차곡 Flutter 앱

기존 Spring API로 회원가입, 회원 로그인, 회원·등급 조회, 차량 목록·추가·수정,
지점·층·구역·주차면 조회, 빈자리 수 조회, 내 차량의 주차면 조회를 연결했습니다.

## 실행

처음 내려받은 환경에서는 실행 전에 설정 예제를 복사합니다. 실제 설정 파일은
Git에서 제외하며, 저장소의 예제에는 API 키와 VAPID 공개키를 빈 값으로 둡니다.
이미 실제 설정 파일이 있는 환경에서는 아래 명령을 다시 실행하지 마세요.

```powershell
Copy-Item config/firebase_options.dart.example lib/firebase_options.dart
Copy-Item config/google-services.json.example android/app/google-services.json
Copy-Item config/firebase-push-config.js.example web/firebase-push-config.js
```

FCM을 사용하려면 Android 설정은 아래 FlutterFire 설정 절차로 생성하고,
웹 설정은 `web/firebase-push-config.js`에 본인의 Firebase API 키와 VAPID 공개키를 입력합니다.
빈 예제만 복사한 상태에서는 푸시 등록이 동작하지 않습니다.
CI는 분석·테스트·웹 빌드를 위해 빈 설정 예제를 복사합니다.

Java 서버를 먼저 8080 포트에서 실행한 후 이 프로젝트 폴더에서 실행합니다.

```powershell
flutter pub get
# Android Studio 기본 에뮬레이터는 기본 주소 http://10.0.2.2:8080 사용
flutter run
# 휴대폰 없이 Flutter Web으로 테스트 (웹 포트는 자동 선택)
flutter run -d chrome
# 실제 휴대폰에서는 PC와 같은 네트워크에서 접근 가능한 PC IP 지정
flutter run --dart-define=API_BASE_URL=http://192.168.0.10:8080
# 다른 서버 또는 지점 ID 사용
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080 --dart-define=BRANCH_IDS=1,2,3
```

현재 Spring의 로컬 개발 설정 `app.cors.allow-localhost`는 기본값이 true이며,
`http://localhost`와 `http://127.0.0.1`의 임의 포트에서 보내는 웹 요청을 허용합니다.
Spring 설정을 적용하려면 Java 서버를 재시작하세요. Spring API 포트는 8080이며,
React와 Flutter 웹의 포트를 맞출 필요가 없습니다.
배포 환경에서는 `APP_CORS_ALLOW_LOCALHOST=false`로 끄고,
`app.cors.allowed-origin`에 배포한 웹 화면의 주소를 지정하세요.
실제 휴대폰은 PC 방화벽에서 개발 서버 접근이 허용되어 있어야 합니다.
Android의 로컬 HTTP 허용은 debug/profile 빌드에만 적용했습니다.
릴리스에서는 HTTPS 서버 주소를 지정하세요.

## 화면과 API

| 화면 | API |
| --- | --- |
| 회원가입 | POST /post_member |
| 로그인과 인증 확인 | POST /login_member, GET /auth/user |
| MY의 이름·등급 | GET /get_member?memberId=... |
| MY 하단 회원탈퇴 | DELETE /delete_member?memberId=... |
| 내 차량 목록 | GET /get_register?memberId=... |
| 차량 추가·수정 | POST /post_vehicle, PATCH /patch_vehicle?vehicleId=... |
| 지점 선택 | GET /get_branch?branchId=... |
| 층·구역·주차면 | GET /get_floorAll, /get_zone, /get_seats |
| 지점 빈자리 수 | GET /get_remainSeats?branchId=... |
| 내 차 찾기 | GET /get_vehicle?vehicleId=... 및 기존 시설 조회 API |

회원가입은 계정을 만든 뒤 로그인 화면으로 돌아갑니다. 차량은 로그인 후 MY에서
여러 대 등록하고 선택할 수 있습니다. 회원이 새 차량을 생성하면 Java에서 회원과
자동 연결합니다. 이미 DB에 존재하는 차량 번호는 현재 Java 정책에 따라 409가 발생하며,
기존 차량을 연결하는 관리자 API를 앱에서 호출하지 않습니다.

회원탈퇴는 MY 하단의 작은 버튼에서 확인 창을 거쳐 진행합니다. 로그인 응답의 회원 ID와
JWT로 본인 탈퇴 API를 호출하며, 204 성공 응답을 받으면 메모리의 로그인 정보를 비우고
로그인 화면으로 돌아갑니다. 요청 실패 시 오류를 표시하며, 401은 기존 재로그인 처리로 연결됩니다.
Spring은 회원 행을 삭제하지 않고 WITHDRAWN 상태로 변경합니다. 기존 JWT의 서버 측
즉시 무효화는 이 화면 연동에 포함되지 않습니다.

지점 목록 API가 없어 `BRANCH_IDS`에 지정한 ID를 각각 조회합니다. 404인 지점은 제외하며,
인증·통신 실패는 화면에 오류로 표시합니다. 층·구역·주차면 구성은 서버 응답을 사용합니다.
좌표 API가 없어 지도는 구역별 주차면 목록으로 표시하며 실제 도면이나 경로는 생성하지 않습니다.
층·구역별 빈자리 수는 활성 상태와 `EMPTY`를 기준으로 계산합니다.
`UNKNOWN`과 운영 중지 상태는 빈자리에 포함하지 않습니다.

내 차 찾기는 서버가 반환하는 `Vehicle.seatId`를 시설 조회 결과와 대조합니다.
값이 없으면 위치 미확인, 설정된 지점에서 찾지 못하면 주차면 ID만 표시합니다.
현재 Java의 주차기록 상태 변경은 차량 위치·주차면 점유 상태와 자동 동기화되지 않으므로
AI가 자동으로 주차 위치를 갱신하는 기능은 별도 서버 구현이 필요합니다.

JWT는 앱 실행 중 메모리에 보관하며 보호 API에 Bearer 헤더로 전달합니다.
앱 재실행·웹 새로고침 시 다시 로그인해야 합니다. 보호 API가 401을 반환하면
로그인 정보를 비우고 로그인 화면으로 돌아갑니다. 로그아웃은 앱의 토큰을 삭제하며,
현재 서버에는 토큰 폐기·Refresh Token API가 없습니다.

정산, 알림 내역 조회, 거리 기반 추천, 본인 인증, 서류 업로드, 계정 찾기는 API가 없어
요청하지 않습니다. 제공하지 않는 기능은 준비 중으로 표시합니다.

## localhost:64017 웹 FCM

Chrome에서도 회원 푸시를 수신하도록 연결했습니다. 사용자가 Firebase 콘솔에서 웹 앱을 등록하고
`web/firebase-push-config.js`의 **웹 앱 설정과 VAPID 공개키**를 먼저 입력해야 합니다.
설정 파일은 Flutter 앱과 Service Worker가 함께 읽으며 Android용 설정은 유지합니다.

VS Code에서 **차곡 웹 FCM (localhost:64017)** 구성을 선택하거나 다음 명령을 직접 실행합니다.

```powershell
.\flutter\bin\flutter.bat run -d chrome --web-hostname=localhost --web-port=64017 --dart-define=API_BASE_URL=http://localhost:8080
```

회원 로그인 → 알림 탭 → **브라우저 알림 허용 및 등록** → 권한 허용 순서로 기기를 등록합니다.
이미 권한을 허용했다면 로그인 후 자동 재등록하며, 기존 회원도 사용할 수 있습니다.
React 관리자에서 `WEB` 대상과 설치 UUID를 골라 발송하면 전면에서는 앱 안 안내와 최근 수신,
후면에서는 브라우저 알림을 확인할 수 있습니다. 서버는 수정한 코드로 재시작해야 합니다.

Firebase 콘솔 설정, 실행 순서와 오류별 확인 방법은 [웹 FCM 로컬 안내](docs/FCM_WEB_LOCAL.md)에 정리했습니다.
이번 웹 FCM 변경에서는 앱·서버 실행, 빌드, 테스트, 실제 발송을 수행하지 않았습니다.

## Android 회원 푸시

알림 탭에서 푸시 기기 등록 상태와 설치 UUID를 확인하고 **푸시 기기 다시 등록**으로 재시도할 수 있습니다.
관리자 React 대시보드에서 이 UUID의 기기를 선택하면 서버 `.env`에 대상 UUID를 입력하지 않아도 됩니다.
등록·선택 발송의 전체 순서는 [FCM 구현 안내](../FCM_IMPLEMENTATION.md)를 참고하세요.

1. Spring과 같은 Firebase 프로젝트에 Android 앱 `com.example.chagok_app`을 등록하고
   Firebase Cloud Messaging API를 활성화합니다. Android 7.0(API 24) 이상의 Google Play 서비스 탑재 기기나
   Google Play를 지원하는 에뮬레이터를 사용합니다. [Firebase 설정](https://firebase.google.com/docs/flutter/setup)
2. Firebase CLI를 설치하고 로그인한 후 이 프로젝트에서 FlutterFire 설정을 생성합니다.

   ```powershell
   firebase login
   dart pub global activate flutterfire_cli
   $firebaseProjectId = Read-Host 'Spring의 Firebase 프로젝트 ID'
   flutterfire configure --project=$firebaseProjectId --platforms=android --android-package-name=com.example.chagok_app --out=lib/firebase_options.dart
   ```

   FlutterFire로 `lib/firebase_options.dart`와 `android/app/google-services.json`을 설정합니다.
   저장소의 기본 `firebase_options.dart`는 프로젝트 설정 생성 전에도 앱을 실행할 수 있게 합니다.
   Chrome 수신은 위의 웹 FCM 설정을 사용합니다. Android 설정은 이 절차대로 유지합니다.
3. Spring은 `chagok_java/README.md`의 **회원용 FCM 푸시** 절차에 따라 같은 프로젝트 ID, 발송 권한이 있는
   ADC(Application Default Credentials), `local` 프로필로 실행합니다. 서비스 계정 키는 Spring의 실행 환경에
   보관합니다.
4. Android에서 디버그 빌드를 실행하고 회원으로 로그인합니다. Android 13 이상에서는 알림 권한을 허용합니다.
   앱은 FID를 받으면 자체 저장한 설치별 UUID와 회원 JWT로 기기를 등록합니다. FID가 갱신돼도 UUID를 유지하며,
   로그아웃/JWT 만료 시 회원 세션만 비우고 기기 해제 API를 호출하지 않아 서버 등록을 유지합니다.
   같은 설치에서 다른 회원으로 로그인하면 같은 UUID 행을 새 회원으로 갱신합니다. 등록이 성공하면 Flutter 실행 로그에
   `차곡 푸시 등록 완료 (installationId=...)`가 표시됩니다.

### Spring 테스트 발송으로 확인

Spring 로컬 서버가 실행 중인 PC의 별도 PowerShell에서 같은 회원의 JWT와 앱 로그의 `installationId`를 사용합니다.
회원 JWT는 해당 계정의 `POST /login_member` 응답에서 확인할 수 있습니다.

```powershell
$installationId = Read-Host '앱 로그의 installationId'
$jwt = Read-Host '같은 회원의 JWT'
$url = "http://localhost:8080/api/me/push-installations/$installationId/test"
$headers = @{ Authorization = "Bearer $jwt" }
(Invoke-WebRequest -UseBasicParsing -Method Post -Uri $url -Headers $headers).StatusCode
```

각 상태에서 `POST`를 다시 실행하고 `204` 응답과 다음 동작을 확인합니다.

| 앱 상태 | 확인할 동작 |
| --- | --- |
| 사용 중 | 앱 안에 알림 제목과 본문이 표시되고 **열기**를 누르면 알림 탭으로 이동합니다. |
| 홈 버튼으로 백그라운드 전환 | Android 알림창에 알림이 표시되고 누르면 앱의 알림 탭이 열립니다. |
| 최근 앱 목록에서 종료 | Android 알림을 누른 뒤 회원 로그인을 완료하면 알림 탭이 한 번 열립니다. |

로그아웃한 뒤에도 관리자 기기 목록에 같은 UUID가 남아 있어야 합니다. 관리자에서 해당 기기로 발송하면
후면에서는 기존 OS/브라우저 알림을, 전면 로그인 화면에서는 개인정보 없는 고정 TEST 문구를 표시합니다.
수정된 Java 서버는 확인 표시 없는 구버전 DELETE도 보존합니다. 명시적인 기기 해제 API는 `?confirm=true`를 사용합니다.
회원 탈퇴·명시적 기기 해제·Firebase UNREGISTERED 정리는 별도이며, 등록 유지가 FID의 영구 유효성을 뜻하지는 않습니다.

## 확인

```powershell
flutter analyze
flutter test
flutter build web
```

Windows에서 한글 경로 때문에 셰이더 컴파일러(`impellerc`)가 종료되면 영문 프로젝트 경로에서 다시 실행합니다.

테스트는 실제 API 경로·요청·JWT 헤더·오류 응답을 모의 서버로 검증합니다.
실제 DB에 접속하는 테스트는 포함하지 않습니다.
푸시 자동 테스트 코드에서는 Firebase 대역으로 등록과 FID 갱신, 로그아웃 후 등록 유지, 권한 거부,
알림 표시와 TEST 알림 탭 이동을 확인합니다.
이번 로그아웃 정책 변경에서는 테스트 코드를 갱신했으며 앱 실행/빌드/테스트/실제 발송은 수행하지 않았습니다.
