// Android/데스크톱 빌드에는 dart:js_interop를 가져오지 않습니다.
// 웹으로 컴파일할 때만 브라우저와 연결하는 구현을 선택합니다.
export 'web_push_bridge_stub.dart'
    if (dart.library.js_interop) 'web_push_bridge_browser.dart';
