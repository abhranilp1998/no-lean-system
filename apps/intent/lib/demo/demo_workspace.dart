import '../features/planning/domain/workspace.dart';

/// Fixed synthetic portfolio fixtures. Never written to a workspace repository.
class DemoWorkspace {
  static const period = 'Sample week · 30 Nov–6 Dec 2026';

  static IntentWorkspace create() => IntentWorkspace(
    goals: [
      IntentGoal(
        id: 'demo-goal-study',
        title: 'Make room for deep work',
        reason: 'Finish one meaningful piece of work before the evening ends.',
        profileId: 'demo-profile-study',
        sessionsPerWeek: 5,
      ),
      IntentGoal(
        id: 'demo-goal-read',
        title: 'Read a little, regularly',
        reason: 'Trade a few minutes of scrolling for a book I enjoy.',
        profileId: 'demo-profile-read',
        sessionsPerWeek: 3,
      ),
    ],
    profiles: [
      FocusProfile(
        id: 'demo-profile-study',
        name: 'Evening focus',
        durationMinutes: 50,
      ),
      FocusProfile(
        id: 'demo-profile-read',
        name: 'Reading reset',
        durationMinutes: 20,
      ),
    ],
  );

  static const sessions = [
    DemoSession('Monday', 'Evening focus', 50),
    DemoSession('Tuesday', 'Reading reset', 20),
    DemoSession('Wednesday', 'Evening focus', 50),
    DemoSession('Friday', 'Evening focus', 50),
  ];

  static int get totalMinutes =>
      sessions.fold(0, (total, session) => total + session.minutes);
}

class DemoSession {
  const DemoSession(this.day, this.profile, this.minutes);
  final String day;
  final String profile;
  final int minutes;
}
