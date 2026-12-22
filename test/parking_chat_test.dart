import 'dart:convert';

import 'package:chagok_app/data/parking_api.dart';
import 'package:chagok_app/ui/parking_chat.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

const _room = {
  'roomId': 'r1',
  'title': '무료 시간은?',
  'lastMessage': '30분 이내 무료입니다.',
  'questionCount': 2,
  'updatedAt': '2026-12-22 15:00',
};

const _roomMessages = {
  'roomId': 'r1',
  'messages': [
    {'id': 'q1', 'role': 'user', 'content': '무료 시간은?'},
    {'id': 'q1', 'role': 'assistant', 'content': '30분 이내 무료입니다.'},
    {'id': 'q2', 'role': 'user', 'content': 'VIP는?'},
    {'id': 'q2', 'role': 'assistant', 'content': '120분 무료입니다.'},
  ],
};

ParkingApi _api(Future<http.Response> Function(http.Request req) handler) =>
    ParkingApi(baseUrl: 'http://example.test', client: MockClient(handler))
      ..token = 'test';

void main() {
  testWidgets('대화방이 없으면 새 채팅으로 질문하고 서버가 정한 방번호를 받는다', (tester) async {
    final bodies = <Object?>[];
    final api = _api((req) async {
      expect(req.headers['Authorization'], 'Bearer test');
      if (req.method == 'GET' && req.url.path == '/chatbot/user/rooms') {
        return _json({'rooms': []});
      }
      if (req.method == 'POST') {
        expect(req.url.path, '/chatbot/user');
        bodies.add(jsonDecode(req.body));
        return _json({'answer': '입차 후 30분 이내입니다.', 'roomId': 'new1'});
      }
      expect(req.url.path, '/chatbot/user/rooms/new1');
      return _json({
        'roomId': 'new1',
        'messages': [
          {'id': 'a', 'role': 'user', 'content': '무료 회차 시간은?'},
          {'id': 'a', 'role': 'assistant', 'content': '입차 후 30분 이내입니다.'},
        ],
      });
    });
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: ParkingChat(api: api)));
    await tester.pumpAndSettle();
    for (final q in ['무료 회차 시간은?', '그럼 VIP는?']) {
      await tester.enterText(find.byType(TextField), q);
      await tester.tap(find.byTooltip('보내기'));
      await tester.pumpAndSettle();
    }
    expect(bodies, [
      {'message': '무료 회차 시간은?'},
      {'message': '그럼 VIP는?', 'roomId': 'new1'},
    ]);
  });

  testWidgets('들어오면 가장 최근 대화방을 이어서 보여 주고, 새 채팅은 빈 화면에서 시작한다', (tester) async {
    final api = _api((req) async {
      if (req.url.path == '/chatbot/user/rooms') return _json({'rooms': [_room]});
      expect(req.url.path, '/chatbot/user/rooms/r1');
      return _json(_roomMessages);
    });
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: ParkingChat(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('120분 무료입니다.'), findsOneWidget);

    await tester.tap(find.byTooltip('새 채팅'));
    await tester.pumpAndSettle();
    expect(find.text('120분 무료입니다.'), findsNothing);
    expect(find.text('주차 규정이 궁금하신가요?'), findsOneWidget);
  });

  testWidgets('보관함에서 이전 대화방을 다시 연다', (tester) async {
    var rooms = <Map<String, Object>>[];
    final api = _api((req) async {
      if (req.url.path == '/chatbot/user/rooms') return _json({'rooms': rooms});
      return _json(_roomMessages);
    });
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: ParkingChat(api: api)));
    await tester.pumpAndSettle();
    rooms = [_room];
    await tester.tap(find.byTooltip('보관함'));
    await tester.pumpAndSettle();
    expect(find.text('대화 보관함'), findsOneWidget);
    await tester.tap(find.text('무료 시간은?'));
    await tester.pumpAndSettle();
    expect(find.text('30분 이내 무료입니다.'), findsOneWidget);
  });

  testWidgets('말풍선을 길게 누르면 그 질문과 답변만 삭제한다', (tester) async {
    final requests = <String>[];
    var deleted = false;
    final api = _api((req) async {
      requests.add('${req.method} ${req.url.path}');
      if (req.url.path == '/chatbot/user/rooms') return _json({'rooms': [_room]});
      if (req.method == 'DELETE') return http.Response('', 204);
      final messages = (_roomMessages['messages'] as List)
          .where((m) => !deleted || (m as Map)['id'] != 'q2')
          .toList();
      return _json({'roomId': 'r1', 'messages': messages});
    });
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: ParkingChat(api: api)));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('VIP는?'));
    await tester.pumpAndSettle();
    deleted = true;
    await tester.tap(find.widgetWithText(TextButton, '삭제'));
    await tester.pumpAndSettle();
    expect(requests, contains('DELETE /chatbot/user/rooms/r1/messages/q2'));
    expect(find.text('VIP는?'), findsNothing);
    expect(find.text('120분 무료입니다.'), findsNothing);
    expect(find.text('30분 이내 무료입니다.'), findsOneWidget);
  });

  testWidgets('대화방 삭제를 확인하면 서버 기록과 화면을 비운다', (tester) async {
    final methods = <String>[];
    final api = _api((req) async {
      methods.add(req.method);
      if (req.method == 'DELETE') return http.Response('', 204);
      if (req.url.path == '/chatbot/user/rooms') return _json({'rooms': [_room]});
      return _json(_roomMessages);
    });
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: ParkingChat(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('대화방 삭제'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '삭제'));
    await tester.pumpAndSettle();
    expect(methods.last, 'DELETE');
    expect(find.text('30분 이내 무료입니다.'), findsNothing);
    expect(find.text('주차 규정이 궁금하신가요?'), findsOneWidget);
  });
}
