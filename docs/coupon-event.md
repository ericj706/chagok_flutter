# 앱 쿠폰 이벤트

## 사용자 흐름

**회원 로그인 → 알림 탭 → 이벤트 카드 → 참여 페이지 → 쿠폰 신청 → 대기 순번 → 발급 결과**

- 카드나 참여 페이지를 여는 것만으로 신청하지 않습니다. 신청 버튼을 눌러야 접수됩니다.
- 대기 순번, 앞선 인원, 접수번호를 표시합니다. SSE로 순번과 발급 결과를 받습니다.
- 대기 취소는 확인창에서 확정해야 실행됩니다. 재신청하면 마지막 순번으로 접수됩니다.
- 화면을 닫거나 앱이 백그라운드로 가면 연결만 정리하며 신청은 유지합니다. 다시 열면 서버에서 현재 상태를 조회합니다.
- 이벤트가 종료되어도 이미 발급받은 회원은 성공 화면과 쿠폰 코드를 볼 수 있습니다. 쿠폰 번호를 복사할 수 있습니다.
- 품절, 관리자 종료, 시작 전, 연결 오류도 각각 표시합니다.

## 파일 구성

| 파일 | 역할 |
| --- | --- |
| `lib/ui/event_screens.dart` | 알림 이벤트 카드와 참여·대기·발급 화면 |
| `lib/state/event_controller.dart` | 상태 조회, 신청·취소, SSE 재연결과 상태 순서 관리 |
| `lib/data/event_models.dart` | Spring 응답 모델과 EventApi 인터페이스 |
| `lib/data/event_stream.dart` | Bearer 인증 SSE와 UTF-8/줄바꿈 처리 |
| `lib/data/parking_api.dart` | 기존 로그인 토큰을 사용하는 이벤트 REST·SSE 연결 |
| `test/event_test.dart` | API 계약, 화면 흐름, 중복 클릭·늦은 응답·재연결 검증 |

| 동작 | 회원 API |
| --- | --- |
| 이벤트 카드 조회 | `GET /api/event` |
| 내 상태 조회 | `GET /api/event/status` |
| 신청 | `POST /api/event/queue` |
| 취소 | `DELETE /api/event/queue` |
| 실시간 상태 | `GET /api/event/stream` · `queue-status` 이벤트 |

회원 ID는 요청에 직접 넣지 않고, 기존 JWT로 Spring이 식별합니다. SSE는 일반 API와 다른 HTTP client를 사용하므로 스트림을 닫아도 다른 요청에 영향을 주지 않습니다. 끊기면 재연결하고, 연결 복구 중에는 약 5초 간격으로 상태를 조회합니다. 이전 요청의 늦은 응답은 최신 상태를 덮어쓰지 않습니다.

## 실행

Spring과 React를 실행하고 관리자가 이벤트를 시작한 뒤 회원으로 로그인합니다. 기존 `ApiConfig`를 그대로 사용합니다.

```powershell
# Chrome: localhost:8080의 Spring에 연결
flutter run -d chrome

# Android 에뮬레이터: 기본 주소 10.0.2.2:8080 사용
flutter run

# 실제 휴대폰: Spring이 실행되는 PC의 LAN IP로 지정
flutter run --dart-define=API_BASE_URL=http://192.168.0.10:8080
```

마지막 주소는 예시이며 실제 PC 주소로 바꿉니다. 휴대폰과 PC는 서로 접속 가능한 네트워크에 있어야 합니다. Flutter Web의 CORS는 기존 Spring 로컬 개발 설정을 사용합니다.

실제 정산에는 사용할 수 없는 **테스트 쿠폰**입니다. 현재 서버는 DB 저장 없이 단일 이벤트를 메모리에서 관리하며, 서버 재시작이나 새 이벤트 시작 시 이전 테스트 내역이 초기화됩니다. EventWorker 객체 하나가 접수 순서대로 쿠폰을 확보한 뒤 최대 3개 풀 스레드에 배정하고, 상태가 바뀌면 SSE로 전송합니다. 발급 완료 순서는 다를 수 있지만 뒤 신청자가 앞선 신청이 확보한 재고를 가져갈 수 없습니다. 발급 주기 스케줄러는 없습니다.

기본값인 `app.event.demo-processing-ms=0`에서는 소수 인원이 거의 바로 발급될 수 있습니다. 순번 화면 시연에는 Spring의 해당 설정이나 실행 환경의 `EVENT_DEMO_PROCESSING_MS`를 1500으로 지정하고 서버를 재시작합니다. 기본 worker-threads=3에서는 앞의 세 작업이 각자 약 1.5초를 병렬 처리합니다. 수량이 세 장이면 세 건 확정 후 나머지는 추가 처리 시간 없이 품절 안내를 받습니다. worker-threads=1로 설정하면 한 건씩 순차 처리합니다. 처리 중인 신청도 발급 확정 전에는 기존 WAITING 응답과 순번을 유지하며 취소할 수 있습니다. 기존 배치 크기/발급 주기 설정은 사용하지 않습니다.

## 검증

```powershell
flutter analyze
flutter test
flutter build web
```

자동 테스트는 분리된 테스트 응답으로 검증합니다. 실제 Spring/DB 통합 확인은 관리자 이벤트 시작 → 앱 신청 → 순번 확인 → 취소/재신청 → 발급/품절 순서로 진행합니다.
