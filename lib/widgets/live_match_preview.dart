import 'package:material_ui/material_ui.dart';

import '../services/community_api.dart';

class LiveMatchPreview extends StatelessWidget {
  const LiveMatchPreview({
    super.key,
    required this.data,
    required this.onScores,
  });

  final Future<CommunityRecord?> data;
  final VoidCallback onScores;

  @override
  Widget build(BuildContext context) => FutureBuilder<CommunityRecord?>(
    future: data,
    builder: (context, snapshot) {
      final matches = (snapshot.data?['matches'] as List? ?? const [])
          .whereType<CommunityRecord>();
      final live = matches
          .where((match) => match['status'] == 'live')
          .firstOrNull;
      if (live != null) return _LiveScoreCard(match: live, onScores: onScores);
      final colors = Theme.of(context).colorScheme;
      final note = snapshot.connectionState != ConnectionState.done
          ? 'Checking for live matches…'
          : snapshot.data == null
          ? 'Live scores are temporarily unavailable.'
          : 'No city matches are live right now.';
      return Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          minTileHeight: 84,
          leading: CircleAvatar(
            backgroundColor: colors.secondaryContainer,
            foregroundColor: colors.onSecondaryContainer,
            child: const Icon(Icons.sensors),
          ),
          title: const Text('City scoreboards'),
          subtitle: Text(note),
          trailing: const Icon(Icons.chevron_right),
          onTap: onScores,
        ),
      );
    },
  );
}

class _LiveScoreCard extends StatelessWidget {
  const _LiveScoreCard({required this.match, required this.onScores});

  final CommunityRecord match;
  final VoidCallback onScores;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Text(
                      'Live',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ),
                ),
                Text(
                  "${match['city']} · ${match['venue']}",
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              "${match['home']} vs ${match['away']}",
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _InningsScore(value: match['home_score'])),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  child: Text('vs'),
                ),
                Expanded(
                  child: _InningsScore(value: match['away_score'], end: true),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: onScores,
                icon: const Icon(Icons.arrow_forward),
                iconAlignment: IconAlignment.end,
                label: const Text('View city scoreboards'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InningsScore extends StatelessWidget {
  const _InningsScore({required this.value, this.end = false});

  final Object? value;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final raw = value is String ? value as String : '';
    final divider = raw.endsWith(')') ? raw.indexOf(' (') : -1;
    final score = divider < 0 ? raw : raw.substring(0, divider);
    final overs = divider < 0
        ? null
        : raw.substring(divider + 2, raw.length - 1);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          score.isEmpty ? '—' : score,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        if (overs != null) Text(overs, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
