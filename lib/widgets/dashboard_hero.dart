import 'package:material_ui/material_ui.dart';

class DashboardHero extends StatelessWidget {
  const DashboardHero({
    super.key,
    required this.scroll,
    required this.onTournaments,
    required this.onScores,
  });

  final VoidCallback onTournaments;
  final VoidCallback onScores;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        const ink = Color(0xFFF4FFF7);
        const green = Color(0xFFBAF1CA);
        return ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: ColoredBox(
            color: const Color(0xFF102C24),
            child: Stack(
              children: [
                Positioned.fill(
                  top: -70,
                  child: ListenableBuilder(
                    listenable: scroll,
                    child: Image.asset(
                      'assets/club-match.jpg',
                      fit: BoxFit.cover,
                      alignment: wide
                          ? const Alignment(.4, -1)
                          : const Alignment(.58, 0),
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                    builder: (context, child) {
                      final offset =
                          scroll.hasClients &&
                              !MediaQuery.disableAnimationsOf(context)
                          ? (scroll.offset * .14).clamp(0.0, 16.0)
                          : 0.0;
                      return Transform.translate(
                        offset: Offset(0, 54 + offset),
                        child: child,
                      );
                    },
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: wide ? Alignment.centerLeft : Alignment.topLeft,
                        end: wide
                            ? Alignment.centerRight
                            : Alignment.bottomRight,
                        colors: wide
                            ? const [
                                Color(0xFA071F19),
                                Color(0xC40C281E),
                                Color(0x30091C14),
                              ]
                            : const [
                                Color(0xF008211A),
                                Color(0xCC09271C),
                                Color(0x95061D16),
                              ],
                        stops: const [0, .53, 1],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: wide ? 44 : 22,
                    vertical: wide ? 42 : 26,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: wide ? 530 : double.infinity,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Find your next match',
                          style:
                              (wide
                                      ? theme.textTheme.displayMedium
                                      : theme.textTheme.headlineLarge)
                                  ?.copyWith(
                                    color: ink,
                                    fontWeight: FontWeight.w800,
                                    height: 1.06,
                                    letterSpacing: -.8,
                                  ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Enter local tournaments, follow city cricket, and keep your own scorecards.',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: const Color(0xFFD7EBDD),
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: green,
                                foregroundColor: const Color(0xFF0D3021),
                                minimumSize: const Size(0, 44),
                              ),
                              onPressed: onTournaments,
                              icon: const Icon(Icons.emoji_events_outlined),
                              label: const Text('Find tournaments'),
                            ),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                backgroundColor: const Color(0x4A0D3021),
                                foregroundColor: ink,
                                minimumSize: const Size(0, 44),
                                side: const BorderSide(
                                  color: Color(0xA6D7EBDD),
                                ),
                              ),
                              onPressed: onScores,
                              child: const Text('See city scores'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
