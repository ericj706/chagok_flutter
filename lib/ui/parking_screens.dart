import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/parking_api.dart';
import 'design.dart';
import 'parking_map.dart';
import 'payment_screens.dart';

class MapScreen extends StatelessWidget {
  const MapScreen({
    super.key,
    required this.branches,
    required this.parking,
    required this.branchId,
    required this.floorId,
    required this.seatId,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onBranchChanged,
    required this.onFloorChanged,
    required this.onSeatChanged,
    required this.onChat,
    required this.onMembership,
  });
  final List<BranchInfo> branches;
  final BranchParking? parking;
  final int? branchId;
  final int? floorId;
  final int? seatId;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;
  final ValueChanged<int> onBranchChanged;
  final ValueChanged<int> onFloorChanged;
  final ValueChanged<int> onSeatChanged;
  final VoidCallback onChat;
  final VoidCallback onMembership;

  @override
  Widget build(BuildContext context) {
    final floor = parking?.floors
        .where((f) => f.floor.id == floorId)
        .firstOrNull;
    final location = seatId == null ? null : parking?.locate(seatId!);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('주차 지도', style: TextStyle(fontSize: 23)),
              ),
              if (branches.isNotEmpty)
                DropdownButton<int>(
                  value: branchId,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final branch in branches)
                      DropdownMenuItem(
                        value: branch.id,
                        child: Text(
                          branch.name,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                  onChanged: loading
                      ? null
                      : (id) {
                          if (id != null) onBranchChanged(id);
                        },
                ),
              IconButton(
                tooltip: '주차 현황 새로고침',
                onPressed: loading ? null : onRefresh,
                icon: const Icon(Icons.refresh, size: 20),
              ),
            ],
          ),
          FilledButton.icon(
            onPressed: onChat,
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
            label: const Text('차곡 주차 도우미'),
          ),
          if (loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (error != null) ...[
            Text(
              error!,
              style: const TextStyle(fontSize: 12, color: ChagokColors.red),
            ),
            TextButton(onPressed: onRefresh, child: const Text('다시 불러오기')),
          ],
          if (!loading && error == null && parking == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Text('조회할 주차장이 없습니다.'),
            ),
          if (parking != null) ...[
            const SizedBox(height: 12),
            Text(
              parking!.branch.operating
                  ? '지점 전체 빈자리 ${parking!.remainingSeats}면'
                  : '운영이 중지된 지점입니다.',
              key: const ValueKey('branch-remaining'),
              style: const TextStyle(fontSize: 13, color: ChagokColors.green),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final item in parking!.floors)
                  ChoiceChip(
                    key: ValueKey('floor-${item.floor.name}'),
                    label: Text(
                      '${item.floor.name} · ${item.emptyCount}면${item.floor.active ? '' : ' · 중지'}',
                    ),
                    selected: item.floor.id == floorId,
                    onSelected: (_) => onFloorChanged(item.floor.id),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (floor == null) const Text('등록된 층이 없습니다.'),
            if (floor != null) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final zone in floor.zones)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: ChagokColors.soft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${zone.zone.name}구역 · ${zone.emptyCount} / ${zone.seats.length}면',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              ParkingMap(
                zones: floor.zones,
                floor: floor.floor.name,
                selectedSeatId: seatId,
                onSelect: onSeatChanged,
              ),
            ],
            if (location != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: ChagokColors.ink,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '선택한 주차면',
                      style: TextStyle(fontSize: 10, color: Colors.white70),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${location.floor.floor.name} · ${location.seat.number}',
                      style: const TextStyle(fontSize: 23, color: Colors.white),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      '${location.seat.typeLabel} · ${location.zone.available ? location.seat.statusLabel : '운영 중지'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      '주차면 선택으로 자리가 예약되지는 않습니다.',
                      style: TextStyle(fontSize: 10, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: onMembership,
              icon: const Icon(Icons.workspace_premium_outlined, size: 16),
              label: const Text('내 멤버십 확인'),
            ),
          ],
        ],
      ),
    );
  }
}

class MembershipScreen extends StatelessWidget {
  const MembershipScreen({
    super.key,
    required this.member,
    required this.plate,
    required this.parking,
    required this.onBack,
    required this.api,
  });
  final MemberProfile member;
  final String plate;
  final BranchParking? parking;
  final VoidCallback onBack;
  final ParkingApi api; // 주차 정산 카드용

  @override
  Widget build(BuildContext context) => Column(
    children: [
      PageHeader(title: '등급 전용 구역', onBack: onBack),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            ParkingPayCard(api: api),
            const SizedBox(height: 20),
            VipCard(member: member, plate: plate),
            const SizedBox(height: 24),
            const Text('현재 지점의 주차면 유형', style: TextStyle(fontSize: 14)),
            const SizedBox(height: 12),
            if (parking == null) const Text('주차 현황을 불러온 후 확인할 수 있습니다.'),
            if (parking != null)
              for (final floor in parking!.floors)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    '${floor.floor.name} · ${floor.floor.type == 'VIP_ONLY' ? 'VIP 전용층' : '일반층'} · 빈자리 ${floor.emptyCount}면',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            const SizedBox(height: 20),
            const Text(
              '전용 주차면 이용 조건과 주차 혜택은 현장 안내를 확인해주세요.',
              style: TextStyle(
                fontSize: 11,
                color: ChagokColors.muted,
                height: 1.7,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class VipCard extends StatelessWidget {
  const VipCard({super.key, required this.member, required this.plate});
  final MemberProfile member;
  final String plate;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: ChagokColors.ink,
      borderRadius: BorderRadius.circular(15),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'MEMBERSHIP',
          style: TextStyle(
            fontSize: 9,
            letterSpacing: 2.3,
            color: ChagokColors.gold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          member.gradeLabel,
          style: const TextStyle(fontSize: 35, color: ChagokColors.paper),
        ),
        const SizedBox(height: 16),
        Text(
          '${member.name}님',
          style: const TextStyle(fontSize: 12, color: ChagokColors.paper),
        ),
        const SizedBox(height: 7),
        Text(
          plate,
          style: const TextStyle(fontSize: 12, color: ChagokColors.paper),
        ),
      ],
    ),
  );
}

class MovementScreen extends StatelessWidget {
  const MovementScreen({super.key, required this.onBack, this.pushStatus});
  final VoidCallback onBack;
  final Widget? pushStatus;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      PageHeader(title: '알림', onBack: onBack),
      Expanded(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (pushStatus != null) ...[
                  pushStatus!,
                  const SizedBox(height: 24),
                ],
                const Icon(
                  Icons.notifications_none_rounded,
                  size: 48,
                  color: ChagokColors.gold,
                ),
                const SizedBox(height: 18),
                const Text('주차 알림은 준비 중입니다.'),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
