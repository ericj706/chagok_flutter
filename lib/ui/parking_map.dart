import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'design.dart';

class ParkingMap extends StatelessWidget {
  const ParkingMap({
    super.key,
    required this.zones,
    required this.floor,
    required this.selectedSeatId,
    required this.onSelect,
  });
  final List<ZoneParking> zones;
  final String floor;
  final int? selectedSeatId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: ChagokColors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('구역별 주차면 보기', style: TextStyle(fontSize: 12)),
        const SizedBox(height: 14),
        if (zones.isEmpty) const Text('등록된 구역이 없습니다.'),
        for (final zone in zones) ...[
          Text(
            '${zone.zone.name}구역${zone.available ? '' : ' · 운영 중지'}',
            style: const TextStyle(fontSize: 11, color: ChagokColors.muted),
          ),
          const SizedBox(height: 8),
          if (zone.seats.isEmpty)
            const Text(
              '등록된 주차면이 없습니다.',
              style: TextStyle(fontSize: 11, color: ChagokColors.muted),
            ),
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final seat in zone.seats)
                  SizedBox(
                    width: (constraints.maxWidth - 18) / 4,
                    child: _seat(seat, zone.available),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        const Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            _Legend(ChagokColors.green, '빈자리'),
            _Legend(ChagokColors.line, '주차 중'),
            _Legend(ChagokColors.goldLight, '확인 중'),
            _Legend(ChagokColors.soft, '운영 중지'),
          ],
        ),
      ],
    ),
  );

  Widget _seat(SeatInfo seat, bool operating) {
    final status = operating ? seat.statusLabel : '운영 중지';
    final color = !operating || !seat.active
        ? ChagokColors.soft
        : switch (seat.occupancy) {
            'EMPTY' => ChagokColors.greenLight,
            'OCCUPIED' => ChagokColors.line,
            _ => ChagokColors.goldLight,
          };
    final selected = selectedSeatId == seat.id;
    final label = '$floor · ${seat.number} · ${seat.typeLabel} · $status';
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      child: Tooltip(
        message: label,
        child: InkWell(
          key: ValueKey('seat-${seat.id}'),
          onTap: () => onSelect(seat.id),
          borderRadius: BorderRadius.circular(5),
          child: Container(
            height: 49,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: selected ? ChagokColors.red : ChagokColors.line,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  seat.number,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  seat.typeLabel,
                  style: const TextStyle(
                    fontSize: 8,
                    color: ChagokColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 7, height: 7, color: color),
      const SizedBox(width: 4),
      Text(
        label,
        style: const TextStyle(fontSize: 9, color: ChagokColors.muted),
      ),
    ],
  );
}
