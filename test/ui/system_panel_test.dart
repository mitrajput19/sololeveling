import 'dart:math' as math;

import 'package:arise/ui/theme/tokens.dart';
import 'package:arise/ui/widgets/system_message.dart';
import 'package:arise/ui/widgets/system_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final l1 = _lum(a), l2 = _lum(b);
  final hi = math.max(l1, l2), lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

Widget _wrap(Widget child, {bool disableAnimations = false}) => MaterialApp(
  theme: ariseTheme(useGoogleFonts: false),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Scaffold(body: child),
  ),
);

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  test('button text on danger/gold/accent fills is at least 4.5:1', () {
    expect(
      contrast(AriseColors.onDanger, AriseColors.danger),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(AriseColors.onGold, AriseColors.gold),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(AriseColors.background, AriseColors.accent),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('text contrast vs background is at least 4.5:1', () {
    expect(
      contrast(AriseColors.textPrimary, AriseColors.background),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(AriseColors.textSecondary, AriseColors.background),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('SystemPanel renders title and child', (tester) async {
    await tester.pumpWidget(
      _wrap(const SystemPanel(title: 'QUEST INFO', child: Text('x'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('QUEST INFO'), findsOneWidget);
    expect(find.text('x'), findsOneWidget);
  });

  testWidgets('SystemPanel has no animation when disabled', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const SystemPanel(title: 'T', child: Text('x')),
        disableAnimations: true,
      ),
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('SystemMessage reveals full text', (tester) async {
    await tester.pumpWidget(_wrap(const SystemMessage('[SYSTEM] hi')));
    await tester.pumpAndSettle();
    expect(find.text('[SYSTEM] hi'), findsOneWidget);
  });

  testWidgets('SystemMessage shows full text immediately when disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const SystemMessage('[SYSTEM] hi'), disableAnimations: true),
    );
    expect(find.text('[SYSTEM] hi'), findsOneWidget);
  });
}
