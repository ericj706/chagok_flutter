typedef EventJson = Map<String, dynamic>;

class CouponEvent {
  const CouponEvent({
    required this.id,
    required this.name,
    required this.status,
    required this.totalQuantity,
    required this.issuedQuantity,
    required this.remainingQuantity,
    required this.waitingCount,
    required this.revision,
    this.endReason,
    this.startedAt,
  });

  factory CouponEvent.fromJson(EventJson json) => CouponEvent(
    id: json['eventId'] as String?,
    name: json['name'] as String,
    status: json['status'] as String,
    endReason: json['endReason'] as String?,
    totalQuantity: (json['totalQuantity'] as num).toInt(),
    issuedQuantity: (json['issuedQuantity'] as num).toInt(),
    remainingQuantity: (json['remainingQuantity'] as num).toInt(),
    waitingCount: (json['waitingCount'] as num).toInt(),
    revision: (json['revision'] as num).toInt(),
    startedAt: DateTime.tryParse(json['startedAt'] as String? ?? ''),
  );

  final String? id;
  final String name, status;
  final String? endReason;
  final int totalQuantity,
      issuedQuantity,
      remainingQuantity,
      waitingCount,
      revision;
  final DateTime? startedAt;
  bool get isOpen => status == 'OPEN';
  String get statusLabel => switch (status) {
    'OPEN' => '진행 중',
    'ENDED' => '종료',
    _ => '시작 전',
  };
}

class EventQueueSnapshot {
  const EventQueueSnapshot({
    required this.event,
    required this.status,
    required this.revision,
    this.position,
    this.aheadCount,
    this.ticketNumber,
    this.couponCode,
  });

  factory EventQueueSnapshot.fromJson(EventJson json) => EventQueueSnapshot(
    event: CouponEvent.fromJson(json['event'] as EventJson),
    status: json['status'] as String,
    revision: (json['revision'] as num).toInt(),
    position: (json['position'] as num?)?.toInt(),
    aheadCount: (json['aheadCount'] as num?)?.toInt(),
    ticketNumber: (json['ticketNumber'] as num?)?.toInt(),
    couponCode: json['couponCode'] as String?,
  );

  final CouponEvent event;
  final String status;
  final int revision;
  final int? position, aheadCount, ticketNumber;
  final String? couponCode;
  bool get waiting => status == 'WAITING';
  bool get issued => status == 'ISSUED';
  bool get canJoin =>
      event.isOpen && (status == 'NOT_JOINED' || status == 'CANCELLED');
}

abstract interface class EventApi {
  Future<CouponEvent> getCouponEvent();
  Future<EventQueueSnapshot> getEventStatus();
  Future<EventQueueSnapshot> joinEventQueue();
  Future<EventQueueSnapshot> cancelEventQueue();
  Stream<EventQueueSnapshot> watchEventStatus();
}
