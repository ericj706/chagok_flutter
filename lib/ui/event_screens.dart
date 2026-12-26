import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/event_models.dart';
import '../state/event_controller.dart';
import 'design.dart';

class EventNotificationsScreen extends StatefulWidget {
  const EventNotificationsScreen({
    super.key,
    required this.api,
    required this.active,
    required this.onBack,
    this.pushStatus,
  });
  final EventApi api;
  final bool active;
  final VoidCallback onBack;
  final Widget? pushStatus;

  @override
  State<EventNotificationsScreen> createState() =>
      _EventNotificationsScreenState();
}

class _EventNotificationsScreenState extends State<EventNotificationsScreen>
    with WidgetsBindingObserver {
  CouponEvent? _event;
  String? _error;
  Timer? _timer;
  bool _opening = false, _foreground = true;
  int _version = 0;

  bool get _enabled => widget.active && !_opening && _foreground;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restart();
  }

  @override
  void didUpdateWidget(covariant EventNotificationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active || widget.api != oldWidget.api) {
      _restart();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      _restart();
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _foreground = false;
      _restart();
    }
  }

  void _restart() {
    _timer?.cancel();
    final version = ++_version;
    if (_enabled) unawaited(_load(version));
  }

  Future<void> _load(int version) async {
    try {
      final event = await widget.api.getCouponEvent();
      if (!mounted || version != _version || !_enabled) return;
      setState(() {
        _event = event;
        _error = null;
      });
    } catch (failure) {
      if (!mounted || version != _version || !_enabled) return;
      setState(() => _error = failure.toString());
    }
    if (mounted && version == _version && _enabled) {
      _timer = Timer(const Duration(seconds: 5), () => _load(version));
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    _restart();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EventParticipationPage(api: widget.api),
      ),
    );
    if (!mounted) return;
    _opening = false;
    _restart();
  }

  @override
  void dispose() {
    _version++;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      PageHeader(title: '알림', onBack: widget.onBack),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () async {
            _restart();
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: [
              const Text(
                '차곡에서 전하는 소식',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 7),
              const Text(
                '이벤트를 확인하고 선착순 쿠폰에 참여해보세요.',
                style: TextStyle(fontSize: 12, color: ChagokColors.muted),
              ),
              const SizedBox(height: 24),
              if (widget.pushStatus case final pushStatus?) ...[
                pushStatus,
                const SizedBox(height: 20),
              ],
              if (_event case final event?)
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    key: const ValueKey('event-notification-card'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: _open,
                    child: Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: ChagokColors.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.confirmation_number_outlined,
                                color: ChagokColors.gold,
                                size: 28,
                              ),
                              const Spacer(),
                              _EventBadge(event: event),
                            ],
                          ),
                          const SizedBox(height: 22),
                          const Text(
                            'COUPON EVENT',
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 2,
                              color: ChagokColors.gold,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            event.name,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            event.isOpen
                                ? '선착순 ${event.totalQuantity}명 · 남은 쿠폰 ${event.remainingQuantity}장'
                                : event.status == 'READY'
                                ? '곧 시작될 이벤트를 확인해보세요.'
                                : '이벤트 결과와 내 발급 내역을 확인하세요.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: ChagokColors.muted,
                            ),
                          ),
                          const SizedBox(height: 24),
                          const Row(
                            children: [
                              Text(
                                '이벤트 보러 가기',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Spacer(),
                              Icon(Icons.arrow_forward_rounded, size: 19),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (_error == null && _enabled)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                _ErrorNotice(message: _error!),
                TextButton(onPressed: _restart, child: const Text('다시 불러오기')),
              ],
              const SizedBox(height: 20),
              const Text(
                '발급 후 7일간 사용 가능한 무료주차쿠폰입니다.',
                style: TextStyle(fontSize: 11, color: ChagokColors.muted),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class EventParticipationPage extends StatefulWidget {
  const EventParticipationPage({super.key, required this.api});
  final EventApi api;
  @override
  State<EventParticipationPage> createState() => _EventParticipationPageState();
}

class _EventParticipationPageState extends State<EventParticipationPage>
    with WidgetsBindingObserver {
  late final EventQueueController _controller;
  String? _soldOutDialogEventId;
  bool _soldOutDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = EventQueueController(widget.api)
      ..addListener(_showSoldOutDialog)
      ..start();
  }

  void _showSoldOutDialog() {
    final state = _controller.snapshot;
    if (!mounted || state == null || state.status != 'SOLD_OUT') return;

    final eventId =
        state.event.id ??
        state.event.startedAt?.toIso8601String() ??
        state.event.name;
    if (_soldOutDialogOpen || _soldOutDialogEventId == eventId) return;
    _soldOutDialogOpen = true;
    _soldOutDialogEventId = eventId;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _soldOutDialogOpen = false;
        return;
      }
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          content: const Text('선착순 마감되어 쿠폰 사용이 불가합니다.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('확인'),
            ),
          ],
        ),
      );
      if (mounted) _soldOutDialogOpen = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _controller.start();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _controller.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('대기를 취소할까요?'),
        content: const Text('다시 신청하면 대기열의 마지막 순번으로 접수됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('계속 기다리기'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('대기 취소'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _controller.cancel();
  }

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('쿠폰 번호를 복사했습니다.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final state = _controller.snapshot;
          return Column(
            children: [
              PageHeader(
                title: '쿠폰 이벤트',
                onBack: () => Navigator.pop(context),
                trailing: IconButton(
                  tooltip: '새로고침',
                  onPressed: _controller.refresh,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _controller.refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 32),
                    children: [
                      if (_controller.loading && state == null)
                        const Padding(
                          padding: EdgeInsets.all(60),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      if (state != null) ...[
                        Row(
                          children: [
                            const Text(
                              'CHAGOK · EVENT',
                              style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 2,
                                color: ChagokColors.gold,
                              ),
                            ),
                            const Spacer(),
                            _EventBadge(event: state.event),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          state.event.name,
                          style: const TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 9),
                        const Text(
                          '신청 순서대로 한 분께 한 장씩 발급해드려요.',
                          style: TextStyle(
                            color: ChagokColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 25),
                        _statusCard(state),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: ChagokColors.soft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              _EventStat(
                                label: '전체 쿠폰',
                                value: '${state.event.totalQuantity}장',
                              ),
                              _EventStat(
                                label: '남은 쿠폰',
                                value: '${state.event.remainingQuantity}장',
                              ),
                              _EventStat(
                                label: '현재 대기',
                                value: '${state.event.waitingCount}명',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Icon(
                              _controller.connected
                                  ? Icons.wifi_rounded
                                  : Icons.sync_rounded,
                              size: 14,
                              color: ChagokColors.muted,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _controller.connected
                                    ? '실시간으로 상태를 확인하고 있어요.'
                                    : '실시간 연결 복구 중 · 상태를 주기적으로 확인해요.',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: ChagokColors.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 25),
                        const Text(
                          '참여 안내',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 9),
                        const Text(
                          '• 화면을 닫아도 접수한 신청은 유지됩니다.\n• 대기 취소 후 재신청하면 마지막 순번으로 접수됩니다.\n• 수량이 소진되면 자동으로 이벤트가 종료됩니다.\n• 정산 화면에서 쿠폰 1장으로 남은 요금을 전액 할인받으세요.\n• 발급된 쿠폰은 내 쿠폰함에 보관됩니다. 서버 재시작 시 미발급 대기는 초기화됩니다.',
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.9,
                            color: ChagokColors.muted,
                          ),
                        ),
                      ],
                      if (_controller.error case final error?) ...[
                        const SizedBox(height: 18),
                        _ErrorNotice(message: error),
                        TextButton(
                          onPressed: _controller.refresh,
                          child: const Text('상태 다시 확인'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _statusCard(EventQueueSnapshot state) {
    final busy = _controller.busy;
    // 내 발급 성공은 이벤트 전체의 종료 여부보다 먼저 표시합니다.
    if (state.issued) {
      return _ResultPanel(
        icon: Icons.check_circle_outline_rounded,
        color: ChagokColors.green,
        title: '쿠폰이 발급되었어요!',
        description: '내 쿠폰함에 보관되었습니다. 발급 후 7일 안에 정산 화면에서 사용하세요.',
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              color: Colors.white,
              child: SelectableText(
                state.couponCode ?? '발급 번호 확인 중',
                key: const ValueKey('event-coupon-code'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.7,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: state.couponCode == null
                  ? null
                  : () => _copy(state.couponCode!),
              child: const Text('쿠폰 번호 복사'),
            ),
          ],
        ),
      );
    }
    if (state.waiting) {
      return _ResultPanel(
        icon: Icons.hourglass_top_rounded,
        color: ChagokColors.gold,
        title: '쿠폰 발급을 기다리고 있어요',
        description: '대기열에서 처리 중입니다. 잠시만 기다려 주세요.',
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: const LinearProgressIndicator(
                minHeight: 8,
                backgroundColor: ChagokColors.line,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              '발급 가능 여부를 확인하고 있습니다.',
              style: TextStyle(fontSize: 12, color: ChagokColors.muted),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              key: const ValueKey('event-cancel'),
              onPressed: busy ? null : _cancel,
              child: Text(busy ? '처리 중…' : '대기 취소'),
            ),
          ],
        ),
      );
    }
    if (state.canJoin) {
      return _ResultPanel(
        icon: Icons.confirmation_number_outlined,
        color: ChagokColors.gold,
        title: state.status == 'CANCELLED' ? '대기가 취소되었어요' : '선착순 쿠폰을 신청해보세요',
        description: state.status == 'CANCELLED'
            ? '다시 신청하면 새로운 순번으로 접수됩니다.'
            : '버튼을 누르면 대기열에 접수됩니다.',
        child: FilledButton(
          key: const ValueKey('event-join'),
          onPressed: busy ? null : _controller.join,
          child: Text(
            busy
                ? '접수 중…'
                : state.status == 'CANCELLED'
                ? '다시 신청하기'
                : '쿠폰 신청하기',
          ),
        ),
      );
    }
    final ready = state.event.status == 'READY';
    final soldOut =
        state.status == 'SOLD_OUT' || state.event.endReason == 'SOLD_OUT';
    return _ResultPanel(
      icon: ready ? Icons.schedule_rounded : Icons.event_busy_outlined,
      color: ChagokColors.muted,
      title: ready
          ? '이벤트 시작을 기다려주세요'
          : soldOut
          ? '준비한 쿠폰이 모두 소진되었어요'
          : '이벤트가 종료되었어요',
      description: ready
          ? '관리자가 이벤트를 시작하면 신청할 수 있어요.'
          : '새로운 이벤트가 열리면 다시 참여해주세요.',
    );
  }
}

class _EventBadge extends StatelessWidget {
  const _EventBadge({required this.event});
  final CouponEvent event;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: event.isOpen ? ChagokColors.greenLight : ChagokColors.soft,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      event.statusLabel,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        color: event.isOpen ? ChagokColors.green : ChagokColors.muted,
      ),
    ),
  );
}

class _EventStat extends StatelessWidget {
  const _EventStat({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: ChagokColors.muted),
        ),
        const SizedBox(height: 7),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({
    required this.icon,
    required this.color,
    required this.title,
    required this.description,
    this.child,
  });
  final IconData icon;
  final Color color;
  final String title, description;
  final Widget? child;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .07),
      border: Border.all(color: color.withValues(alpha: .25)),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      children: [
        Icon(icon, size: 36, color: color),
        const SizedBox(height: 15),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 9),
        Text(
          description,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 11,
            height: 1.6,
            color: ChagokColors.muted,
          ),
        ),
        if (child != null) ...[const SizedBox(height: 22), child!],
      ],
    ),
  );
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: ChagokColors.redLight,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      message,
      style: const TextStyle(
        fontSize: 12,
        height: 1.6,
        color: ChagokColors.red,
      ),
    ),
  );
}
