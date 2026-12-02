import 'community_transport_stub.dart'
    if (dart.library.js_interop) 'community_transport_web.dart';

typedef CommunityRecord = Map<String, dynamic>;

class CommunityApi {
  const CommunityApi();

  Future<CommunityRecord> get(String path) async =>
      Map<String, dynamic>.from(await sendCommunityRequest(path, null) as Map);

  Future<CommunityRecord> postResult(
    String path,
    Map<String, Object?> data,
  ) async =>
      Map<String, dynamic>.from(await sendCommunityRequest(path, data) as Map);

  Future<void> post(String path, [Map<String, Object?> data = const {}]) async {
    await sendCommunityRequest(path, data);
  }
}
