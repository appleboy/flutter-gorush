import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gorush/src/gorush/gorush_client.dart';
import 'package:gorush/src/gorush/models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  group('PushNotification.toJson', () {
    test('FCM omits APNs-only fields', () {
      final json = const PushNotification(
        platform: PushPlatform.fcm,
        tokens: ['t1'],
        title: 'Hi',
        message: 'Body',
        topic: 'com.example',
        data: {'k': 'v'},
      ).toJson();

      expect(json, {
        'platform': 2,
        'tokens': ['t1'],
        'title': 'Hi',
        'message': 'Body',
        'data': {'k': 'v'},
      });
    });

    test('APNs sets topic and gateway', () {
      final dev = const PushNotification(
        platform: PushPlatform.apns,
        tokens: ['t'],
        message: 'm',
        topic: 'com.appleboy.gorush',
      ).toJson();
      expect(dev['platform'], 1);
      expect(dev['topic'], 'com.appleboy.gorush');
      expect(dev['development'], true);
      expect(dev.containsKey('production'), isFalse);

      final prod = const PushNotification(
        platform: PushPlatform.apns,
        tokens: ['t'],
        production: true,
      ).toJson();
      expect(prod['production'], true);
      expect(prod.containsKey('development'), isFalse);
    });

    test('blank strings are dropped', () {
      final json = const PushNotification(
        platform: PushPlatform.fcm,
        tokens: ['t'],
        title: '  ',
        message: '',
      ).toJson();
      expect(json.containsKey('title'), isFalse);
      expect(json.containsKey('message'), isFalse);
    });
  });

  group('GorushClient', () {
    test('normalizes the base URL', () {
      expect(
        GorushClient(baseUrl: 'localhost:8088/').baseUri.toString(),
        'http://localhost:8088',
      );
      expect(
        GorushClient(baseUrl: 'https://push.example.com/gorush/').baseUri.path,
        '/gorush',
      );
    });

    test('push sends JSON with bearer token and parses response', () async {
      late http.Request captured;
      final client = GorushClient(
        baseUrl: 'http://gorush.test/prefix',
        bearerToken: ' secret ',
        httpClient: MockClient((req) async {
          captured = req;
          return _json({
            'success': 'ok',
            'counts': 1,
            'logs': [
              {
                'type': 'failed-push',
                'platform': 'android',
                'token': 't1',
                'message': 'm',
                'error': 'invalid token',
              },
            ],
          });
        }),
      );

      final res = await client.push(
        const PushRequest([
          PushNotification(platform: PushPlatform.fcm, tokens: ['t1']),
        ]),
      );

      expect(captured.method, 'POST');
      expect(captured.url.toString(), 'http://gorush.test/prefix/api/push');
      expect(captured.headers['Authorization'], 'Bearer secret');
      expect(captured.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(captured.body), {
        'notifications': [
          {
            'platform': 2,
            'tokens': ['t1'],
          },
        ],
      });
      expect(res.counts, 1);
      expect(res.logs.single.error, 'invalid token');
    });

    test('omits Authorization when no token', () async {
      late http.Request captured;
      final client = GorushClient(
        baseUrl: 'http://gorush.test',
        httpClient: MockClient((req) async {
          captured = req;
          return _json({'version': 'v1.20.0'});
        }),
      );
      expect(await client.version(), 'v1.20.0');
      expect(captured.headers.containsKey('Authorization'), isFalse);
    });

    test('maps gorush error body to GorushException', () async {
      final client = GorushClient(
        baseUrl: 'http://gorush.test',
        httpClient: MockClient(
          (_) async => _json({
            'code': 401,
            'message': 'Unauthorized: missing or invalid bearer token.',
          }, 401),
        ),
      );

      await expectLater(
        client.appStats(),
        throwsA(
          isA<GorushException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.isUnauthorized, 'isUnauthorized', true)
              .having((e) => e.message, 'message', contains('bearer token')),
        ),
      );
    });

    test('wraps transport errors', () async {
      final client = GorushClient(
        baseUrl: 'http://gorush.test',
        httpClient: MockClient((_) async => throw http.ClientException('boom')),
      );
      await expectLater(
        client.health(),
        throwsA(
          isA<GorushException>().having(
            (e) => e.statusCode,
            'statusCode',
            isNull,
          ),
        ),
      );
    });

    test('parses app stats', () async {
      final client = GorushClient(
        baseUrl: 'http://gorush.test',
        httpClient: MockClient(
          (_) async => _json({
            'version': 'v1.20.0',
            'busy_workers': 1,
            'success_tasks': 150,
            'failure_tasks': 5,
            'submitted_tasks': 155,
            'total_count': 155,
            'ios': {'push_success': 80, 'push_error': 2},
            'android': {'push_success': 70, 'push_error': 3},
            'huawei': {'push_success': 0, 'push_error': 0},
          }),
        ),
      );
      final stats = await client.appStats();
      expect(stats.submittedTasks, 155);
      expect(stats.ios.success, 80);
      expect(stats.android.error, 3);
    });

    test('toCurl redacts the bearer token by default', () {
      final client = GorushClient(
        baseUrl: 'http://gorush.test',
        bearerToken: 'secret',
      );
      const req = PushRequest([
        PushNotification(
          platform: PushPlatform.fcm,
          tokens: ['t'],
          message: "it's",
        ),
      ]);
      final curl = client.toCurl(req);
      expect(curl, contains(r'Bearer $GORUSH_TOKEN'));
      expect(curl, isNot(contains('secret')));
      expect(curl, contains(r"it'\''s"));
      expect(client.toCurl(req, redactToken: false), contains('Bearer secret'));
    });
  });
}
