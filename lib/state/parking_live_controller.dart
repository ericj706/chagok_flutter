import 'dart:async';

import '../data/parking_api.dart' show ApiException;
import '../data/parking_stream.dart';

/// 지점 전환·앱 복귀·재연결과 신호 합치기만 담당합니다. 실제 REST 조회는 화면에서 수행합니다.
class ParkingLiveController {
  ParkingLiveController({required this.watch, required this.onRefresh});

  final Stream<ParkingSignal> Function(int branchId) watch;
  final void Function(int branchId) onRefresh;
  StreamSubscription<ParkingSignal>? _subscription;
  Timer? _reconnect, _refresh, _fallback;
  int? _branchId;
  int _generation = 0, _retry = 0;
  bool _paused = false, _disposed = false, _connected = false, _blocked = false;

  void selectBranch(int branchId) {
    if (_disposed || _branchId == branchId) return;
    _stop();
    _branchId = branchId;
    _retry = 0;
    _blocked = false;
    if (!_paused) _start();
  }

  void pause() {
    if (_disposed || _paused) return;
    _paused = true;
    _stop();
  }

  void resume() {
    if (_disposed || !_paused) return;
    _paused = false;
    _retry = 0;
    if (_branchId != null) {
      _requestRefresh();
      _start();
    }
  }

  void _start() {
    _connect();
    // SSE가 막힌 환경에서도 연결 장애 중에는 최소한의 주기로 현재 현황을 확인합니다.
    _fallback = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!_connected && !_blocked) _requestRefresh();
    });
  }

  void _connect() {
    final branch = _branchId;
    if (_disposed || _paused || _blocked || branch == null) return;
    final generation = ++_generation;
    _subscription = watch(branch).listen(
      (signal) {
        if (generation != _generation || _disposed || _paused) return;
        if (signal.branchId != _branchId) return;
        _connected = true;
        _retry = 0;
        _requestRefresh();
      },
      onError: (Object error) => _lost(generation, error),
      onDone: () => _lost(generation, null),
      cancelOnError: true,
    );
  }

  void _lost(int generation, Object? error) {
    if (generation != _generation || _disposed || _paused) return;
    _generation++;
    _connected = false;
    if (error is ApiException && (error.status == 401 || error.status == 403)) {
      _blocked = true;
      return;
    }
    final seconds = [1, 2, 4, 8, 16, 30][_retry.clamp(0, 5)];
    _retry++;
    _reconnect?.cancel();
    _reconnect = Timer(Duration(seconds: seconds), _connect);
  }

  void _requestRefresh() {
    if (_disposed || _paused || _refresh != null) return;
    final branch = _branchId;
    // 계속 신호가 와도 타이머를 뒤로 미루지 않아 갱신이 무기한 지연되지 않습니다.
    _refresh = Timer(const Duration(milliseconds: 250), () {
      _refresh = null;
      if (!_disposed && !_paused && branch == _branchId && branch != null) {
        onRefresh(branch);
      }
    });
  }

  void _stop() {
    _generation++;
    _connected = false;
    _reconnect?.cancel();
    _refresh?.cancel();
    _refresh = null;
    _fallback?.cancel();
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void dispose() {
    _disposed = true;
    _stop();
  }
}
