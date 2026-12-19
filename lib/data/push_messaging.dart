import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'web_push_bridge.dart';

/// [registered]는 회원 기기 등록 API가 204를 반환했다는 뜻입니다.
/// Firebase 등록 시작이나 실제 메시지 수신 확인과는 구분합니다.
enum PushRegistrationStatus {
  unavailable,
  idle,
  registering,
  registered,
  disconnecting,
  disconnected,
  permissionDenied,
  failed,
}

class PushMessage {
  const PushMessage({this.id, this.title, this.body, this.type});

  final String? id;
  final String? title;
  final String? body;
  final String? type;

  factory PushMessage._fromFirebase(RemoteMessage message) {
    final type = message.data['type'];
    return PushMessage(
      id: message.messageId,
      // WEB의 data-only 알림도 Android notification 알림과 같은 화면 모델로 변환합니다.
      title: message.notification?.title ?? _string(message.data['title']),
      body: message.notification?.body ?? _string(message.data['body']),
      type: type is String ? type : null,
    );
  }

  factory PushMessage._fromWebOpen(String json) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    return PushMessage(
      id: _string(data['id']),
      title: _string(data['title']),
      body: _string(data['body']),
      type: _string(data['type']),
    );
  }

  static String? _string(Object? value) => value is String ? value : null;
}

abstract interface class PushMessaging {
  Stream<String> get onRegistered;
  Stream<PushMessage> get onMessage;
  Stream<PushMessage> get onMessageOpenedApp;
  Future<PushMessage?> getInitialMessage();
  Future<bool> requestPermission();
  Future<void> register();
}

class FirebasePushMessaging implements PushMessaging {
  FirebasePushMessaging({this.webVapidKey})
    : _messaging = FirebaseMessaging.instance;

  final FirebaseMessaging _messaging;
  final String? webVapidKey;

  @override
  Stream<String> get onRegistered => _messaging.onRegistered;

  @override
  Stream<PushMessage> get onMessage =>
      FirebaseMessaging.onMessage.map(PushMessage._fromFirebase);

  @override
  Stream<PushMessage> get onMessageOpenedApp => kIsWeb
      ? webPushOpenMessages.map(PushMessage._fromWebOpen)
      : FirebaseMessaging.onMessageOpenedApp.map(PushMessage._fromFirebase);

  @override
  Future<PushMessage?> getInitialMessage() async {
    // FlutterFire의 웹 getInitialMessage는 null을 반환합니다.
    // 따라서 Worker가 만든 새 탭의 URL 표식/대기 신호를 직접 받아 Android와 같은 흐름으로 넘깁니다.
    if (kIsWeb) {
      final json = takeInitialWebPushOpenJson();
      return json == null ? null : PushMessage._fromWebOpen(json);
    }
    final message = await _messaging.getInitialMessage();
    return message == null ? null : PushMessage._fromFirebase(message);
  }

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized;
  }

  @override
  Future<void> register() async {
    if (kIsWeb) {
      await prepareWebPushWorker();
      // 먼저 구독한 onRegistered로 FID를 받습니다. getToken() 결과를 FID로 저장하지 않습니다.
      // Worker 경로를 별도 전달하면 SDK가 루트 scope로 등록하므로, 준비한 기본 FCM scope를 재사용합니다.
      await _messaging.register(vapidKey: webVapidKey);
      return;
    }
    await _messaging.register();
  }
}
