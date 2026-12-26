import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/parking_api.dart';
import '../data/push_messaging.dart';
import '../state/app_controller.dart';
import '../state/parking_live_controller.dart';
import 'design.dart';
import 'dialogs.dart';
import 'event_screens.dart';
import 'parking_chat.dart';
import 'parking_screens.dart';
import 'parking_stay_card.dart';
import 'push_registration_panel.dart';
import 'vehicle_screens.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller});
  final AppController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  static const _notificationsTab = 3;

  int _tab = 1;
  List<BranchInfo> _branches = [];
  BranchParking? _parking;
  int? _branchId;
  int? _floorId;
  int? _seatId;
  int _loadVersion = 0;
  bool _loading = true;
  String? _error;
  CarLocation? _carLocation;
  ParkingFee? _carParkingFee;
  bool _carParkingLoading = false;
  bool _carParkingFailed = false;
  int? _reportedSeatId;
  bool _locationChecked = false;
  bool _findingCar = false;
  String? _carError;
  int? _selectedVehicleId;
  int _findVersion = 0;
  bool _withdrawing = false;
  StreamSubscription<PushMessage>? _foregroundPushSubscription;
  ScaffoldMessengerState? _pushMessenger;
  late final ParkingLiveController _parkingLive;
  bool _parkingFetching = false;
  int? _pendingParkingRefresh;

  AppController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _parkingLive = ParkingLiveController(
      watch: controller.api.watchParking,
      onRefresh: _onParkingChanged,
    );
    _selectedVehicleId = controller.selectedVehicleId;
    controller.addListener(_controllerChanged);
    if (controller.consumePushOpenRequest()) _tab = _notificationsTab;
    _foregroundPushSubscription = controller.foregroundPushMessages.listen(
      _showPushMessage,
    );
    _loadBranches();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _parkingLive.dispose();
    controller.removeListener(_controllerChanged);
    unawaited(_foregroundPushSubscription?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _parkingLive.resume();
    } else {
      _parkingLive.pause();
    }
  }

  void _onParkingChanged(int branchId) {
    if (!mounted || !controller.loggedIn || branchId != _branchId) return;
    if (_parkingFetching) {
      _pendingParkingRefresh = branchId;
      return;
    }
    unawaited(_loadBranch(branchId, background: true));
  }

  void _controllerChanged() {
    if (!mounted) return;
    if (!controller.loggedIn) {
      _parkingLive.pause();
      _pushMessenger
        ?..clearSnackBars()
        ..removeCurrentSnackBar();
      _pushMessenger = null;
    }
    if (controller.consumePushOpenRequest()) _openNotifications();
    if (_selectedVehicleId != controller.selectedVehicleId) {
      _findVersion++;
      setState(() {
        _selectedVehicleId = controller.selectedVehicleId;
        _carLocation = null;
        _carParkingFee = null;
        _carParkingLoading = false;
        _carParkingFailed = false;
        _reportedSeatId = null;
        _locationChecked = false;
        _findingCar = false;
        _carError = null;
      });
    } else {
      setState(() {});
    }
  }

  void _openNotifications() {
    if (!mounted || !controller.loggedIn) return;
    final shellRoute = ModalRoute.of(context);
    if (shellRoute != null && !shellRoute.isCurrent) {
      Navigator.of(context).popUntil((route) => route == shellRoute);
    }
    if (_tab != _notificationsTab) setState(() => _tab = _notificationsTab);
  }

  void _showPushMessage(PushMessage message) {
    if (!mounted || !controller.loggedIn) return;
    final title = message.title?.trim() ?? '';
    final body = message.body?.trim() ?? '';
    if (title.isEmpty && body.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    _pushMessenger = messenger;
    messenger.showSnackBar(
      SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title.isNotEmpty)
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            if (body.isNotEmpty)
              Text(body, maxLines: 3, overflow: TextOverflow.ellipsis),
          ],
        ),
        action: message.type == 'TEST'
            ? SnackBarAction(label: '열기', onPressed: _openNotifications)
            : null,
      ),
    );
  }

  String _message(Object error) =>
      error is ApiException ? error.message : '정보를 불러오지 못했습니다. 다시 시도해주세요.';

  Future<void> _loadBranches() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final branches = await controller.api.getBranches();
      if (!mounted) return;
      setState(() => _branches = branches);
      final selected =
          branches.where((b) => b.id == _branchId).firstOrNull ??
          branches.firstOrNull;
      if (selected == null) {
        setState(() {
          _parking = null;
          _branchId = null;
          _loading = false;
        });
      } else {
        await _loadBranch(selected.id);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _message(error);
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadBranch(int branchId, {bool background = false}) async {
    final version = ++_loadVersion;
    final branch = _branches.firstWhere((b) => b.id == branchId);
    final sameBranch = _branchId == branchId;
    _parkingFetching = true;
    _pendingParkingRefresh = null;
    _parkingLive.selectBranch(branchId);
    setState(() {
      _error = null;
      _branchId = branchId;
      if (!background) {
        _loading = true;
        _parking = null;
        _seatId = null;
      }
    });
    try {
      final parking = await controller.api.getParking(branch);
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _parking = parking;
        _branches = [
          for (final item in _branches)
            item.id == branchId ? parking.branch : item,
        ];
        _floorId =
            sameBranch && parking.floors.any((f) => f.floor.id == _floorId)
            ? _floorId
            : parking.floors.firstOrNull?.floor.id;
        if (_seatId != null && parking.locate(_seatId!) == null) _seatId = null;
        _loading = false;
      });
    } catch (error) {
      if (mounted && version == _loadVersion) {
        setState(() {
          _loading = false;
          _error = _message(error);
        });
      }
    } finally {
      if (mounted && version == _loadVersion) {
        _parkingFetching = false;
        if (_pendingParkingRefresh == _branchId) {
          _pendingParkingRefresh = null;
          _onParkingChanged(branchId);
        }
      }
    }
  }

  Future<void> _refresh() => _branches.isEmpty || _branchId == null
      ? _loadBranches()
      : _loadBranch(_branchId!);

  Future<void> _findCar() async {
    final vehicle = controller.selectedVehicle;
    if (vehicle == null || _findingCar) return;
    final version = ++_findVersion;
    setState(() {
      _findingCar = true;
      _carError = null;
      _carLocation = null;
      _reportedSeatId = null;
      _locationChecked = false;
      _carParkingFee = null;
      _carParkingLoading = true;
      _carParkingFailed = false;
    });
    // A timing lookup failure must not discard a successfully resolved location.
    unawaited(_loadCarParking(vehicle, version));
    try {
      final seatId = await controller.api.getVehicleSeat(vehicle.id);
      CarLocation? location;
      if (seatId != null) {
        final branches = _branches.isEmpty
            ? await controller.api.getBranches()
            : _branches;
        final ordered = [...branches]
          ..sort(
            (a, b) => a.id == _branchId
                ? -1
                : b.id == _branchId
                ? 1
                : 0,
          );
        for (final branch in ordered) {
          if (!mounted || version != _findVersion) return;
          final parking = await controller.api.getParking(branch);
          location = parking.locate(seatId);
          if (location != null) break;
        }
      }
      if (!mounted || version != _findVersion) return;
      setState(() {
        _carLocation = location;
        _reportedSeatId = seatId;
        _locationChecked = true;
        _findingCar = false;
      });
    } catch (error) {
      if (mounted && version == _findVersion) {
        setState(() {
          _findingCar = false;
          _carError = _message(error);
        });
      }
    }
  }

  Future<void> _loadCarParking(VehicleInfo vehicle, int version) async {
    try {
      final records = await controller.api.getMyParking();
      String normalizedPlate(String plate) =>
          plate.replaceAll(RegExp(r'\s+'), '').toUpperCase();
      final parking = records
          .where(
            (record) =>
                normalizedPlate(record.plate) == normalizedPlate(vehicle.plate),
          )
          .firstOrNull;
      if (!mounted || version != _findVersion) return;
      setState(() {
        _carParkingFee = parking;
        _carParkingLoading = false;
      });
    } catch (_) {
      if (!mounted || version != _findVersion) return;
      setState(() {
        _carParkingLoading = false;
        _carParkingFailed = true;
      });
    }
  }

  void _showCarOnMap() {
    final location = _carLocation;
    if (location == null) return;
    // 진행 중이던 다른 지점 조회가 차량 위치 화면을 덮어쓰지 않게 합니다.
    _loadVersion++;
    _parkingFetching = false;
    _pendingParkingRefresh = null;
    _parkingLive.selectBranch(location.parking.branch.id);
    setState(() {
      _parking = location.parking;
      _branchId = location.parking.branch.id;
      if (!_branches.any((b) => b.id == _branchId)) {
        _branches = [..._branches, location.parking.branch];
      }
      _floorId = location.floor.floor.id;
      _seatId = location.seat.id;
      _loading = false;
      _error = null;
      _tab = 1;
    });
  }

  Future<void> _manageVehicles() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VehicleManagerScreen(controller: controller),
      ),
    );
  }

  Future<void> _withdrawMember() async {
    if (_withdrawing) return;
    setState(() => _withdrawing = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('회원탈퇴'),
          content: const Text(
            '탈퇴 후에는 이 계정으로 로그인하거나 같은 아이디로 다시 가입할 수 없습니다.\n\n회원탈퇴를 진행하시겠어요?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('취소'),
            ),
            FilledButton(
              key: const ValueKey('withdraw-confirm'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                backgroundColor: ChagokColors.red,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('탈퇴하기'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || !controller.loggedIn) return;
      await controller.withdrawMember();
    } catch (error) {
      if (mounted && controller.loggedIn) {
        showNotice(context, _message(error));
      }
    } finally {
      if (mounted) setState(() => _withdrawing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final member = controller.member;
    if (member == null) return const SizedBox.shrink();
    final vehicle = controller.selectedVehicle;
    final plate = vehicle?.plate ?? '등록된 차량 없음';
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _tab,
          children: [
            MembershipScreen(
              member: member,
              plate: plate,
              parking: _parking,
              onBack: () => setState(() => _tab = 1),
              api: controller.api,
            ),
            MapScreen(
              branches: _branches,
              parking: _parking,
              branchId: _branchId,
              floorId: _floorId,
              seatId: _seatId,
              loading: _loading,
              error: _error,
              onRefresh: _refresh,
              onBranchChanged: _loadBranch,
              onFloorChanged: (id) => setState(() {
                _floorId = id;
                _seatId = null;
              }),
              onSeatChanged: (id) => setState(() => _seatId = id),
              onChat: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ParkingChat(api: controller.api),
                ),
              ),
              onMembership: () => setState(() => _tab = 0),
            ),
            _FindCarScreen(
              vehicles: controller.vehicles,
              selectedVehicleId: vehicle?.id,
              onSelect: controller.selectVehicle,
              onManageVehicles: _manageVehicles,
              location: _carLocation,
              reportedSeatId: _reportedSeatId,
              parkingFee: _carParkingFee,
              stayLoading: _carParkingLoading,
              stayFailed: _carParkingFailed,
              checked: _locationChecked,
              loading: _findingCar,
              error: _carError,
              onFind: _findCar,
              onShowMap: _showCarOnMap,
            ),
            EventNotificationsScreen(
              api: controller.api,
              active: _tab == _notificationsTab,
              onBack: () => setState(() => _tab = 1),
              pushStatus: PushRegistrationPanel(controller: controller),
            ),
            _MyScreen(
              member: member,
              plate: plate,
              vehicleType: vehicle?.description ?? '차량을 등록해주세요.',
              vehicleCount: controller.vehicles.length,
              onRegister: _manageVehicles,
              onLogout: controller.logout,
              onWithdraw: _withdrawMember,
              withdrawing: _withdrawing,
              onMembership: () => setState(() => _tab = 0),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _BottomNav(
        selected: _tab,
        onSelected: (tab) => setState(() => _tab = tab),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.selected, required this.onSelected});
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: ChagokColors.surface,
      border: Border(top: BorderSide(color: ChagokColors.line)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            for (final (index, item) in const [
              (Icons.home_outlined, '홈'),
              (Icons.map_outlined, '주차 지도'),
              (Icons.document_scanner_outlined, '내 차 찾기'),
              (Icons.notifications_none_rounded, '알림'),
              (Icons.person_outline, 'MY'),
            ].indexed)
              Expanded(
                child: Semantics(
                  selected: index == selected,
                  button: true,
                  child: InkWell(
                    key: ValueKey('nav-$index'),
                    onTap: () => onSelected(index),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            item.$1,
                            size: 22,
                            color: index == selected
                                ? ChagokColors.accent
                                : ChagokColors.muted,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            item.$2,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: index == selected
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: index == selected
                                  ? ChagokColors.accent
                                  : ChagokColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _FindCarScreen extends StatelessWidget {
  const _FindCarScreen({
    required this.vehicles,
    required this.selectedVehicleId,
    required this.onSelect,
    required this.onManageVehicles,
    required this.location,
    required this.reportedSeatId,
    required this.parkingFee,
    required this.stayLoading,
    required this.stayFailed,
    required this.checked,
    required this.loading,
    required this.error,
    required this.onFind,
    required this.onShowMap,
  });
  final List<VehicleInfo> vehicles;
  final int? selectedVehicleId;
  final ValueChanged<int> onSelect;
  final VoidCallback onManageVehicles;
  final CarLocation? location;
  final int? reportedSeatId;
  final ParkingFee? parkingFee;
  final bool stayLoading;
  final bool stayFailed;
  final bool checked;
  final bool loading;
  final String? error;
  final VoidCallback onFind;
  final VoidCallback onShowMap;

  String get _locationText {
    if (loading) return '차량의 주차 위치를 확인하고 있습니다.';
    if (location != null) return location!.label;
    if (!checked) return '버튼을 눌러 현재 주차 위치를 확인하세요.';
    if (reportedSeatId != null) {
      return '주차면 ID $reportedSeatId · 상세 위치를 확인할 수 없습니다.';
    }
    if (stayLoading) return '입차 기록을 확인하고 있습니다.';
    if (parkingFee != null) return '입차가 확인되었습니다.\n주차 위치는 아직 확인되지 않았습니다.';
    if (stayFailed) return '주차 위치가 아직 확인되지 않았습니다.';
    return '현재 주차 중인 차량이 아닙니다.';
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const Text(
        '내 차 찾기',
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: ChagokColors.ink,
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        '등록한 차량의 주차 위치를 확인하세요.',
        style: TextStyle(fontSize: 12, color: ChagokColors.muted),
      ),
      const SizedBox(height: 20),
      if (vehicles.isEmpty) ...[
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: ChagokColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ChagokColors.line),
          ),
          child: Column(
            children: [
              const Text('등록된 차량이 없습니다.'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onManageVehicles,
                child: const Text('차량 등록하기'),
              ),
            ],
          ),
        ),
      ] else ...[
        DropdownButtonFormField<int>(
          initialValue: selectedVehicleId,
          key: ValueKey(selectedVehicleId),
          items: [
            for (final vehicle in vehicles)
              DropdownMenuItem(value: vehicle.id, child: Text(vehicle.plate)),
          ],
          onChanged: loading
              ? null
              : (id) {
                  if (id != null) onSelect(id);
                },
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: ChagokColors.surface,
            border: Border.all(color: ChagokColors.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: ChagokColors.accentSoft,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.directions_car_outlined,
                  size: 30,
                  color: ChagokColors.accent,
                ),
              ),
              const SizedBox(height: 18),
              if (location != null)
                Semantics(
                  label: location!.label,
                  child: ExcludeSemantics(
                    child: Column(
                      children: [
                        const Text(
                          '현재 주차 위치',
                          style: TextStyle(
                            fontSize: 12,
                            color: ChagokColors.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${location!.floor.floor.name} · ${location!.seat.number}',
                            key: const ValueKey('car-location'),
                            style: const TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.w800,
                              color: ChagokColors.accent,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${location!.parking.branch.name} · ${location!.zone.zone.name}구역',
                          key: const ValueKey('car-location-details'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: ChagokColors.ink2,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Text(
                  _locationText,
                  key: const ValueKey('car-location'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, height: 1.7),
                ),
              if (parkingFee != null) ...[
                const SizedBox(height: 16),
                ParkingStayCard(parking: parkingFee!),
              ] else if (stayLoading) ...[
                const SizedBox(height: 14),
                const Text(
                  '입차 시간 정보를 확인하고 있습니다…',
                  style: TextStyle(fontSize: 12, color: ChagokColors.muted),
                ),
              ] else if (stayFailed) ...[
                const SizedBox(height: 14),
                const Text(
                  '주차 시간 정보를 불러오지 못했습니다. 다시 확인해주세요.',
                  key: ValueKey('car-parking-error'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: ChagokColors.muted),
                ),
              ] else if (checked && reportedSeatId != null) ...[
                const SizedBox(height: 14),
                const Text(
                  '입차 시각 정보가 아직 확인되지 않았습니다.',
                  style: TextStyle(fontSize: 12, color: ChagokColors.muted),
                ),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: const TextStyle(
                      color: ChagokColors.red,
                      fontSize: 12,
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              if (location != null) ...[
                FilledButton(
                  onPressed: onShowMap,
                  child: const Text('지도에서 보기'),
                ),
                TextButton(
                  onPressed: loading ? null : onFind,
                  child: Text(loading ? '위치 확인 중…' : '내 차 위치 확인'),
                ),
              ] else
                FilledButton(
                  onPressed: loading ? null : onFind,
                  child: Text(loading ? '위치 확인 중…' : '내 차 위치 확인'),
                ),
            ],
          ),
        ),
      ],
    ],
  );
}

class _MyScreen extends StatelessWidget {
  const _MyScreen({
    required this.member,
    required this.plate,
    required this.vehicleType,
    required this.vehicleCount,
    required this.onRegister,
    required this.onLogout,
    required this.onWithdraw,
    required this.withdrawing,
    required this.onMembership,
  });
  final MemberProfile member;
  final String plate;
  final String vehicleType;
  final int vehicleCount;
  final VoidCallback onRegister;
  final VoidCallback onLogout;
  final VoidCallback onWithdraw;
  final bool withdrawing;
  final VoidCallback onMembership;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const Text(
        'MY',
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: ChagokColors.ink,
        ),
      ),
      const SizedBox(height: 14),
      Text(
        '${member.name}님, 반가워요.',
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: ChagokColors.ink,
        ),
      ),
      const SizedBox(height: 14),
      VipCard(member: member, plate: plate),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        decoration: BoxDecoration(
          color: ChagokColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: ChagokColors.line),
        ),
        child: Column(
          children: [
            DetailRow('선택한 차량', plate),
            DetailRow('차량 정보', vehicleType),
            DetailRow('등록 차량', '$vehicleCount대'),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Material(
        color: ChagokColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: ChagokColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          child: Column(
            children: [
              _MenuRow(
                Icons.receipt_long_outlined,
                '영수증 주차 정산',
                () => showNotice(context, '주차 정산은 준비 중입니다.'),
              ),
              const Divider(height: 1, color: ChagokColors.lineSoft),
              _MenuRow(
                Icons.workspace_premium_outlined,
                '등급 전용 구역',
                onMembership,
              ),
              const Divider(height: 1, color: ChagokColors.lineSoft),
              _MenuRow(Icons.directions_car_outlined, '차량 등록 · 변경', onRegister),
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      OutlinedButton(
        onPressed: withdrawing ? null : onLogout,
        child: const Text('로그아웃'),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          key: const ValueKey('withdraw-member'),
          onPressed: withdrawing ? null : onWithdraw,
          style: TextButton.styleFrom(
            foregroundColor: ChagokColors.muted,
            textStyle: const TextStyle(fontSize: 11),
          ),
          child: const Text('회원탈퇴'),
        ),
      ),
    ],
  );
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, size: 21, color: ChagokColors.muted),
    title: Text(label, style: const TextStyle(fontSize: 12)),
    trailing: const Icon(
      Icons.chevron_right,
      size: 18,
      color: ChagokColors.muted,
    ),
    onTap: onTap,
  );
}
