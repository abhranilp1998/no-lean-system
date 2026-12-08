/// Offline taper guidance. Plain words, researched in advance
/// (docs/taper-research.md). No helpline or emergency numbers: warning
/// signs point to his own SOS contact, a doctor or the nearest hospital.
library;

/// Always shown on the taper screens.
const taperSafetyRules = <String>[
  'Don\'t mix it with benzos, alcohol, sleeping pills or another syrup. '
      'Together they can slow your breathing until it stops.',
  'After you cut down, your body handles less. Going back to your old '
      'amount, even once, can be dangerous. Tolerance drops in about a week.',
  'Take only the syrup you already use, measured, once you\'ve checked the '
      'target. Never double up to "catch up".',
  'Feeling rough is expected. Feeling in danger is not. If you see any '
      'warning sign below, stop and get help.',
];

/// Warning signs: hospital / SOS contact now.
const taperWarningSigns = <String>[
  'Very slow or shallow breathing, or lips turning blue',
  'Can\'t be woken up, or very confused',
  'A seizure (fit)',
  'Chest pain, or a racing heart that won\'t settle',
  'Vomiting or diarrhoea so bad you can\'t keep water down for a day '
      '(very little dark pee, dizzy, fainting)',
  'Blood in vomit or stool',
  'Thoughts of hurting yourself',
];

const taperWarningAction =
    'Any of these: go to the nearest hospital now, or call your SOS contact '
    'to take you. Tell them what you took and how much.';

/// When to see a doctor (not an emergency).
const taperSeeDoctor = <String>[
  'The plan keeps failing even with Holds.',
  'You also take benzos (alprazolam, clonazepam, etc).',
  'You have heart, lung or liver problems, epilepsy, or are pregnant.',
  'A doctor can give medicine that makes withdrawal much easier, and can '
      'supervise the taper. A de-addiction clinic or psychiatrist can help.',
];

const taperBenzoNote =
    'Benzos are not part of this taper. Cutting or stopping benzos on your '
    'own can cause seizures. A benzo taper must be planned with a doctor. '
    'Keep taking them only as your doctor says, and never with the syrup.';

const taperPromethazineNote =
    'Many syrups also have promethazine or chlorpheniramine. They add to the '
    'sleepiness and the slow breathing, and coming off them can bring a few '
    'nights of bad sleep, restlessness and sweating. That passes.';

/// When to press Hold.
const taperHoldWhen = <String>[
  'You can\'t sleep for more than one or two nights.',
  'Sweats, cramps, diarrhoea or chills are strong.',
  'Cravings are so strong you\'re close to taking extra.',
  'Life is extra hard this week (exams, work deadline, a loss).',
];

const taperHoldWhy =
    'Holding is not failing. Staying longer on a step lets your body catch up. '
    'Slower tapers work better than fast ones. The plan never speeds up.';

const taperOverTargetNote =
    'Took more than the target? It happens. No reset, no shame. Log what you '
    'really took. If it keeps happening, re-plan from where you really are. '
    'A plan you can follow beats a plan you keep breaking.';

/// What a cut usually feels like (a short-acting opioid such as codeine).
class TaperPhase {
  const TaperPhase(this.when, this.what);
  final String when;
  final String what;
}

const taperAfterCut = <TaperPhase>[
  TaperPhase(
    'Day 1–2 after a cut',
    'Restless, yawning, runny nose, watery eyes, a bit anxious. Cravings '
        'at your usual time.',
  ),
  TaperPhase(
    'Day 2–4',
    'Usually the hardest part of a step: poorer sleep, aches, loose stools, '
        'hot and cold, irritable.',
  ),
  TaperPhase(
    'Day 4–7',
    'Body settles at the new amount. Sleep and mood still a bit off.',
  ),
  TaperPhase(
    'Rest of the step',
    'Mostly steady. This is when you\'re ready for the next small cut.',
  ),
];

const taperNearTheEnd = <TaperPhase>[
  TaperPhase(
    'Last steps and after stopping',
    'Low doses can feel harder than expected. Steps below 20 ml last at '
        'least 2 weeks. After the last dose, the worst is usually over in '
        '5–7 days.',
  ),
  TaperPhase(
    'Weeks to months after',
    'Low mood, poor sleep and cravings can come in waves. They get weaker '
        'with time, routine and movement.',
  ),
];

/// Comfort tips, by symptom.
const taperComfortTips = <(String, String)>[
  (
    'Diarrhoea or vomiting',
    'Sip ORS after every loose stool. Small bland meals: banana, rice, curd, '
        'khichdi, toast.',
  ),
  (
    'Aches',
    'Warm bath, hot water bottle, gentle stretching. Paracetamol as the pack '
        'says (check with a pharmacist).',
  ),
  (
    'Can\'t sleep',
    'Same bedtime every night, no phone in bed, short walk in daylight. '
        'Don\'t use sleeping pills or extra syrup to sleep.',
  ),
  (
    'Restless or anxious',
    'Slow breathing (in 4, out 6), a walk, a shower, call someone. It peaks '
        'and passes.',
  ),
  (
    'Cravings',
    'Delay 10 minutes, change rooms, eat something, text your SOS contact. '
        'Don\'t keep extra syrup in the house.',
  ),
  (
    'Runny nose, sweats',
    'Drink water, change clothes, cool cloth. Normal during a cut.',
  ),
];

/// Plain words for the check-in scales.
const taperSymptomWords = <String>[
  'None',
  'Mild',
  'Medium',
  'Strong',
  'Very bad',
];
const taperSleepWords = <String>['Bad', 'Okay', 'Good'];
const taperMoodWords = <String>['Low', 'Okay', 'Good'];

const taperDisclaimer =
    'General information from health guidelines (HHS 2019, CDC 2022, NICE). '
    'Not a doctor. A doctor-led taper is safer and easier.';
