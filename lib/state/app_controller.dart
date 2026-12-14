import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/parking_api.dart';

class AppController extends ChangeNotifier {
  AppController(this.api) {
    api.onUnauthorized = () => logout(expired: true);
  }
  final ParkingApi api;
  LoginSession? session;
  MemberProfile? member;
  List<VehicleInfo> vehicles = [];
  int? selectedVehicleId;
  String? loginMessage;
  bool get loggedIn => session != null;
  VehicleInfo? get selectedVehicle {
    for (final vehicle in vehicles) {
      if (vehicle.id == selectedVehicleId) return vehicle;
    }
    return null;
  }

  Future<void> login(String id, String password) async {
    final result = await api.login(id, password);
    if (result.role != 'ROLE_MEMBER') {
      throw const ApiException('회원 계정으로 로그인해주세요.');
    }
    api.token = result.token;
    try {
      final user = await api.currentUser();
      if (user['id'] != result.id || user['role'] != result.role) {
        throw const ApiException('로그인 정보를 확인할 수 없습니다.');
      }
      final data = await Future.wait<dynamic>([
        api.getMember(result.id),
        api.getVehicles(result.id),
      ]);
      member = data[0] as MemberProfile;
      vehicles = data[1] as List<VehicleInfo>;
      selectedVehicleId = vehicles.firstOrNull?.id;
      session = result;
      loginMessage = null;
      notifyListeners();
    } catch (_) {
      api.token = null;
      rethrow;
    }
  }

  Future<void> refreshVehicles() async {
    final currentSession = session;
    if (currentSession == null) return;
    final result = await api.getVehicles(currentSession.id);
    if (session != currentSession) return;
    vehicles = result;
    if (!vehicles.any((v) => v.id == selectedVehicleId)) {
      selectedVehicleId = vehicles.firstOrNull?.id;
    }
    notifyListeners();
  }

  void selectVehicle(int id) {
    if (!vehicles.any((v) => v.id == id)) return;
    selectedVehicleId = id;
    notifyListeners();
  }

  Future<void> withdrawMember() async {
    final currentSession = session;
    if (currentSession == null) {
      throw const ApiException('로그인이 필요합니다.', status: 401);
    }
    await api.withdrawMember(currentSession.id);
    // 처리 중 다른 계정으로 로그인했다면 새 로그인 상태를 지우지 않습니다.
    if (session == currentSession) {
      logout(message: '회원탈퇴가 완료되었습니다.');
    }
  }

  void logout({bool expired = false, String? message}) {
    api.token = null;
    session = null;
    member = null;
    vehicles = [];
    selectedVehicleId = null;
    loginMessage = expired ? '로그인이 만료되었습니다. 다시 로그인해주세요.' : message;
    notifyListeners();
  }

  @override
  void dispose() {
    api.onUnauthorized = null;
    api.close();
    super.dispose();
  }
}
