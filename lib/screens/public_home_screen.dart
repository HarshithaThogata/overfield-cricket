import 'package:material_ui/material_ui.dart';

import '../widgets/home_footer.dart';
import '../widgets/stadium_backdrop.dart';

class PublicHomeScreen extends StatelessWidget {
  PublicHomeScreen({super.key, required this.onSignIn});

  final VoidCallback onSignIn;
  final _featuresAnchor = GlobalKey();

  static const _features = [
    (
      Icons.scoreboard_outlined,
      'Score',
      'Post a live scoreboard or log a practice match ball by ball.',
    ),
    (
      Icons.person_outline,
      'Profile',
      'Add your photo, playing role, and cricket details.',
    ),
    (
      Icons.insights_outlined,
      'Analyse',
      'Track your runs, wickets, and strike rate. Ask AI Coach for a drill to work on next.',
    ),
    (
      Icons.play_circle_outline,
      'Watch',
      'Follow stream and replay links shared by match scorers.',
    ),
    (
      Icons.military_tech_outlined,
      'Recognize',
      'Earn player badges and see Player of the Match awards.',
    ),
    (
      Icons.emoji_events_outlined,
      'Organize',
      'List a tournament, manage entries, and schedule fixtures. Players can find grounds and apply with a team.',
    ),
  ];

  void _scrollToFeatures(BuildContext context) {
    final target = _featuresAnchor.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 40,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF5E7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Image.asset(
                'assets/overfield-mark.png',
                excludeFromSemantics: true,
              ),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text('Overfield Cricket', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 16),
            child: FilledButton(
              onPressed: onSignIn,
              child: const Text('Sign in'),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StadiumBackdrop(
              child: Align(
                alignment: Alignment.center,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 680;
                      return Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: wide ? 56 : 22,
                          vertical: wide ? 96 : 55,
                        ),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: SizedBox(
                            width: 620,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Cricket starts\nclose to home.',
                                  style:
                                      (wide
                                              ? theme.textTheme.displayLarge
                                              : theme.textTheme.displaySmall)
                                          ?.copyWith(
                                            color: const Color(0xFFF5FFF4),
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -1.4,
                                            height: 1.02,
                                          ),
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  'Find tournaments near you, follow local scoreboards, and build your game with a player profile, match stats, and AI Coach.',
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    color: const Color(0xFFE3F0E6),
                                    height: 1.5,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 10,
                                  children: [
                                    FilledButton.icon(
                                      onPressed: onSignIn,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xFFCFF68A,
                                        ),
                                        foregroundColor: const Color(
                                          0xFF142715,
                                        ),
                                        minimumSize: const Size(0, 48),
                                      ),
                                      icon: const Icon(Icons.arrow_forward),
                                      label: const Text('Get started'),
                                    ),
                                    OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        side: const BorderSide(
                                          color: Color(0x99FFFFFF),
                                        ),
                                        minimumSize: const Size(0, 48),
                                      ),
                                      onPressed: () =>
                                          _scrollToFeatures(context),
                                      child: const Text('Explore features'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            Align(
              key: _featuresAnchor,
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1160),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 36, 22, 42),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'What you can do on Overfield',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 20),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          const gap = 14.0;
                          final width = constraints.maxWidth;
                          final columns = width >= 830
                              ? 3
                              : (width >= 490 ? 2 : 1);
                          return Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              for (final (icon, title, description)
                                  in _features)
                                SizedBox(
                                  width:
                                      (width - (columns - 1) * gap) / columns,
                                  child: Card(
                                    margin: EdgeInsets.zero,
                                    clipBehavior: Clip.antiAlias,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      side: BorderSide(
                                        color: colors.outlineVariant,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(18),
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          minHeight: columns > 1 ? 126 : 0,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            DecoratedBox(
                                              decoration: BoxDecoration(
                                                color:
                                                    colors.secondaryContainer,
                                                borderRadius:
                                                    BorderRadius.circular(11),
                                              ),
                                              child: Padding(
                                                padding: const EdgeInsets.all(
                                                  10,
                                                ),
                                                child: Icon(
                                                  icon,
                                                  color: colors
                                                      .onSecondaryContainer,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 11),
                                            Text(
                                              title,
                                              style: theme.textTheme.titleLarge,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              description,
                                              style: theme.textTheme.bodyMedium,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.center,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1160),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 30),
                  child: HomeFooter(
                    onExplore: () => _scrollToFeatures(context),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
