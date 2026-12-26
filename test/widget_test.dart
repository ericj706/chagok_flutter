import 'dart:async';
import 'dart:convert';

import 'package:chagok_app/data/models.dart';
import 'package:chagok_app/data/parking_api.dart';
import 'package:chagok_app/data/push_messaging.dart';
import 'package:chagok_app/main.dart' as app;
import 'package:chagok_app/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiFixture {
  final branchIds = <int>[1];
  final parkingStreams = <_ParkingStreamClient>[];
  bool addedFloor = false;
  String firstOccupancy = 'EMPTY';
  Completer<void>? floorGate;
  final requests = <http.Request>[];
  bool expired = false;
  bool signupConflict = false;
  bool failVehicleRefresh = false;
  bool failParkingLookup = false;
  int? firstVehicleSeat = 1;
  Completer<void>? parkingGate;
  final parkingFees = <Json>[
    {
      'recordId': 41,
      'plateNumber': '123가 4567',
      'entryTime': '2026-12-26T10:00:00',
      'parkedMinutes': 135,
      'freeMinutes': 30,
      'amount': 7000,
      'paymentState': 'UNPAID',
    },
  ];
  int withdrawalStatus = 204;
  Completer<void>? withdrawalGate;
  int pushStatus = 204;
  Completer<void>? pushPutGate;
  Iterable<http.Request> get pushRequests => requests.where(
    (request) => request.url.path.startsWith('/api/me/push-installations/'),
  );

  final vehicles = <Json>[
    {
      'vehicleId': 31,
      'plateNumber': '123가4567',
      'vehicleSize': 'SUV',
      'vehicleType': 'NORMAL',
      'seatId': 1,
    },
    {
      'vehicleId': 32,
      'plateNumber': '12나3456',
      'vehicleSize': '경차',
      'vehicleType': 'EV',
      'seatId': null,
    },
  ];

  http.Response response(Object value, [int status = 200]) => http.Response(
    jsonEncode(value),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  late final api = ParkingApi(
    baseUrl: 'http://test:8080',
    branchIds: branchIds,
    parkingStreamClientFactory: () {
      final client = _ParkingStreamClient();
      parkingStreams.add(client);
      return client;
    },
    client: MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      final body = request.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(request.body) as Json;
      if (path == '/post_member') {
        return response(
          signupConflict ? {'message': '이미 사용 중인 아이디입니다.'} : {'memberId': 7},
          signupConflict ? 409 : 201,
        );
      }
      if (path == '/login_member') {
        if (body['password'] != 'pass123!') {
          return response({'message': '아이디 또는 비밀번호가 올바르지 않습니다.'}, 401);
        }
        final secondAccount = body['loginId'] == 'second-member';
        return response({
          'token': secondAccount ? 'second-access' : 'test-access',
          'role': 'ROLE_MEMBER',
          'id': secondAccount ? 8 : 7,
        });
      }
      final authorization = request.headers['Authorization'];
      final secondAccount = authorization == 'Bearer second-access';
      if (expired ||
          (!secondAccount && authorization != 'Bearer test-access')) {
        return response({'message': '로그인이 필요합니다.'}, 401);
      }
      if (path.startsWith('/api/me/push-installations/')) {
        if (request.method == 'PUT') await pushPutGate?.future;
        return http.Response('', pushStatus);
      }
      if (path == '/delete_member') {
        await withdrawalGate?.future;
        if (withdrawalStatus != 204) {
          return response({'message': '회원탈퇴를 처리할 수 없습니다.'}, withdrawalStatus);
        }
        return http.Response('', 204);
      }
      if (path == '/get_myParking') {
        await parkingGate?.future;
        return failParkingLookup
            ? response({'message': '주차 시간 조회 실패'}, 503)
            : response(parkingFees);
      }
      if (path == '/get_floorAll' && floorGate != null) {
        final gate = floorGate;
        floorGate = null;
        await gate!.future;
      }
      return switch (path) {
        '/auth/user' => response({
          'id': secondAccount ? 8 : 7,
          'role': 'ROLE_MEMBER',
        }),
        '/get_member' => response({
          'memberId': secondAccount ? 8 : 7,
          'loginId': secondAccount ? 'second-member' : 'member',
          'name': '김테스트',
          'grade': 'NORMAL',
        }),
        '/get_register' =>
          failVehicleRefresh
              ? response({'message': '목록 조회 실패'}, 503)
              : response(vehicles),
        '/post_vehicle' => _createVehicle(body),
        '/patch_vehicle' => _updateVehicle(request, body),
        '/get_vehicle' => response({
          'vehicleId': int.parse(request.url.queryParameters['vehicleId']!),
          'seatId': request.url.queryParameters['vehicleId'] == '31'
              ? firstVehicleSeat
              : null,
        }),
        '/get_branch' => response({
          'branchId': int.parse(request.url.queryParameters['branchId']!),
          'name': request.url.queryParameters['branchId'] == '2'
              ? '판교점'
              : '테스트점',
          'address': '서울',
          'status': 'OPERATING',
        }),
        '/get_floorAll' => response([
          if (addedFloor)
            {
              'floorId': 13,
              'floorName': 'B3',
              'floorOrder': -3,
              'floorType': 'NORMAL',
              'active': true,
            },
          {
            'floorId': 11,
            'floorName': 'B1',
            'floorOrder': -1,
            'floorType': 'VIP_ONLY',
            'active': true,
          },
          {
            'floorId': 12,
            'floorName': 'B2',
            'floorOrder': -2,
            'floorType': 'NORMAL',
            'active': false,
          },
        ]),
        '/get_remainSeats' => response({'branchId': 1, 'remainingSeats': 1}),
        '/get_zone' => response(
          request.url.queryParameters['floorId'] == '11'
              ? [
                  {'zoneId': 101, 'zoneName': 'A', 'active': true},
                  {'zoneId': 102, 'zoneName': 'B', 'active': false},
                ]
              : [
                  {'zoneId': 103, 'zoneName': 'C', 'active': true},
                ],
        ),
        '/get_seats' => response(
          switch (request.url.queryParameters['zoneId']) {
            '101' => [
              _seat(1, 'A-01', firstOccupancy),
              _seat(2, 'A-02', 'OCCUPIED'),
              _seat(3, 'A-03', 'UNKNOWN'),
              _seat(4, 'A-04', 'EMPTY', active: false),
            ],
            '102' => [_seat(5, 'B-01', 'EMPTY')],
            _ => [_seat(6, 'C-01', 'EMPTY')],
          },
        ),
        _ => response({'message': '존재하지 않는 API'}, 404),
      };
    }),
  );

  Json _seat(int id, String number, String occupancy, {bool active = true}) => {
    'seatId': id,
    'seatNo': number,
    'seatType': 'NORMAL',
    'active': active,
    'occupancyStatus': occupancy,
  };

  http.Response _createVehicle(Json body) {
    final vehicle = <String, dynamic>{...body, 'vehicleId': 33, 'seatId': null};
    vehicles.add(vehicle);
    return response(vehicle, 201);
  }

  http.Response _updateVehicle(http.Request request, Json body) {
    final vehicle = vehicles.firstWhere(
      (v) => '${v['vehicleId']}' == request.url.queryParameters['vehicleId'],
    );
    vehicle.addAll(body);
    return response(vehicle);
  }
}

class _ParkingStreamClient extends http.BaseClient {
  final bytes = StreamController<List<int>>();
  int? branchId;
  bool closed = false;

  void emit() {
    if (!closed) {
      bytes.add(
        utf8.encode('event: parking-changed\ndata: {"branchId":$branchId}\n\n'),
      );
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    branchId = int.parse(request.url.queryParameters['branchId']!);
    return http.StreamedResponse(
      bytes.stream,
      200,
      headers: {'content-type': 'text/event-stream'},
    );
  }

  @override
  void close() {
    closed = true;
    unawaited(bytes.close());
  }
}

class _WidgetPushMessaging implements PushMessaging {
  _WidgetPushMessaging({this.initialMessage, this.permissionGranted = false});

  final PushMessage? initialMessage;
  final bool permissionGranted;
  final registered = StreamController<String>.broadcast(sync: true);
  final received = StreamController<PushMessage>.broadcast();
  final opened = StreamController<PushMessage>.broadcast();
  int registerCalls = 0;
  int permissionRequests = 0;

  @override
  Stream<String> get onRegistered => registered.stream;

  @override
  Stream<PushMessage> get onMessage => received.stream;

  @override
  Stream<PushMessage> get onMessageOpenedApp => opened.stream;

  @override
  Future<PushMessage?> getInitialMessage() async => initialMessage;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionGranted;
  }

  @override
  Future<void> register() async {
    registerCalls++;
    registered.add('initial-fid');
  }

  Future<void> close() async {
    await registered.close();
    await received.close();
    await opened.close();
  }
}

Future<void> start(
  WidgetTester tester,
  ApiFixture fixture, {
  double width = 390,
  PushMessaging? pushMessaging,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    app.MyApp(api: fixture.api, pushMessaging: pushMessaging),
  );
}

Future<void> login(WidgetTester tester) async {
  await tester.enterText(find.byKey(const ValueKey('login-id')), 'member');
  await tester.enterText(
    find.byKey(const ValueKey('login-password')),
    'pass123!',
  );
  await tester.ensureVisible(find.widgetWithText(FilledButton, '로그인'));
  await tester.tap(find.widgetWithText(FilledButton, '로그인'));
  await tester.pumpAndSettle();
}

Future<void> openWithdrawal(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('nav-4')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('withdraw-member')));
  await tester.tap(find.byKey(const ValueKey('withdraw-member')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('주차 변경 신호는 화면을 유지하며 새 층과 점유 상태를 자동으로 다시 조회한다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await login(tester);
    final reads = fixture.requests
        .where((r) => r.url.path == '/get_floorAll')
        .length;
    fixture.addedFloor = true;
    fixture.firstOccupancy = 'OCCUPIED';
    for (var i = 0; i < 20; i++) {
      fixture.parkingStreams.single.emit();
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('floor-B3')), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const ValueKey('floor-B1')))
          .selected,
      isTrue,
    );
    expect(
      fixture.requests.where((r) => r.url.path == '/get_floorAll').length,
      reads + 1,
    );
    await tester.tap(find.text('A-01'));
    await tester.pumpAndSettle();
    expect(find.text('일반 · 주차 중'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(fixture.parkingStreams.single.closed, isTrue);
  });

  testWidgets('지점을 변경하면 이전 SSE 연결을 닫고 새 지점으로 구독한다', (tester) async {
    final fixture = ApiFixture()..branchIds.add(2);
    await start(tester, fixture);
    await login(tester);
    final first = fixture.parkingStreams.single;
    expect(first.branchId, 1);
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('판교점').last);
    await tester.pumpAndSettle();
    expect(first.closed, isTrue);
    expect(fixture.parkingStreams.last.branchId, 2);
    expect(
      fixture.requests
          .lastWhere((r) => r.url.path == '/get_floorAll')
          .url
          .queryParameters['branchId'],
      '2',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('조회 중 받은 추가 변경 신호도 조회 완료 후 한 번 더 반영한다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await login(tester);
    final reads = fixture.requests
        .where((r) => r.url.path == '/get_floorAll')
        .length;
    final gate = Completer<void>();
    fixture.floorGate = gate;
    fixture.parkingStreams.single.emit();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    fixture.parkingStreams.single.emit();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    fixture.addedFloor = true;
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('floor-B3')), findsOneWidget);
    expect(
      fixture.requests.where((r) => r.url.path == '/get_floorAll').length,
      reads + 2,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Firebase 설정 없이 앱 진입점에서 로그인 화면을 연다', (tester) async {
    await tester.runAsync(app.main);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('login-id')), findsOneWidget);
    expect(find.byKey(const ValueKey('login-password')), findsOneWidget);
  });

  testWidgets('앱 사용 중 알림 제목과 본문을 표시하고 TEST의 열기 버튼은 알림 탭으로 이동한다', (
    tester,
  ) async {
    final push = _WidgetPushMessaging();
    addTearDown(push.close);
    await start(tester, ApiFixture(), pushMessaging: push);
    await login(tester);

    push.received.add(
      const PushMessage(type: 'TEST', title: '테스트 제목', body: '테스트 본문'),
    );
    await tester.pumpAndSettle();
    expect(find.text('테스트 제목'), findsOneWidget);
    expect(find.text('테스트 본문'), findsOneWidget);
    expect(find.text('차곡에서 전하는 소식'), findsNothing);

    await tester.tap(find.widgetWithText(SnackBarAction, '열기'));
    await tester.pumpAndSettle();
    expect(find.text('차곡에서 전하는 소식'), findsOneWidget);
  });

  testWidgets('로그아웃 후에도 TEST를 표시하고 알 수 없는 개인 메시지는 표시하지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final fixture = ApiFixture();
    final push = _WidgetPushMessaging(permissionGranted: true);
    addTearDown(push.close);
    await start(tester, fixture, pushMessaging: push);
    await login(tester);

    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('로그아웃'));
    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login-id')), findsOneWidget);
    expect(
      fixture.pushRequests.where((request) => request.method == 'DELETE'),
      isEmpty,
    );

    push.received.add(
      const PushMessage(
        type: 'TEST',
        title: '로그아웃 테스트 제목',
        body: '기기 등록 유지 확인',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('로그아웃 테스트 제목'), findsOneWidget);

    push.received.add(const PushMessage(type: 'PRIVATE', title: '개인 계정 정보'));
    await tester.pumpAndSettle();
    expect(find.textContaining('개인 계정 정보'), findsNothing);
  });

  testWidgets('종료 상태에서 누른 TEST는 로그인 뒤 알림 탭을 한 번 열고 중복은 건너뛴다', (tester) async {
    const message = PushMessage(id: 'cold-start', type: 'TEST');
    final push = _WidgetPushMessaging(initialMessage: message);
    addTearDown(push.close);
    await start(tester, ApiFixture(), pushMessaging: push);
    expect(find.byKey(const ValueKey('nav-3')), findsNothing);

    await login(tester);
    expect(find.text('차곡에서 전하는 소식'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-1')));
    await tester.pumpAndSettle();

    push.opened.add(message);
    push.opened.add(const PushMessage(type: 'UNKNOWN'));
    push.opened.add(const PushMessage());
    await tester.pumpAndSettle();
    expect(find.text('차곡에서 전하는 소식'), findsNothing);

    push.opened.add(const PushMessage(id: 'resumed', type: 'TEST'));
    await tester.pumpAndSettle();
    expect(find.text('차곡에서 전하는 소식'), findsOneWidget);
  });

  testWidgets('로그인 성공 후 JWT 헤더와 실제 회원·차량·주차 현황을 사용한다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture, width: 320);
    await login(tester);
    expect(find.text('지점 전체 빈자리 1면'), findsOneWidget);
    expect(find.text('B1 · 1면'), findsOneWidget);
    expect(find.text('B2 · 0면 · 중지'), findsOneWidget);
    final protected = fixture.requests.where(
      (r) => r.url.path != '/login_member',
    );
    expect(
      protected.every(
        (r) => r.headers['Authorization'] == 'Bearer test-access',
      ),
      isTrue,
    );
    for (final tab in [0, 1, 2, 3, 4]) {
      await tester.tap(find.byKey(ValueKey('nav-$tab')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('김테스트님, 반가워요.'), findsOneWidget);
    expect(find.text('2대'), findsOneWidget);
    expect(find.text('일반'), findsWidgets);
    expect(fixture.requests.first.body, contains('pass123!'));
    expect(
      fixture.requests.first.headers.containsKey('Authorization'),
      isFalse,
    );
  });

  testWidgets('로그인 실패와 필수값 오류는 로그인 화면에 남긴다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await tester.tap(find.widgetWithText(FilledButton, '로그인'));
    await tester.pump();
    expect(find.text('아이디를 입력해주세요.'), findsOneWidget);
    expect(fixture.requests, isEmpty);
    await tester.enterText(find.byKey(const ValueKey('login-id')), 'member');
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'wrong',
    );
    await tester.tap(find.widgetWithText(FilledButton, '로그인'));
    await tester.pumpAndSettle();
    expect(find.text('아이디 또는 비밀번호가 올바르지 않습니다.'), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-1')), findsNothing);
  });

  testWidgets('가입 직후 아이디·안내를 표시하고 로그인 후 로그아웃하면 초기화한다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await tester.ensureVisible(find.widgetWithText(TextButton, '회원가입'));
    await tester.tap(find.widgetWithText(TextButton, '회원가입'));
    await tester.pumpAndSettle();
    for (final entry in {
      'signup-name': '신규회원',
      'signup-id': 'newmember',
      'signup-password': 'pass123!',
      'signup-confirm': 'pass123!',
      'signup-phone': '010-1234-5678',
    }.entries) {
      await tester.enterText(find.byKey(ValueKey(entry.key)), entry.value);
    }
    await tester.ensureVisible(find.text('회원가입 완료'));
    await tester.tap(find.text('회원가입 완료'));
    await tester.pumpAndSettle();
    final request = fixture.requests.single;
    expect(request.url.path, '/post_member');
    expect(jsonDecode(request.body), {
      'loginId': 'newmember',
      'password': 'pass123!',
      'name': '신규회원',
      'phone': '010-1234-5678',
    });
    expect(request.headers.containsKey('Authorization'), isFalse);
    expect(find.text('회원가입이 완료되었습니다. 로그인해주세요.'), findsOneWidget);
    expect(find.byKey(const ValueKey('login-id')), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-1')), findsNothing);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('login-id')))
          .controller!
          .text,
      'newmember',
    );

    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'pass123!',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, '로그인'));
    await tester.tap(find.widgetWithText(FilledButton, '로그인'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('로그아웃'));
    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('login-id')))
          .controller!
          .text,
      isEmpty,
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('login-password')))
          .controller!
          .text,
      isEmpty,
    );
    expect(find.text('회원가입이 완료되었습니다. 로그인해주세요.'), findsNothing);
    expect(fixture.api.token, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('가입 알림 동의 버튼은 권한 요청으로 연결되고 로그인 후 기기를 등록한다', (tester) async {
    final fixture = ApiFixture();
    final push = _WidgetPushMessaging(permissionGranted: true);
    addTearDown(push.close);
    await start(tester, fixture, pushMessaging: push);
    await tester.ensureVisible(find.widgetWithText(TextButton, '회원가입'));
    await tester.tap(find.widgetWithText(TextButton, '회원가입'));
    await tester.pumpAndSettle();
    for (final entry in {
      'signup-name': '신규회원',
      'signup-id': 'newmember',
      'signup-password': 'pass123!',
      'signup-confirm': 'pass123!',
    }.entries) {
      await tester.enterText(find.byKey(ValueKey(entry.key)), entry.value);
    }
    final consent = find.byKey(const ValueKey('signup-message-consent'));
    await tester.ensureVisible(consent);
    await tester.tap(consent);
    await tester.pumpAndSettle();
    expect(push.permissionRequests, 1);
    expect(tester.widget<CheckboxListTile>(consent).value, isTrue);
    expect(fixture.pushRequests, isEmpty);

    await tester.ensureVisible(find.text('회원가입 완료'));
    await tester.tap(find.text('회원가입 완료'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('login-password')),
      'pass123!',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, '로그인'));
    await tester.tap(find.widgetWithText(FilledButton, '로그인'));
    await tester.pumpAndSettle();
    expect(fixture.pushRequests.single.method, 'PUT');
  });

  test('가입 시 미동의하면 재시작 후 로그인에서도 권한과 기기 등록을 요청하지 않는다', () async {
    final signupFixture = ApiFixture();
    final signup = AppController(signupFixture.api);
    await signup.signup(
      loginId: 'newmember',
      password: 'pass123!',
      name: '신규회원',
      phone: '',
      receiveMessages: false,
    );
    signup.dispose();

    final fixture = ApiFixture();
    final push = _WidgetPushMessaging(permissionGranted: true);
    final controller = AppController(fixture.api, pushMessaging: push);
    addTearDown(controller.dispose);
    addTearDown(push.close);
    await controller.login('newmember', 'pass123!');
    await Future<void>.delayed(Duration.zero);
    expect(controller.loggedIn, isTrue);
    expect(push.permissionRequests, 0);
    expect(fixture.pushRequests, isEmpty);
    expect(
      controller.pushRegistrationStatus,
      PushRegistrationStatus.disconnected,
    );
  });

  test('연결 끊기는 진행 중 PUT 다음 DELETE를 보내고 다음 로그인 자동 등록을 막는다', () async {
    final gate = Completer<void>();
    final fixture = ApiFixture()..pushPutGate = gate;
    final push = _WidgetPushMessaging(permissionGranted: true);
    final controller = AppController(fixture.api, pushMessaging: push);
    addTearDown(controller.dispose);
    addTearDown(push.close);
    await controller.login('member', 'pass123!');
    await Future<void>.delayed(Duration.zero);
    final disconnect = controller.disconnectPushInstallation();
    push.registered.add('late-fid');
    expect(fixture.pushRequests.map((r) => r.method), ['PUT']);
    gate.complete();
    await disconnect;
    final requests = fixture.pushRequests.toList();
    expect(requests.map((r) => r.method), ['PUT', 'DELETE']);
    expect(requests.last.url.queryParameters['confirm'], 'true');
    expect(requests.last.url.path, requests.first.url.path);
    expect(
      controller.pushRegistrationStatus,
      PushRegistrationStatus.disconnected,
    );
    expect(controller.pushInstallationId, isNull);

    await controller.logout();
    await controller.login('member', 'pass123!');
    await Future<void>.delayed(Duration.zero);
    expect(fixture.pushRequests, hasLength(2));
    expect(
      controller.pushRegistrationStatus,
      PushRegistrationStatus.disconnected,
    );
    await controller.retryPushRegistration();
    await Future<void>.delayed(Duration.zero);
    expect(fixture.pushRequests.last.method, 'PUT');
    expect(fixture.pushRequests.last.url.path, requests.first.url.path);
    expect(
      controller.pushRegistrationStatus,
      PushRegistrationStatus.registered,
    );
  });

  testWidgets('연결 해제 실패는 재시작 후에도 표시하고 같은 UUID로 다시 해제할 수 있다', (tester) async {
    final firstFixture = ApiFixture();
    final firstPush = _WidgetPushMessaging(permissionGranted: true);
    final firstController = AppController(
      firstFixture.api,
      pushMessaging: firstPush,
    );
    await firstController.login('member', 'pass123!');
    await tester.pump();
    final installationPath = firstFixture.pushRequests.single.url.path;
    firstFixture.pushStatus = 503;
    await firstController.disconnectPushInstallation();
    expect(
      firstController.pushRegistrationStatus,
      PushRegistrationStatus.failed,
    );
    expect(firstController.pushDisconnectionPending, isTrue);
    firstController.dispose();
    await firstPush.close();

    final fixture = ApiFixture();
    final push = _WidgetPushMessaging(permissionGranted: true);
    addTearDown(push.close);
    await start(tester, fixture, pushMessaging: push);
    await login(tester);
    expect(fixture.pushRequests, isEmpty);
    expect(push.permissionRequests, 0);
    await tester.tap(find.byKey(const ValueKey('nav-3')));
    await tester.pumpAndSettle();
    expect(find.textContaining('이전 알림 연결 해제 요청이 완료되지 않았습니다.'), findsOneWidget);
    final disconnect = find.byKey(
      const ValueKey('disconnect-push-registration'),
    );
    await tester.ensureVisible(disconnect);
    await tester.tap(disconnect);
    await tester.pumpAndSettle();
    expect(fixture.pushRequests.single.method, 'DELETE');
    expect(fixture.pushRequests.single.url.path, installationPath);
    expect(find.text('공지사항 알림 연결'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('disconnect-push-registration')),
      findsNothing,
    );
  });

  testWidgets('차량 추가와 수정은 회원 로그인 세션으로 API를 호출한다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await login(tester);
    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('차량 등록 · 변경'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('차량 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('plate-number')),
      '77다7777',
    );
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(find.text('77다7777'), findsOneWidget);
    expect(
      fixture.requests.where((r) => r.url.path == '/post_vehicle').length,
      1,
    );
    await tester.tap(find.byTooltip('차량 정보 수정').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('plate-number')),
      '88라8888',
    );
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(find.text('88라8888'), findsOneWidget);
    final patch = fixture.requests.singleWhere(
      (r) => r.url.path == '/patch_vehicle',
    );
    expect(patch.method, 'PATCH');
    expect(patch.url.queryParameters['vehicleId'], '33');
  });

  testWidgets('차량 위치는 seatId로 실제 층·구역을 찾아 지도에 표시한다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await login(tester);
    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 차 위치 확인'));
    await tester.pumpAndSettle();
    expect(find.text('B1 · A-01'), findsOneWidget);
    expect(find.text('테스트점 · A구역'), findsOneWidget);
    expect(find.text('2시간 15분'), findsOneWidget);
    expect(find.text('2026.12.26 10:00'), findsOneWidget);
    await tester.ensureVisible(find.text('지도에서 보기'));
    await tester.tap(find.text('지도에서 보기'));
    await tester.pumpAndSettle();
    expect(find.text('B1 · A-01'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('차량 등록 · 변경'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12나3456'));
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 차 위치 확인'));
    await tester.pumpAndSettle();
    expect(find.text('현재 주차 중인 차량이 아닙니다.'), findsOneWidget);
    expect(find.byKey(const ValueKey('car-parking-stay')), findsNothing);
    expect(find.text('지도에서 보기'), findsNothing);
  });

  testWidgets('입차 기록이 있으면 주차면 확인 전에도 주차 시간을 표시한다', (tester) async {
    final fixture = ApiFixture()..firstVehicleSeat = null;
    await start(tester, fixture);
    await login(tester);
    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 차 위치 확인'));
    await tester.pumpAndSettle();
    expect(find.text('입차가 확인되었습니다.\n주차 위치는 아직 확인되지 않았습니다.'), findsOneWidget);
    expect(find.text('2시간 15분'), findsOneWidget);
    expect(find.text('지도에서 보기'), findsNothing);
  });

  testWidgets('시간 조회 실패는 위치를 유지하고 재조회하면 시간을 복구한다', (tester) async {
    final fixture = ApiFixture()..failParkingLookup = true;
    await start(tester, fixture);
    await login(tester);
    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 차 위치 확인'));
    await tester.pumpAndSettle();
    expect(find.text('B1 · A-01'), findsOneWidget);
    expect(find.text('테스트점 · A구역'), findsOneWidget);
    expect(find.byKey(const ValueKey('car-parking-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('car-parking-stay')), findsNothing);
    fixture.failParkingLookup = false;
    await tester.ensureVisible(find.text('내 차 위치 확인'));
    await tester.tap(find.text('내 차 위치 확인'));
    await tester.pumpAndSettle();
    expect(find.text('2시간 15분'), findsOneWidget);
    expect(find.byKey(const ValueKey('car-parking-error')), findsNothing);
  });

  testWidgets('차량 변경 후 도착한 이전 차량의 주차 시간은 표시하지 않는다', (tester) async {
    final gate = Completer<void>();
    final fixture = ApiFixture()..parkingGate = gate;
    await start(tester, fixture);
    await login(tester);
    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 차 위치 확인'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12나3456').last);
    await tester.pumpAndSettle();
    fixture.parkingGate = null;
    await tester.tap(find.text('내 차 위치 확인'));
    await tester.pumpAndSettle();
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('현재 주차 중인 차량이 아닙니다.'), findsOneWidget);
    expect(find.byKey(const ValueKey('car-parking-stay')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('보호 API의 401은 차량 등록 화면을 닫고 재로그인을 요구한다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await login(tester);
    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('차량 등록 · 변경'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('차량 추가'));
    await tester.pumpAndSettle();
    fixture.expired = true;
    await tester.enterText(
      find.byKey(const ValueKey('plate-number')),
      '77다7777',
    );
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(find.text('로그인이 만료되었습니다. 다시 로그인해주세요.'), findsOneWidget);
    expect(find.byKey(const ValueKey('login-id')), findsOneWidget);
    expect(fixture.api.token, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('저장 후 목록 조회 실패를 재시도해도 차량을 중복 생성하지 않는다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await login(tester);
    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('차량 등록 · 변경'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('차량 추가'));
    await tester.pumpAndSettle();
    fixture.failVehicleRefresh = true;
    await tester.enterText(
      find.byKey(const ValueKey('plate-number')),
      '77다7777',
    );
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(find.text('차량 정보는 저장되었습니다. 목록을 다시 불러와주세요.'), findsOneWidget);
    fixture.failVehicleRefresh = false;
    await tester.tap(find.text('목록 다시 불러오기'));
    await tester.pumpAndSettle();
    expect(
      fixture.requests.where((r) => r.url.path == '/post_vehicle').length,
      1,
    );
    expect(find.text('77다7777'), findsOneWidget);
  });

  testWidgets('회원탈퇴 확인을 취소하면 요청 없이 로그인 상태를 유지한다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await login(tester);
    await openWithdrawal(tester);
    expect(find.text('탈퇴하기'), findsOneWidget);
    expect(
      fixture.requests.where((r) => r.url.path == '/delete_member'),
      isEmpty,
    );
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(
      fixture.requests.where((r) => r.url.path == '/delete_member'),
      isEmpty,
    );
    expect(fixture.api.token, 'test-access');
    expect(find.text('김테스트님, 반가워요.'), findsOneWidget);
  });

  testWidgets('탈퇴 204 응답 후 토큰을 비우고 초기화된 로그인 화면으로 돌아간다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture, width: 320);
    await login(tester);
    await openWithdrawal(tester);
    await tester.tap(find.byKey(const ValueKey('withdraw-confirm')));
    await tester.pumpAndSettle();
    final request = fixture.requests.singleWhere(
      (r) => r.url.path == '/delete_member',
    );
    expect(request.method, 'DELETE');
    expect(request.url.queryParameters['memberId'], '7');
    expect(request.headers['Authorization'], 'Bearer test-access');
    expect(request.body, isEmpty);
    expect(fixture.api.token, isNull);
    expect(find.text('회원탈퇴가 완료되었습니다.'), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-4')), findsNothing);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('login-id')))
          .controller!
          .text,
      isEmpty,
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('login-password')))
          .controller!
          .text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.widgetWithText(TextButton, '회원가입'));
    await tester.tap(find.widgetWithText(TextButton, '회원가입'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    expect(find.text('회원탈퇴가 완료되었습니다.'), findsNothing);
  });

  testWidgets('탈퇴 실패 시 오류를 알리고 로그인 상태와 재시도 버튼을 유지한다', (tester) async {
    final fixture = ApiFixture()..withdrawalStatus = 403;
    await start(tester, fixture);
    await login(tester);
    await openWithdrawal(tester);
    await tester.tap(find.byKey(const ValueKey('withdraw-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('회원탈퇴를 처리할 수 없습니다.'), findsOneWidget);
    expect(fixture.api.token, 'test-access');
    expect(find.text('김테스트님, 반가워요.'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(const ValueKey('withdraw-member')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('탈퇴 요청에서 401을 받으면 만료 안내와 함께 로그인 화면으로 돌아간다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await login(tester);
    await openWithdrawal(tester);
    fixture.expired = true;
    await tester.tap(find.byKey(const ValueKey('withdraw-confirm')));
    await tester.pumpAndSettle();
    expect(fixture.api.token, isNull);
    expect(find.text('로그인이 만료되었습니다. 다시 로그인해주세요.'), findsOneWidget);
    expect(find.text('회원탈퇴가 완료되었습니다.'), findsNothing);
    expect(find.byKey(const ValueKey('login-id')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('탈퇴 처리 중 중복 요청과 로그아웃을 막는다', (tester) async {
    final gate = Completer<void>();
    final fixture = ApiFixture()..withdrawalGate = gate;
    await start(tester, fixture);
    await login(tester);
    await openWithdrawal(tester);
    await tester.tap(find.byKey(const ValueKey('withdraw-confirm')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester
          .widget<TextButton>(find.byKey(const ValueKey('withdraw-member')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '로그아웃'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey('withdraw-member')));
    await tester.pump();
    expect(
      fixture.requests.where((r) => r.url.path == '/delete_member').length,
      1,
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('회원탈퇴가 완료되었습니다.'), findsOneWidget);
  });

  test('지점·층·구역·주차면의 운영 상태와 UNKNOWN을 빈자리 집계에 반영한다', () async {
    final fixture = ApiFixture();
    fixture.api.token = 'test-access';
    final branches = await fixture.api.getBranches();
    final parking = await fixture.api.getParking(branches.single);
    expect(parking.floors[0].emptyCount, 1);
    expect(parking.floors[1].emptyCount, 0);
    expect(parking.floors[0].zones[1].emptyCount, 0);
    expect(parking.locate(3)?.seat.statusLabel, '확인 중');
    fixture.api.close();
  });

  test('로그아웃해도 기기 해제 없이 등록과 UUID를 유지하고 재실행 후 같은 UUID를 사용한다', () async {
    SharedPreferences.setMockInitialValues({});
    final fixture = ApiFixture();
    final push = _WidgetPushMessaging(permissionGranted: true);
    final controller = AppController(fixture.api, pushMessaging: push);
    addTearDown(controller.dispose);
    addTearDown(push.close);

    await controller.login('member', 'pass123!');
    await Future<void>.delayed(Duration.zero);
    final registration = fixture.pushRequests.single;
    expect(
      controller.pushRegistrationStatus,
      PushRegistrationStatus.registered,
    );
    expect(controller.pushInstallationId, registration.url.pathSegments.last);
    expect(registration.method, 'PUT');
    expect(registration.headers['Authorization'], 'Bearer test-access');
    expect(jsonDecode(registration.body), {
      'fid': 'initial-fid',
      'platform': 'ANDROID',
    });
    expect(
      registration.url.pathSegments.last,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );

    push.registered.add('refreshed-fid');
    await Future<void>.delayed(Duration.zero);
    expect(fixture.pushRequests.last.url, registration.url);
    expect(jsonDecode(fixture.pushRequests.last.body)['fid'], 'refreshed-fid');

    final registrationCount = fixture.pushRequests.length;
    await controller.logout();
    expect(fixture.pushRequests, hasLength(registrationCount));
    expect(
      fixture.pushRequests.where((request) => request.method == 'DELETE'),
      isEmpty,
    );
    expect(
      (await SharedPreferences.getInstance()).getString('push.installationId'),
      registration.url.pathSegments.last,
    );
    expect(fixture.api.token, isNull);
    expect(controller.pushRegistrationStatus, PushRegistrationStatus.idle);
    expect(controller.pushInstallationId, isNull);

    // Reinitialize the preferences cache from persisted values.
    final saved = await SharedPreferences.getInstance();
    SharedPreferences.setMockInitialValues({
      for (final key in saved.getKeys()) key: saved.get(key)!,
    });
    final restartedFixture = ApiFixture();
    final restartedPush = _WidgetPushMessaging(permissionGranted: true);
    final restarted = AppController(
      restartedFixture.api,
      pushMessaging: restartedPush,
    );
    addTearDown(restarted.dispose);
    addTearDown(restartedPush.close);
    await restarted.login('second-member', 'pass123!');
    await Future<void>.delayed(Duration.zero);
    expect(restartedFixture.pushRequests.single.url, registration.url);
  });

  test('알림 권한을 거부해도 로그인하고 기기 등록은 요청하지 않는다', () async {
    SharedPreferences.setMockInitialValues({});
    final fixture = ApiFixture();
    final push = _WidgetPushMessaging();
    final controller = AppController(fixture.api, pushMessaging: push);
    addTearDown(controller.dispose);
    addTearDown(push.close);

    await controller.login('member', 'pass123!');
    expect(controller.loggedIn, isTrue);
    expect(fixture.api.token, 'test-access');
    push.registered.add('unrequested-fid');
    await Future<void>.delayed(Duration.zero);
    expect(push.registerCalls, 0);
    expect(fixture.pushRequests, isEmpty);
    expect(
      controller.pushRegistrationStatus,
      PushRegistrationStatus.permissionDenied,
    );
  });

  test('등록 실패를 표시하고 다시 등록하면 같은 UUID로 복구한다', () async {
    SharedPreferences.setMockInitialValues({});
    final fixture = ApiFixture()..pushStatus = 503;
    final push = _WidgetPushMessaging(permissionGranted: true);
    final controller = AppController(fixture.api, pushMessaging: push);
    addTearDown(controller.dispose);
    addTearDown(push.close);

    await controller.login('member', 'pass123!');
    await Future<void>.delayed(Duration.zero);
    final firstUrl = fixture.pushRequests.single.url;
    expect(controller.loggedIn, isTrue);
    expect(controller.pushRegistrationStatus, PushRegistrationStatus.failed);
    expect(controller.pushRegistrationError, isNotEmpty);

    fixture.pushStatus = 204;
    await controller.retryPushRegistration();
    await Future<void>.delayed(Duration.zero);
    expect(fixture.pushRequests, hasLength(2));
    expect(fixture.pushRequests.last.url, firstUrl);
    expect(
      controller.pushRegistrationStatus,
      PushRegistrationStatus.registered,
    );
    expect(controller.pushRegistrationError, isNull);
  });

  test('기기 등록에서 401을 받아도 기존 회원 세션을 유지한다', () async {
    SharedPreferences.setMockInitialValues({});
    final fixture = ApiFixture()..pushStatus = 401;
    final push = _WidgetPushMessaging(permissionGranted: true);
    final controller = AppController(fixture.api, pushMessaging: push);
    addTearDown(controller.dispose);
    addTearDown(push.close);

    await controller.login('member', 'pass123!');
    await Future<void>.delayed(Duration.zero);
    expect(fixture.pushRequests.single.method, 'PUT');
    expect(controller.loggedIn, isTrue);
    expect(fixture.api.token, 'test-access');
  });

  test('계정 전환 시 기기를 삭제하지 않고 이전 PUT이 끝난 뒤 같은 UUID에 새 회원을 등록한다', () async {
    SharedPreferences.setMockInitialValues({});
    final gate = Completer<void>();
    final fixture = ApiFixture()..pushPutGate = gate;
    final push = _WidgetPushMessaging(permissionGranted: true);
    final controller = AppController(fixture.api, pushMessaging: push);
    addTearDown(controller.dispose);
    addTearDown(push.close);

    await controller.login('member', 'pass123!');
    await Future<void>.delayed(Duration.zero);
    final logout = controller.logout();
    push.registered.add('stale-fid');
    final secondLogin = controller.login('second-member', 'pass123!');
    expect(fixture.pushRequests.single.method, 'PUT');
    expect(fixture.api.token, isNull);

    gate.complete();
    await logout;
    await secondLogin;
    await Future<void>.delayed(Duration.zero);
    final requests = fixture.pushRequests.toList();
    expect(requests.map((r) => r.method), ['PUT', 'PUT']);
    expect(requests.map((r) => r.headers['Authorization']), [
      'Bearer test-access',
      'Bearer second-access',
    ]);
    expect(requests.map((r) => r.url).toSet(), hasLength(1));
    expect(jsonDecode(requests.last.body)['fid'], 'initial-fid');
  });
}
