import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';

import 'web_push_bridge.dart';

/// Firebase 웹 앱 설정이 없더라도 기존 로그인/차량 화면은 계속 사용할 수 있습니다.
/// 이 예외의 안내 문구는 알림 탭에 표시하며 입력한 설정값 자체는 로그에 출력하지 않습니다.
class WebPushConfigurationException implements Exception {
  const WebPushConfigurationException(this.message);
  final String message;
}

class WebPushConfiguration {
  const WebPushConfiguration({required this.options, required this.vapidKey});

  final FirebaseOptions options;
  final String vapidKey;

  factory WebPushConfiguration.load() {
    final environmentError = webPushEnvironmentError();
    if (environmentError != null) {
      throw WebPushConfigurationException(environmentError);
    }
    final decoded = jsonDecode(webPushConfigJson());
    if (decoded is! Map<String, dynamic> ||
        decoded['firebase'] is! Map<String, dynamic>) {
      throw const WebPushConfigurationException(
        'web/firebase-push-config.js에 Firebase 웹 앱 설정을 입력해주세요.',
      );
    }
    final firebase = decoded['firebase'] as Map<String, dynamic>;
    final appId = _required(firebase, 'appId');
    if (!appId.contains(':web:')) {
      throw const WebPushConfigurationException(
        'Firebase appId에 Android 값이 아닌 웹 앱의 :web: 값을 입력해주세요.',
      );
    }
    final vapidKey = _required(decoded, 'vapidKey');
    return WebPushConfiguration(
      options: FirebaseOptions(
        apiKey: _required(firebase, 'apiKey'),
        appId: appId,
        messagingSenderId: _required(firebase, 'messagingSenderId'),
        projectId: _required(firebase, 'projectId'),
        authDomain: _required(firebase, 'authDomain'),
        storageBucket: firebase['storageBucket'] is String
            ? (firebase['storageBucket'] as String).trim()
            : null,
      ),
      vapidKey: vapidKey,
    );
  }

  static String _required(Map<String, dynamic> values, String name) {
    final value = values[name];
    if (value is! String ||
        value.trim().isEmpty ||
        value.contains('YOUR_')) {
      throw WebPushConfigurationException(
        'web/firebase-push-config.js의 $name 값을 Firebase 콘솔에서 복사해 입력해주세요.',
      );
    }
    return value.trim();
  }
}
