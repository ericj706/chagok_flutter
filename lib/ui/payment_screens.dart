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
  List<MemberCoupon> _coupons = [];
  final Map<int, int> _selectedCoupons = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final fees = await widget.api.getMyParking();
      final coupons = await widget.api.getMyCoupons();
      if (mounted) {
        setState(() {
          _fees = fees;
          _coupons = coupons;
          _selectedCoupons.removeWhere(
            (record, id) => !coupons.any((c) => c.id == id && c.usable),
          );
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  // 정산하기: 서버에서 결제 준비(금액·주문번호) → 결제 화면 → 끝나면 다시 불러오기
  Future<void> _pay(ParkingFee fee) async {
    setState(() => _payingRecordId = fee.recordId);
    try {
      final selected = _selectedCoupons[fee.recordId];
      if (selected != null) {
        final accepted = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('무료주차쿠폰 사용'),
            content: const Text(
              '쿠폰 1장을 사용해 현재 정산금액을 0원으로 처리할까요? 정산 후 출차 유예시간이 지나면 추가 요금이 발생할 수 있습니다.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('취소'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('0원 정산'),
              ),
            ],
          ),
        );
        if (accepted != true) return;
      }
      final ready = await widget.api.readyPayment(
        fee.recordId,
        memberCouponId: selected,
      );
      if (!mounted) return;
      if (ready.settled) {
        showNotice(context, '무료주차쿠폰으로 0원 정산이 완료되었습니다. 출차 유예시간 내 출차해주세요.');
        _selectedCoupons.remove(fee.recordId);
        await _load();
        return;
      }
      final paid = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) =>
              PaymentScreen(api: widget.api, ready: ready, plate: fee.plate),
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
                child: Text(
                  '주차 정산',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                onPressed: _load,
                icon: const Icon(
                  Icons.refresh,
                  size: 18,
                  color: ChagokColors.muted,
                ),
                tooltip: '새로고침',
              ),
            ],
          ),
          TextButton.icon(
            onPressed: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => CouponWalletScreen(api: widget.api),
                ),
              );
              if (mounted) await _load();
            },
            icon: const Icon(Icons.confirmation_number_outlined, size: 18),
            label: const Text('내 쿠폰함'),
          ),
          const SizedBox(height: 6),
          if (_error != null)
            Text(
              _error!,
              style: const TextStyle(fontSize: 12, color: ChagokColors.red),
            )
          else if (fees == null)
            const Text(
              '불러오는 중…',
              style: TextStyle(fontSize: 12, color: ChagokColors.muted),
            )
          else if (fees.isEmpty)
            const Text(
              '지금 주차 중인 차량이 없어요.',
              style: TextStyle(fontSize: 12, color: ChagokColors.muted),
            )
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
          Text(
            fee.plate,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            '주차 ${minutesText(fee.parkedMinutes)} · 무료 ${minutesText(fee.freeMinutes)}',
            style: const TextStyle(fontSize: 12, color: ChagokColors.muted),
          ),
          if (fee.amount > 0) ...[
            for (final coupon in _coupons.where((c) => c.usable))
              Material(
                color: Colors.transparent,
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _selectedCoupons[fee.recordId] == coupon.id,
                  onChanged: paying
                      ? null
                      : (checked) => setState(() {
                          if (checked == true) {
                            _selectedCoupons[fee.recordId] = coupon.id;
                          } else {
                            _selectedCoupons.remove(fee.recordId);
                          }
                        }),
                  title: Text('무료주차쿠폰 · ${coupon.name}'),
                  subtitle: Text(
                    '전액 할인 · ${coupon.expiresAt.toLocal().toString().substring(0, 16)}까지',
                  ),
                ),
              ),
            if (_selectedCoupons.containsKey(fee.recordId))
              const Text(
                '쿠폰 적용 예상금액 0원 · 최종 금액은 서버에서 확인합니다.',
                style: TextStyle(color: ChagokColors.green, fontSize: 12),
              ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  won(fee.amount),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (fee.amount > 0)
                SizedBox(
                  width: 120,
                  child: FilledButton(
                    onPressed: paying ? null : () => _pay(fee),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(120, 44),
                    ),
                    child: Text(
                      paying
                          ? '준비 중…'
                          : _selectedCoupons.containsKey(fee.recordId)
                          ? '0원 정산'
                          : '정산하기',
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: ChagokColors.greenLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    fee.paymentState == 'PAID' ? '정산 완료' : '무료 출차 가능',
                    style: const TextStyle(
                      fontSize: 12,
                      color: ChagokColors.green,
                      fontWeight: FontWeight.w600,
                    ),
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
  const PaymentScreen({
    super.key,
    required this.api,
    required this.ready,
    required this.plate,
  });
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
        amount: Amount(
          value: widget.ready.amount,
          currency: Currency.KRW,
          country: 'KR',
        ),
      );
    } catch (error) {
      _showError('결제수단을 불러오지 못했어요. $error');
    }
    try {
      _agreementControl = await paymentWidget.renderAgreement(
        selector: _agreementSelector,
      );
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
    if (paymentWidget == null ||
        _methodControl == null ||
        _agreementControl == null) {
      _showError('결제위젯을 불러오는 중이에요. 잠시 후 다시 눌러 주세요.');
      return false;
    }
    final agreement = await _agreementControl!.getAgreementStatus().timeout(
      const Duration(seconds: 5),
    );
    if (agreement.agreedRequiredTerms != true) {
      _showError('필수 약관에 동의해 주세요.');
      return false;
    }

    final Result result = await paymentWidget.requestPayment(
      paymentInfo: PaymentInfo(
        orderId: widget.ready.orderId,
        orderName: widget.ready.orderName,
      ),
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
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: ChagokColors.muted),
          ),
        ),
        Text(value, style: const TextStyle(fontSize: 13)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          PageHeader(
            title: '주차 요금 결제',
            onBack: () => Navigator.of(context).pop(false),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                Text(
                  widget.plate,
                  style: const TextStyle(
                    fontSize: 14,
                    color: ChagokColors.muted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  won(widget.ready.amount),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 20),
                _row('상품', widget.ready.orderName),
                _row('주문번호', widget.ready.orderId.substring(0, 15)),
                if (_useToss && _paymentWidget != null) ...[
                  // 토스 결제위젯: 결제수단 선택 + 약관 동의
                  PaymentMethodWidget(
                    paymentWidget: _paymentWidget!,
                    selector: _methodsSelector,
                  ),
                  AgreementWidget(
                    paymentWidget: _paymentWidget!,
                    selector: _agreementSelector,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '토스페이먼츠 테스트 결제입니다. 실제 금액은 결제되지 않아요.',
                    style: TextStyle(
                      fontSize: 11,
                      color: ChagokColors.muted,
                      height: 1.6,
                    ),
                  ),
                ] else ...[
                  _row('결제 수단', '테스트 결제'),
                  const SizedBox(height: 12),
                  const Text(
                    '시연용 모의 결제입니다. 실제 금액은 결제되지 않아요.',
                    style: TextStyle(
                      fontSize: 11,
                      color: ChagokColors.muted,
                      height: 1.6,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: FilledButton(
              onPressed: _paying ? null : _pay,
              child: Text(
                _paying ? '결제 진행 중…' : '${won(widget.ready.amount)} 결제하기',
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class CouponWalletScreen extends StatefulWidget {
  const CouponWalletScreen({super.key, required this.api});
  final ParkingApi api;
  @override
  State<CouponWalletScreen> createState() => _CouponWalletScreenState();
}

class _CouponWalletScreenState extends State<CouponWalletScreen> {
  late Future<List<MemberCoupon>> _items;
  @override
  void initState() {
    super.initState();
    _items = widget.api.getMyCoupons();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('내 쿠폰함'),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: () => setState(() => _items = widget.api.getMyCoupons()),
        ),
      ],
    ),
    body: FutureBuilder<List<MemberCoupon>>(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('쿠폰을 불러오지 못했어요. ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snapshot.data!;
        if (items.isEmpty) {
          return const Center(child: Text('발급받은 쿠폰이 없습니다. 알림의 이벤트에서 신청해주세요.'));
        }
        return ListView(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('정산당 1장 · 발급 후 7일 · 현재 정산금액 전액 할인'),
            ),
            for (final c in items)
              ListTile(
                leading: const Icon(Icons.confirmation_number_outlined),
                title: Text(c.name),
                subtitle: Text(
                  '${c.expiresAt.toLocal().toString().substring(0, 16)}까지',
                ),
                trailing: Text(
                  c.usable
                      ? '사용 가능'
                      : c.status == 'USED'
                      ? '사용 완료'
                      : '기간 만료',
                ),
              ),
          ],
        );
      },
    ),
  );
}
