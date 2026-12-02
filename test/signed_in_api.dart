import 'package:cricrise/services/community_api.dart';

class SignedInTestApi extends CommunityApi {
  const SignedInTestApi();

  @override
  Future<CommunityRecord> get(String path) async => {
    'user': {'id': 1, 'name': 'Test player'},
  };
}
