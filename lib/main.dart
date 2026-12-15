import 'package:material_ui/material_ui.dart';

import 'data/parking_api.dart';
import 'state/app_controller.dart';
import 'ui/app_shell.dart';
import 'ui/auth_screens.dart';
import 'ui/design.dart';
import 'ui/signup_screen.dart';
// testtest
void main() => runApp(const MyApp());

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.api});
  final ParkingApi? api;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final _controller = AppController(widget.api ?? ParkingApi());
  bool _registering = false;
  bool _wasLoggedIn = false;
  String _loginId = '';
  String? _signupMessage;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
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
    _controller.removeListener(_changed);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigator,
    title: '차곡 · 주차의 순간을 편하게',
    debugShowCheckedModeBanner: false,
    theme: chagokTheme(),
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
                    api: _controller.api,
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
