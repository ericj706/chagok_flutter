import 'package:material_ui/material_ui.dart';

import '../data/parking_api.dart';
import 'design.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.onLogin,
    required this.onRegister,
    this.initialLoginId = '',
    this.message,
  });
  final Future<void> Function(String loginId, String password) onLogin;
  final VoidCallback onRegister;
  final String initialLoginId;
  final String? message;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  late final _loginId = TextEditingController(text: widget.initialLoginId);
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _loginId.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onLogin(_loginId.text.trim(), _password.text);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '로그인을 완료하지 못했습니다. 다시 시도해주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 40, 28, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - 64).clamp(0, double.infinity),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 36),
                  const Brand(),
                  const SizedBox(height: 10),
                  const Text(
                    '쇼핑 시간엔, 주차 걱정 말고.\n주차의 순간을 차곡차곡 편하게.',
                    style: TextStyle(
                      fontSize: 12,
                      color: ChagokColors.muted,
                      height: 1.7,
                    ),
                  ),
                  const SizedBox(height: 58),
                  Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FieldLabel('아이디'),
                        TextFormField(
                          controller: _loginId,
                          key: const ValueKey('login-id'),
                          style: const TextStyle(fontSize: 13),
                          enabled: !_busy,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            hintText: '아이디를 입력해주세요',
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? '아이디를 입력해주세요.'
                              : null,
                        ),
                        const SizedBox(height: 14),
                        const FieldLabel('비밀번호'),
                        TextFormField(
                          controller: _password,
                          enabled: !_busy,
                          key: const ValueKey('login-password'),
                          obscureText: _obscure,
                          style: const TextStyle(fontSize: 13),
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _login(),
                          decoration: InputDecoration(
                            hintText: '비밀번호를 입력해주세요',
                            suffixIcon: IconButton(
                              tooltip: _obscure ? '비밀번호 보기' : '비밀번호 숨기기',
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                size: 17,
                                color: ChagokColors.muted,
                              ),
                            ),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? '비밀번호를 입력해주세요.'
                              : null,
                        ),
                        const SizedBox(height: 20),
                        if (_error != null || widget.message != null) ...[
                          Text(
                            _error ?? widget.message!,
                            key: const ValueKey('login-message'),
                            style: TextStyle(
                              fontSize: 12,
                              color: _error != null
                                  ? ChagokColors.red
                                  : ChagokColors.green,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        FilledButton(
                          onPressed: _busy ? null : _login,
                          child: Text(_busy ? '로그인 중…' : '로그인'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                    _loginId.text = 'user01';
                                    _password.text = '1234';
                                  }),
                          child: const Text('테스트 계정 입력 (user01)'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 40),
                  const Text(
                    '도착 전에\n자리를 먼저\n확인하세요.',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w400,
                      height: 1.35,
                      letterSpacing: -1.3,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: _busy ? null : widget.onRegister,
                        child: const Text('회원가입'),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '·',
                        style: TextStyle(color: ChagokColors.muted),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () =>
                            showNotice(context, '아이디 · 비밀번호 찾기는 준비 중입니다.'),
                        child: const Text('아이디 · 비밀번호 찾기'),
                      ),
                    ],
                  ),
                ],
              ),
              Column(
                children: [
                  const SizedBox(height: 16),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '멤버십 번호가 기억나지 않아도',
                          style: TextStyle(
                            fontSize: 10,
                            color: ChagokColors.muted,
                          ),
                        ),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () =>
                        showNotice(context, '멤버십 간편 로그인은 준비 중입니다.'),
                    child: const Text('멤버십 간편 로그인'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
