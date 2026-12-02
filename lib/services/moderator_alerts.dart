import 'community_api.dart';

Future<List<CommunityRecord>> loadModeratorAlerts(CommunityApi api) async {
  try {
    final result = await api.get('/api/moderation/alerts');
    return (result['alerts'] as List<dynamic>? ?? const [])
        .cast<CommunityRecord>();
  } catch (_) {
    return const [];
  }
}

String moderatorAlertKey(int moderatorId, CommunityRecord alert) =>
    'notification:moderation:$moderatorId:${alert['id']}';
