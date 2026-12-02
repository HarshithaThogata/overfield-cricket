import 'package:material_ui/material_ui.dart';

import '../services/community_api.dart';
import '../widgets/listing_report.dart';

class ModerationScreen extends StatefulWidget {
  const ModerationScreen({super.key, required this.api});

  final CommunityApi api;

  @override
  State<ModerationScreen> createState() => _ModerationScreenState();
}

class _ModerationScreenState extends State<ModerationScreen> {
  late Future<CommunityRecord> _reports = _fetch();
  bool _saving = false;

  Future<CommunityRecord> _fetch() => widget.api.get('/api/moderation');
  void _refresh() => setState(() => _reports = _fetch());

  Future<void> _review(CommunityRecord report, String decision) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.api.post('/api/moderation/reports/${report['id']}', {
        'decision': decision,
      });
      if (mounted) _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StateError
                  ? error.message
                  : 'Could not review this report.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _triageNote(CommunityRecord report) {
    final state = report['triage_state'];
    final summary = report['triage_summary'] as String?;
    final high = report['triage_priority'] == 'high';
    if (summary == null) {
      if (state == 'working') return const Text('AI is checking the listing.');
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        "${high ? 'Higher priority' : 'Routine'} · AI suggestion: $summary",
      ),
    );
  }

  Widget _group(List<CommunityRecord> group) {
    final first = group.first;
    if (group.length == 1 || first['status'] == 'hidden') {
      return _report(first, showTriage: true);
    }
    return Card(
      child: ExpansionTile(
        title: Text(first['title'] as String? ?? 'Listing removed'),
        subtitle: Text('${group.length} reports about this listing'),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          if (first['triage_summary'] != null) _triageNote(first),
          for (final report in group) _report(report),
        ],
      ),
    );
  }

  Widget _report(CommunityRecord report, {bool showTriage = false}) {
    final hidden = report['status'] == 'hidden';
    final kind = report['kind'] == 'match' ? 'Scoreboard' : 'Tournament';
    final reason = listingReportReasons[report['reason']] ?? 'Report';
    final detail = report['detail'] as String? ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              report['title'] as String? ?? 'Listing removed',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              [
                kind,
                if (report['city'] case final String city) city,
                hidden ? 'Hidden' : 'Pending review',
              ].join(' · '),
            ),
            Text(reason),
            if (detail.isNotEmpty) Text(detail),
            if (showTriage && !hidden) _triageNote(report),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (hidden)
                  OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => _review(report, 'restore'),
                    child: const Text('Restore listing'),
                  )
                else ...[
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => _review(report, 'dismiss'),
                    child: const Text('Dismiss report'),
                  ),
                  FilledButton.tonal(
                    onPressed: _saving ? null : () => _review(report, 'hide'),
                    child: const Text('Hide listing'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Review reports'),
      actions: [
        IconButton(
          tooltip: 'Refresh reports',
          onPressed: _saving ? null : _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<CommunityRecord>(
        future: _reports,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: _refresh,
                child: const Text('Could not load reports. Retry'),
              ),
            );
          }
          final reports =
              (snapshot.data?['reports'] as List<dynamic>? ?? const [])
                  .cast<CommunityRecord>();
          final groups = <(Object?, Object?, Object?), List<CommunityRecord>>{};
          for (final report in reports) {
            final key = (report['kind'], report['target_id'], report['status']);
            (groups[key] ??= []).add(report);
          }
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (reports.isEmpty)
                    const Text('No pending reports or hidden listings.'),
                  if (reports.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Review flagged reports first. Routine reports can wait until you have time.',
                      ),
                    ),
                  for (final group in groups.values) _group(group),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
