import 'package:flutter/foundation.dart';

import 'community_api.dart';

class CommunitySession extends ChangeNotifier {
  CommunitySession(this.api);

  final CommunityApi api;
  CommunityRecord? _account;
  bool _loading = false;
  bool _disposed = false;
  String? _error;
  int _request = 0;

  CommunityRecord? get user => _account?['user'] as CommunityRecord?;
  bool get loading => _loading;
  String? get error => _error;
  List<CommunityRecord> get applications => _records('applications');
  List<CommunityRecord> get tournaments => _records('tournaments');
  List<CommunityRecord> get scoreboards => _records('scoreboards');

  List<CommunityRecord> _records(String key) =>
      (_account?[key] as List<dynamic>? ?? const []).cast<CommunityRecord>();

  Future<void> refresh() async {
    if (_disposed) return;
    final request = ++_request;
    _loading = true;
    notifyListeners();
    try {
      final account = await api.get('/api/account');
      if (_disposed || request != _request) return;
      _account = account;
      _error = null;
    } catch (_) {
      if (_disposed || request != _request) return;
      _error = 'Could not refresh your account.';
    } finally {
      if (!_disposed && request == _request) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> signOut() async {
    if (_disposed) return;
    ++_request;
    _loading = true;
    notifyListeners();
    try {
      await api.post('/api/logout');
      if (!_disposed) {
        _account = null;
        _error = null;
      }
    } finally {
      if (!_disposed) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  void reconcileViewer(CommunityRecord? viewer) {
    if (!_loading && viewer?['id'] != user?['id']) refresh();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
