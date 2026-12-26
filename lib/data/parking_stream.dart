import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'parking_api.dart' show ApiException;

class ParkingSignal {
  const ParkingSignal(this.branchId);
  final int branchId;
}

// connect도 재조회 신호로 취급해 초기 조회와 연결 사이, 재연결 중의 변경을 복구합니다.
Stream<ParkingSignal> decodeParkingStream(Stream<List<int>> bytes) {
  var event = '';
  final data = <String>[];
  // Transformer는 취소를 바이트 스트림에 즉시 전달합니다.
  return bytes
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .transform(
        StreamTransformer<String, ParkingSignal>.fromHandlers(
          handleData: (line, sink) {
            if (line.isEmpty) {
              if ((event == 'connect' || event == 'parking-changed') &&
                  data.isNotEmpty) {
                final json =
                    jsonDecode(data.join('\n')) as Map<String, dynamic>;
                sink.add(ParkingSignal(json['branchId'] as int));
              }
              event = '';
              data.clear();
            } else if (line.startsWith('event:')) {
              event = line.substring(6).trimLeft();
            } else if (line.startsWith('data:')) {
              final value = line.substring(5);
              data.add(value.startsWith(' ') ? value.substring(1) : value);
            }
          },
        ),
      );
}

Stream<ParkingSignal> openParkingStream({
  required Uri uri,
  required String token,
  required void Function() onUnauthorized,
  http.Client Function()? clientFactory,
}) {
  late final StreamController<ParkingSignal> output;
  http.Client? client;
  StreamSubscription<ParkingSignal>? subscription;
  var cancelled = false;

  void fail(Object error) {
    if (cancelled || output.isClosed) return;
    output.addError(
      error is ApiException
          ? error
          : const ApiException('주차 현황 실시간 연결을 다시 시도합니다.'),
    );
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
          '주차 현황 실시간 연결을 사용할 수 없습니다.',
          status: response.statusCode,
        );
      }
      if (!(response.headers['content-type'] ?? '').contains(
        'text/event-stream',
      )) {
        throw const ApiException('주차 현황 실시간 응답 형식을 확인할 수 없습니다.');
      }
      subscription =
          decodeParkingStream(
            response.stream.timeout(const Duration(seconds: 40)),
          ).listen(
            (signal) {
              if (!cancelled) output.add(signal);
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

  output = StreamController<ParkingSignal>(
    onListen: () => unawaited(connect()),
    onCancel: () {
      cancelled = true;
      client?.close();
      return subscription?.cancel();
    },
  );
  return output.stream;
}
