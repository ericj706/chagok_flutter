import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../data/models.dart';
import '../data/parking_api.dart';
import '../data/push_messaging.dart';
import '../data/web_push_bridge.dart';

class AppController extends ChangeNotifier {
  AppController(
    this.api, {
    PushMessaging? pushMessaging,
    this.pushUnavailableReason,
  }) : _pushMessaging = pushMessaging {
    api.onUnauthorized = () => unawaited(logout(expired: true));
    if (pushMessaging != null) {
      _pushSubscriptions.addAll([
        pushMessaging.onRegistered.listen(
          _registerPushInstallation,
          onError: _onPushRegistrationError,
        ),
        pushMessaging.onMessage.listen((message) {
          // 현재 서버의 TEST는 개인정보가 없는 고정 문구이므로 로그아웃 상태에서도 수신합니다.
          // 다른 종류의 메시지는 로그인 조건을 유지해 계정 정보가 로그인 화면에 표시되지 않게 합니다.
          final publicTest = message.type == 'TEST';
          if (!_disposed &&
              _pushEnabled &&
              (publicTest || (loggedIn && _logoutOperation == null))) {
            lastPushMessage = message;
            lastPushReceivedAt = DateTime.now();
            _foregroundPushMessages.add(message);
            notifyListeners();
          }
        }, onError: _onPushError),
        pushMessaging.onMessageOpenedApp.listen(
          _handlePushOpen,
          onError: _onPushError,
        ),
      ]);
      unawaited(_loadInitialPush(pushMessaging));
    }
  }

  static const _installationIdKey = 'push.installationId';

  final ParkingApi api;
  final PushMessaging? _pushMessaging;
  final String? pushUnavailableReason;
  final _pushSubscriptions = <StreamSubscription<dynamic>>[];
  final _foregroundPushMessages = StreamController<PushMessage>.broadcast();
  final _openedPushMessageIds = <String>{};
  final _messageConsents = <String, bool>{};
  final _pendingDisconnections = <String, bool>{};
  Future<void> _pushRequests = Future.value();
  Future<void>? _logoutOperation;
  LoginSession? _pushSession;
  bool _pushOpenPending = false;
  bool _disposed = false;
  bool _pushEnabled = true;
  bool pushDisconnectionPending = false;
  Timer? _pushRegistrationTimer;
  PushRegistrationStatus _pushRegistrationStatus = PushRegistrationStatus.idle;
  String? pushInstallationId;
  String? pushRegistrationError;
  // 수신 확인용 메모리 상태입니다. 서버 알림 이력으로 저장하거나 다음 로그인에 넘기지 않습니다.
  PushMessage? lastPushMessage;
  DateTime? lastPushReceivedAt;

  PushRegistrationStatus get pushRegistrationStatus => _pushMessaging == null
      ? PushRegistrationStatus.unavailable
      : _pushRegistrationStatus;

  LoginSession? session;
  MemberProfile? member;
  List<VehicleInfo> vehicles = [];
  int? selectedVehicleId;
  String? loginMessage;
  bool get loggedIn => session != null;
  Stream<PushMessage> get foregroundPushMessages =>
      _foregroundPushMessages.stream;

  bool consumePushOpenRequest() {
    if (!loggedIn || !_pushOpenPending) return false;
    _pushOpenPending = false;
    return true;
  }

  Future<void> _loadInitialPush(PushMessaging pushMessaging) async {
    try {
      final message = await pushMessaging.getInitialMessage();
      if (message != null) _handlePushOpen(message);
    } catch (error) {
      _onPushError(error);
    }
  }

  void _handlePushOpen(PushMessage message) {
    if (_disposed ||
        !_pushEnabled ||
        _logoutOperation != null ||
        message.type != 'TEST') {
      return;
    }
    final id = message.id;
    if (id != null && id.isNotEmpty && !_openedPushMessageIds.add(id)) return;
    _pushOpenPending = true;
    if (loggedIn) notifyListeners();
  }

  Future<void> _enablePushFor(LoginSession currentSession) async {
    final pushMessaging = _pushMessaging;
    if (pushMessaging == null || !_canUsePush(currentSession)) return;
    _pushSession = null;
    _setPushRegistrationStatus(PushRegistrationStatus.registering);
    try {
      final allowed = await pushMessaging.requestPermission();
      if (!_canUsePush(currentSession)) return;
      if (!allowed) {
        _setPushRegistrationStatus(PushRegistrationStatus.permissionDenied);
        return;
      }
      _pushSession = currentSession;
      // register()는 FID를 반환하지 않습니다. 별도 onRegistered 콜백과 서버 PUT까지 기다립니다.
      // 콜백이 오지 않아도 계속 '등록 중'에 머무르지 않도록 재시도할 수 있는 상태로 전환합니다.
      _pushRegistrationTimer?.cancel();
      _pushRegistrationTimer = Timer(const Duration(seconds: 45), () {
        if (_canUsePush(currentSession) &&
            _pushRegistrationStatus == PushRegistrationStatus.registering) {
          _onPushRegistrationError(
            const ApiException('기기 등록 응답이 늦어지고 있습니다. 네트워크를 확인한 뒤 다시 등록해주세요.'),
          );
        }
      });
      await pushMessaging.register();
    } catch (error) {
      if (_canUsePush(currentSession)) _onPushRegistrationError(error);
    }
  }

  /// 로그인 성공 시와 동일한 흐름을 다시 실행합니다. UUID는 기존 값을 재사용합니다.
  /// 권한을 OS 설정에서 허용하거나 서버 연결을 복구한 뒤 앱 재설치 없이 호출할 수 있습니다.
  Future<void> retryPushRegistration() async {
    final currentSession = session;
    final currentMember = member;
    if (currentSession == null ||
        currentMember == null ||
        pushRegistrationStatus == PushRegistrationStatus.registering ||
        pushRegistrationStatus == PushRegistrationStatus.disconnecting) {
      return;
    }
    _pushEnabled = true;
    pushDisconnectionPending = false;
    // 저장소를 기다리기 전에 권한 요청을 시작해 웹의 사용자 동작을 유지합니다.
    final registration = _enablePushFor(currentSession);
    await _saveMessageConsent(currentMember.loginId, true);
    await _savePendingDisconnection(currentMember.loginId, false);
    await registration;
  }

  Future<bool> requestSignupPushPermission() async {
    try {
      return await _pushMessaging?.requestPermission() ?? false;
    } catch (error) {
      _onPushError(error);
      return false;
    }
  }

  Future<void> signup({
    required String loginId,
    required String password,
    required String name,
    required String phone,
    required bool receiveMessages,
  }) async {
    await api.signup(
      loginId: loginId,
      password: password,
      name: name,
      phone: phone,
    );
    // 회원 생성이 성공한 뒤 저장하므로 중복 가입 요청으로 기존 계정 동의를 바꾸지 않습니다.
    await _saveMessageConsent(loginId, receiveMessages);
  }

  String _messageConsentKey(String loginId) =>
      'push.messageConsent.${Uri.encodeComponent(loginId.trim())}';

  Future<void> _saveMessageConsent(String loginId, bool accepted) async {
    final key = _messageConsentKey(loginId);
    _messageConsents[key] = accepted;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!await preferences.setBool(key, accepted)) {
        _onPushError(StateError('알림 수신 동의를 저장하지 못했습니다.'));
      }
    } catch (error) {
      // 이미 완료한 회원가입/연결 해제를 저장소 오류 때문에 실패로 표시하지 않습니다.
      // 현재 실행 중에는 메모리의 명시적인 선택을 계속 적용합니다.
      _onPushError(error);
    }
  }

  Future<bool?> _loadMessageConsent(String loginId) async {
    final key = _messageConsentKey(loginId);
    if (_messageConsents.containsKey(key)) return _messageConsents[key];
    try {
      final preferences = await SharedPreferences.getInstance();
      return preferences.getBool(key);
    } catch (error) {
      _onPushError(error);
      return null;
    }
  }

  String _pendingDisconnectionKey(String loginId) =>
      'push.pendingDisconnection.${Uri.encodeComponent(loginId.trim())}';

  Future<void> _savePendingDisconnection(String loginId, bool pending) async {
    final key = _pendingDisconnectionKey(loginId);
    _pendingDisconnections[key] = pending;
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!await preferences.setBool(key, pending)) {
        _onPushError(StateError('알림 연결 해제 상태를 저장하지 못했습니다.'));
      }
    } catch (error) {
      _onPushError(error);
    }
  }

  Future<bool> _loadPendingDisconnection(String loginId) async {
    final key = _pendingDisconnectionKey(loginId);
    if (_pendingDisconnections.containsKey(key)) {
      return _pendingDisconnections[key]!;
    }
    try {
      final preferences = await SharedPreferences.getInstance();
      return preferences.getBool(key) ?? false;
    } catch (error) {
      _onPushError(error);
      return false;
    }
  }

  Future<void> disconnectPushInstallation() async {
    final currentSession = session;
    final currentMember = member;
    if (currentSession == null ||
        currentMember == null ||
        _pushRegistrationStatus == PushRegistrationStatus.disconnecting) {
      return;
    }
    // 늦게 도착한 FID/권한 응답이 DELETE 뒤에 다시 PUT되지 않게 즉시 차단합니다.
    _pushEnabled = false;
    pushDisconnectionPending = true;
    _pushSession = null;
    _setPushRegistrationStatus(PushRegistrationStatus.disconnecting);
    await _queuePushRequest(() async {
      try {
        await _savePendingDisconnection(currentMember.loginId, true);
        await _saveMessageConsent(currentMember.loginId, false);
        final installationId = await _getInstallationId(create: false);
        if (installationId != null) {
          if (_isCurrentSession(currentSession)) {
            pushInstallationId = installationId;
          }
          await api.unregisterPushInstallation(
            installationId: installationId,
            jwt: currentSession.token,
          );
        }
        await _savePendingDisconnection(currentMember.loginId, false);
        if (!_isCurrentSession(currentSession)) return;
        pushDisconnectionPending = false;
        pushInstallationId = null;
        lastPushMessage = null;
        lastPushReceivedAt = null;
        _setPushRegistrationStatus(PushRegistrationStatus.disconnected);
      } catch (error) {
        if (_isCurrentSession(currentSession)) {
          _setPushRegistrationStatus(
            PushRegistrationStatus.failed,
            error: error is ApiException
                ? error.message
                : '알림 연결을 끊지 못했습니다. 네트워크를 확인한 뒤 다시 시도해주세요.',
          );
        }
      }
    });
  }

  void _setPushRegistrationStatus(
    PushRegistrationStatus status, {
    String? error,
  }) {
    if (_disposed) return;
    if (status != PushRegistrationStatus.registering) {
      _pushRegistrationTimer?.cancel();
    }
    _pushRegistrationStatus = status;
    pushRegistrationError = error;
    notifyListeners();
  }

  void _onPushRegistrationError(Object error) {
    _onPushError(error);
    if (_disposed || !loggedIn || _logoutOperation != null) return;
    // Firebase 예외 전체에는 내부 정보가 있을 수 있으므로 앱에는 복구 안내만 표시합니다.
    // 서버 ApiException은 공통 오류 응답의 사용자용 message만 포함합니다.
    _setPushRegistrationStatus(
      PushRegistrationStatus.failed,
      error: error is ApiException
          ? error.message
          : '푸시 기기를 등록하지 못했습니다. Firebase 설정과 네트워크를 확인한 뒤 다시 등록해주세요.',
    );
  }

  bool _isCurrentSession(LoginSession currentSession) =>
      !_disposed &&
      _logoutOperation == null &&
      identical(session, currentSession);

  bool _canUsePush(LoginSession currentSession) =>
      _pushEnabled && _isCurrentSession(currentSession);

  void _registerPushInstallation(String fid) {
    final currentSession = _pushSession;
    if (currentSession == null ||
        !_canUsePush(currentSession) ||
        fid.trim().isEmpty) {
      return;
    }
    _setPushRegistrationStatus(PushRegistrationStatus.registering);
    unawaited(
      _queuePushRequest(() async {
        if (!_canUsePush(currentSession)) return;
        try {
          final installationId = await _getInstallationId(create: true);
          if (!_canUsePush(currentSession)) return;
          if (installationId == null) {
            throw const ApiException(
              '기기 UUID를 저장하지 못했습니다. 저장 공간을 확인한 뒤 다시 등록해주세요.',
            );
          }
          pushInstallationId = installationId;
          await api.registerPushInstallation(
            installationId: installationId,
            fid: fid,
            platform: kIsWeb ? 'WEB' : 'ANDROID',
            jwt: currentSession.token,
          );
          // 이전 계정의 늦은 응답으로 새 로그인 화면의 등록 상태를 바꾸지 않습니다.
          if (!_canUsePush(currentSession)) return;
          _setPushRegistrationStatus(PushRegistrationStatus.registered);
          if (kDebugMode) {
            debugPrint('차곡 푸시 등록 완료 (installationId=$installationId)');
          }
        } catch (error) {
          if (_canUsePush(currentSession)) _onPushRegistrationError(error);
        }
      }),
    );
  }

  // FID 갱신과 계정 변경이 겹쳐도 이전 PUT 뒤 새 계정의 PUT 순서를 지킵니다.
  Future<void> _queuePushRequest(Future<void> Function() request) {
    return _pushRequests = _pushRequests.then((_) async {
      if (_disposed) return;
      try {
        await request();
      } catch (error) {
        _onPushError(error);
      }
    });
  }

  Future<String?> _getInstallationId({required bool create}) async {
    final preferences = await SharedPreferences.getInstance();
    final existingId = preferences.getString(_installationIdKey);
    if (existingId != null || !create) return existingId;

    final id = const Uuid().v4();
    if (!await preferences.setString(_installationIdKey, id)) {
      // SharedPreferences 업데이트는 디스크 저장 전에 메모리에 반영됩니다.
      await preferences.reload();
      return null;
    }
    return id;
  }

  void _onPushError(Object error) {
    if (kDebugMode) debugPrint('차곡 푸시 처리 실패 (${error.runtimeType})');
  }

  VehicleInfo? get selectedVehicle {
    for (final vehicle in vehicles) {
      if (vehicle.id == selectedVehicleId) return vehicle;
    }
    return null;
  }

  Future<void> login(String id, String password) async {
    final loggingOut = _logoutOperation;
    if (loggingOut != null) await loggingOut;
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
      final messageConsent = await _loadMessageConsent(id);
      final pendingDisconnection = await _loadPendingDisconnection(id);
      final pendingInstallationId = pendingDisconnection
          ? await _getInstallationId(create: false)
          : null;
      session = result;
      _pushEnabled = messageConsent != false && !pendingDisconnection;
      pushDisconnectionPending = pendingDisconnection;
      loginMessage = null;
      _pushRegistrationTimer?.cancel();
      _pushSession = null;
      _pushRegistrationStatus = pendingDisconnection
          ? PushRegistrationStatus.failed
          : _pushEnabled
          ? PushRegistrationStatus.idle
          : PushRegistrationStatus.disconnected;
      pushInstallationId = pendingInstallationId;
      pushRegistrationError = pendingDisconnection
          ? '이전 알림 연결 해제 요청이 완료되지 않았습니다. 아래 알림 연결 끊기 버튼으로 다시 시도해주세요.'
          : null;
      lastPushMessage = null;
      lastPushReceivedAt = null;
      notifyListeners();
      // 웹의 최초 권한 요청은 사용자가 알림 탭의 버튼을 직접 누를 때 실행합니다.
      // 로그인 API를 기다린 뒤 자동으로 브라우저 권한 창을 열면 사용자 동작으로 인정되지 않아
      // 브라우저가 요청을 막을 수 있습니다. 이미 허용한 브라우저는 로그인 후 자동 재등록합니다.
      if (_pushEnabled &&
          _pushMessaging != null &&
          (!kIsWeb || webPushPermissionGranted())) {
        unawaited(_enablePushFor(result));
      }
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
      _clearLogin(message: '회원탈퇴가 완료되었습니다.');
    }
  }

  Future<void> logout({bool expired = false, String? message}) {
    final loggingOut = _logoutOperation;
    if (loggingOut != null) return loggingOut;

    if (kDebugMode) {
      debugPrint('차곡 로그아웃: 회원 세션만 정리, 푸시 기기 등록 유지 (KEEP_INSTALLATION)');
    }
    // 로그아웃은 회원 세션만 정리합니다. 서버 기기 DELETE/SDK unregister를 호출하지 않으므로
    // 이미 저장한 installationId와 FID, PostgreSQL의 push_installation 행은 그대로 남습니다.
    // 진행 중인 PUT은 완료시킨 뒤 다음 로그인으로 넘어가 새 계정 등록이 이전 요청에 덮이지 않게 합니다.
    final operation = _pushRequests.whenComplete(() {
      _logoutOperation = null;
    });
    _logoutOperation = operation;
    // JWT/회원 화면은 네트워크 대기 없이 즉시 비웁니다. 설치 UUID의 로컬 저장 값은 지우지 않습니다.
    _clearLogin(expired: expired, message: message);
    return operation;
  }

  void _clearLogin({bool expired = false, String? message}) {
    _pushRegistrationTimer?.cancel();
    _pushRegistrationStatus = PushRegistrationStatus.idle;
    pushRegistrationError = null;
    pushInstallationId = null;
    pushDisconnectionPending = false;
    lastPushMessage = null;
    lastPushReceivedAt = null;
    _pushSession = null;
    if (session != null) _pushOpenPending = false;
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
    _disposed = true;
    _pushRegistrationTimer?.cancel();
    for (final subscription in _pushSubscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_foregroundPushMessages.close());
    api.onUnauthorized = null;
    api.close();
    super.dispose();
  }
}
