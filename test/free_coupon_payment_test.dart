import 'package:chagok_app/data/models.dart';
import 'package:chagok_app/data/parking_api.dart';
import 'package:chagok_app/ui/payment_screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class CouponApi extends ParkingApi {
  bool settled = false;
  int? selectedCoupon;
  @override
  Future<List<ParkingFee>> getMyParking() async => [
    ParkingFee(
      1,
      '12가3456',
      DateTime(2026, 12, 1),
      240,
      60,
      settled ? 0 : 8000,
      settled ? 'FREE' : 'UNPAID',
    ),
  ];
  @override
  Future<List<MemberCoupon>> getMyCoupons() async => [
    MemberCoupon(
      7,
      '무료주차쿠폰',
      settled ? 'USED' : 'ISSUED',
      DateTime.now().add(const Duration(days: 7)),
    ),
  ];
  @override
  Future<PaymentReady> readyPayment(int recordId, {int? memberCouponId}) async {
    selectedCoupon = memberCouponId;
    settled = memberCouponId != null;
    return PaymentReady(
      'order-1',
      '주차 정산',
      settled ? 0 : 8000,
      'member-1',
      settled: settled,
      discountAmount: settled ? 8000 : 0,
    );
  }
}

void main() {
  test('zero-won completion is decoded from the Spring response', () {
    final ready = PaymentReady.fromJson({
      'orderId': 'order-1',
      'orderName': '무료 정산',
      'amount': 0,
      'customerKey': 'member-1',
      'settled': true,
      'discountAmount': 8000,
    });
    expect(ready.settled, isTrue);
    expect(ready.amount, 0);
    expect(ready.discountAmount, 8000);
  });
  testWidgets('coupon confirmation completes settlement without a PG screen', (
    tester,
  ) async {
    final api = CouponApi();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ParkingPayCard(api: api)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0원 정산'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '0원 정산'));
    await tester.pumpAndSettle();
    expect(api.selectedCoupon, 7);
    expect(api.settled, isTrue);
    expect(find.byType(PaymentScreen), findsNothing);
    expect(find.text('무료 출차 가능'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
