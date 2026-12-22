import 'package:flutter/foundation.dart';

abstract final class ApiConfig {
  // 실제 휴대폰에서는 --dart-define=API_BASE_URL=http://PC_IP:8080 로 지정합니다.
  static String get baseUrl {
    const configured = String.fromEnvironment('API_BASE_URL');
    if (configured.isNotEmpty) return configured;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080';
    }
    return 'http://localhost:8080';
  }

  // 토스 결제위젯 클라이언트 키 (개발자센터 > 결제위젯 연동 키 > test_gck_...)
  // Spring .env의 TOSS_SECRET_KEY(test_gsk_...)와 같은 세트여야 함
  // 실행할 때: flutter run --dart-define=TOSS_CLIENT_KEY=test_gck_...
  // 토스 결제위젯 클라이언트 키 (공개용 키라 코드에 둬도 됨, 시크릿 키는 절대 넣지 말 것)
  // --dart-define=TOSS_CLIENT_KEY=... 로 넘기면 그 값이 우선
  static const tossClientKey = String.fromEnvironment(
    'TOSS_CLIENT_KEY',
    defaultValue: 'toss 클라이언트 키 넣기',
  );

  // 토스 결제창을 쓸지: 키가 있고 안드로이드·iOS일 때만 (윈도우·웹은 모의 결제)
  static bool get useTossPayment =>
      tossClientKey.isNotEmpty &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  // 지점 목록 API가 없으므로 조회할 지점 ID만 실행 설정으로 받습니다.
  static List<int> get branchIds => const String.fromEnvironment(
    'BRANCH_IDS',
    defaultValue: '1,2,3',
  ).split(',').map((value) => int.parse(value.trim())).toSet().toList();
}
