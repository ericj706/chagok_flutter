# 차곡 Flutter 앱

기존 Spring API로 회원가입, 회원 로그인, 회원·등급 조회, 차량 목록·추가·수정,
지점·층·구역·주차면 조회, 빈자리 수 조회, 내 차량의 주차면 조회를 연결했습니다.

## 실행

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

정산, 알림, 거리 기반 추천, 본인 인증, 서류 업로드, 계정 찾기는 API가 없어
요청하지 않습니다. 제공하지 않는 기능은 준비 중으로 표시합니다.

## 확인

```powershell
flutter analyze
flutter test
flutter build web
```

테스트는 실제 API 경로·요청·JWT 헤더·오류 응답을 모의 서버로 검증합니다.
실제 DB에 접속하는 테스트는 포함하지 않습니다.
