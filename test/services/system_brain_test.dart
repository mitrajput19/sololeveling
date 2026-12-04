import 'dart:convert';

import 'package:arise/domain/system_directive.dart';
import 'package:arise/services/system_brain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String _reply(String text) => jsonEncode({
  'candidates': [
    {
      'content': {
        'parts': [
          {'text': text},
        ],
      },
    },
  ],
});

void main() {
  test('no key: no network, null result', () async {
    var calls = 0;
    final brain = GeminiSystemBrain(
      apiKey: '',
      client: MockClient((_) async {
        calls++;
        return http.Response('', 200);
      }),
    );
    expect(await brain.dailyDirective({}), isNull);
    expect(calls, 0);
  });

  test('parses and clamps a directive', () async {
    late http.Request sent;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      client: MockClient((req) async {
        sent = req;
        return http.Response(
          _reply(jsonEncode({'brief': 'Move.', 'repScale': 3})),
          200,
        );
      }),
    );
    final d = await brain.dailyDirective({'streak': 2});
    expect(d!.brief, 'Move.');
    expect(d.repScale, maxRepScale);
    expect(sent.headers['x-goog-api-key'], 'k');
    expect(sent.url.path, contains(geminiModel));
  });

  test('HTTP error and malformed JSON yield null', () async {
    final failing = GeminiSystemBrain(
      apiKey: 'k',
      client: MockClient((_) async => http.Response('quota', 429)),
    );
    expect(await failing.dailyDirective({}), isNull);
    expect(await failing.verdict({}), isNull);
    final garbage = GeminiSystemBrain(
      apiKey: 'k',
      client: MockClient((_) async => http.Response(_reply('not json'), 200)),
    );
    expect(await garbage.dailyDirective({}), isNull);
  });

  test('verdict text is returned trimmed', () async {
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      client: MockClient(
        (_) async => http.Response(_reply('  Adequate.  '), 200),
      ),
    );
    expect(await brain.verdict({}), 'Adequate.');
  });
}
