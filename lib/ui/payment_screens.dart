import 'package:material_ui/material_ui.dart';
import 'package:tosspayments_widget_sdk_flutter/model/payment_info.dart';
import 'package:tosspayments_widget_sdk_flutter/model/payment_widget_options.dart';
import 'package:tosspayments_widget_sdk_flutter/model/tosspayments_result.dart';
import 'package:tosspayments_widget_sdk_flutter/payment_widget.dart';
import 'package:tosspayments_widget_sdk_flutter/widgets/agreement.dart';
import 'package:tosspayments_widget_sdk_flutter/widgets/payment_method.dart';

import '../data/api_config.dart';
import '../data/models.dart';
import '../data/parking_api.dart';
import 'design.dart';

// 12345 → '12,345원'
String won(int value) =>
    '${value.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}원';

// 125 → '2시간 5분'
String minutesText(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m분';
  return m == 0 ? '$h시간' : '$h시간 $m분';
}

// 홈 화면 정산 카드: 내 차 주차 중 기록과 지금 요금, 정산하기 버튼
class ParkingPayCard extends StatefulWidget {
  const ParkingPayCard({super.key, required this.api});
  final ParkingApi api;

  @override
  State<ParkingPayCard> createState() => _ParkingPayCardState();
}

class _ParkingPayCardState extends State<ParkingPayCard> {
  List<ParkingFee>? _fees; // null: 불러오는 중
  String? _error;
  int? _payingRecordId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final fees = await widget.api.getMyParking();
      if (mounted) setState(() => _fees = fees);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  // 정산하기: 서버에서 결제 준비(금액·주문번호) → 결제 화면 → 끝나면 다시 불러오기
  Future<void> _pay(ParkingFee fee) async {
    setState(() => _payingRecordId = fee.recordId);
    try {
      final ready = await widget.api.readyPayment(fee.recordId);
      if (!mounted) return;
      final paid = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => PaymentScreen(api: widget.api, ready: ready, plate: fee.plate),
        ),
      );
      if (!mounted) return;
      if (paid == true) {
        showNotice(context, '정산이 완료되었습니다. 15분 안에 출차해주세요.');
      }
      await _load();
    } catch (error) {
      if (mounted) showNotice(context, error.toString());
    } finally {
      if (mounted) setState(() => _payingRecordId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fees = _fees;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ChagokColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('주차 정산', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              IconButton(
                onPressed: _load,
                icon: const Icon(Icons.refresh, size: 18, color: ChagokColors.muted),
                tooltip: '새로고침',
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_error != null)
            Text(_error!, style: const TextStyle(fontSize: 12, color: ChagokColors.red))
          else if (fees == null)
            const Text('불러오는 중…', style: TextStyle(fontSize: 12, color: ChagokColors.muted))
          else if (fees.isEmpty)
            const Text('지금 주차 중인 차량이 없어요.', style: TextStyle(fontSize: 12, color: ChagokColors.muted))
          else
            for (final fee in fees) _feeRow(fee),
        ],
      ),
    );
  }

  Widget _feeRow(ParkingFee fee) {
    final paying = _payingRecordId == fee.recordId;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(fee.plate, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            '주차 ${minutesText(fee.parkedMinutes)} · 무료 ${minutesText(fee.freeMinutes)}',
            style: const TextStyle(fontSize: 12, color: ChagokColors.muted),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(won(fee.amount), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              ),
              if (fee.amount > 0)
                SizedBox(
                  width: 120,
                  child: FilledButton(
                    onPressed: paying ? null : () => _pay(fee),
                    style: FilledButton.styleFrom(minimumSize: const Size(120, 44)),
                    child: Text(paying ? '준비 중…' : '정산하기'),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: ChagokColors.greenLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    fee.paymentState == 'PAID' ? '정산 완료' : '무료 출차 가능',
                    style: const TextStyle(fontSize: 12, color: ChagokColors.green, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// 결제 화면: 금액 확인 → 결제하기 → 서버 승인
// - 토스 키가 있고 안드로이드·iOS면: 토스 결제위젯(결제수단·약관) → 결제창 → 받은 paymentKey로 서버 승인
// - 그 외(윈도우·웹, 키 없음): 서버 모의 승인 (결제키는 MOCK-주문번호, 서버 TOSS_MOCK=true일 때만 성공)
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.api, required this.ready, required this.plate});
  final ParkingApi api;
  final PaymentReady ready;
  final String plate;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  static const _methodsSelector = 'payment-methods';
  static const _agreementSelector = 'agreement';

  final bool _useToss = ApiConfig.useTossPayment;
  bool _paying = false;

  PaymentWidget? _paymentWidget;
  PaymentMethodWidgetControl? _methodControl;
  AgreementWidgetControl? _agreementControl;

  @override
  void initState() {
    super.initState();
    if (_useToss) _initTossWidget();
  }

  // 토스 결제위젯 준비: 결제수단·약관 위젯 렌더링 (금액은 서버가 계산한 값)
  void _initTossWidget() {
    final paymentWidget = PaymentWidget(
      clientKey: ApiConfig.tossClientKey,
      customerKey: widget.ready.customerKey, // 서버가 준 회원 식별값 (member-회원번호)
    );
    _paymentWidget = paymentWidget;
    _renderTossWidget(paymentWidget);
  }

  Future<void> _renderTossWidget(PaymentWidget paymentWidget) async {
    try {
      _methodControl = await paymentWidget.renderPaymentMethods(
        selector: _methodsSelector,
        amount: Amount(value: widget.ready.amount, currency: Currency.KRW, country: 'KR'),
      );
    } catch (error) {
      _showError('결제수단을 불러오지 못했어요. $error');
    }
    try {
      _agreementControl = await paymentWidget.renderAgreement(selector: _agreementSelector);
    } catch (error) {
      _showError('약관을 불러오지 못했어요. $error');
    }
  }

  void _showError(String message) {
    if (mounted) showNotice(context, message);
  }

  Future<void> _pay() async {
    setState(() => _paying = true);
    try {
      final done = _useToss ? await _payWithToss() : await _payMock();
      if (done && mounted) Navigator.of(context).pop(true);
    } catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  // 모의 결제: 서버가 금액을 다시 확인하고 승인
  Future<bool> _payMock() async {
    await widget.api.confirmPayment(
      paymentKey: 'MOCK-${widget.ready.orderId}',
      orderId: widget.ready.orderId,
      amount: widget.ready.amount,
    );
    return true;
  }

  // 토스 결제: 결제창 인증 → 성공 값(paymentKey·orderId·amount)으로 서버가 최종 승인
  Future<bool> _payWithToss() async {
    final paymentWidget = _paymentWidget;
    if (paymentWidget == null || _methodControl == null || _agreementControl == null) {
      _showError('결제위젯을 불러오는 중이에요. 잠시 후 다시 눌러 주세요.');
      return false;
    }
    final agreement = await _agreementControl!.getAgreementStatus().timeout(const Duration(seconds: 5));
    if (agreement.agreedRequiredTerms != true) {
      _showError('필수 약관에 동의해 주세요.');
      return false;
    }

    final Result result = await paymentWidget.requestPayment(
      paymentInfo: PaymentInfo(orderId: widget.ready.orderId, orderName: widget.ready.orderName),
    );

    final success = result.success;
    if (success != null) {
      // 결제창 성공은 인증만 끝난 상태: 서버가 저장한 금액과 비교한 뒤 토스에 승인 요청
      await widget.api.confirmPayment(
        paymentKey: success.paymentKey,
        orderId: success.orderId,
        amount: num.parse('${success.amount}').toInt(),
      );
      return true;
    }

    final fail = result.fail;
    if (fail != null) {
      // 결제창 실패·취소 → 서버에 기록 (READY → FAILED)
      await widget.api.failPayment(
        orderId: widget.ready.orderId,
        code: fail.errorCode,
        message: fail.errorMessage,
      );
      _showError('결제가 취소되었거나 실패했어요. (${fail.errorMessage})');
    }
    return false;
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 13, color: ChagokColors.muted))),
        Text(value, style: const TextStyle(fontSize: 13)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          PageHeader(title: '주차 요금 결제', onBack: () => Navigator.of(context).pop(false)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                Text(widget.plate, style: const TextStyle(fontSize: 14, color: ChagokColors.muted)),
                const SizedBox(height: 4),
                Text(won(widget.ready.amount), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                const SizedBox(height: 20),
                _row('상품', widget.ready.orderName),
                _row('주문번호', widget.ready.orderId.substring(0, 15)),
                if (_useToss && _paymentWidget != null) ...[
                  // 토스 결제위젯: 결제수단 선택 + 약관 동의
                  PaymentMethodWidget(paymentWidget: _paymentWidget!, selector: _methodsSelector),
                  AgreementWidget(paymentWidget: _paymentWidget!, selector: _agreementSelector),
                  const SizedBox(height: 8),
                  const Text(
                    '토스페이먼츠 테스트 결제입니다. 실제 금액은 결제되지 않아요.',
                    style: TextStyle(fontSize: 11, color: ChagokColors.muted, height: 1.6),
                  ),
                ] else ...[
                  _row('결제 수단', '테스트 결제'),
                  const SizedBox(height: 12),
                  const Text(
                    '시연용 모의 결제입니다. 실제 금액은 결제되지 않아요.',
                    style: TextStyle(fontSize: 11, color: ChagokColors.muted, height: 1.6),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: FilledButton(
              onPressed: _paying ? null : _pay,
              child: Text(_paying ? '결제 진행 중…' : '${won(widget.ready.amount)} 결제하기'),
            ),
          ),
        ],
      ),
    ),
  );
}
