import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/event_models.dart';
import '../data/parking_api.dart' show ApiException;

class EventQueueController extends ChangeNotifier {
  EventQueueController(this.api);
  final EventApi api;
  EventQueueSnapshot? snapshot;
  bool loading = true, busy = false, connected = false;
  String? error;
  bool _disposed = false, _active = false, _fetching = false;
  int _generation = 0, _activity = 0, _updates = 0, _retry = 0;
  StreamSubscription<EventQueueSnapshot>? _subscription;
  Timer? _reconnect, _fallback;

  void start() {
    if (_disposed || _active) return;
    _active = true;
    _activity++;
    unawaited(refresh());
    _connect();
    _fallback = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!connected && !busy) unawaited(refresh());
    });
  }

  // 화면 이탈/앱 종료는 연결만 닫습니다. 신청 취소는 cancel()에서만 실행합니다.
  void pause() {
    _active = false;
    _activity++;
    _generation++;
    _reconnect?.cancel();
    _fallback?.cancel();
    unawaited(_subscription?.cancel());
    _subscription = null;
    connected = false;
  }

  void _connect() {
    if (!_active || _disposed) return;
    final generation = ++_generation;
    final updates = _updates;
    var first = true;
    _subscription = api.watchEventStatus().listen(
      (next) {
        if (_disposed || !_active || generation != _generation) return;
        connected = true;
        _retry = 0;
        _apply(next, allowReset: first && updates == _updates);
        first = false;
      },
      onError: (Object failure) {
        if (failure is ApiException && failure.status == 429) _retry = 3;
        _lost(generation);
      },
      onDone: () => _lost(generation),
      cancelOnError: true,
    );
  }

  void _lost(int generation) {
    if (_disposed || !_active || generation != _generation) return;
    // onError 뒤 onDone이 와도 재연결은 하나만 예약합니다.
    _generation++;
    connected = false;
    _notify();
    final seconds = [2, 4, 8, 16, 20][_retry.clamp(0, 4)];
    _retry++;
    _reconnect?.cancel();
    _reconnect = Timer(Duration(seconds: seconds), _connect);
    unawaited(refresh());
  }

  Future<void> refresh() async {
    if (_disposed || !_active || _fetching) return;
    _fetching = true;
    final updates = _updates;
    final activity = _activity;
    try {
      final next = await api.getEventStatus();
      if (!_disposed &&
          _active &&
          activity == _activity &&
          updates == _updates) {
        _apply(next, allowReset: true);
      }
    } catch (failure) {
      if (!_disposed &&
          _active &&
          activity == _activity &&
          updates == _updates) {
        error = failure.toString();
      }
    } finally {
      _fetching = false;
      if (!_disposed) {
        loading = false;
        _notify();
      }
    }
  }

  void _apply(EventQueueSnapshot next, {bool allowReset = false}) {
    final current = snapshot;
    if (current != null) {
      if (current.event.id == next.event.id &&
          next.revision < current.revision) {
        return;
      }
      if (!allowReset &&
          current.event.id != next.event.id &&
          (next.event.startedAt == null ||
              (current.event.startedAt != null &&
                  next.event.startedAt!.isBefore(current.event.startedAt!)))) {
        return;
      }
    }
    snapshot = next;
    _updates++;
    error = null;
    loading = false;
    _notify();
  }

  Future<void> join() => _mutate(api.joinEventQueue);
  Future<void> cancel() => _mutate(api.cancelEventQueue);

  Future<void> _mutate(Future<EventQueueSnapshot> Function() action) async {
    if (_disposed || busy) return;
    busy = true;
    error = null;
    _notify();
    try {
      final next = await action();
      if (!_disposed) _apply(next);
    } catch (failure) {
      // 경합으로 이미 발급되었거나 품절된 경우에도 최신 결과를 확인합니다.
      if (!_disposed) {
        await refresh();
        if (!_disposed) error = failure.toString();
      }
    } finally {
      if (!_disposed) {
        busy = false;
        _notify();
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    super.dispose();
  }
}
