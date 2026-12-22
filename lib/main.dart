import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
// 토스 결제위젯 SDK는 flutter/material의 MaterialLocalizations를 찾아서 그 기본값도 함께 등록
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material show DefaultMaterialLocalizations;
import 'package:material_ui/material_ui.dart';

import 'data/parking_api.dart';
import 'data/push_messaging.dart';
import 'data/web_push_configuration.dart';
import 'firebase_options.dart';
import 'state/app_controller.dart';
import 'ui/app_shell.dart';
import 'ui/auth_screens.dart';
import 'ui/design.dart';
import 'ui/signup_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final push = await _initializePushMessaging();
  runApp(
    MyApp(pushMessaging: push.messaging, pushUnavailableReason: push.reason),
  );
}

Future<({PushMessaging? messaging, String? reason})>
_initializePushMessaging() async {
  if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
    return (messaging: null, reason: '이 플랫폼에서는 푸시 알림을 지원하지 않습니다.');
  }

  try {
    if (kIsWeb) {
      // Android용 자동 생성 firebase_options.dart를 덮어쓰지 않습니다.
      // 웹의 공개 설정은 페이지와 Worker가 공유하는 JS 파일 한 곳에서 읽습니다.
      final config = WebPushConfiguration.load();
      await Firebase.initializeApp(options: config.options);
      if (!await FirebaseMessaging.instance.isSupported()) {
        return (
          messaging: null,
          reason: '이 브라우저 환경은 FCM을 지원하지 않습니다. 일반 Chrome 창을 사용해주세요.',
        );
      }
      return (
        messaging: FirebasePushMessaging(webVapidKey: config.vapidKey),
        reason: null,
      );
    }
    final options = DefaultFirebaseOptions.currentPlatform;
    if (options.apiKey.trim().isEmpty ||
        options.apiKey.contains('YOUR_') ||
        options.projectId.contains('YOUR_') ||
        options.appId.contains('YOUR_')) {
      return (
        messaging: null,
        reason: 'lib/firebase_options.dart에 실제 Firebase 설정 값을 입력하면 푸시 알림을 사용할 수 있습니다.',
      );
    }
    await Firebase.initializeApp(options: options);
    return (messaging: FirebasePushMessaging(), reason: null);
  } on WebPushConfigurationException catch (error) {
    return (messaging: null, reason: error.message);
  } on UnsupportedError {
    return (messaging: null, reason: '이 플랫폼의 Firebase 설정이 준비되지 않았습니다.');
  } catch (error) {
    debugPrint('Firebase 초기화 실패 (${error.runtimeType})');
    return (
      messaging: null,
      reason: 'Firebase 초기화에 실패했습니다. 웹/Android 설정과 네트워크를 확인해주세요.',
    );
  }
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.api,
    this.pushMessaging,
    this.pushUnavailableReason,
  });
  final ParkingApi? api;
  final PushMessaging? pushMessaging;
  final String? pushUnavailableReason;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final _controller = AppController(
    widget.api ?? ParkingApi(),
    pushMessaging: widget.pushMessaging,
    pushUnavailableReason: widget.pushUnavailableReason,
  );
  bool _registering = false;
  bool _wasLoggedIn = false;
  String _loginId = '';
  String? _signupMessage;
  StreamSubscription<PushMessage>? _loggedOutPushSubscription;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
    _loggedOutPushSubscription = _controller.foregroundPushMessages.listen(
      _showLoggedOutTestPush,
    );
  }

  void _showLoggedOutTestPush(PushMessage message) {
    // 로그인 후에는 AppShell이 표시하므로 중복하지 않습니다.
    // 로그아웃 화면에서는 현재 서버의 고정 TEST 문구만 표시합니다.
    if (!mounted || _controller.loggedIn || message.type != 'TEST') return;
    final title = message.title?.trim() ?? '';
    final body = message.body?.trim() ?? '';
    if (title.isEmpty && body.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _controller.loggedIn) return;
      _messenger.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            [title, body].where((part) => part.isNotEmpty).join('\n'),
          ),
        ),
      );
    });
  }

  void _changed() {
    final loggedIn = _controller.loggedIn;
    if (_wasLoggedIn != loggedIn) {
      // 가입 직후의 아이디와 안내 문구는 로그인 성공·종료 시 정리
      _loginId = '';
      _signupMessage = null;
      _registering = false;
    }
    if (_wasLoggedIn && !loggedIn) {
      _navigator.currentState?.popUntil((route) => route.isFirst);
    }
    _wasLoggedIn = loggedIn;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    unawaited(_loggedOutPushSubscription?.cancel());
    _controller.removeListener(_changed);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigator,
    scaffoldMessengerKey: _messenger,
    title: '차곡 · 주차의 순간을 편하게',
    debugShowCheckedModeBanner: false,
    theme: chagokTheme(),
    localizationsDelegates: const [flutter_material.DefaultMaterialLocalizations.delegate],
    builder: (context, child) => ColoredBox(
      color: const Color(0xFFEFECE5),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: child,
        ),
      ),
    ),
    home: _controller.loggedIn
        ? AppShell(controller: _controller)
        : Scaffold(
            body: _registering
                ? SignupScreen(
                    controller: _controller,
                    onBack: () => setState(() => _registering = false),
                    onRegistered: (loginId) => setState(() {
                      _registering = false;
                      _loginId = loginId;
                      _signupMessage = '회원가입이 완료되었습니다. 로그인해주세요.';
                    }),
                  )
                : LoginScreen(
                    key: ValueKey(_loginId),
                    initialLoginId: _loginId,
                    message: _controller.loginMessage ?? _signupMessage,
                    onLogin: _controller.login,
                    onRegister: () => setState(() {
                      _registering = true;
                      _signupMessage = null;
                      _controller.loginMessage = null;
                    }),
                  ),
          ),
  );
}
