import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../data/parking_api.dart';
import '../state/app_controller.dart';
import 'design.dart';

// 8자 이상이고 기호가 1개 이상 있어야 한다 (기호: 영문·숫자·한글·공백이 아닌 글자)
final _passwordRule = RegExp(r'^(?=.*[^A-Za-z0-9가-힣ㄱ-ㅎㅏ-ㅣ\s]).{8,}$');

class SignupScreen extends StatefulWidget {
  const SignupScreen({
    super.key,
    required this.controller,
    required this.onBack,
    required this.onRegistered,
  });
  final AppController controller;
  final VoidCallback onBack;
  final ValueChanged<String> onRegistered;

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;
  bool _receiveMessages = false;
  bool _requestingPermission = false;
  String? _permissionMessage;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_id, _password, _confirm, _name, _phone]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.signup(
        loginId: _id.text.trim(),
        password: _password.text,
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        receiveMessages: _receiveMessages,
      );
      if (mounted) widget.onRegistered(_id.text.trim());
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '회원가입을 완료하지 못했습니다. 다시 시도해주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeMessageConsent(bool? accepted) async {
    if (_busy || _requestingPermission) return;
    setState(() {
      _receiveMessages = accepted == true;
      _permissionMessage = null;
      _requestingPermission = _receiveMessages;
    });
    if (!_receiveMessages) return;
    // 체크한 사용자 동작 안에서 권한을 요청해야 웹에서도 권한 창을 열 수 있습니다.
    final allowed = await widget.controller.requestSignupPushPermission();
    if (!mounted) return;
    setState(() {
      _requestingPermission = false;
      _permissionMessage = allowed
          ? '로그인하면 이 기기로 공지사항 알림을 받을 수 있어요.'
          : '기기 알림 권한이 필요합니다. 로그인 후 알림 화면에서 다시 연결할 수 있어요.';
    });
  }

  Widget _field(
    String label,
    TextEditingController controller,
    String key, {
    bool password = false,
    int? maxLength,
    bool required = true,
    String? helper,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label),
        TextFormField(
          key: ValueKey(key),
          controller: controller,
          enabled: !_busy,
          obscureText: password,
          maxLength: maxLength,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(counterText: '', helperText: helper),
          validator:
              validator ??
              (value) => required && (value == null || value.trim().isEmpty)
                  ? '$label 항목을 입력해주세요.'
                  : null,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      children: [
        PageHeader(
          title: '회원가입',
          onBack: _busy || _requestingPermission ? null : widget.onBack,
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Material(
              color: ChagokColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: ChagokColors.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '차곡과 함께\n편안한 주차를 시작하세요.',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '차량은 로그인 후 MY에서 여러 대 등록할 수 있어요.',
                      style: TextStyle(fontSize: 12, color: ChagokColors.muted),
                    ),
                    const SizedBox(height: 24),
                  _field('이름', _name, 'signup-name', maxLength: 30),
                  _field('아이디', _id, 'signup-id', maxLength: 50),
                  _field(
                    '비밀번호',
                    _password,
                    'signup-password',
                    password: true,
                    helper: '8자 이상, 기호 1개 이상 포함',
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return '비밀번호를 입력해주세요.';
                      }
                      if (!_passwordRule.hasMatch(value)) {
                        return '비밀번호는 8자 이상, 기호를 1개 이상 넣어주세요.';
                      }
                      if (utf8.encode(value).length > 72) {
                        return '비밀번호는 영문 기준 72자 이내로 입력해주세요.';
                      }
                      return null;
                    },
                  ),
                  _field(
                    '비밀번호 확인',
                    _confirm,
                    'signup-confirm',
                    password: true,
                    validator: (value) =>
                        value != _password.text ? '비밀번호가 일치하지 않습니다.' : null,
                  ),
                  _field(
                    '전화번호 (선택)',
                    _phone,
                    'signup-phone',
                    maxLength: 20,
                    required: false,
                  ),
                  CheckboxListTile(
                    key: const ValueKey('signup-message-consent'),
                    value: _receiveMessages,
                    onChanged: _busy || _requestingPermission
                        ? null
                        : _changeMessageConsent,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('공지사항 알림 수신 동의 (선택)'),
                    subtitle: const Text('동의하지 않아도 회원가입할 수 있어요.'),
                  ),
                  if (_permissionMessage case final message?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        message,
                        style: const TextStyle(
                          fontSize: 12,
                          color: ChagokColors.muted,
                        ),
                      ),
                    ),
                  if (_error != null) ...[
                    Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: ChagokColors.red,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                    FilledButton(
                      onPressed: _busy || _requestingPermission ? null : _submit,
                      child: Text(_busy ? '가입 중…' : '회원가입 완료'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      ],
    ),
  );
}
