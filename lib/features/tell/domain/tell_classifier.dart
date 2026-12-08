/// P1 "Tell me anything": a tiny on-device classifier. No network, no model;
/// keyword rules over normalised text, so it is predictable and testable.
enum TellKind { urgent, relapse, aboutToUse, condition, feedback, other }

enum TellCondition { tired, hungry, tense, isolated }

class TellResult {
  const TellResult(this.kind, {this.hoursAgo, this.conditions = const []});
  final TellKind kind;
  final List<TellCondition> conditions;

  /// "2 hours ago", "an hour back" → prefill for the past-relapse logger.
  final int? hoursAgo;
}

String _norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r"[’']"), '')
    .replaceAll(RegExp(r'[^a-z0-9 ]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

final _negation = RegExp(
  r'\b((didnt|did not|havent|have not|never|not) (use|used|drink|drank|take|took|relapse|relapsed|buy|bought)|(dont|do not|not|wont|will not|no longer) (want to|going to|gonna|wanna|need|craving|tempted)|no (urge|craving|cravings))\b',
);

final _relapse = RegExp(
  r'\b(i (just |already )?(used|relapsed|slipped)|relapsed|slipped up|(had|drank|took|bought|got) (a |one |two |some |\d+ )?(bottle|bottles|lean|syrup|ascoril|phensedyl|corex|codeine|sip|sips)|fell off|messed up again)\b',
);

final _about = RegExp(
  r'\b((craving|cravings|crave|urge|urges|tempted)(?! (food|dinner|water|sleep|coffee|a meal)\b)|'
  r'about to(?: buy| use| relapse)?$|'
  r'(about to|going to|gonna|wanna|want to|tempted to|might) (use|relapse|buy|go get some)(?: (again|tonight|right now|now))?(?:$| (lean|codeine|syrup)\b)|'
  r'(want|need) (some (lean|codeine|syrup)|lean|codeine|syrup)\b|'
  r'(thinking (of|about) (buying|using)|on my way to buy)(?:$| (lean|codeine|syrup)\b))',
);

final _feedback = RegExp(
  r'\b(app|widget|notification|notifications|button|screen|settings|feedback|bug|crash|crashes|feature|ui|ux|please add|can you add)\b',
);

final _urgent = RegExp(
  r'\b(cant breathe|cannot breathe|stopped breathing|breathing slowly|'
  r'slow or shallow breathing|cant wake (up|him|her|them)|wont wake up|'
  r'want to (die|kill myself)|going to (kill|hurt) myself)\b',
);

final _conditions = <TellCondition, RegExp>{
  TellCondition.tired: RegExp(
    r'\b((didnt|cant|cannot|couldnt|barely) sleep|barely slept|no sleep|exhausted|'
    r'slept (one|two|three|four|five|[1-5]) (hour|hours|hr|hrs|h)|tired)\b',
  ),
  TellCondition.hungry: RegExp(
    r'\b(hungry|skipped (a meal|breakfast|lunch|dinner)|havent eaten|didnt eat|nothing to eat)\b',
  ),
  TellCondition.tense: RegExp(
    r'\b(stressed|anxious|overwhelmed|panicking|angry|shaking)\b',
  ),
  TellCondition.isolated: RegExp(
    r'\b(lonely|isolated|home alone|all alone|no one to call)\b',
  ),
};
final _conditionNegation = RegExp(
  r'\b(not|never|no longer|used to be|wasnt|arent) (?:feeling |really |very )?$',
);

final _hoursAgo = RegExp(
  r'\b(\d{1,2}|an|a|one|two|three|four|five|six) (hour|hours|hr|hrs|h) (ago|back|before)\b',
);

const _words = {
  'a': 1,
  'an': 1,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
};

/// Splits on sentence punctuation and contrast words, then normalises.
List<String> splitClauses(String raw) => raw
    .split(
      RegExp(
        r"[.!?;,\n]+|\b(?:but|though|although|however|then)\b",
        caseSensitive: false,
      ),
    )
    .map(_norm)
    .where((c) => c.isNotEmpty)
    .toList();

TellResult classifyTell(String raw) {
  final t = _norm(raw);
  if (t.isEmpty) return const TellResult(TellKind.other);
  final ago = _hoursAgo.firstMatch(t);
  final hours = ago == null
      ? null
      : (int.tryParse(ago.group(1)!) ?? _words[ago.group(1)!]);
  // Negation is per clause: "didn't use yesterday but used today" is a
  // relapse; "I didn't use" alone is not.
  final clauses = splitClauses(raw);
  bool any(RegExp r) =>
      clauses.any((c) => !_negation.hasMatch(c) && r.hasMatch(c));
  // Safety first: a used/using signal outranks feedback in the same text.
  if (any(_urgent)) return const TellResult(TellKind.urgent);
  if (any(_relapse)) return TellResult(TellKind.relapse, hoursAgo: hours);
  if (any(_about)) return const TellResult(TellKind.aboutToUse);
  final conditions = [
    for (final item in _conditions.entries)
      if (clauses.any(
        (clause) => item.value
            .allMatches(clause)
            .any(
              (match) => !_conditionNegation.hasMatch(
                clause.substring(0, match.start),
              ),
            ),
      ))
        item.key,
  ];
  if (conditions.isNotEmpty) {
    return TellResult(TellKind.condition, conditions: conditions);
  }
  if (_feedback.hasMatch(t)) return const TellResult(TellKind.feedback);
  return const TellResult(TellKind.other);
}
