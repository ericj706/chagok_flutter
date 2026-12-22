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
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: ChagokColors.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: ChagokColors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '구역별 주차면 보기',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: ChagokColors.ink,
          ),
        ),
        const SizedBox(height: 12),
        if (zones.isEmpty)
          const Text(
            '등록된 구역이 없습니다.',
            style: TextStyle(fontSize: 12, color: ChagokColors.muted),
          ),
        for (final zone in zones) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: ChagokColors.surfaceWarm,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: ChagokColors.lineSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${zone.zone.name}구역${zone.available ? '' : ' · 운영 중지'}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: ChagokColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                if (zone.seats.isEmpty)
                  const Text(
                    '등록된 주차면이 없습니다.',
                    style: TextStyle(fontSize: 11, color: ChagokColors.muted),
                  )
                else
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
              ],
            ),
          ),
        ],
        const Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            _Legend(ChagokColors.green, '빈자리 (주차 가능)'),
            _Legend(ChagokColors.occupied, '주차 중'),
            _Legend(Color(0xFFF1F3F6), '확인 중', borderColor: ChagokColors.muted2),
            _Legend(ChagokColors.inactive, '운영 중지'),
          ],
        ),
      ],
    ),
  );

  Widget _seat(SeatInfo seat, bool operating) {
    final active = operating && seat.active;
    final status = operating ? seat.statusLabel : '운영 중지';
    final isEmpty = active && seat.occupancy == 'EMPTY';
    final isOccupied = active && seat.occupancy == 'OCCUPIED';

    final Color bgColor;
    final Color fgColor;
    final Color subColor;
    final Color borderColor;

    if (!active) {
      bgColor = ChagokColors.inactive;
      fgColor = ChagokColors.ink2;
      subColor = ChagokColors.muted;
      borderColor = Colors.transparent;
    } else if (isEmpty) {
      bgColor = ChagokColors.green;
      fgColor = Colors.white;
      subColor = Colors.white.withValues(alpha: 0.85);
      borderColor = Colors.transparent;
    } else if (isOccupied) {
      bgColor = ChagokColors.occupied;
      fgColor = ChagokColors.ink;
      subColor = ChagokColors.ink2;
      borderColor = Colors.transparent;
    } else {
      bgColor = const Color(0xFFF1F3F6);
      fgColor = ChagokColors.ink2;
      subColor = ChagokColors.muted;
      borderColor = ChagokColors.muted2;
    }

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
              color: bgColor,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: selected ? ChagokColors.ink : borderColor,
                width: selected ? 2.5 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  seat.number,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: fgColor,
                  ),
                ),
                Text(
                  seat.typeLabel,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: subColor,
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
  const _Legend(this.color, this.label, {this.borderColor});
  final Color color;
  final String label;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
          border: borderColor != null ? Border.all(color: borderColor!) : null,
        ),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: const TextStyle(fontSize: 10, color: ChagokColors.muted),
      ),
    ],
  );
}
