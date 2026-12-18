import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'chagok_logo.dart';
import 'design.dart';

class MemberSidebar extends StatelessWidget {
  const MemberSidebar({
    super.key,
    required this.collapsed,
    required this.floorsExpanded,
    required this.selected,
    required this.floors,
    required this.floorId,
    required this.onSelected,
    required this.onFloorSelected,
    required this.onToggleFloors,
    this.onToggleSidebar,
    this.onClose,
  });

  final bool collapsed;
  final bool floorsExpanded;
  final int selected;
  final List<FloorParking> floors;
  final int? floorId;
  final ValueChanged<int> onSelected;
  final ValueChanged<int> onFloorSelected;
  final VoidCallback onToggleFloors;
  final VoidCallback? onToggleSidebar;
  final VoidCallback? onClose;

  static const _tabs = [
    (Icons.home_outlined, '홈'),
    (Icons.map_outlined, '주차 지도'),
    (Icons.directions_car_outlined, '내 차 찾기'),
    (Icons.notifications_none_rounded, '알림'),
    (Icons.person_outline, '내 계정'),
  ];

  @override
  Widget build(BuildContext context) => SizedBox(
    width: collapsed ? 60 : 220,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: ChagokColors.line)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          right: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              collapsed ? 6 : 10,
              10,
              collapsed ? 6 : 10,
              8,
            ),
            child: Column(
              children: [
                _header(),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      _item(0),
                      _item(1),
                      if (!collapsed && floorsExpanded && floors.isNotEmpty)
                        _floorList(),
                      _item(2),
                      _item(3),
                    ],
                  ),
                ),
                const Divider(height: 12),
                _item(4),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _header() {
    if (collapsed) {
      return IconButton(
        tooltip: '사이드바 펼치기',
        onPressed: onToggleSidebar,
        icon: const ChagokLogo(showWordmark: false),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const ChagokLogo(),
          IconButton(
            tooltip: onClose == null ? '사이드바 접기' : '메뉴 닫기',
            onPressed: onClose ?? onToggleSidebar,
            icon: Icon(
              onClose == null ? Icons.chevron_left : Icons.close,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  Widget _item(int index) {
    final (icon, label) = _tabs[index];
    final current = index == selected;
    final foreground = current ? ChagokColors.accentText : ChagokColors.ink;
    final link = Semantics(
      label: label,
      selected: current,
      button: true,
      excludeSemantics: true,
      onTap: () => onSelected(index),
      child: InkWell(
        key: ValueKey('nav-$index'),
        onTap: () => onSelected(index),
        hoverColor: ChagokColors.surfaceWarm,
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          height: 44,
          child: collapsed
              ? Center(
                  child: Tooltip(
                    message: label,
                    child: Icon(icon, size: 18, color: foreground),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(
                    children: [
                      Icon(icon, size: 18, color: foreground),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: foreground,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Ink(
        decoration: BoxDecoration(
          color: current ? ChagokColors.accentSoft : null,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Expanded(child: link),
            if (index == 1 && !collapsed && floors.isNotEmpty)
              Semantics(
                expanded: floorsExpanded,
                child: IconButton(
                  tooltip: floorsExpanded ? '층별 메뉴 접기' : '층별 메뉴 펼치기',
                  onPressed: onToggleFloors,
                  icon: Icon(
                    floorsExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: foreground,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _floorList() => Container(
    margin: const EdgeInsets.fromLTRB(18, 2, 0, 6),
    padding: const EdgeInsets.only(left: 9),
    decoration: const BoxDecoration(
      border: Border(left: BorderSide(color: ChagokColors.line)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in floors)
          Semantics(
            selected: selected == 1 && item.floor.id == floorId,
            child: TextButton(
              key: ValueKey(('sidebar-floor', item.floor.id)),
              onPressed: () => onFloorSelected(item.floor.id),
              style: TextButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                foregroundColor: selected == 1 && item.floor.id == floorId
                    ? ChagokColors.accentText
                    : ChagokColors.muted,
                minimumSize: const Size(0, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: Text(
                item.floor.name,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
      ],
    ),
  );
}
