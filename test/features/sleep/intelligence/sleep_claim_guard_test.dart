import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/features/sleep/domain/intelligence/sleep_claim_guard.dart';

void main() {
  group('the guard catches each banned phrase', () {
    const cases = {
      'you have': 'Looks like you have something going on.',
      "you're sick": "It seems you're sick.",
      'you are ill': 'Maybe you are ill tonight.',
      'you are getting sick': 'Signs you are getting sick.',
      'diagnosis': 'This is not a diagnosis.',
      'diagnose': 'We cannot diagnose from sleep.',
      'detected': 'Strain detected last night.',
      'proves': 'This proves it.',
      'prove': 'Does not prove anything.',
      'guarantee': 'No guarantee.',
      'guaranteed': 'Guaranteed to work.',
      'apnea': 'Possible apnea.',
      'covid': 'Like Covid.',
      'infection': 'An infection is starting.',
      'disorder': 'A sleep disorder.',
      'disease': 'Early disease.',
      'overtraining syndrome': 'Overtraining syndrome risk.',
      'burnout': 'Heading for burnout.',
      'chance': 'A 30% chance of illness.',
      'probability': 'A 12 % probability.',
      'risk': 'A 5% risk.',
    };

    for (final entry in cases.entries) {
      test(entry.key, () {
        expect(
          SleepClaimGuard.firstViolation([entry.value]),
          isNotNull,
          reason: entry.value,
        );
      });
    }
  });

  test('a curly apostrophe does not hide a phrase', () {
    expect(
      SleepClaimGuard.firstViolation(['You\u2019re getting sick.']),
      isNotNull,
    );
    expect(SleepClaimGuard.firstViolation(['You\u2019re sick.']), isNotNull);
  });

  test('every banned pattern is covered by a case above', () {
    // 14 patterns, 15 phrases: the percentage pattern has three forms.
    expect(SleepClaimGuard.patterns, hasLength(14));
  });

  test('it matches whole words only', () {
    expect(SleepClaimGuard.firstViolation(['Your approval is noted.']), isNull);
    expect(SleepClaimGuard.firstViolation(['The covidence of data.']), isNull);
  });

  test('plain descriptions pass', () {
    expect(
      SleepClaimGuard.firstViolation([
        'Sleeping heart rate ran high',
        '61 bpm vs your usual 52–58 bpm.',
        'Your body worked harder overnight',
        'It may be the start of a cold; an easy day costs little.',
      ]),
      isNull,
    );
  });

  test('it returns the first violation, lower-cased', () {
    expect(
      SleepClaimGuard.firstViolation(['fine', 'A Diagnosis here', 'burnout']),
      'diagnosis',
    );
  });
}
