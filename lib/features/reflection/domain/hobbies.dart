/// Curated offline hobby list for the hobby picker, picked to be doable in
/// India, most of it in Kolkata. Prices and places are rough pointers, not
/// recommendations; nothing is fetched.
enum HobbyBudget { free, low, medium }

class Hobby {
  const Hobby({
    required this.id,
    required this.name,
    required this.social,
    required this.active,
    required this.outdoor,
    required this.evening,
    required this.budget,
    required this.why,
    required this.where,
    required this.steps,
  });

  final String id;
  final String name;
  final bool social;
  final bool active;
  final bool outdoor;

  /// Works inside a 17:00–21:00 style evening.
  final bool evening;
  final HobbyBudget budget;

  /// Why it fights the evening pull.
  final String why;

  /// Where to start (Kolkata-first pointers).
  final String where;

  /// Seven tiny daily steps for the try-it challenge.
  final List<String> steps;
}

const hobbies = <Hobby>[
  Hobby(
    id: 'football',
    name: 'Football',
    social: true,
    active: true,
    outdoor: true,
    evening: true,
    budget: HobbyBudget.free,
    why:
        'Ninety minutes where your hands and head are busy, with people who expect you back.',
    where:
        'Evening pickup games on the Maidan, local para grounds, Salt Lake stadium-side turfs.',
    steps: [
      'Find one ground or turf near you and note its evening timing.',
      'Buy or borrow a ball. Kick it for 15 minutes.',
      'Ask one person if they play. Get a time.',
      'Go and watch a game for 20 minutes.',
      'Join a game, even for 10 minutes.',
      'Play a full session.',
      'Book next week\'s slot before you leave.',
    ],
  ),
  Hobby(
    id: 'cricket_nets',
    name: 'Cricket nets',
    social: true,
    active: true,
    outdoor: true,
    evening: true,
    budget: HobbyBudget.low,
    why: 'Booked slots make an evening appointment you have to keep.',
    where:
        'Club nets around the Maidan, academy nets in Salt Lake, Behala and Tollygunge.',
    steps: [
      'List two nets near you with their fees.',
      'Call one and ask about evening slots.',
      'Shadow-bat or bowl for 15 minutes at home.',
      'Book one session.',
      'Go to the session.',
      'Ask the coach for one drill to practise.',
      'Book a regular weekly slot.',
    ],
  ),
  Hobby(
    id: 'swimming',
    name: 'Swimming',
    social: false,
    active: true,
    outdoor: false,
    evening: true,
    budget: HobbyBudget.low,
    why: 'You can\'t check your phone in a pool, and you sleep better after.',
    where:
        'Public and club pools (College Square, Rabindra Sarobar area, Salt Lake), with monthly passes.',
    steps: [
      'Find one pool and its evening batch time.',
      'Get the trunks, cap and goggles together.',
      'Go and register.',
      'Swim (or wade) for 15 minutes.',
      'Swim 20 minutes.',
      'Swim 25 minutes and note how you slept.',
      'Pay for the month.',
    ],
  ),
  Hobby(
    id: 'cycling',
    name: 'Cycling',
    social: false,
    active: true,
    outdoor: true,
    evening: true,
    budget: HobbyBudget.low,
    why: 'Gets you out of the room and away from the usual spot fast.',
    where:
        'Early or evening loops round Rabindra Sarobar, New Town and Eco Park; local cycling groups.',
    steps: [
      'Get a cycle working: borrow, rent or fix one.',
      'Ride 10 minutes around your block.',
      'Plan a 30-minute route that avoids the old spot.',
      'Ride that route.',
      'Find one group ride and note its day.',
      'Ride 45 minutes.',
      'Join the group ride or ride with a friend.',
    ],
  ),
  Hobby(
    id: 'jogging',
    name: 'Running',
    social: false,
    active: true,
    outdoor: true,
    evening: true,
    budget: HobbyBudget.free,
    why:
        'The cheapest way to burn the restless energy that usually goes to using.',
    where:
        'Maidan, Rabindra Sarobar, Central Park Salt Lake, any long lane near home.',
    steps: [
      'Lay out shoes and clothes by the door.',
      'Walk 15 minutes.',
      'Walk 2 min, jog 1 min, ×5.',
      'Same again, a bit faster.',
      'Jog 10 minutes without stopping.',
      'Rest day: walk 20 minutes.',
      'Jog 15 minutes. Note the time.',
    ],
  ),
  Hobby(
    id: 'gym',
    name: 'Gym',
    social: false,
    active: true,
    outdoor: false,
    evening: true,
    budget: HobbyBudget.medium,
    why: 'A paid membership is money working for you instead of the dealer.',
    where: 'Neighbourhood gyms usually offer monthly evening plans.',
    steps: [
      'Visit one gym and ask the monthly price.',
      'Do 20 minutes of bodyweight work at home.',
      'Take a trial day.',
      'Pick 3 fixed evenings a week.',
      'Go on the first one.',
      'Go on the second.',
      'Pay for the month.',
    ],
  ),
  Hobby(
    id: 'guitar',
    name: 'Guitar',
    social: false,
    active: false,
    outdoor: false,
    evening: true,
    budget: HobbyBudget.medium,
    why:
        'Busy hands, a skill you can hear improving, and something to show for the evening.',
    where:
        'Second-hand guitars around Park Street and online; free lessons online.',
    steps: [
      'Borrow or price a guitar.',
      'Learn to hold it and tune it (15 min).',
      'Learn two chords.',
      'Switch between them for 10 minutes.',
      'Learn a third chord.',
      'Play one simple song slowly.',
      'Record yourself and keep it.',
    ],
  ),
  Hobby(
    id: 'cooking',
    name: 'Cooking',
    social: false,
    active: false,
    outdoor: false,
    evening: true,
    budget: HobbyBudget.low,
    why: 'Fills the exact hours the craving comes and fixes skipped meals.',
    where: 'Your kitchen. Start with one Bengali home dish you miss.',
    steps: [
      'Pick one dish and write the ingredients.',
      'Buy them on the way home.',
      'Cook it.',
      'Cook it again, better.',
      'Learn one new dish.',
      'Cook for someone else.',
      'Plan next week\'s two dinners.',
    ],
  ),
  Hobby(
    id: 'drawing',
    name: 'Drawing / sketching',
    social: false,
    active: false,
    outdoor: false,
    evening: true,
    budget: HobbyBudget.free,
    why: 'Calm, absorbing, and it works alone in a room at 20:00.',
    where:
        'A pen and a notebook. Sketch walks around North Kolkata lanes later.',
    steps: [
      'Get a notebook and a pen.',
      'Draw one object for 10 minutes.',
      'Draw your hand.',
      'Draw the view from your window.',
      'Copy one drawing you like.',
      'Draw for 30 minutes straight.',
      'Show one drawing to someone.',
    ],
  ),
  Hobby(
    id: 'photo_walks',
    name: 'Photography walks',
    social: false,
    active: true,
    outdoor: true,
    evening: true,
    budget: HobbyBudget.free,
    why: 'A reason to be outside and walking, with a phone you already own.',
    where: 'Kumartuli, College Street, Prinsep Ghat at dusk, the riverside.',
    steps: [
      'Pick a place that is not near the old spot.',
      'Walk there and take 10 photos.',
      'Take 10 photos of one colour.',
      'Shoot at dusk.',
      'Pick your best 3.',
      'Walk a new route and shoot 20.',
      'Post or share one you are proud of.',
    ],
  ),
  Hobby(
    id: 'chess',
    name: 'Chess club',
    social: true,
    active: false,
    outdoor: false,
    evening: true,
    budget: HobbyBudget.free,
    why:
        'Long focus, real opponents and a club that notices when you miss a week.',
    where:
        'Kolkata has many chess clubs and evening tournaments; online rapid in between.',
    steps: [
      'Play 3 online games.',
      'Learn one opening.',
      'Find one club near you and its meeting day.',
      'Solve 10 puzzles.',
      'Go to the club.',
      'Play a full rapid game there.',
      'Sign up for the next meetup.',
    ],
  ),
  Hobby(
    id: 'volunteering',
    name: 'Volunteering',
    social: true,
    active: false,
    outdoor: true,
    evening: false,
    budget: HobbyBudget.free,
    why: 'Being needed by someone beats being numb for no one.',
    where: 'Local NGOs, animal shelters, para clubs and food drives.',
    steps: [
      'List two places that take volunteers.',
      'Message one.',
      'Ask what a first shift looks like.',
      'Fix a date.',
      'Go.',
      'Note how you felt that evening.',
      'Book the next one.',
    ],
  ),
  Hobby(
    id: 'badminton',
    name: 'Badminton',
    social: true,
    active: true,
    outdoor: false,
    evening: true,
    budget: HobbyBudget.low,
    why: 'Fast, social, and courts run in the evening.',
    where:
        'Club and para courts, indoor courts in Salt Lake and South Kolkata.',
    steps: [
      'Find a court and its evening fee.',
      'Get a racquet and shuttles.',
      'Find one partner.',
      'Play 30 minutes.',
      'Play again.',
      'Play a proper game with scores.',
      'Fix a weekly slot.',
    ],
  ),
  Hobby(
    id: 'yoga',
    name: 'Yoga / stretching',
    social: false,
    active: true,
    outdoor: false,
    evening: true,
    budget: HobbyBudget.free,
    why:
        'Calms the body when the restlessness hits, and needs nothing but a mat.',
    where: 'At home with a free video, or a para class.',
    steps: [
      'Clear a space the size of a mat.',
      'Do 10 minutes of a beginner video.',
      'Do 15 minutes.',
      'Try breathing practice for 5 minutes.',
      'Do 20 minutes.',
      'Do it during your risk window.',
      'Find a class or keep a fixed time.',
    ],
  ),
  Hobby(
    id: 'reading',
    name: 'Reading club',
    social: true,
    active: false,
    outdoor: false,
    evening: true,
    budget: HobbyBudget.free,
    why: 'A book plus a group that asks what you read keeps evenings occupied.',
    where: 'College Street for cheap books, libraries and reading circles.',
    steps: [
      'Pick one short book.',
      'Read 10 pages.',
      'Read 20 pages.',
      'Find one reading group or a friend who reads.',
      'Read 30 pages.',
      'Tell someone about it.',
      'Pick the next book.',
    ],
  ),
];

/// Quiz answers. Null means "no preference".
class HobbyQuiz {
  const HobbyQuiz({
    this.social,
    this.active,
    this.outdoor,
    this.budget,
    this.eveningOnly = true,
  });

  final bool? social;
  final bool? active;
  final bool? outdoor;

  /// Highest budget he is willing to spend.
  final HobbyBudget? budget;
  final bool eveningOnly;
}

/// Three suggestions, best first. Hard filter on budget and evening; soft
/// scoring on the rest. Ties keep the list order (deterministic).
List<Hobby> suggestHobbies(
  HobbyQuiz q, {
  int count = 3,
  Set<String> exclude = const {},
}) {
  int score(Hobby h) {
    var s = 0;
    if (q.social != null) s += h.social == q.social ? 2 : 0;
    if (q.active != null) s += h.active == q.active ? 2 : 0;
    if (q.outdoor != null) s += h.outdoor == q.outdoor ? 1 : 0;
    if (h.evening) s += 1;
    return s;
  }

  final pool = hobbies.where((h) {
    if (exclude.contains(h.id)) return false;
    if (q.budget != null && h.budget.index > q.budget!.index) return false;
    if (q.eveningOnly && !h.evening) return false;
    return true;
  }).toList();
  final indexed = [for (var i = 0; i < pool.length; i++) (i, pool[i])];
  indexed.sort((a, b) {
    final d = score(b.$2) - score(a.$2);
    return d != 0 ? d : a.$1 - b.$1;
  });
  return indexed.take(count).map((e) => e.$2).toList();
}

Hobby? hobbyById(String id) => hobbies.where((h) => h.id == id).firstOrNull;
