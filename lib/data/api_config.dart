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

  // 토스 결제위젯 클라이언트 키 (Spring .env의 TOSS_SECRET_KEY와 같은 세트여야 함)
  // 기본값은 토스 문서용 위젯 테스트 키, 바꿀 때: --dart-define=TOSS_CLIENT_KEY=test_gck_...
  static const tossClientKey = String.fromEnvironment(
    'TOSS_CLIENT_KEY',
    defaultValue: '토스api키넣기',
  );

  // 지점 목록 API가 없으므로 조회할 지점 ID만 실행 설정으로 받습니다.
  static List<int> get branchIds => const String.fromEnvironment(
    'BRANCH_IDS',
    defaultValue: '1,2,3',
  ).split(',').map((value) => int.parse(value.trim())).toSet().toList();
}
