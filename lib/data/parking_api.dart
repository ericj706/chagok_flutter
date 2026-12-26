import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'chat_models.dart';
import 'event_models.dart';
import 'event_stream.dart';
import 'models.dart';
import 'parking_stream.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class ParkingApi implements EventApi {
  ParkingApi({
    http.Client? client,
    String? baseUrl,
    List<int>? branchIds,
    this.eventStreamClientFactory,
    this.parkingStreamClientFactory,
  }) : _client = client ?? http.Client(),
       baseUrl = (baseUrl ?? ApiConfig.baseUrl).replaceFirst(
         RegExp(r'/+$'),
         '',
       ),
       branchIds = branchIds ?? ApiConfig.branchIds;

  final http.Client _client;
  final http.Client Function()? eventStreamClientFactory;
  final http.Client Function()? parkingStreamClientFactory;
  final String baseUrl;
  final List<int> branchIds;
  String? token;
  void Function()? onUnauthorized;

  @override
  Future<CouponEvent> getCouponEvent() async =>
      CouponEvent.fromJson(await _request('GET', '/api/event') as Json);

  @override
  Future<EventQueueSnapshot> getEventStatus() async =>
      EventQueueSnapshot.fromJson(
        await _request('GET', '/api/event/status') as Json,
      );

  @override
  Future<EventQueueSnapshot> joinEventQueue() async =>
      EventQueueSnapshot.fromJson(
        await _request('POST', '/api/event/queue') as Json,
      );

  @override
  Future<EventQueueSnapshot> cancelEventQueue() async =>
      EventQueueSnapshot.fromJson(
        await _request('DELETE', '/api/event/queue') as Json,
      );

  @override
  Stream<EventQueueSnapshot> watchEventStatus() {
    final requestToken = token;
    if (requestToken == null) {
      return Stream.error(const ApiException('로그인이 필요합니다.', status: 401));
    }
    return openEventStream(
      uri: Uri.parse('$baseUrl/api/event/stream'),
      token: requestToken,
      clientFactory: eventStreamClientFactory,
      onUnauthorized: () {
        if (token == requestToken) {
          token = null;
          onUnauthorized?.call();
        }
      },
    );
  }

  Stream<ParkingSignal> watchParking(int branchId) {
    final requestToken = token;
    if (requestToken == null) {
      return Stream.error(const ApiException('로그인이 필요합니다.', status: 401));
    }
    return openParkingStream(
      uri: Uri.parse('$baseUrl/api/parking/stream')
          .replace(queryParameters: {'branchId': '$branchId'}),
      token: requestToken,
      clientFactory: parkingStreamClientFactory,
      onUnauthorized: () {
        if (token == requestToken) {
          token = null;
          onUnauthorized?.call();
        }
      },
    );
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Json? body,
    Map<String, String>? query,
    Duration timeout = const Duration(seconds: 15),
    bool authenticated = true,
    String? sessionJwt,
    int? expectedStatus,
  }) async {
    final requestToken = sessionJwt ?? token;
    final request = http.Request(
      method,
      Uri.parse('$baseUrl$path').replace(queryParameters: query),
    );
    request.headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=UTF-8';
      request.body = jsonEncode(body);
    }
    if (authenticated) {
      if (requestToken == null) {
        throw const ApiException('로그인이 필요합니다.', status: 401);
      }
      request.headers['Authorization'] = 'Bearer $requestToken';
    }
    try {
      final response = await (() async {
        final streamed = await _client.send(request);
        return http.Response.fromStream(streamed);
      })().timeout(timeout);
      dynamic decoded;
      try {
        decoded = response.bodyBytes.isEmpty
            ? null
            : jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        decoded = null;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (authenticated &&
            sessionJwt == null &&
            response.statusCode == 401 &&
            token == requestToken) {
          token = null;
          onUnauthorized?.call();
        }
        final message = decoded is Map && decoded['message'] is String
            ? decoded['message'] as String
            : '요청을 처리하지 못했습니다. 잠시 후 다시 시도해주세요.';
        throw ApiException(message, status: response.statusCode);
      }
      if (expectedStatus != null && response.statusCode != expectedStatus) {
        throw ApiException(
          '서버 응답 형식을 확인할 수 없습니다.',
          status: response.statusCode,
        );
      }
      if (decoded == null && response.statusCode != 204) {
        throw const ApiException('서버 응답 형식을 확인할 수 없습니다.');
      }
      return decoded;
    } on TimeoutException {
      throw const ApiException('서버 응답이 늦어지고 있습니다. 다시 시도해주세요.');
    } on http.ClientException {
      throw const ApiException('서버에 연결할 수 없습니다. 네트워크 연결을 확인해주세요.');
    }
  }

  // ---------- 회원 챗봇 (대화방별 저장) ----------

  /// [roomId]가 없으면 새 채팅(새 대화방)으로 시작합니다. 이전 대화는 서버에 대화방별로 저장되어
  /// 후속 질문의 맥락으로 쓰이며, 서버는 내 차량·지금 요금도 함께 챗봇에 전달합니다.
  Future<({String answer, String roomId})> askParking(
    String message, {
    String? roomId,
  }) async {
    final result = await _request(
      'POST',
      '/chatbot/user',
      body: {'message': message, 'roomId': ?roomId},
      timeout: const Duration(seconds: 125),
    );
    if (result is! Json ||
        result['answer'] is! String ||
        result['roomId'] is! String) {
      throw const ApiException('챗봇 답변을 확인할 수 없습니다.');
    }
    return (
      answer: result['answer'] as String,
      roomId: result['roomId'] as String,
    );
  }

  /// 보관함: 내 대화방 목록 (최근 순)
  Future<List<ChatRoom>> getChatRooms() async {
    final result = await _request('GET', '/chatbot/user/rooms');
    if (result is! Json || result['rooms'] is! List) {
      throw const ApiException('대화 보관함을 확인할 수 없습니다.');
    }
    return [
      for (final item in result['rooms'] as List)
        if (item is Json && item['roomId'] is String) ChatRoom.fromJson(item),
    ];
  }

  /// 대화방 하나의 대화 기록 (오래된 순)
  Future<List<ChatMessage>> getChatRoom(String roomId) async {
    final result = await _request(
      'GET',
      '/chatbot/user/rooms/${Uri.encodeComponent(roomId)}',
    );
    if (result is! Json || result['messages'] is! List) {
      throw const ApiException('대화 기록을 확인할 수 없습니다.');
    }
    return [
      for (final item in result['messages'] as List)
        if (item is Json && item['content'] is String)
          ChatMessage.fromJson(item),
    ];
  }

  /// 대화방 전체 삭제
  Future<void> deleteChatRoom(String roomId) async {
    await _request(
      'DELETE',
      '/chatbot/user/rooms/${Uri.encodeComponent(roomId)}',
      expectedStatus: 204,
    );
  }

  /// 특정 질문과 그 답변만 삭제
  Future<void> deleteChatMessage(String roomId, String messageId) async {
    await _request(
      'DELETE',
      '/chatbot/user/rooms/${Uri.encodeComponent(roomId)}'
          '/messages/${Uri.encodeComponent(messageId)}',
      expectedStatus: 204,
    );
  }

  Future<LoginSession> login(String loginId, String password) async =>
      LoginSession.fromJson(
        await _request(
          'POST',
          '/login_member',
          authenticated: false,
          body: {'loginId': loginId, 'password': password},
        ) as Json,
      );

  Future<void> signup({
    required String loginId,
    required String password,
    required String name,
    required String phone,
  }) async {
    await _request(
      'POST',
      '/post_member',
      authenticated: false,
      body: {
        'loginId': loginId,
        'password': password,
        'name': name,
        'phone': phone,
      },
    );
  }

  Future<Json> currentUser() async =>
      await _request('GET', '/auth/user') as Json;

  Future<void> registerPushInstallation({
    required String installationId,
    required String fid,
    required String platform,
    required String jwt,
  }) async {
    await _request(
      'PUT',
      '/api/me/push-installations/${Uri.encodeComponent(installationId)}',
      body: {'fid': fid, 'platform': platform},
      sessionJwt: jwt,
      expectedStatus: 204,
    );
  }

  Future<void> unregisterPushInstallation({
    required String installationId,
    required String jwt,
  }) async {
    await _request(
      'DELETE',
      '/api/me/push-installations/${Uri.encodeComponent(installationId)}',
      // 이 메서드는 사용자가 명시적으로 등록 해제를 선택할 때만 사용합니다. 일반 로그아웃에서는 호출하지 않습니다.
      query: {'confirm': 'true'},
      sessionJwt: jwt,
      expectedStatus: 204,
    );
  }

  Future<void> withdrawMember(int memberId) async {
    await _request(
      'DELETE',
      '/delete_member',
      query: {'memberId': '$memberId'},
    );
  }

  Future<MemberProfile> getMember(int id) async => MemberProfile.fromJson(
    await _request('GET', '/get_member', query: {'memberId': '$id'}) as Json,
  );

  Future<List<VehicleInfo>> getVehicles(int memberId) async => (await _request(
    'GET',
    '/get_register',
    query: {'memberId': '$memberId'},
  ) as List).map((json) => VehicleInfo.fromJson(json as Json)).toList();

  Future<void> saveVehicle({
    int? vehicleId,
    required String plate,
    required String size,
    required bool electric,
  }) async {
    await _request(
      vehicleId == null ? 'POST' : 'PATCH',
      vehicleId == null ? '/post_vehicle' : '/patch_vehicle',
      query: vehicleId == null ? null : {'vehicleId': '$vehicleId'},
      body: {
        'plateNumber': plate,
        'vehicleSize': size,
        'vehicleType': electric ? 'EV' : 'NORMAL',
      },
    );
  }

  Future<int?> getVehicleSeat(int vehicleId) async =>
      (await _request('GET', '/get_vehicle', query: {'vehicleId': '$vehicleId'})
              as Json)['seatId']
          as int?;

  Future<List<BranchInfo>> getBranches() async {
    final branches = await Future.wait(
      branchIds.map((id) async {
        try {
          return BranchInfo.fromJson(
            await _request('GET', '/get_branch', query: {'branchId': '$id'})
                as Json,
          );
        } on ApiException catch (error) {
          if (error.status == 404) return null;
          rethrow;
        }
      }),
    );
    return branches.whereType<BranchInfo>().toList();
  }

  Future<BranchParking> getParking(BranchInfo branch) async {
    final result = await Future.wait<dynamic>([
      _request('GET', '/get_floorAll', query: {'branchId': '${branch.id}'}),
      _request('GET', '/get_remainSeats', query: {'branchId': '${branch.id}'}),
      _request('GET', '/get_branch', query: {'branchId': '${branch.id}'}),
    ]);
    final currentBranch = BranchInfo.fromJson(result[2] as Json);
    final floors =
        (result[0] as List).map((j) => FloorInfo.fromJson(j as Json)).toList()
          ..sort((a, b) => b.order.compareTo(a.order));
    final parking = await Future.wait(
      floors.map((floor) async {
        final zones = (await _request(
          'GET',
          '/get_zone',
          query: {'floorId': '${floor.id}'},
        ) as List).map((j) => ZoneInfo.fromJson(j as Json)).toList();
        final zoneParking = await Future.wait(
          zones.map((zone) async {
            final seats = (await _request(
              'GET',
              '/get_seats',
              query: {'zoneId': '${zone.id}'},
            ) as List).map((j) => SeatInfo.fromJson(j as Json)).toList();
            return ZoneParking(
              zone,
              seats,
              operating: currentBranch.operating && floor.active,
            );
          }),
        );
        return FloorParking(floor, zoneParking);
      }),
    );
    return BranchParking(
      currentBranch,
      parking,
      (result[1] as Json)['remainingSeats'] as int,
    );
  }

  Future<List<MemberCoupon>> getMyCoupons() async =>
      (await _request('GET', '/api/event/coupons') as List)
          .map((j) => MemberCoupon.fromJson(j as Json))
          .toList();

  // ---------- 주차 정산 (앱 사전 결제) ----------

  // 내 차량들의 주차 중 기록 + 지금 요금
  Future<List<ParkingFee>> getMyParking() async =>
      (await _request('GET', '/get_myParking') as List)
          .map((json) => ParkingFee.fromJson(json as Json))
          .toList();

  // 결제 준비: 서버가 금액을 계산하고 주문번호 발급
  Future<PaymentReady> readyPayment(
    int recordId, {
    int? memberCouponId,
  }) async => PaymentReady.fromJson(
    await _request(
      'POST',
      '/post_paymentReady',
      body: {'recordId': recordId, 'memberCouponId': ?memberCouponId},
    ) as Json,
  );

  // 결제 승인: 결제창 성공 값으로 서버가 토스에 최종 승인
  Future<PaymentRecord> confirmPayment({
    required String paymentKey,
    required String orderId,
    required int amount,
  }) async => PaymentRecord.fromJson(
    await _request(
      'POST',
      '/post_paymentConfirm',
      body: {'paymentKey': paymentKey, 'orderId': orderId, 'amount': amount},
    ) as Json,
  );

  // 결제창 실패·취소 기록
  Future<void> failPayment({
    required String orderId,
    required String code,
    required String message,
  }) async {
    await _request(
      'POST',
      '/post_paymentFail',
      body: {'orderId': orderId, 'code': code, 'message': message},
    );
  }

  // 내 결제 내역
  Future<List<PaymentRecord>> getMyPayments() async =>
      (await _request('GET', '/get_myPayments') as List)
          .map((json) => PaymentRecord.fromJson(json as Json))
          .toList();

  void close() => _client.close();
}
