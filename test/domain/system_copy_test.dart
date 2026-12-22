import 'package:arise/domain/system_copy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all lines non-empty and bracketed', () {
    final lines = [
      SystemCopy.awakening,
      SystemCopy.questArrived,
      SystemCopy.warning2h,
      SystemCopy.emergency,
      SystemCopy.warningPenalty,
      SystemCopy.finalWarning,
      SystemCopy.penalty,
      SystemCopy.playerReturned,
      SystemCopy.recovery,
      SystemCopy.jobChange,
      SystemCopy.monarchTrial,
      SystemCopy.questCleared,
      SystemCopy.levelUp(2, 3),
      SystemCopy.rankTrial('D'),
      SystemCopy.titleAcquired('Iron Will'),
    ];
    for (final l in lines) {
      expect(l.title, startsWith('['));
      expect(l.title, endsWith(']'));
      expect(l.body.trim(), isNotEmpty);
    }
  });

  test('parameterised lines interpolate', () {
    expect(
      SystemCopy.levelUpBody(5, 3),
      'You have reached Level 5. 3 stat points are available.',
    );
    expect(SystemCopy.rankTrialBody('C'), contains('C'));
    expect(SystemCopy.titleAcquiredBody('Iron Will'), contains('Iron Will'));
  });
  test('auth error codes map to System copy', () {
    expect(SystemCopy.authErrorMessage('canceled'), isNull);
    expect(
      SystemCopy.authErrorMessage('invalid-credential'),
      SystemCopy.authErrorMessage('wrong-password'),
    );
    for (final code in [
      'wrong-password',
      'user-not-found',
      'email-already-in-use',
      'network-request-failed',
      'something-else',
      null,
    ]) {
      expect(SystemCopy.authErrorMessage(code), startsWith('[SYSTEM]'));
    }
    expect(
      SystemCopy.authErrorMessage('user-not-found'),
      isNot(SystemCopy.authErrorMessage(null)),
    );
  });

  test('waterLeft has no naive plurals', () {
    expect(
      SystemCopy.waterLeft('Office bottle', 2, 'Home glass', 4),
      '2 × Office bottle or 4 × Home glass left',
    );
  });
}
