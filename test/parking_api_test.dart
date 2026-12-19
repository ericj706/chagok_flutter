import 'dart:convert';

import 'package:chagok_app/data/parking_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const installationId = 'da959c04-141f-40d3-9422-c19c52803f1e';
  const installationPath = '/api/me/push-installations/$installationId';

  test('푸시 등록과 해제는 지정한 회원 JWT로 Spring 규격을 사용한다', () async {
    final requests = <http.Request>[];
    final api = ParkingApi(
      baseUrl: 'http://test:8080',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('', 204);
      }),
    )..token = 'next-member-jwt';
    addTearDown(api.close);

    await api.registerPushInstallation(
      installationId: installationId,
      fid: 'firebase-installation-id',
      platform: 'ANDROID',
      jwt: 'previous-member-jwt',
    );
    await api.unregisterPushInstallation(
      installationId: installationId,
      jwt: 'previous-member-jwt',
    );

    expect(requests.map((request) => request.method), ['PUT', 'DELETE']);
    for (final request in requests) {
      expect(request.url.path, installationPath);
      expect(request.headers['Authorization'], 'Bearer previous-member-jwt');
    }
    expect(jsonDecode(requests.first.body), {
      'fid': 'firebase-installation-id',
      'platform': 'ANDROID',
    });
    expect(requests.last.body, isEmpty);
    expect(api.token, 'next-member-jwt');
  });

  test('푸시 등록 요청의 401은 현재 로그인 JWT를 유지한다', () async {
    var unauthorizedCalls = 0;
    final api = ParkingApi(
      baseUrl: 'http://test:8080',
      client: MockClient((request) async => http.Response('', 401)),
    );
    api.token = 'member-jwt';
    api.onUnauthorized = () => unauthorizedCalls++;
    addTearDown(api.close);

    await expectLater(
      api.registerPushInstallation(
        installationId: installationId,
        fid: 'firebase-installation-id',
        platform: 'ANDROID',
        jwt: 'member-jwt',
      ),
      throwsA(
        isA<ApiException>().having((error) => error.status, 'status', 401),
      ),
    );

    expect(api.token, 'member-jwt');
    expect(unauthorizedCalls, 0);
  });
}
