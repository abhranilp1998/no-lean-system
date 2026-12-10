/// =====================================================================
/// LINES FROM AP (Abhranil) TO HIS FRIEND
///
/// AP edits these in the repo. Changes ship in the next build; the app
/// never needs the network for them. Rules for every line:
///   - Blunt, loving, angry-friend voice. No insults or slurs, no
///     "you've got this" fluff.
///   - Must make sense whatever his data says (no numbers, no dates).
///   - A line allowed in [FriendPlace.notification] must NEVER name a
///     substance (lean, codeine, syrup, benzo, alcohol, ...). Private
///     mode still swaps the posted text for the app's neutral reminder.
///   - No phone numbers and no helplines.
/// To add a line: copy a block, give it a NEW unique id (never reuse a
/// retired id: the no-repeat rotation stores ids), and set where it may
/// appear.
/// =====================================================================
library;

enum FriendPlace { home, afterLog, notification }

class FriendLine {
  const FriendLine({
    required this.id,
    required this.text,
    this.places = const {
      FriendPlace.home,
      FriendPlace.afterLog,
      FriendPlace.notification,
    },
  });

  final String id;
  final String text;
  final Set<FriendPlace> places;

  bool allowedIn(FriendPlace place) => places.contains(place);
}

/// Name shown under an AP line: the saved SOS / trusted contact name when
/// there is one, otherwise "AP".
String friendSignature(String? contactName) {
  final name = contactName?.trim() ?? '';
  return name.isEmpty ? 'AP' : name;
}

/// How AP lines are signed everywhere: "~ AP", or "~ (SOS contact name)".
String friendSignLine(String? contactName) =>
    '~ ${friendSignature(contactName)}';

const _everywhere = {
  FriendPlace.home,
  FriendPlace.afterLog,
  FriendPlace.notification,
};

// In-app only: this line says "bottle", so it is not sent as a notification.
const _inAppOnly = {FriendPlace.home, FriendPlace.afterLog};

// Body lines: Home only. Never right after a log (no shaming there) and
// never on a lock screen.
const _homeOnly = {FriendPlace.home};

const friendLines = <FriendLine>[
  FriendLine(
    id: 'ap_01_built_this',
    text: 'I built this whole app because I\'m not losing you to a bottle.',
    places: _inAppOnly,
  ),
  FriendLine(
    id: 'ap_02_not_giving_up',
    text: 'I\'m not giving up on you. Don\'t you dare give up on yourself.',
    places: _everywhere,
  ),
  FriendLine(
    id: 'ap_03_lie_to_yourself',
    text:
        'You can lie to everyone else. Don\'t lie to yourself. You know exactly what this is costing you.',
    places: _everywhere,
  ),
  FriendLine(
    id: 'ap_04_evening_plans',
    text:
        'Remember when we made plans for the evening and actually did them? I want that back. So do you.',
    places: _everywhere,
  ),
  FriendLine(
    id: 'ap_05_who_you_were',
    text:
        'I know who you were before this started. He\'s still in there. Go get him back.',
    places: _everywhere,
  ),
  FriendLine(
    id: 'ap_06_call_me',
    text:
        'If the urge hits, call me. Yell at me if you want. Just don\'t go buy it.',
    places: _everywhere,
  ),
  FriendLine(
    id: 'ap_07_fun_never',
    text:
        'This was never fun. It was a habit wearing a costume. Take the costume off.',
    places: _everywhere,
  ),
  FriendLine(
    id: 'ap_08_hiding',
    text:
        'Hiding it from your family doesn\'t make it smaller. It just makes you carry it alone.',
    places: _everywhere,
  ),
  FriendLine(
    id: 'ap_09_tonight',
    text:
        'Tonight, between 5 and 9, is where it wins or you do. Pick yourself.',
    places: _everywhere,
  ),
  FriendLine(
    id: 'ap_10_angry',
    text:
        'Yes, I\'m angry. Angry at the thing that is eating you, and angry that you keep feeding it.',
    places: _everywhere,
  ),
  FriendLine(
    id: 'ap_11_money',
    text: 'That money was meant for your life. Stop handing it to a shop.',
    places: _everywhere,
  ),
  FriendLine(
    id: 'ap_12_one_day',
    text:
        'I don\'t need you to fix everything today. I need you to not do it today. Just today.',
    places: _everywhere,
  ),
  // Fit then, fat now. Home only.
  FriendLine(
    id: 'ap_13_fittest_guy',
    text:
        '3 years ago you were the fittest guy in the room. Look what the bottle bought you.',
    places: _homeOnly,
  ),
  FriendLine(
    id: 'ap_14_look_at_you',
    text:
        '3 years ago people wanted to look like you. Now look at you. That\'s not age. That\'s the bottle.',
    places: _homeOnly,
  ),
  FriendLine(
    id: 'ap_15_you_let_it',
    text:
        'Nobody took the fit you away. You handed it over, one bottle at a time.',
    places: _homeOnly,
  ),
  FriendLine(
    id: 'ap_16_stud',
    text:
        'You were a stud. I remember. Don\'t tell me that guy is gone. You just stopped showing up for him.',
    places: _homeOnly,
  ),
  FriendLine(
    id: 'ap_17_that_guy',
    text:
        '3 years ago you\'d never have let yourself get like this. What happened to that guy? You did.',
    places: _homeOnly,
  ),
  FriendLine(
    id: 'ap_18_sedated',
    text:
        'Your body didn\'t quit on you. You quit on it. Every evening you sit there sedated is a vote.',
    places: _homeOnly,
  ),
  FriendLine(
    id: 'ap_19_no_excuses',
    text:
        'Don\'t blame your metabolism, your job or your age. You know what changed. So do I.',
    places: _homeOnly,
  ),
  FriendLine(
    id: 'ap_20_comeback',
    text:
        'You built that body once. You can build it again. It starts with not drinking it away tonight.',
    places: _homeOnly,
  ),
];

final Map<String, FriendLine> friendLinesById = {
  for (final line in friendLines) line.id: line,
};

List<FriendLine> friendLinesFor(FriendPlace place) =>
    friendLines.where((l) => l.allowedIn(place)).toList();
