import 'dart:async';
import 'dart:js_interop';

// web/index.html이 먼저 읽은 firebase-push-bridge.js의 함수들입니다.
// 외부 패키지/폐기 예정 dart:html 없이 Dart의 정적 JS interop만 사용합니다.
@JS('chagokWebPush.configJson')
external JSString _configJson();

@JS('chagokWebPush.environmentError')
external JSString? _environmentError();

@JS('chagokWebPush.permissionGranted')
external JSBoolean _permissionGranted();

@JS('chagokWebPush.prepareWorker')
external JSPromise<JSAny?> _prepareWorker();

@JS('chagokWebPush.takeInitialOpenJson')
external JSString? _takeInitialOpenJson();

@JS('chagokWebPush.listenForOpen')
external void _listenForOpen(JSFunction listener);

String webPushConfigJson() => _configJson().toDart;
String? webPushEnvironmentError() => _environmentError()?.toDart;
bool webPushPermissionGranted() {
  try {
    return _permissionGranted().toDart;
  } catch (_) {
    // 연결 스크립트가 누락된 환경에서는 권한 창을 자동으로 열지 않습니다.
    return false;
  }
}
String? takeInitialWebPushOpenJson() => _takeInitialOpenJson()?.toDart;

Future<void> prepareWebPushWorker() async {
  await _prepareWorker().toDart;
}

// 컨트롤러를 다시 만들 때도 JS 리스너가 여러 개 쌓이지 않게 앱 전체가 공유합니다.
// 로그인 전 클릭은 JS의 pendingOpen 또는 URL 표식에서 getInitialMessage로 한 번 소비합니다.
final StreamController<String> _openMessages = StreamController<String>.broadcast(
  onListen: () {
    _listenForOpen(((JSString json) => _openMessages.add(json.toDart)).toJS);
  },
);

Stream<String> get webPushOpenMessages => _openMessages.stream;
