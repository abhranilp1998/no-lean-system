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
];

final Map<String, FriendLine> friendLinesById = {
  for (final line in friendLines) line.id: line,
};

List<FriendLine> friendLinesFor(FriendPlace place) =>
    friendLines.where((l) => l.allowedIn(place)).toList();
