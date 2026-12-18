import 'dart:ui' show ImageFilter, TileMode;

import 'package:material_ui/material_ui.dart';

import '../data/parking_api.dart';
import 'chagok_logo.dart';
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
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(
            sigmaX: 6,
            sigmaY: 6,
            tileMode: TileMode.clamp,
          ),
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: ChagokColors.ink,
              image: DecorationImage(
                image: AssetImage('assets/images/login-storefront.jpg'),
                fit: BoxFit.cover,
                alignment: Alignment(0.24, 0),
                colorFilter: ColorFilter.mode(
                  Color(0x6B111C2D),
                  BlendMode.srcATop,
                ),
              ),
            ),
          ),
        ),
      ),
      _buildContent(),
    ],
  );

  Widget _buildContent() => SafeArea(
    child: LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - 48).clamp(0.0, double.infinity),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: ChagokColors.line),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x3D111C2D),
                      blurRadius: 30,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: (constraints.maxWidth * .06).clamp(18.0, 28.0),
                    vertical: 28,
                  ),
                  child: AutofillGroup(child: _buildForm()),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildForm() => Form(
    key: _form,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: ChagokLogo(size: 36),
        ),
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: const Text(
            '회원 로그인',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
        ),
        const SizedBox(height: 24),
        const _LoginLabel('아이디'),
        TextFormField(
          key: const ValueKey('login-id'),
          controller: _loginId,
          enabled: !_busy,
          style: const TextStyle(fontSize: 14),
          autofillHints: const [AutofillHints.username],
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            hintText: '아이디를 입력해 주세요',
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            constraints: BoxConstraints(minHeight: 46),
          ),
          validator: (value) =>
              value == null || value.trim().isEmpty ? '아이디를 입력해주세요.' : null,
        ),
        const SizedBox(height: 14),
        const _LoginLabel('비밀번호'),
        TextFormField(
          key: const ValueKey('login-password'),
          controller: _password,
          enabled: !_busy,
          obscureText: _obscure,
          style: const TextStyle(fontSize: 14),
          autofillHints: const [AutofillHints.password],
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _login(),
          decoration: InputDecoration(
            hintText: '비밀번호를 입력해 주세요',
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 13,
            ),
            constraints: const BoxConstraints(minHeight: 46),
            suffixIcon: IconButton(
              tooltip: _obscure ? '비밀번호 보기' : '비밀번호 숨기기',
              onPressed: _busy
                  ? null
                  : () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 18,
                color: ChagokColors.muted,
              ),
            ),
          ),
          validator: (value) =>
              value == null || value.isEmpty ? '비밀번호를 입력해주세요.' : null,
        ),
        const SizedBox(height: 18),
        if (_error != null || widget.message != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _error ?? widget.message!,
              key: const ValueKey('login-message'),
              style: TextStyle(
                fontSize: 12,
                color: _error != null
                    ? ChagokColors.red
                    : ChagokColors.inkSecondary,
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          onPressed: _busy ? null : _login,
          child: Text(_busy ? '로그인 중…' : '로그인'),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          children: [
            TextButton(
              onPressed: _busy ? null : widget.onRegister,
              child: const Text('회원가입'),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => showNotice(context, '아이디 · 비밀번호 찾기는 준비 중입니다.'),
              child: const Text('아이디 · 비밀번호 찾기'),
            ),
          ],
        ),
        const Divider(height: 12),
        TextButton(
          onPressed: _busy
              ? null
              : () => showNotice(context, '멤버십 간편 로그인은 준비 중입니다.'),
          child: const Text('멤버십 간편 로그인'),
        ),
      ],
    ),
  );
}

class _LoginLabel extends StatelessWidget {
  const _LoginLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      label,
      style: const TextStyle(
        color: ChagokColors.inkSecondary,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.5,
      ),
    ),
  );
}
