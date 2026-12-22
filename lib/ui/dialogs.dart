import 'package:material_ui/material_ui.dart';

import 'design.dart';

class SettlementDialog extends StatefulWidget {
  const SettlementDialog({super.key, required this.plate});
  final String plate;

  @override
  State<SettlementDialog> createState() => _SettlementDialogState();
}

class _SettlementDialogState extends State<SettlementDialog> {
  final _receipt = TextEditingController();
  bool _discount = false;
  String? _error;

  @override
  void dispose() {
    _receipt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChagokDialog(
    title: '영수증 주차 정산',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 1),
        DetailRow('매장 차량', widget.plate),
        const DetailRow('입차', '12:42 · 1시간 50분 이용'),
        const DetailRow('기본 요금', '8,000원'),
        DetailRow('구매 할인', _discount ? '-3,000원' : '-0원'),
        DetailRow('정산 금액', _discount ? '5,000원' : '8,000원', bold: true),
        const SizedBox(height: 12),
        const Text(
          '당일 구매 금액에 따라 주차 요금이 할인됩니다.\n동일 영수증은 1회 사용할 수 있어요.',
          style: TextStyle(
            fontSize: 10,
            height: 1.7,
            color: ChagokColors.muted,
          ),
        ),
        const SizedBox(height: 18),
        const FieldLabel('영수증 번호 또는 사진 첨부'),
        TextField(
          controller: _receipt,
          style: const TextStyle(fontSize: 12),
          decoration: InputDecoration(
            hintText: '예시 영수증 번호를 입력해주세요',
            errorText: _error,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => setState(() {
                _error = _receipt.text.trim().isEmpty
                    ? '영수증 번호를 입력해주세요.'
                    : null;
                _discount = _receipt.text.trim().isNotEmpty;
              }),
              child: const Text('예시 영수증 적용'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => Navigator.pop(context, true),
              child: Text('${_discount ? '5,000' : '8,000'}원 정산 확인'),
            ),
          ],
        ),
      ],
    ),
  );
}

class RegistrationDocumentDialog extends StatefulWidget {
  const RegistrationDocumentDialog({super.key});

  @override
  State<RegistrationDocumentDialog> createState() =>
      _RegistrationDocumentDialogState();
}

class _RegistrationDocumentDialogState
    extends State<RegistrationDocumentDialog> {
  bool _selected = false;

  @override
  Widget build(BuildContext context) => ChagokDialog(
    title: '자동차등록증 첨부',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('자동차등록증 파일'),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 22),
          decoration: BoxDecoration(
            border: Border.all(color: ChagokColors.line),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Column(
            children: [
              Icon(
                _selected ? Icons.task_alt : Icons.upload_file_outlined,
                color: _selected ? ChagokColors.green : ChagokColors.muted,
                size: 26,
              ),
              const SizedBox(height: 10),
              Text(
                _selected ? '자동차등록증_예시.pdf' : '파일을 선택해주세요',
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () {
            if (_selected) {
              Navigator.pop(context, '자동차등록증_예시.pdf');
            } else {
              setState(() => _selected = true);
            }
          },
          child: Text(_selected ? '첨부 완료' : '예시 파일 선택'),
        ),
      ],
    ),
  );
}

class AccountHelpDialog extends StatelessWidget {
  const AccountHelpDialog({super.key});

  @override
  Widget build(BuildContext context) => ChagokDialog(
    title: '아이디 · 비밀번호 찾기',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '가입한 이메일로 계정을 찾을 수 있어요.',
          style: TextStyle(fontSize: 12, color: ChagokColors.muted),
        ),
        const SizedBox(height: 18),
        const TextField(
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(hintText: '이메일 주소'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            Navigator.pop(context);
            showNotice(context, '화면 미리보기입니다. 계정 찾기는 API 연결 후 이용할 수 있어요.');
          },
          child: const Text('계정 찾기'),
        ),
      ],
    ),
  );
}

class DetailRow extends StatelessWidget {
  const DetailRow(this.label, this.value, {super.key, this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 11),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: ChagokColors.line)),
    ),
    child: Row(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: ChagokColors.muted),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 11,
              fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ],
    ),
  );
}
