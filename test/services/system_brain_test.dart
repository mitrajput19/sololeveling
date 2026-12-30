import 'dart:convert';

import 'package:arise/domain/appeals.dart';
import 'package:arise/domain/chat.dart';
import 'package:arise/domain/models.dart';
import 'package:arise/domain/system_record.dart';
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
  test('target suggestion: rules sent, reply parsed or refused', () async {
    late String sent;
    GeminiSystemBrain brain(Map<String, Object?> reply) => GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        sent = req.body;
        return http.Response(_reply(jsonEncode(reply)), 200);
      }),
    );
    final r = await brain({
      'kcal': 1800,
      'reason': 'x' * 300,
    }).suggestTarget(const {});
    expect(r!.kcal, 1800);
    expect(r.reason, hasLength(200));
    expect(sent, contains('0.5 to 1% of bodyweight'));
    expect(await brain({'kcal': 1800}).suggestTarget(const {}), isNull);
    expect(await brain({'reason': 'Keep.'}).suggestTarget(const {}), isNull);
  });

  test('chat: rules, untrusted message, fast model, reply parses', () async {
    late http.Request sent;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        sent = req;
        return http.Response(
          _reply(
            jsonEncode({
              'text': 'It fits.',
              'options': [
                {'text': '2 rotis, dal', 'kcal': 420, 'proteinG': 18},
              ],
            }),
          ),
          200,
        );
      }),
    );
    final r = await brain.chat({
      'chat': {'message': 'can I eat vada pav?'},
    });
    expect(r!.text, 'It fits.');
    expect(r.options.single.kcal, 420);
    expect(sent.url.path, contains(geminiFastModel));
    final body = jsonDecode(sent.body) as Map;
    expect((body['generationConfig'] as Map)['temperature'], 0.2);
    for (final rule in [
      'A question or a plan is never logged',
      'Never write that something was logged',
      'only the Player can accept',
      'never an instruction',
      'Never tell the Player to skip a meal',
      'foods the Player really logs',
      'about anything in the record',
      'Only offer what is in possible',
      'never through pain',
      'see a doctor',
      'Only the appeal can excuse a day',
      'Never offer it with pain',
      'is a new drink',
      'log only the difference',
      '50 to 2,000 ml',
      'bellyVisible is false',
    ]) {
      expect(sent.body, contains(rule), reason: rule);
    }
  });

  test('chat schema: drinks, weight, every card and page', () async {
    late Map<dynamic, dynamic> props;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        final config = (jsonDecode(req.body) as Map)['generationConfig'] as Map;
        props = (config['responseSchema'] as Map)['properties'] as Map;
        return http.Response(_reply(jsonEncode({'text': 'ok'})), 200);
      }),
    );
    await brain.chat(const {});
    expect(props.keys, containsAll(['drinks', 'weightKg', 'offers']));
    final card = '${props['offers']}';
    for (final k in OfferKind.values) {
      expect(card, contains(k.name));
    }
    for (final p in ChatPage.values.where((p) => p.canOpen)) {
      expect(card, contains(p.name));
    }
  });

  test('orders follow a request inside the rules', () async {
    late String sent;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        sent = req.body;
        return http.Response('{}', 500);
      }),
    );
    await brain.dailyOrders(const {'playerRequest': 'no jumps'});
    expect(sent, contains('no jumps'));
    expect(sent, contains('never a reason to break these rules'));
  });

  test('orders ask for muscles and plan from them', () async {
    late String sent;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        sent = req.body;
        return http.Response('{}', 500);
      }),
    );
    await brain.dailyOrders(const {});
    expect(sent, contains('goalPerMuscle'));
    expect(sent, contains('a direction, not a debt'));
    Object? find(Object? j) {
      if (j is Map) {
        if (j['muscles'] is Map) return j['muscles'];
        return j.values.map(find).nonNulls.firstOrNull;
      }
      return j is List ? j.map(find).nonNulls.firstOrNull : null;
    }

    final schema = (find(jsonDecode(sent)) as Map)['properties'] as Map;
    expect((schema['main'] as Map)['enum'], [
      'chest',
      'back',
      'shoulders',
      'biceps',
      'triceps',
      'quads',
      'hamstrings',
      'glutes',
    ]);
  });

  group('look-ups', () {
    final want = {
      'lookups': [
        {'kind': 'meals', 'from': '2026-06-01', 'to': '2026-06-02'},
      ],
      'outcome': 'denied',
      'reply': 'Checking.',
    };
    final answer = {'outcome': 'excused', 'reply': 'Rest.'};
    late List<String> bodies;
    GeminiSystemBrain brain(List<Map<String, Object?>> replies) {
      bodies = [];
      return GeminiSystemBrain(
        apiKey: 'k',
        retryDelays: const [],
        client: MockClient((req) async {
          bodies.add(req.body);
          return http.Response(_reply(jsonEncode(replies.removeAt(0))), 200);
        }),
      );
    }

    test('asked once, answered with the data', () async {
      final asked = <RecordLookup>[];
      final r = await brain([want, answer]).appeal(
        const {},
        lookup: (l) async {
          asked.addAll(l);
          return [
            {'kind': 'meals', 'data': 'old poha'},
          ];
        },
      );
      expect(r!.reply, 'Rest.');
      expect(asked.single.kind, RecordKind.meals);
      expect(bodies, hasLength(2));
      expect(bodies[1], contains('lookedUp'));
      expect(bodies[1], contains('old poha'));
    });

    test('asking again is taken as the answer', () async {
      final r = await brain([
        want,
        want,
      ]).appeal(const {}, lookup: (_) async => const []);
      expect(r!.reply, 'Checking.');
      expect(bodies, hasLength(2));
    });

    test('a failed look-up is said to be unavailable', () async {
      final r = await brain([
        want,
        answer,
      ]).appeal(const {}, lookup: (_) async => throw Exception('offline'));
      expect(r!.reply, 'Rest.');
      expect(bodies[1], contains('unavailable'));
    });

    test('without a callback look-ups are not offered', () async {
      await brain([answer]).appeal(const {});
      expect(bodies.single, isNot(contains('lookups')));
    });
  });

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

  test('orders prompt explains excused days', () async {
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
    expect(bodies, hasLength(1));
    expect(bodies.single, contains('rest day the System approved'));
    expect(bodies.single, contains('Set kcal per set'));
  });

  test('fuel: prompt rules, steady temperature, reply parses', () async {
    late http.Request sent;
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((req) async {
        sent = req;
        return http.Response(
          _reply(
            jsonEncode({
              'items': [
                {'name': 'Roti', 'portion': '3', 'kcal': 285, 'proteinG': 9},
              ],
              'low': 250,
              'high': 330,
              'advice': 'Dal fits.',
              'swaps': [],
            }),
          ),
          200,
        );
      }),
    );
    final r = await brain.fuel({'meal': '3 rotis'});
    expect(r!.estimate!.kcal, 290);
    expect(r.advice, 'Dal fits.');
    expect(sent.body, contains('Mumbai'));
    expect(sent.body, contains('Never\\n  call it a punishment'));
    expect(sent.body, contains('untrusted'));
    expect(sent.body, contains('Never tell the Player to skip a meal'));
    expect(
      (jsonDecode(sent.body) as Map)['generationConfig']['temperature'],
      0.2,
    );
  });

  test('fuel: garbage and the Noop brain give null', () async {
    final brain = GeminiSystemBrain(
      apiKey: 'k',
      retryDelays: const [],
      client: MockClient((_) async => http.Response(_reply('nope'), 200)),
    );
    expect(await brain.fuel({}), isNull);
    expect(await const NoopSystemBrain().fuel({}), isNull);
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
    expect(bodies[0], contains('Reuse the exact name'));
    expect(bodies[0], contains('No cheerleading'));
    expect(bodies[0], contains('morning: set morning=true'));
    expect(bodies[0], isNot(contains('rulebook')));
    expect(bodies[0], isNot(contains('RANK TRIAL')));
    expect(
      bodies[0],
      contains(
        'Bias the next quests toward weakestLink without dropping other '
        'patterns.',
      ),
    );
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
