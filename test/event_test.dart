import 'dart:async';
import 'dart:convert';

import 'package:chagok_app/data/event_models.dart';
import 'package:chagok_app/data/event_stream.dart';
import 'package:chagok_app/data/parking_api.dart';
import 'package:chagok_app/state/event_controller.dart';
import 'package:chagok_app/ui/design.dart';
import 'package:chagok_app/ui/event_screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> snapshotJson({
  String status = 'NOT_JOINED',
  int revision = 1,
  String eventStatus = 'OPEN',
  int position = 3,
  String eventId = 'round-1',
}) => {
  'event': {
    'eventId': eventId,
    'name': '차곡 테스트 쿠폰',
    'status': eventStatus,
    'endReason': eventStatus == 'ENDED' ? 'SOLD_OUT' : null,
    'totalQuantity': 10,
    'issuedQuantity': eventStatus == 'ENDED' ? 10 : 2,
    'remainingQuantity': eventStatus == 'ENDED' ? 0 : 8,
    'waitingCount': status == 'WAITING' ? 3 : 0,
    'revision': revision,
    'startedAt': eventId == 'round-2'
        ? '2026-12-16T00:01:00Z'
        : '2026-12-16T00:00:00Z',
  },
  'status': status,
  'revision': revision,
  'position': position,
  'aheadCount': position - 1,
  'ticketNumber': 9,
  'couponCode': status == 'ISSUED' ? 'TEST-round-1-9' : null,
};

EventQueueSnapshot snapshot({
  String status = 'NOT_JOINED',
  int revision = 1,
  String eventStatus = 'OPEN',
  int position = 3,
  String eventId = 'round-1',
}) => EventQueueSnapshot.fromJson(
  snapshotJson(
    status: status,
    revision: revision,
    eventStatus: eventStatus,
    position: position,
    eventId: eventId,
  ),
);

class FakeEventApi implements EventApi {
  EventQueueSnapshot current = snapshot();
  final updates = StreamController<EventQueueSnapshot>.broadcast(sync: true);
  int joins = 0, cancels = 0, subscriptions = 0;
  Completer<EventQueueSnapshot>? statusGate, joinGate;

  void emit(EventQueueSnapshot value) {
    current = value;
    updates.add(value);
  }

  @override
  Future<CouponEvent> getCouponEvent() async => current.event;
  @override
  Future<EventQueueSnapshot> getEventStatus() async =>
      statusGate == null ? current : statusGate!.future;
  @override
  Future<EventQueueSnapshot> joinEventQueue() async {
    joins++;
    if (joinGate != null) return joinGate!.future;
    return current = snapshot(
      status: 'WAITING',
      revision: current.revision + 1,
    );
  }

  @override
  Future<EventQueueSnapshot> cancelEventQueue() async {
    cancels++;
    return current = snapshot(
      status: 'CANCELLED',
      revision: current.revision + 1,
    );
  }

  @override
  Stream<EventQueueSnapshot> watchEventStatus() {
    subscriptions++;
    return updates.stream;
  }
}

class PendingClient extends http.BaseClient {
  final response = Completer<http.StreamedResponse>();
  bool closed = false;
  http.BaseRequest? request;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    this.request = request;
    return response.future;
  }

  @override
  void close() {
    closed = true;
  }
}

void main() {
  test('event REST uses authenticated member routes, bodyless join and explicit DELETE', () async {
    final requests = <http.Request>[];
    final api = ParkingApi(
      baseUrl: 'http://test',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode(
            request.url.path == '/api/event'
                ? snapshotJson()['event']
                : snapshotJson(),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    )..token = 'member-token';
    addTearDown(api.close);
    await api.getCouponEvent();
    await api.getEventStatus();
    await api.joinEventQueue();
    await api.cancelEventQueue();
    expect(requests.map((r) => '${r.method} ${r.url.path}'), [
      'GET /api/event',
      'GET /api/event/status',
      'POST /api/event/queue',
      'DELETE /api/event/queue',
    ]);
    expect(
      requests.every(
        (r) => r.headers['Authorization'] == 'Bearer member-token',
      ),
      isTrue,
    );
    expect(requests[2].body, isEmpty);
  });

  test('SSE parses split Korean UTF-8, CRLF, heartbeat and multi-line data', () async {
    final json = jsonEncode(snapshotJson(status: 'WAITING'));
    final midpoint = json.indexOf(',') + 1;
    final wire =
        ': heartbeat\r\n\r\nevent: queue-status\r\nid: round-1:1\r\n'
        'data: ${json.substring(0, midpoint)}\r\ndata: ${json.substring(midpoint)}\r\n\r\n';
    final bytes = utf8.encode(wire);
    final parsed = await decodeEventStream(
      Stream.fromIterable([
        for (var i = 0; i < bytes.length; i += 2)
          bytes.sublist(i, (i + 2).clamp(0, bytes.length)),
      ]),
    ).toList();
    expect(parsed, hasLength(1));
    expect(parsed.single.event.name, '차곡 테스트 쿠폰');
    expect(parsed.single.position, 3);
  });

  test('closing a stream before headers closes its own client without cancelling queue', () async {
    final client = PendingClient();
    final api = ParkingApi(
      baseUrl: 'http://test',
      eventStreamClientFactory: () => client,
    )..token = 'member-token';
    addTearDown(api.close);
    final subscription = api.watchEventStatus().listen((_) {});
    await Future<void>.delayed(Duration.zero);
    expect(client.request?.headers['Authorization'], 'Bearer member-token');
    await subscription.cancel();
    expect(client.closed, isTrue);
    client.response.complete(
      http.StreamedResponse(
        const Stream.empty(),
        200,
        headers: {'content-type': 'text/event-stream'},
      ),
    );
    await Future<void>.delayed(Duration.zero);
  });

  test('SSE 401 from an earlier login does not log out a new login', () async {
    final client = PendingClient();
    var unauthorized = 0;
    final api =
        ParkingApi(
            baseUrl: 'http://test',
            eventStreamClientFactory: () => client,
          )
          ..token = 'old-token'
          ..onUnauthorized = () => unauthorized++;
    addTearDown(api.close);
    final failure = expectLater(
      api.watchEventStatus(),
      emitsError(isA<ApiException>()),
    );
    await Future<void>.delayed(Duration.zero);
    api.token = 'new-token';
    client.response.complete(http.StreamedResponse(const Stream.empty(), 401));
    await failure;
    expect(unauthorized, 0);
    expect(api.token, 'new-token');
  });

  test(
    'stale GET and join responses cannot overwrite a newer SSE issuance',
    () async {
      final api = FakeEventApi()..statusGate = Completer<EventQueueSnapshot>();
      final controller = EventQueueController(api)..start();
      api.emit(snapshot(status: 'WAITING', revision: 4, position: 2));
      api.statusGate!.complete(
        snapshot(status: 'WAITING', revision: 3, position: 8),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.snapshot?.position, 2);
      api.joinGate = Completer<EventQueueSnapshot>();
      final join = controller.join();
      final duplicate = controller.join();
      api.emit(snapshot(status: 'ISSUED', revision: 6, eventStatus: 'ENDED'));
      api.joinGate!.complete(snapshot(status: 'WAITING', revision: 5));
      await Future.wait([join, duplicate]);
      expect(api.joins, 1);
      expect(controller.snapshot?.issued, isTrue);
      controller.pause();
      controller.dispose();
      expect(api.cancels, 0);
      await api.updates.close();
    },
  );

  test(
    'late initial SSE cannot restore a previous event round after a newer GET',
    () async {
      final api = FakeEventApi()
        ..current = snapshot(eventId: 'round-2', revision: 10);
      final controller = EventQueueController(api)..start();
      await Future<void>.delayed(Duration.zero);
      api.emit(snapshot(eventId: 'round-1', status: 'ISSUED', revision: 9));
      expect(controller.snapshot?.event.id, 'round-2');
      controller.dispose();
      await api.updates.close();
    },
  );

  testWidgets(
    'disconnect recovers latest state and lifecycle pause never cancels',
    (tester) async {
      final api = FakeEventApi();
      final controller = EventQueueController(api)..start();
      await tester.pump();
      api.updates.addError(const ApiException('연결 끊김'));
      await tester.pump();
      api.current = snapshot(status: 'WAITING', revision: 3, position: 1);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      api.emit(api.current);
      expect(api.subscriptions, 2);
      expect(controller.snapshot?.position, 1);
      controller.pause();
      api.current = snapshot(
        status: 'ISSUED',
        revision: 4,
        eventStatus: 'ENDED',
      );
      controller.start();
      await tester.pump();
      expect(controller.snapshot?.issued, isTrue);
      expect(api.cancels, 0);
      controller.dispose();
      await api.updates.close();
    },
  );

  testWidgets(
    'notification → detail → join → loading update → cancel → rejoin → issued',
    (tester) async {
      // 로딩 애니메이션의 종료를 기다리지 않고 일정 프레임만 진행합니다.
      Future<void> pumpUi() async {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = FakeEventApi();

      await tester.pumpWidget(
        MaterialApp(
          theme: chagokTheme(),
          home: Scaffold(
            body: EventNotificationsScreen(
              api: api,
              active: true,
              onBack: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const ValueKey('event-notification-card')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.joins, 0, reason: '카드 클릭이나 상세 진입만으로 신청하지 않음');
      await tester.tap(find.byKey(const ValueKey('event-join')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('쿠폰 발급을 기다리고 있어요'), findsOneWidget);
      expect(find.text('3번째'), findsNothing);
      api.emit(snapshot(status: 'WAITING', revision: 3, position: 2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('쿠폰 발급을 기다리고 있어요'), findsOneWidget);
      expect(find.text('2번째'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('event-cancel')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.widgetWithText(TextButton, '대기 취소'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.cancels, 1);
      expect(find.text('대기가 취소되었어요'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      // 다시 신청하면 로딩이 표시됩니다.
      await tester.tap(find.byKey(const ValueKey('event-join')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.joins, 2);
      api.emit(snapshot(status: 'ISSUED', revision: 8, eventStatus: 'ENDED'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('쿠폰이 발급되었어요!'), findsOneWidget);
      expect(find.text('TEST-round-1-9'), findsOneWidget);
      expect(find.byKey(const ValueKey('event-cancel')), findsNothing);
      expect(find.text('준비한 쿠폰이 모두 소진되었어요'), findsNothing);

      // 화면을 닫는 동작은 추가 취소 요청을 보내지 않습니다.
      await tester.tap(find.byTooltip('뒤로'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(api.cancels, 1, reason: '페이지를 닫아도 취소 요청을 보내지 않음');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await api.updates.close();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sold out has no join action; new event round becomes available via SSE',
    (tester) async {
      final api = FakeEventApi()
        ..current = snapshot(status: 'SOLD_OUT', eventStatus: 'ENDED');
      await tester.pumpWidget(
        MaterialApp(
          theme: chagokTheme(),
          home: EventParticipationPage(api: api),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('event-join')), findsNothing);
      expect(find.text('준비한 쿠폰이 모두 소진되었어요'), findsOneWidget);
      api.emit(snapshot(eventId: 'round-2', revision: 2));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('event-join')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(api.cancels, 0);
      await api.updates.close();
    },
  );
}
