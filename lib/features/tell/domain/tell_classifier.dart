import '../../recovery/domain/data_fixes_v12.dart';
import '../../recovery/domain/mixing_alert.dart';
import '../../recovery/domain/relapse_log_entry.dart';

/// P1 "Tell me anything": a tiny on-device classifier. No network, no model;
/// keyword rules over normalised text, so it is predictable and testable.
enum TellKind {
  urgent,
  mixedUse,
  relapse,
  aboutToUse,
  condition,
  feedback,
  other,
}

enum TellCondition { tired, hungry, tense, isolated }

class TellResult {
  const TellResult(
    this.kind, {
    this.hoursAgo,
    this.conditions = const [],
    this.useType,
    this.intensity,
    this.strongUrge = false,
    this.purchase = false,
  });
  final TellKind kind;
  final List<TellCondition> conditions;
  final RelapseType? useType;
  final int? intensity;
  final bool strongUrge;
  final bool purchase;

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

const _reportIntro =
    r'(?:(?:btw|ngl|tbh|fml|ugh|um|uh|ok|okay|yeah|so|well|earlier|today|tonight|yesterday|now) )*';
final _reportedUse = RegExp(
  '^$_reportIntro'
  r'(?:i |we )?(?:(?:just|already) )?(?:had|drank|took|used|mixed|popped|swallowed|sipped) (.+)$',
);
final _relapse = RegExp(
  r'^(?:i )?(?:(?:just|already) )?'
  r'(?:relapsed|slipped up|fell off|'
  r'used(?: again)?(?:$| (?:last|earlier|after|before|this|today|tonight|yesterday|[0-9]+ hours?|an? hour)\b))\b',
);
final _lean = RegExp(r'\blean\b');
final _reportedBottles = RegExp(
  r'^(?:(?:a|one|two|[0-9]+) )?(?:bottles?|sips?)'
  r'(?:$| (?:of (?:ascoril|lean|syrup)\b|today\b|tonight\b|earlier\b|yesterday\b|an? hour\b|[0-9]+ hours?\b))',
);
final _purchase = RegExp(
  r'\b(about to buy|going to buy|gonna buy|wanna buy|want to buy|'
  r'on my way to buy|thinking (?:of|about) buying|go get some)\b',
);
final _strongUrge = RegExp(
  r'\b(?:so+ bad|really bad|like crazy|hard|unbearable|overwhelming|out of control)\b',
);
final _rating = RegExp(r'\b(10|[1-9])\s*(?:/|out of|outta|of)\s*10\b');

final _about = RegExp(
  r'\b((?:craving|cravings|urge|urges|tempted)(?=$| '
  r'(?:[0-9]+|is|are|it|so+ bad|really bad|hard|like crazy|right now|rn|today|tonight|again|all day|hit|wont stop)\b)|'
  r'(?:crave|craving|urge for|tempted by) (?:some )?(?:lean|codeine|syrup)\b|'
  r'about to(?: buy| use| relapse)?$|'
  r'(about to|going to|gonna|wanna|want to|tempted to|might) (use|relapse|buy|go get some)(?: (again|tonight|right now|now))?(?:$| (lean|codeine|syrup)\b)|'
  r'(want|need) (some (lean|codeine|syrup)|lean|codeine|syrup)\b|'
  r'(thinking (of|about) (buying|using)|on my way to buy)(?:$| (lean|codeine|syrup)\b)|'
  r'(bought|ordered) (some )?(lean|codeine|syrup)\b)',
);

final _feedback = RegExp(
  r'\b(app|widget|notification|notifications|button|screen|settings|feedback|bug|crash|crashes|feature|ui|ux|please add|can you add)\b',
);

final _urgent = RegExp(
  r'\b(cant breath(?:e)?|cannot breath(?:e)?|trouble breathing|struggling to breathe|'
  r'stopped breathing|breathing (?:really |very )?(slowly|slow|shallow)|'
  r'(?:slow|shallow|slow or shallow) breathing|(?:cant|barely) stay awake|'
  r'cant wake (up|him|her|them)|wont wake up|'
  r'want to (die|kill myself)|going to (kill|hurt) myself)\b',
);
final _signalNegation = RegExp(
  r'\b(no|not|never|without|dont|do not|didnt|did not|no longer|worried about)'
  r' (?:\w+ ){0,2}$',
);
bool _negatedSignal(String preceding) =>
    _signalNegation.hasMatch(preceding.split(' and ').last);

final _futureOrConditional = RegExp(
  r'\b(if|what if|want to|wish i|about to|might|thinking about|going to|while|looking up|reading about)\b',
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
        r"[.!?;,\n]+|\b(?:but|though|although|however|then)\b|"
        r"\band\s+(?=(?:i|we|my|he|she|they|took|had|drank|used|popped|craving)\b)",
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
  final clauses = splitClauses(raw);
  bool affirmed(String clause, RegExp pattern) => pattern
      .allMatches(clause)
      .any((match) => !_negatedSignal(clause.substring(0, match.start)));
  bool any(RegExp pattern) => clauses.any((c) => affirmed(c, pattern));

  // A denial of consumption never suppresses an affirmed breathing symptom.
  if (any(_urgent)) {
    return const TellResult(TellKind.urgent);
  }

  var lean = false;
  var benzo = false;
  var alcohol = false;
  var genericUse = false;
  for (final clause in clauses) {
    final report = _reportedUse.firstMatch(clause);
    if (report == null) continue;
    final described = report.group(1)!;
    final qualifications = _futureOrConditional.firstMatch(described);
    final taken = qualifications == null
        ? described
        : described.substring(0, qualifications.start).trim();
    if (qualifications?.start == 0) continue;
    lean |=
        mentionsLeanBrand(taken) ||
        _lean
            .allMatches(taken)
            .any((match) => !_negatedSignal(taken.substring(0, match.start)));
    benzo |= mentionedBenzo(taken) != null;
    alcohol |= mentionsAlcohol(taken);
    genericUse |= _reportedBottles.hasMatch(taken);
  }
  final mixed = lean && (benzo || alcohol) || benzo && alcohol;
  if (mixed || lean || benzo || alcohol || genericUse || any(_relapse)) {
    return TellResult(
      mixed ? TellKind.mixedUse : TellKind.relapse,
      hoursAgo: hours,
      useType: switch ((lean, benzo, alcohol)) {
        (true, _, true) => RelapseType.leanPlusAlcohol,
        (true, _, _) => RelapseType.fullLean,
        (_, true, _) => RelapseType.benzo,
        (_, _, true) => RelapseType.alcohol,
        // Substance not stated: count it as lean, as before. Never silently
        // pick a type that would leave the lean timer running.
        _ => RelapseType.fullLean,
      },
    );
  }

  if (any(_about)) {
    final rating = _rating.firstMatch(raw.toLowerCase());
    final intensity = rating == null ? null : int.parse(rating.group(1)!);
    return TellResult(
      TellKind.aboutToUse,
      intensity: intensity,
      strongUrge: intensity == null ? any(_strongUrge) : intensity >= 8,
      purchase: any(_purchase),
    );
  }
  // Shorthand can name a risky combination without saying it was taken.
  final possibleMix =
      raw.contains('+') &&
      !_negation.hasMatch(t) &&
      !t.contains('without ') &&
      ((mentionsLeanBrand(t) || affirmed(t, _lean)) &&
              (mentionedBenzo(raw) != null || mentionsAlcohol(raw)) ||
          mentionedBenzo(raw) != null && mentionsAlcohol(raw));
  if (possibleMix) return const TellResult(TellKind.mixedUse);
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
