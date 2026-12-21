import 'dart:convert';

import 'package:chagok_app/data/parking_api.dart';
import 'package:chagok_app/ui/parking_chat.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('회원 인증 후 질문만 전달하고 규정 답변을 표시한다', (tester) async {
    final api = ParkingApi(
      baseUrl: 'http://example.test',
      client: MockClient((req) async {
        expect(req.url.path, '/chatbot/user');
        expect(req.headers['Authorization'], 'Bearer test');
        expect(jsonDecode(req.body), {'message': '무료 회차 시간은?'});
        return http.Response.bytes(
          utf8.encode(jsonEncode({'answer': '입차 후 30분 이내입니다.'})),
          200,
        );
      }),
    )..token = 'test';
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: ParkingChat(api: api)));
    await tester.enterText(find.byType(TextField), '무료 회차 시간은?');
    await tester.tap(find.byTooltip('보내기'));
    await tester.pumpAndSettle();
    expect(find.text('입차 후 30분 이내입니다.'), findsOneWidget);
  });

  testWidgets('후속 질문에는 이전 질문과 답변을 함께 보낸다', (tester) async {
    final bodies = <Object?>[];
    final api = ParkingApi(
      baseUrl: 'http://example.test',
      client: MockClient((req) async {
        bodies.add(jsonDecode(req.body));
        final answer = bodies.length == 1 ? '10분당 200원입니다.' : '30분 이내는 무료입니다.';
        return http.Response.bytes(
          utf8.encode(jsonEncode({'answer': answer})),
          200,
        );
      }),
    )..token = 'test';
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: ParkingChat(api: api)));
    for (final question in ['40분 주차 요금은?', '40분 이전은?']) {
      await tester.enterText(find.byType(TextField), question);
      await tester.tap(find.byTooltip('보내기'));
      await tester.pumpAndSettle();
    }
    expect(bodies, [
      {'message': '40분 주차 요금은?'},
      {
        'message': '40분 이전은?',
        'history': [
          {'role': 'user', 'content': '40분 주차 요금은?'},
          {'role': 'assistant', 'content': '10분당 200원입니다.'},
        ],
      },
    ]);
    expect(find.text('30분 이내는 무료입니다.'), findsOneWidget);
  });
}
