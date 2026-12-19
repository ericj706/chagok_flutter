import 'dart:async';

// 웹 이외의 플랫폼용 구현입니다. Android 푸시는 기존 FlutterFire 흐름을 사용합니다.
String webPushConfigJson() => '{}';
String? webPushEnvironmentError() => '웹 브라우저에서만 사용할 수 있습니다.';
bool webPushPermissionGranted() => false;
Future<void> prepareWebPushWorker() async {}
String? takeInitialWebPushOpenJson() => null;
Stream<String> get webPushOpenMessages => const Stream<String>.empty();

