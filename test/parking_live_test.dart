import 'dart:async';
import 'dart:convert';

import 'package:chagok_app/data/parking_api.dart';
import 'package:chagok_app/data/parking_stream.dart';
import 'package:chagok_app/state/parking_live_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class StreamClient extends http.BaseClient {
  final bytes = StreamController<List<int>>();
  http.BaseRequest? request;
  bool closed = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    this.request = request;
    return http.StreamedResponse(
      bytes.stream,
      200,
      headers: {'content-type': 'text/event-stream'},
    );
  }

  @override
  void close() {
    closed = true;
    unawaited(bytes.close());
  }
}

void main() {
  test('SSE 청크와 CRLF를 복원하고 연결 신호·변경 신호만 처리한다', () async {
    final bytes = utf8.encode(
      ': ping\r\n\r\nevent: connect\r\ndata: {"branchId":1}\r\n\r\n'
      'event: notification\ndata: {"message":"다른 용도"}\n\n'
      'event: parking-changed\ndata: {"branchId":2}\n\n',
    );
    final signals = await decodeParkingStream(
      Stream.fromIterable([
        for (var i = 0; i < bytes.length; i += 3)
          bytes.sublist(i, (i + 3).clamp(0, bytes.length)),
      ]),
    ).toList();
    expect(signals.map((s) => s.branchId), [1, 2]);
  });

  test('회원 JWT와 지점 ID를 전달하고 해제 시 전용 HTTP 연결을 닫는다', () async {
    final client = StreamClient();
    final api = ParkingApi(
      baseUrl: 'http://test:8080',
      client: MockClient((_) async => http.Response('', 204)),
      parkingStreamClientFactory: () => client,
    )..token = 'member-token';
    final signals = <ParkingSignal>[];
    final subscription = api.watchParking(2).listen(signals.add);
    await Future<void>.delayed(Duration.zero);
    expect(client.request!.url.path, '/api/parking/stream');
    expect(client.request!.url.queryParameters, {'branchId': '2'});
    expect(client.request!.headers['Authorization'], 'Bearer member-token');
    client.bytes.add(utf8.encode('event: connect\ndata: {"branchId":2}\n\n'));
    await Future<void>.delayed(Duration.zero);
    expect(signals.single.branchId, 2);
    await subscription.cancel().timeout(const Duration(seconds: 2));
    expect(client.closed, isTrue);
    api.close();
  });

  test('이전 로그인 연결의 늦은 401이 새 로그인 세션을 지우지 않는다', () async {
    final gate = Completer<http.Response>();
    var unauthorized = 0;
    final api =
        ParkingApi(
            baseUrl: 'http://test:8080',
            client: MockClient((_) async => http.Response('', 204)),
            parkingStreamClientFactory: () => MockClient((_) => gate.future),
          )
          ..token = 'old-token'
          ..onUnauthorized = () => unauthorized++;
    final failures = <Object>[];
    final subscription = api
        .watchParking(1)
        .listen((_) {}, onError: failures.add);
    await Future<void>.delayed(Duration.zero);
    api.token = 'new-token';
    gate.complete(http.Response('', 401));
    await Future<void>.delayed(Duration.zero);
    expect(failures.single, isA<ApiException>());
    expect(unauthorized, 0);
    expect(api.token, 'new-token');
    await subscription.cancel();
    api.close();
  });

  testWidgets('지점 전환 시 이전 신호를 무시하고 연속 신호를 한 번의 조회로 묶는다', (tester) async {
    final sources = <int, StreamController<ParkingSignal>>{
      1: StreamController.broadcast(sync: true),
      2: StreamController.broadcast(sync: true),
    };
    final refreshed = <int>[];
    final controller = ParkingLiveController(
      watch: (id) => sources[id]!.stream,
      onRefresh: refreshed.add,
    );
    controller.selectBranch(1);
    sources[1]!.add(const ParkingSignal(1));
    controller.selectBranch(2);
    sources[1]!.add(const ParkingSignal(1));
    sources[2]!.add(const ParkingSignal(1));
    for (var i = 0; i < 100; i++) {
      sources[2]!.add(const ParkingSignal(2));
    }
    await tester.pump(const Duration(milliseconds: 300));
    expect(refreshed, [2]);
    controller.dispose();
    for (final source in sources.values) {
      await source.close();
    }
  });

  testWidgets('재연결·앱 복귀에 최신 상태를 조회하고 백그라운드에서는 구독을 중단한다', (tester) async {
    final sources = <StreamController<ParkingSignal>>[];
    final refreshed = <int>[];
    final controller = ParkingLiveController(
      watch: (_) {
        final source = StreamController<ParkingSignal>.broadcast(sync: true);
        sources.add(source);
        return source.stream;
      },
      onRefresh: refreshed.add,
    );
    controller.selectBranch(1);
    sources.last.add(const ParkingSignal(1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(refreshed, [1]);
    await sources.last.close();
    await tester.pump(const Duration(seconds: 1));
    expect(sources.length, 2);
    sources.last.add(const ParkingSignal(1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(refreshed, [1, 1]);
    controller.pause();
    sources.last.add(const ParkingSignal(1));
    await tester.pump(const Duration(seconds: 20));
    expect(refreshed.length, 2);
    controller.resume();
    await tester.pump(const Duration(milliseconds: 300));
    expect(sources.length, 3);
    expect(refreshed, [1, 1, 1]);
    controller.dispose();
    for (final source in sources) {
      await source.close();
    }
  });

  testWidgets('권한 거절은 재연결과 대체 조회를 반복하지 않는다', (tester) async {
    var connections = 0;
    final refreshed = <int>[];
    final controller = ParkingLiveController(
      watch: (_) {
        connections++;
        return Stream.error(const ApiException('forbidden', status: 403));
      },
      onRefresh: refreshed.add,
    );
    controller.selectBranch(1);
    await tester.pump();
    await tester.pump(const Duration(seconds: 60));
    expect(connections, 1);
    expect(refreshed, isEmpty);
    controller.dispose();
  });
}
