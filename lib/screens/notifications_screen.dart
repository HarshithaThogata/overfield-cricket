import 'package:material_ui/material_ui.dart';

import '../services/community_api.dart';
import '../services/moderator_alerts.dart';
import '../services/progress_storage.dart';
import '../widgets/save_progress.dart';
import 'moderation_screen.dart';

typedef _Update = ({
  String key,
  String title,
  String detail,
  DateTime time,
  bool moderation,
});

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.api,
    required this.progress,
  });

  final CommunityApi api;
  final ProgressController progress;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<
    ({
      CommunityRecord account,
      CommunityRecord community,
      List<CommunityRecord> alerts,
    })
  >
  _records = _load();

  Future<
    ({
      CommunityRecord account,
      CommunityRecord community,
      List<CommunityRecord> alerts,
    })
  >
  _load() async {
    final [account, community] = await Future.wait([
      widget.api.get('/api/account'),
      widget.api.get('/api/community'),
    ]);
    final user = account['user'] as CommunityRecord?;
    final alerts = user?['moderator'] == true
        ? await loadModeratorAlerts(widget.api)
        : const <CommunityRecord>[];
    return (account: account, community: community, alerts: alerts);
  }

  void _refresh() => setState(() => _records = _load());

  @override
  Widget build(BuildContext context) {
    final progress = widget.progress;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            onPressed: _refresh,
            tooltip: 'Refresh notifications',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body:
          FutureBuilder<
            ({
              CommunityRecord account,
              CommunityRecord community,
              List<CommunityRecord> alerts,
            })
          >(
            future: _records,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError || !snapshot.hasData) {
                return Center(
                  child: TextButton(
                    onPressed: _refresh,
                    child: const Text('Could not load notifications. Retry'),
                  ),
                );
              }
              final data = snapshot.data!;
              return ListenableBuilder(
                listenable: progress,
                builder: (context, _) {
                  final updates = _notifications(
                    data.account,
                    data.community,
                    data.alerts,
                    progress,
                  );
                  return Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          const Text(
                            'Tournament application decisions and updates from bookmarked matches.',
                          ),
                          if ((data.account['user']
                                  as CommunityRecord?)?['moderator'] ==
                              true)
                            const Text(
                              'Flagged reports appear here when they need a closer look.',
                            ),
                          if (updates.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 20),
                              child: Text(
                                'No notifications yet. Bookmark a match or apply to a tournament to see updates here.',
                              ),
                            ),
                          for (final item in updates)
                            Card(
                              child: ListTile(
                                leading: Icon(
                                  progress.contains(item.key)
                                      ? Icons.notifications_none
                                      : Icons.notifications_active_outlined,
                                ),
                                title: Text(item.title),
                                onTap: item.moderation
                                    ? () async {
                                        if (progress.ready &&
                                            !progress.contains(item.key)) {
                                          await saveProgress(
                                            context,
                                            () => progress.toggle(item.key),
                                          );
                                        }
                                        if (!context.mounted) return;
                                        await Navigator.of(context).push<void>(
                                          MaterialPageRoute(
                                            builder: (_) => ModerationScreen(
                                              api: widget.api,
                                            ),
                                          ),
                                        );
                                        if (mounted) _refresh();
                                      }
                                    : null,
                                subtitle: Text(item.detail),
                                trailing: progress.contains(item.key)
                                    ? null
                                    : IconButton(
                                        tooltip: 'Mark as read',
                                        onPressed: progress.ready
                                            ? () => saveProgress(
                                                context,
                                                () => progress.toggle(item.key),
                                              )
                                            : null,
                                        icon: const Icon(Icons.done),
                                      ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
    );
  }
}

List<_Update> _notifications(
  CommunityRecord account,
  CommunityRecord community,
  List<CommunityRecord> alerts,
  ProgressController progress,
) {
  final updates = <_Update>[];
  final user = account['user'] as CommunityRecord?;
  final applications = (account['applications'] as List<dynamic>? ?? const [])
      .cast<CommunityRecord>();
  final matches = (community['matches'] as List<dynamic>? ?? const [])
      .cast<CommunityRecord>();
  if (user?['moderator'] == true) {
    for (final alert in alerts) {
      final time = DateTime.tryParse(alert['created_at'] as String? ?? '');
      if (time == null) continue;
      updates.add((
        key: moderatorAlertKey(user!['id'] as int, alert),
        title: 'Listing needs moderator review',
        detail: '${alert['title']} · Open the report queue',
        time: time,
        moderation: true,
      ));
    }
  }
  if (user != null) {
    for (final record in applications) {
      final status = record['status'];
      final time = DateTime.tryParse(record['decided_at'] as String? ?? '');
      if ((status != 'accepted' && status != 'declined') || time == null) {
        continue;
      }
      updates.add((
        key:
            "notification:application:${user['id']}:${record['id']}:${time.microsecondsSinceEpoch}:$status",
        title: "Application $status for ${record['name']}",
        detail: "Team: ${record['team']}",
        time: time,
        moderation: false,
      ));
    }
  }
  for (final match in matches) {
    final id = match['id'];
    final status = match['status'];
    if (!progress.contains('match:community:$id') ||
        (status != 'live' && status != 'final')) {
      continue;
    }
    final time = DateTime.tryParse(match['updated_at'] as String? ?? '');
    if (time == null) continue;
    updates.add((
      key: 'notification:match:$id:$status',
      title: status == 'live'
          ? 'Bookmarked match is live'
          : 'Bookmarked match finished',
      detail: "${match['home']} vs ${match['away']}",
      time: time,
      moderation: false,
    ));
  }
  return updates..sort((a, b) {
    if (a.moderation != b.moderation) return a.moderation ? -1 : 1;
    return b.time.compareTo(a.time);
  });
}
