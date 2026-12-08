import 'reflection_models.dart';

/// One hard question. [brutal] and [firm] say the same thing at two volumes.
class ReflectionQuestion {
  const ReflectionQuestion(this.id, this.brutal, this.firm);

  final String id;
  final String brutal;
  final String firm;

  String text(ReflectionTone tone) => tone.say(brutal, firm);
}

/// Nightly questions. Aimed at the drug, the excuses and the broken promises,
/// never at his worth. No emergency or helpline content by design.
const nightlyQuestions = <ReflectionQuestion>[
  ReflectionQuestion(
    'cost_week',
    'What did lean cost you this week, in rupees and in people?',
    'What has lean cost you this week, in money and in people?',
  ),
  ReflectionQuestion(
    'lied_today',
    'Who did you lie to today? Name them.',
    'Was there anyone you weren\'t honest with today?',
  ),
  ReflectionQuestion(
    'lose_tomorrow',
    'If you use tonight, what is the first thing you lose tomorrow?',
    'If you used tonight, what would tomorrow cost you first?',
  ),
  ReflectionQuestion(
    'excuse_now',
    'What excuse are you rehearsing right now?',
    'Is there an excuse forming in your head right now? Write it down.',
  ),
  ReflectionQuestion(
    'who_watching',
    'Who is watching you slide and saying nothing because they\'re tired of saying it?',
    'Who around you has noticed, even if they haven\'t said it?',
  ),
  ReflectionQuestion(
    'last_time_honest',
    'When did you last tell someone the real number of days?',
    'When did you last tell someone exactly how it\'s going?',
  ),
  ReflectionQuestion(
    'dealer_text',
    'If your dealer texted right now, what would you actually do? Not what you\'d like to do.',
    'If someone offered tonight, what would you honestly do?',
  ),
  ReflectionQuestion(
    'money_instead',
    'Name one thing the lean money should have bought this month.',
    'What would you rather that money had gone to this month?',
  ),
  ReflectionQuestion(
    'future_self',
    'What would you a year from now say about how you spent tonight?',
    'What would future you want from tonight?',
  ),
  ReflectionQuestion(
    'pattern',
    'Same time, same place, same story. What part of it are you pretending is new?',
    'What part of tonight looks like the nights you slipped before?',
  ),
  ReflectionQuestion(
    'earned',
    'What did you actually do today that earns the clean days on the counter?',
    'What did you do today that kept you clean?',
  ),
  ReflectionQuestion(
    'hiding',
    'What are you hiding from this app right now?',
    'Is there anything you haven\'t logged yet?',
  ),
  ReflectionQuestion(
    'body',
    'What is lean doing to your body that you keep ignoring?',
    'What is your body telling you that you\'ve been ignoring?',
  ),
  ReflectionQuestion(
    'one_call',
    'Who is the one person you\'d call before buying, and why haven\'t you told them tonight\'s plan?',
    'Who could you tell about tonight\'s plan?',
  ),
  ReflectionQuestion(
    'proof',
    'Prove today was clean. One concrete thing, not a feeling.',
    'What is one concrete sign today went well?',
  ),
];

/// Asked after every promise period: the commitment for tonight.
const promiseQuestion = ReflectionQuestion(
  'promise',
  'Make one promise for tonight you will be checked on tomorrow. Specific. ("I won\'t go to X.")',
  'One specific commitment for tonight. You\'ll be asked about it tomorrow.',
);

/// Post-slip autopsy.
const autopsyQuestions = <ReflectionQuestion>[
  ReflectionQuestion(
    'what_happened',
    'What happened? Time, place, who. No softening.',
    'What happened? Time, place, who.',
  ),
  ReflectionQuestion(
    'the_lie',
    'What lie did you tell yourself right before?',
    'What did you tell yourself right before?',
  ),
  ReflectionQuestion(
    'the_cost',
    'What did it cost? Rupees, hours, people, the streak.',
    'What did it cost you: money, time, people, the streak?',
  ),
  ReflectionQuestion(
    'tonight',
    'What will you do differently tonight? Exact action, exact time.',
    'What will you do differently tonight?',
  ),
];

/// Three questions for [day], rotating daily through the bank. Deterministic
/// so reopening the screen the same night shows the same three.
List<ReflectionQuestion> questionsFor(DateTime day) {
  final n = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(2020)).inDays;
  final count = nightlyQuestions.length;
  final start = (n * 3) % count;
  return [for (var i = 0; i < 3; i++) nightlyQuestions[(start + i) % count]];
}
