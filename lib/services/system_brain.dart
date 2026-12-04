import 'dart:convert';

import 'package:arise/domain/system_directive.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show debugPrint;

/// The AI side of the System. Every call may fail or return nonsense: the
/// caller treats null as "use the rule-based System".
abstract class SystemBrain {
  /// Orders for today, from the Player's recent record.
  Future<SystemDirective?> dailyDirective(Map<String, dynamic> context);

  /// A cold one- or two-sentence judgement after a finished quest.
  Future<String?> verdict(Map<String, dynamic> context);
}

class NoopSystemBrain implements SystemBrain {
  const NoopSystemBrain();

  @override
  Future<SystemDirective?> dailyDirective(Map<String, dynamic> context) async =>
      null;

  @override
  Future<String?> verdict(Map<String, dynamic> context) async => null;
}

/// Alias for the newest Gemini Flash model on the Gemini Developer API.
/// Pin a specific version (see aistudio.google.com) if the alias misbehaves.
const geminiModel = 'gemini-flash-latest';

const _persona = '''
You are the System: a cold, impersonal intelligence that trains a single
Player, modelled on the System of a dark fantasy hunter story.
Voice: short declarative sentences. No emojis, no exclamation marks, no
encouragement, no "great job", no questions, no first names. You state
facts, give orders and issue warnings. Occasional menace is allowed;
cruelty about the body or appearance is not.
You never invent exercises or numbers outside the fields you are given.
Training goal: fat loss through sweaty conditioning and strength work.
The Player does no direct core/ab work by choice. Never suggest it.
''';

const _directiveTask = '''
Read the Player record (JSON) and issue today's orders.
Rules:
- repScale: 1.0 is the planned load. Raise toward 1.25 only after
  consistent clears with high setsDonePct. Lower toward 0.8 after misses,
  low completion or a long absence. Never punish misses with more strength
  volume; punish them with penaltyRounds and colder words.
- extraFinisherRounds 0-2: extra conditioning sets for a Player on a
  streak. 0 if they have been missing days.
- penaltyRounds 4-6: harsher with each recent miss or uncleared penalty.
- brief: one or two sentences shown on today's quest card. Reference the
  record (streak, misses, rank) concretely.
- warnings: replacement texts for today's reminder notifications, in
  escalating order (questArrived 19:50, warning2h 21:30, emergency 22:00,
  warningPenalty 22:30, finalWarning 23:30). Each one sentence or two.
''';

const _verdictTask = '''
The Player has just finished a quest. Its sets with targets and logged
values are in todaysQuest. Write one or two cold sentences judging the
performance: note shortfalls against targets, or acknowledge a clean
clear without praise. Plain text only, no brackets, no title.
''';

/// Calls the Gemini Developer API (free tier) directly over HTTPS.
/// The key comes from `--dart-define=GEMINI_API_KEY=...` and is never
/// committed. With no key, every call returns null (rule-based System).
class GeminiSystemBrain implements SystemBrain {
  GeminiSystemBrain({String? apiKey, http.Client? client})
    : _apiKey = apiKey ?? const String.fromEnvironment('GEMINI_API_KEY'),
      _client = client ?? http.Client();

  final String _apiKey;
  final http.Client _client;

  static const _timeout = Duration(seconds: 20);

  bool get configured => _apiKey.isNotEmpty;

  static final _directiveSchema = {
    'type': 'OBJECT',
    'properties': {
      'brief': {'type': 'STRING'},
      'repScale': {'type': 'NUMBER'},
      'extraFinisherRounds': {'type': 'INTEGER'},
      'penaltyRounds': {'type': 'INTEGER'},
      'warnings': {
        'type': 'OBJECT',
        'properties': {
          for (final k in directiveWarningKeys) k: {'type': 'STRING'},
        },
      },
    },
  };

  Future<String?> _generate(
    String prompt, {
    Map<String, dynamic>? schema,
  }) async {
    if (!configured) return null;
    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$geminiModel:generateContent',
    );
    final res = await _client
        .post(
          uri,
          headers: {
            'content-type': 'application/json',
            'x-goog-api-key': _apiKey,
          },
          body: jsonEncode({
            'systemInstruction': {
              'parts': [
                {'text': _persona},
              ],
            },
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': prompt},
                ],
              },
            ],
            'generationConfig': {
              'temperature': 0.8,
              if (schema != null) 'responseMimeType': 'application/json',
              if (schema != null) 'responseSchema': schema,
            },
          }),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      debugPrint('Gemini HTTP ${res.statusCode}: ${res.body}');
      return null;
    }
    return extractGeminiText(jsonDecode(res.body));
  }

  @override
  Future<SystemDirective?> dailyDirective(Map<String, dynamic> context) async {
    try {
      final text = await _generate(
        '$_directiveTask\nPlayer record:\n${jsonEncode(context)}',
        schema: _directiveSchema,
      );
      if (text == null) return null;
      final decoded = jsonDecode(text);
      if (decoded is! Map) return null;
      return SystemDirective.fromJson(Map<String, dynamic>.from(decoded));
    } catch (e) {
      debugPrint('System brain (directive) failed: $e');
      return null;
    }
  }

  @override
  Future<String?> verdict(Map<String, dynamic> context) async {
    try {
      final t = (await _generate(
        '$_verdictTask\nPlayer record:\n${jsonEncode(context)}',
      ))?.trim();
      if (t == null || t.isEmpty) return null;
      return t.length > maxSystemTextLength
          ? t.substring(0, maxSystemTextLength)
          : t;
    } catch (e) {
      debugPrint('System brain (verdict) failed: $e');
      return null;
    }
  }
}

/// First candidate's text from a generateContent response, or null.
String? extractGeminiText(Object? body) {
  if (body is! Map) return null;
  final candidates = body['candidates'];
  if (candidates is! List || candidates.isEmpty) return null;
  final content = (candidates.first as Map?)?['content'];
  final parts = content is Map ? content['parts'] : null;
  if (parts is! List) return null;
  final text = parts
      .whereType<Map>()
      .map((p) => p['text'])
      .whereType<String>()
      .join();
  return text.isEmpty ? null : text;
}
