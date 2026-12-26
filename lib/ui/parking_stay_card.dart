import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'design.dart';

/// Uses the server's parking duration, including time covered by free parking.
class ParkingStayCard extends StatelessWidget {
  const ParkingStayCard({super.key, required this.parking});

  final ParkingFee parking;

  String get _duration {
    final total = parking.parkedMinutes < 0 ? 0 : parking.parkedMinutes;
    if (total == 0) return '1분 미만';
    final days = total ~/ (24 * 60);
    final hours = (total ~/ 60) % 24;
    return [
      if (days > 0) '$days일',
      if (hours > 0 || days > 0) '$hours시간',
      '${total % 60}분',
    ].join(' ');
  }

  String get _entryTime {
    // Spring LocalDateTime values use Korea time; offset timestamps parse as UTC.
    final entry = parking.entryTime.isUtc
        ? parking.entryTime.add(const Duration(hours: 9))
        : parking.entryTime;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${entry.year}.${two(entry.month)}.${two(entry.day)} '
        '${two(entry.hour)}:${two(entry.minute)}';
  }

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('car-parking-stay'),
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: ChagokColors.surfaceWarm,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: ChagokColors.lineSoft),
    ),
    child: Column(
      children: [
        Row(
          children: [
            const Icon(
              Icons.access_time_rounded,
              size: 15,
              color: ChagokColors.muted,
            ),
            const SizedBox(width: 6),
            const Text(
              '경과 시간',
              style: TextStyle(fontSize: 11, color: ChagokColors.muted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _duration,
                key: const ValueKey('car-parking-duration'),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ChagokColors.ink2,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '입차 시각',
              style: TextStyle(fontSize: 11, color: ChagokColors.muted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _entryTime,
                key: const ValueKey('car-entry-time'),
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 11, color: ChagokColors.muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Align(
          alignment: Alignment.centerRight,
          child: Text(
            '조회 시점 기준',
            style: TextStyle(fontSize: 10, color: ChagokColors.muted2),
          ),
        ),
      ],
    ),
  );
}
