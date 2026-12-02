import 'package:material_ui/material_ui.dart';

import 'screens/dashboard_screen.dart';
import 'screens/public_home_screen.dart';
import 'services/community_api.dart';
import 'services/community_session.dart';
import 'services/progress_storage.dart';
import 'theme/app_theme.dart';
import 'widgets/community_account.dart';

void main() => runApp(const CricRiseApp());

class CricRiseApp extends StatefulWidget {
  const CricRiseApp({
    super.key,
    this.storage,
    this.communityApi = const CommunityApi(),
  });

  final ProgressStorage? storage;
  final CommunityApi communityApi;

  @override
  State<CricRiseApp> createState() => _CricRiseAppState();
}

class _CricRiseAppState extends State<CricRiseApp> {
  ThemeMode _mode = ThemeMode.system;
  late final CommunitySession _session;
  GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  Object? _viewer;
  bool _checkingSession = true;

  @override
  void initState() {
    super.initState();
    _session = CommunitySession(widget.communityApi)
      ..addListener(_sessionChanged);
    _session.refresh();
  }

  void _sessionChanged() {
    final viewer = _session.user?['id'];
    setState(() {
      if (_viewer != viewer) {
        _viewer = viewer;
        _navigator = GlobalKey<NavigatorState>();
        _mode = ThemeMode.system;
      }
      if (!_session.loading) _checkingSession = false;
    });
  }

  @override
  void dispose() {
    _session.removeListener(_sessionChanged);
    _session.dispose();
    super.dispose();
  }

  void _openSignIn() {
    _navigator.currentState!.push<void>(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/sign-in'),
        builder: (_) => CommunityLoginPage(
          api: _session.api,
          onAuthenticated: () async {
            await _session.refresh();
            if (_session.user == null) {
              throw StateError('Could not open your account. Try again.');
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Overfield Cricket',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _mode,
      navigatorKey: _navigator,
      home: _checkingSession
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _viewer == null
          ? PublicHomeScreen(onSignIn: _openSignIn)
          : DashboardScreen(
              storage:
                  widget.storage ??
                  LocalProgressStorage(accountId: _viewer as int),
              communityApi: _session.api,
              session: _session,
              themeMode: _mode,
              onThemeModeChanged: (mode) {
                if (_mode != mode) setState(() => _mode = mode);
              },
            ),
    );
  }
}
