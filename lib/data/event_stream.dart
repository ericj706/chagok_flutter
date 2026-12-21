import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'event_models.dart';
import 'parking_api.dart' show ApiException;

// 줄바꿈/UTF-8 문자가 여러 네트워크 청크에 걸쳐 와도 하나의 SSE로 읽습니다.
Stream<EventQueueSnapshot> decodeEventStream(Stream<List<int>> bytes) async* {
  var event = '';
  final data = <String>[];
  await for (final line
      in bytes.transform(utf8.decoder).transform(const LineSplitter())) {
    if (line.isEmpty) {
      if (event == 'queue-status' && data.isNotEmpty) {
        yield EventQueueSnapshot.fromJson(
          jsonDecode(data.join('\n')) as EventJson,
        );
      }
      event = '';
      data.clear();
    } else if (line.startsWith('event:')) {
      event = line.substring(6).trimLeft();
    } else if (line.startsWith('data:')) {
      final value = line.substring(5);
      data.add(value.startsWith(' ') ? value.substring(1) : value);
    }
    // id, retry, 주석 heartbeat는 상태 데이터가 아닙니다.
  }
}

Stream<EventQueueSnapshot> openEventStream({
  required Uri uri,
  required String token,
  required void Function() onUnauthorized,
  http.Client Function()? clientFactory,
}) {
  late final StreamController<EventQueueSnapshot> output;
  http.Client? client;
  StreamSubscription<EventQueueSnapshot>? subscription;
  var cancelled = false;

  void fail(Object error) {
    if (cancelled || output.isClosed) return;
    final message = error is ApiException
        ? error
        : const ApiException('실시간 연결을 다시 시도하고 있습니다.');
    output.addError(message);
    unawaited(output.close());
    client?.close();
  }

  Future<void> connect() async {
    try {
      client = (clientFactory ?? http.Client.new)();
      final request = http.Request('GET', uri)
        ..headers['Accept'] = 'text/event-stream'
        ..headers['Authorization'] = 'Bearer $token';
      final response = await client!
          .send(request)
          .timeout(const Duration(seconds: 15));
      if (cancelled) return;
      if (response.statusCode != 200) {
        if (response.statusCode == 401) onUnauthorized();
        throw ApiException(
          response.statusCode == 401 ? '로그인이 필요합니다.' : '실시간 연결을 다시 시도하고 있습니다.',
          status: response.statusCode,
        );
      }
      if (!(response.headers['content-type'] ?? '').contains(
        'text/event-stream',
      )) {
        throw const ApiException('실시간 응답 형식을 확인할 수 없습니다.');
      }
      subscription =
          decodeEventStream(
            response.stream.timeout(const Duration(seconds: 40)),
          ).listen(
            (snapshot) {
              if (!cancelled) output.add(snapshot);
            },
            onError: fail,
            onDone: () {
              client?.close();
              if (!output.isClosed) unawaited(output.close());
            },
            cancelOnError: true,
          );
    } catch (error) {
      fail(error);
    }
  }

  output = StreamController<EventQueueSnapshot>(
    onListen: () => unawaited(connect()),
    onCancel: () {
      cancelled = true;
      // 헤더 응답을 기다리는 중에도 즉시 닫습니다. 일반 API용 client는 건드리지 않습니다.
      client?.close();
      return subscription?.cancel();
    },
  );
  return output.stream;
}
