import 'dart:convert';

import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/models.dart';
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
  test('appeal: prompt forbids training through pain; reply parses', () async {
    late http.Request sent;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        sent = req;
        return http.Response(
          _reply(jsonEncode({'outcome': 'excused', 'reply': 'Rest.'})),
          200,
        );
      }),
    );
    final r = await brain.appeal({
      'appeal': {'text': 'Fever.'},
    });
    expect(r!.outcome, AppealOutcome.excused);
    expect(r.reply, 'Rest.');
    expect(sent.body, contains('never order training through pain'));
    expect(sent.body, contains('seeing a doctor'));
  });

  test('orders and review prompts explain excused days', () async {
    final bodies = <String>[];
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        bodies.add(req.body);
        return http.Response(
          _reply(jsonEncode({'brief': 'x', 'rank': 'e', 'reason': 'r'})),
          200,
        );
      }),
    );
    await brain.dailyOrders({});
    await brain.rankReview({});
    expect(bodies, hasLength(2));
    for (final b in bodies) {
      expect(b, contains('rest day the System approved'));
    }
  });

  test('Noop brain: appeal is null', () async {
    expect(await const NoopSystemBrain().appeal({}), isNull);
  });

  test('no key: no network, null result', () async {
    var calls = 0;
    final brain = GeminiSystemBrain(
      apiKey: '',
      client: MockClient((_) async {
        calls++;
        return http.Response('', 200);
      }),
    );
    expect(await brain.dailyOrders({}), isNull);
    expect(calls, 0);
  });

  test('parses and clamps a directive', () async {
    late http.Request sent;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        sent = req;
        return http.Response(
          _reply(jsonEncode({'brief': 'Move.', 'repScale': 3})),
          200,
        );
      }),
    );
    final o = await brain.dailyOrders({'streak': 2});
    expect(o!.directive.brief, 'Move.');
    expect(sent.headers['x-goog-api-key'], 'k');
    expect(sent.url.path, contains(geminiSmartModel));
  });

  test('HTTP error and malformed JSON yield null', () async {
    final failing = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((_) async => http.Response('quota', 429)),
    );
    expect(await failing.dailyOrders({}), isNull);
    expect(await failing.verdict({}), isNull);
    final garbage = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((_) async => http.Response(_reply('not json'), 200)),
    );
    expect(await garbage.dailyOrders({}), isNull);
  });

  test('verdict text is returned trimmed', () async {
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient(
        (_) async => http.Response(_reply('  Adequate.  '), 200),
      ),
    );
    expect(await brain.verdict({}), 'Adequate.');
  });

  test('retries overloaded responses, then succeeds', () async {
    var calls = 0;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [Duration.zero, Duration.zero],
      client: MockClient((_) async {
        calls++;
        return calls < 3
            ? http.Response('overloaded', 503)
            : http.Response(_reply('Noted.'), 200);
      }),
    );
    expect(await brain.verdict({}), 'Noted.');
    expect(calls, 3);
  });

  test('rank review parses rank and rulebook', () async {
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient(
        (_) async => http.Response(
          _reply(
            jsonEncode({'rank': 'b', 'reason': 'Earned.', 'rulebook': 'R'}),
          ),
          200,
        ),
      ),
    );
    final r = await brain.rankReview({});
    expect(r!.rank, Rank.b);
    expect(r.rulebook, 'R');
  });

  test('orders fall back to the fast model when the smart one fails', () async {
    final paths = <String>[];
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [Duration.zero],
      client: MockClient((req) async {
        paths.add(req.url.path);
        return req.url.path.contains(geminiSmartModel)
            ? http.Response('overloaded', 503)
            : http.Response(_reply(jsonEncode({'brief': 'Lite.'})), 200);
      }),
    );
    final o = await brain.dailyOrders({});
    expect(o!.directive.brief, 'Lite.');
    // Smart model tried once (no retries), then the fast model.
    expect(paths, hasLength(2));
    expect(paths.first, contains(geminiSmartModel));
    expect(paths.last, contains(geminiFastModel));
  });

  test('verdict uses only the fast model', () async {
    late http.Request sent;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        sent = req;
        return http.Response(_reply('Fine.'), 200);
      }),
    );
    await brain.verdict({});
    expect(sent.url.path, contains(geminiFastModel));
  });

  test('prompts use exercise records, not ladders', () async {
    final bodies = <String>[];
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        bodies.add(req.body);
        return http.Response(
          _reply(jsonEncode({'rank': 'b', 'reason': 'x'})),
          200,
        );
      }),
    );
    await brain.dailyOrders({});
    await brain.rankReview({});
    expect(bodies[0], contains('Reuse the exact name'));
    expect(bodies[0], contains('No cheerleading'));
    expect(bodies[0], contains('awakening: 10 minutes or less'));
    expect(bodies[0], contains('vary daily'));
    expect(bodies[1], contains('Judge by exercises records'));
  });

  test('orders prompt asks for a movement target raised ~500/week', () async {
    late String body;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        body = req.body;
        return http.Response(
          _reply(
            jsonEncode({
              'brief': 'x',
              'quest': {},
              'movement': {'steps': 7000, 'label': 'Walk 7,000 steps'},
            }),
          ),
          200,
        );
      }),
    );
    final o = await brain.dailyOrders({});
    expect(body, contains('movement'));
    expect(body, contains('+500'));
    expect(body, contains('8,000-10,000'));
    expect(o!.movement, const Movement(steps: 7000, label: 'Walk 7,000 steps'));
  });
}
