import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/community_session.dart';
import '../services/progress_storage.dart';
import 'community_account.dart';
import '../services/coach_model_stub.dart'
    if (dart.library.js_interop) '../services/coach_model_web.dart';

class PlayerSnapshot {
  PlayerSnapshot(ProgressController progress) {
    final records = (progress.document('performances') as List? ?? const [])
        .whereType<Map>();
    for (final record in records) {
      matches++;
      runs += _count(record, 'runs');
      balls += _count(record, 'balls');
      wickets += _count(record, 'wickets');
    }
  }

  int matches = 0;
  int runs = 0;
  int balls = 0;
  int wickets = 0;

  static int _count(Map record, String key) =>
      int.tryParse(record[key]?.toString() ?? '') ?? 0;
}

class PerformanceOverview extends StatelessWidget {
  const PerformanceOverview({
    super.key,
    required this.stats,
    required this.onOpen,
  });

  final PlayerSnapshot stats;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    if (stats.matches == 0) {
      return Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          minTileHeight: 84,
          leading: const Icon(Icons.bar_chart_outlined),
          title: const Text('Your performance'),
          subtitle: const Text(
            'Add a match to start tracking runs and wickets.',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: onOpen,
        ),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your performance',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 32,
              runSpacing: 12,
              children: [
                for (final (label, value) in [
                  ('Matches', stats.matches),
                  ('Runs', stats.runs),
                  ('Wickets', stats.wickets),
                ])
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$value',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(label),
                    ],
                  ),
              ],
            ),
            TextButton(
              onPressed: onOpen,
              child: const Text('Open performance log'),
            ),
          ],
        ),
      ),
    );
  }
}

class PracticeCoach extends StatefulWidget {
  const PracticeCoach({
    super.key,
    required this.stats,
    required this.session,
    required this.onTraining,
  });

  final PlayerSnapshot stats;
  final CommunitySession session;
  final VoidCallback onTraining;

  @override
  State<PracticeCoach> createState() => _PracticeCoachState();
}

class _PracticeCoachState extends State<PracticeCoach> {
  bool _batting = true;
  final _question = TextEditingController();
  late final _availability = _availableCoaches();
  bool _asking = false;
  double? _downloadProgress;
  String? _answer;
  String? _error;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<({String local, bool online, bool runsOnHost})>
  _availableCoaches() async {
    final local = coachAvailability().timeout(
      const Duration(seconds: 3),
      onTimeout: () => hasCoachModel ? 'checking' : 'unavailable',
    );
    final online = widget.session.api
        .get('/api/coach')
        .then(
          (record) => (
            available: record['available'] == true,
            runsOnHost: record['runsOnHost'] == true,
          ),
          onError: (Object _) => (available: false, runsOnHost: false),
        );
    final server = await online;
    return (
      local: await local,
      online: server.available,
      runsOnHost: server.runsOnHost,
    );
  }

  Future<void> _signIn() async {
    if (await signInToCommunity(context, widget.session) && mounted) {
      setState(() {});
    }
  }

  Future<void> _ask({required bool online}) async {
    final stats = widget.stats;
    final focus = _batting ? 'batting' : 'bowling';
    final question = _question.text.trim();
    setState(() {
      _asking = true;
      _downloadProgress = null;
      _answer = null;
      _error = null;
    });
    try {
      final String answer;
      if (online) {
        final reply = await widget.session.api.postResult('/api/coach', {
          'focus': focus,
          'question': question,
        });
        answer = reply['answer'] as String? ?? '';
      } else {
        answer = await askCoach(
          'You are a grassroots cricket practice coach. Give one short, practical '
          'cricket practice plan with a measurable goal. Stay within cricket training '
          'and do not invent match details or make assumptions about injuries. '
          'Use plain English, up to 120 words. Focus: $focus. Player log: '
          '${stats.matches} matches, ${stats.runs} runs off ${stats.balls} balls, '
          '${stats.wickets} wickets. Player question: '
          '${question.isEmpty ? "What should I practise next?" : question}',
          onDownload: (progress) {
            if (mounted) setState(() => _downloadProgress = progress);
          },
        );
      }
      if (!mounted) return;
      if (answer.isEmpty) {
        setState(() => _error = 'No answer came back. Try again.');
      } else {
        setState(() => _answer = answer);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = online && error is StateError ? error.message : 'AI Coach could not answer. Try again or use a suggested drill.';
        });
      }
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = widget.stats;
    final rate = stats.balls == 0 ? null : stats.runs * 100 / stats.balls;
    final plan = _batting
        ? (rate == null
              ? 'Play 18 controlled shots and record how many you place through a target gate.'
              : rate < 100
              ? 'Practice rotating strike. Use three sets of six balls and aim for a controlled single on four balls in each set.'
              : 'Practice shot selection. Use three sets of six balls and set yourself a scoring target without adding risky shots.')
        : (stats.wickets == 0
              ? 'Bowl three sets of six balls at a marked length. Count how often you hit the target.'
              : 'Bowl two six-ball sets at a marked length. In the final set, alternate two planned deliveries and track accuracy.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Choose a focus for your next session. Suggestions use your saved performance log.',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Batting'),
              selected: _batting,
              onSelected: (_) => setState(() => _batting = true),
            ),
            ChoiceChip(
              label: const Text('Bowling'),
              selected: !_batting,
              onSelected: (_) => setState(() => _batting = false),
            ),
          ],
        ),
        Card(
          child: ListTile(
            title: Text(_batting ? 'Batting drill' : 'Bowling drill'),
            subtitle: Text(plan),
          ),
        ),
        TextButton(
          onPressed: widget.onTraining,
          child: const Text('Open training drills'),
        ),
        const SizedBox(height: 16),
        Text('AI Coach', style: Theme.of(context).textTheme.titleLarge),
        FutureBuilder<({String local, bool online, bool runsOnHost})>(
          future: _availability,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Text('Checking AI Coach availability…');
            }
            final available = snapshot.data!;
            final status = available.local;
            final useOnline =
                available.online &&
                (available.runsOnHost ||
                    !hasCoachModel ||
                    status == 'unavailable');
            if (useOnline && widget.session.user == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Sign in to use online AI Coach. The suggested drills above are also available.',
                  ),
                  FilledButton(
                    onPressed: _signIn,
                    child: const Text('Sign in to ask'),
                  ),
                ],
              );
            }
            if (!useOnline && (!hasCoachModel || status == 'unavailable')) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasCoachModel
                        ? 'Chrome reports that its local AI model is unavailable on this setup. Check that desktop Chrome is up to date, then try on an unmetered connection.'
                        : 'To use AI Coach, open Overfield Cricket in the desktop Google Chrome app. If you are on a phone or using an in-app browser, the suggested drills above are available.',
                  ),
                  if (kIsWeb)
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(
                            text: '${Uri.base.origin}${Uri.base.path}',
                          ),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'App link copied. Paste it into desktop Chrome.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy),
                      label: const Text('Copy app link'),
                    ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(switch ((useOnline, available.runsOnHost, status)) {
                  (true, true, _) => 'The preview computer answers your question. No model download is needed on your phone.',
                  (true, false, _) => 'Your question and practice focus are sent to Cloudflare. Keep personal details out of your question.',
                  (false, _, 'available') =>
                    'Ask about cricket practice. Coaching runs on this device.',
                  _ => 'Chrome may download its on-device model when you first ask.',
                }),
                TextField(
                  controller: _question,
                  maxLength: 400,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Your cricket question (optional)',
                  ),
                ),
                FilledButton(
                  onPressed: _asking ? null : () => _ask(online: useOnline),
                  child: Text(_asking ? 'Preparing advice…' : 'Ask AI Coach'),
                ),
                if (_asking) ...[
                  LinearProgressIndicator(
                    value: _downloadProgress == 1 ? null : _downloadProgress,
                  ),
                  if (_downloadProgress case final double progress)
                    Text(
                      progress < 1
                          ? 'Downloading Chrome model · ${(progress * 100).round()}%'
                          : 'Generating your coaching reply…',
                    ),
                ],
                if (_error case final String error) Text(error),
                if (_answer case final String answer)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: SelectableText(answer),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class PlayerAchievements extends StatelessWidget {
  const PlayerAchievements({super.key, required this.stats});

  final PlayerSnapshot stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final badges = [
      ('First match', 'Matches logged', stats.matches, 1, Icons.flag_outlined),
      (
        'Regular player',
        'Matches logged',
        stats.matches,
        5,
        Icons.calendar_month_outlined,
      ),
      (
        'Club regular',
        'Matches logged',
        stats.matches,
        10,
        Icons.emoji_events_outlined,
      ),
      ('Run maker', 'Runs scored', stats.runs, 50, Icons.sports_cricket),
      ('Century of runs', 'Runs scored', stats.runs, 100, Icons.stars_outlined),
      ('Run collector', 'Runs scored', stats.runs, 500, Icons.bolt_outlined),
      ('First wicket', 'Wickets taken', stats.wickets, 1, Icons.adjust),
      ('Wicket taker', 'Wickets taken', stats.wickets, 5, Icons.track_changes),
      (
        'Strike bowler',
        'Wickets taken',
        stats.wickets,
        20,
        Icons.military_tech_outlined,
      ),
      (
        'Time in the middle',
        'Balls faced',
        stats.balls,
        100,
        Icons.timer_outlined,
      ),
    ];
    final earned = badges.where((badge) => badge.$3 >= badge.$4).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$earned of ${badges.length} badges earned',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        for (final (title, goal, value, target, icon) in badges)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: value >= target
                    ? colors.primaryContainer
                    : colors.surfaceContainerHighest,
                foregroundColor: value >= target
                    ? colors.onPrimaryContainer
                    : colors.onSurfaceVariant,
                child: Icon(icon),
              ),
              title: Text(title),
              subtitle: Text(
                value >= target
                    ? 'Earned · $goal: $target'
                    : '$goal: $value / $target',
              ),
              trailing: Icon(
                value >= target
                    ? Icons.check_circle_outline
                    : Icons.lock_outline,
              ),
            ),
          ),
      ],
    );
  }
}
