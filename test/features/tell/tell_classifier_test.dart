import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/recovery/domain/relapse_log_entry.dart';
import 'package:no_lean/features/tell/domain/tell_classifier.dart';

void main() {
  TellKind k(String s) => classifyTell(s).kind;

  test('relapse', () {
    expect(k('I used again tonight'), TellKind.relapse);
    expect(k('had a bottle of ascoril 2 hours ago'), TellKind.relapse);
    expect(k('I relapsed'), TellKind.relapse);
    expect(classifyTell('drank lean an hour ago').hoursAgo, 1);
    expect(classifyTell('had 2 bottles 3 hours ago').hoursAgo, 3);
  });
  test('negation is not a relapse', () {
    expect(k("I didn't use today"), isNot(TellKind.relapse));
  });
  test('about to use', () {
    expect(k("I'm about to buy"), TellKind.aboutToUse);
    expect(k('craving so bad rn'), TellKind.aboutToUse);
    expect(k('gonna go get some'), TellKind.aboutToUse);
  });
  test('feedback', () {
    expect(k('the widget button is broken'), TellKind.feedback);
    expect(k('please add a dark mode setting'), TellKind.feedback);
  });
  test('use outranks feedback; ordinary text is other', () {
    expect(k('I used, and the app lock did not fire'), TellKind.relapse);
    expect(k('I had a long day at work'), TellKind.other);
    expect(k('took a walk'), TellKind.other);
    expect(k(''), TellKind.other);
  });
  test('negation applies per clause', () {
    expect(
      classifyTell("Didn't use yesterday, but I used 2 hours ago").kind,
      TellKind.relapse,
    );
    expect(classifyTell("I didn't use today").kind, isNot(TellKind.relapse));
    expect(
      classifyTell("I'm not going to buy. No urge today").kind,
      isNot(TellKind.aboutToUse),
    );
    expect(
      classifyTell("Didn't relapse. But I'm about to").kind,
      TellKind.aboutToUse,
    );
  });

  test('mixed use is recognised across affirmative clauses', () {
    final mixed = classifyTell('Took Xanax and had 2 beers an hour ago.');
    expect(mixed.kind, TellKind.mixedUse);
    expect(mixed.useType, RelapseType.benzo);
    expect(mixed.hoursAgo, 1);
    expect(k('Drank lean then took clonazepam'), TellKind.mixedUse);
    expect(k('ngl took Xanax beer an hour ago'), TellKind.mixedUse);
    expect(k('my friend took Xanax with beer'), TellKind.other);
    expect(
      classifyTell('Had codeine with vodka. No Xanax.').useType,
      RelapseType.leanPlusAlcohol,
    );
    expect(k('Had beer but skipped Xanax.'), TellKind.relapse);
    expect(k('I took clonazepam. No alcohol tonight.'), TellKind.relapse);
  });

  test('shorthand and vague phrases do not confirm substance use', () {
    final uncertain = classifyTell('lean + Xanax ... idk');
    expect(uncertain.kind, TellKind.mixedUse);
    expect(uncertain.useType, isNull);
    expect(k('Same as always, I dunno'), TellKind.other);
    expect(k('Had maple syrup with breakfast.'), TellKind.other);
    expect(k('I used my phone while looking up codeine.'), TellKind.other);
    expect(k('What if I take codeine with beer?'), TellKind.other);
    expect(k('I used my phone'), TellKind.other);
  });

  test('urgent symptoms take priority even alongside a denied use', () {
    expect(k("I didn't take anything and I can't breathe"), TellKind.urgent);
    expect(k('Took codeine and can barely stay awake'), TellKind.urgent);
    expect(k('took codeine cant breath'), TellKind.urgent);
    expect(k('No trouble breathing, just craving'), TellKind.aboutToUse);
    expect(k("I don't want to die. I'm tired."), TellKind.condition);
  });

  test('a craving rating is distinct from a plan to purchase', () {
    final strong = classifyTell('Craving 9/10, this is bad');
    expect(strong.kind, TellKind.aboutToUse);
    expect(strong.intensity, 9);
    expect(strong.strongUrge, isTrue);
    expect(strong.purchase, isFalse);
    expect(classifyTell('9 outta 10 wanna use').intensity, 9);
    expect(k('Craving pizza after work'), TellKind.other);
    expect(k('I had an urge to buy a jacket'), TellKind.other);
    expect(classifyTell("Craving 9/10 didn't use yet").strongUrge, isTrue);
    final low = classifyTell('Craving 4 out of 10, thinking of buying lean');
    expect(low.intensity, 4);
    expect(low.strongUrge, isFalse);
    expect(low.purchase, isTrue);
    expect(k('Bought codeine, have not used it'), TellKind.aboutToUse);
  });
}
