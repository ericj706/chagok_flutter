import 'dart:async';
import 'dart:convert';

import 'package:chagok_app/data/models.dart';
import 'package:chagok_app/data/parking_api.dart';
import 'package:chagok_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class ApiFixture {
  final requests = <http.Request>[];
  bool expired = false;
  bool signupConflict = false;
  bool failVehicleRefresh = false;
  int withdrawalStatus = 204;
  Completer<void>? withdrawalGate;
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
    branchIds: [1],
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
        return response({
          'token': 'test-access',
          'role': 'ROLE_MEMBER',
          'id': 7,
        });
      }
      if (expired || request.headers['Authorization'] != 'Bearer test-access') {
        return response({'message': '로그인이 필요합니다.'}, 401);
      }
      if (path == '/delete_member') {
        await withdrawalGate?.future;
        if (withdrawalStatus != 204) {
          return response({'message': '회원탈퇴를 처리할 수 없습니다.'}, withdrawalStatus);
        }
        return http.Response('', 204);
      }
      return switch (path) {
        '/auth/user' => response({'id': 7, 'role': 'ROLE_MEMBER'}),
        '/get_member' => response({
          'memberId': 7,
          'loginId': 'member',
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
          'seatId': request.url.queryParameters['vehicleId'] == '31' ? 1 : null,
        }),
        '/get_branch' => response({
          'branchId': 1,
          'name': '테스트점',
          'address': '서울',
          'status': 'OPERATING',
        }),
        '/get_floorAll' => response([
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
              _seat(1, 'A-01', 'EMPTY'),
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

Future<void> start(
  WidgetTester tester,
  ApiFixture fixture, {
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MyApp(api: fixture.api));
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

Future<void> selectTab(WidgetTester tester, int tab) async {
  final menu = find.byType(DrawerButton);
  if (menu.evaluate().isNotEmpty) {
    await tester.tap(menu);
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(ValueKey('nav-$tab')));
  await tester.pumpAndSettle();
}

Future<void> openWithdrawal(WidgetTester tester) async {
  await selectTab(tester, 4);
  await tester.ensureVisible(find.byKey(const ValueKey('withdraw-member')));
  await tester.tap(find.byKey(const ValueKey('withdraw-member')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('넓은 화면의 사이드바와 층별 메뉴를 접고 선택할 수 있다', (tester) async {
    await start(tester, ApiFixture(), width: 1000);
    await login(tester);
    final secondFloor = find.byKey(const ValueKey(('sidebar-floor', 12)));
    await tester.tap(find.byTooltip('층별 메뉴 접기'));
    await tester.pumpAndSettle();
    expect(secondFloor, findsNothing);
    await tester.tap(find.byTooltip('층별 메뉴 펼치기'));
    await tester.pumpAndSettle();
    await tester.tap(secondFloor);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const ValueKey('floor-B2')))
          .selected,
      isTrue,
    );
    await tester.tap(find.byTooltip('사이드바 접기'));
    await tester.pumpAndSettle();
    expect(secondFloor, findsNothing);
    await tester.tap(find.byTooltip('사이드바 펼치기'));
    await tester.pumpAndSettle();
    expect(secondFloor, findsOneWidget);
  });

  testWidgets('좁은 화면에서 층을 선택하면 사이드바가 닫힌다', (tester) async {
    await start(tester, ApiFixture(), width: 320);
    await login(tester);
    final secondFloor = find.byKey(const ValueKey(('sidebar-floor', 12)));
    expect(secondFloor, findsNothing);
    await tester.tap(find.byType(DrawerButton));
    await tester.pumpAndSettle();
    await tester.tap(secondFloor);
    await tester.pumpAndSettle();
    expect(secondFloor, findsNothing);
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const ValueKey('floor-B2')))
          .selected,
      isTrue,
    );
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
      await selectTab(tester, tab);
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
    await selectTab(tester, 4);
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

  testWidgets('차량 추가와 수정은 회원 로그인 세션으로 API를 호출한다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await login(tester);
    await selectTab(tester, 4);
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
    await selectTab(tester, 2);
    await tester.tap(find.text('내 차 위치 확인'));
    await tester.pumpAndSettle();
    expect(find.text('테스트점 · B1 · A구역 · A-01'), findsOneWidget);
    await tester.tap(find.text('지도에서 보기'));
    await tester.pumpAndSettle();
    expect(find.text('B1 · A-01'), findsOneWidget);
    await selectTab(tester, 4);
    await tester.tap(find.text('차량 등록 · 변경'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12나3456'));
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();
    await selectTab(tester, 2);
    await tester.tap(find.text('내 차 위치 확인'));
    await tester.pumpAndSettle();
    expect(find.text('주차 위치가 아직 확인되지 않았습니다.'), findsOneWidget);
    expect(find.text('지도에서 보기'), findsNothing);
  });

  testWidgets('보호 API의 401은 차량 등록 화면을 닫고 재로그인을 요구한다', (tester) async {
    final fixture = ApiFixture();
    await start(tester, fixture);
    await login(tester);
    await selectTab(tester, 4);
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
    await selectTab(tester, 4);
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
}
