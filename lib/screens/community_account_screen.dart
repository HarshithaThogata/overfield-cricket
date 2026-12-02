import 'package:material_ui/material_ui.dart';

import '../services/community_session.dart';
import '../widgets/community_account.dart';
import '../widgets/record_editor.dart';
import '../widgets/scoreboard_editor.dart';
import 'admin_users_screen.dart';
import 'change_password_page.dart';
import 'moderation_screen.dart';
import 'recovery_code_page.dart';

class CommunityAccountScreen extends StatefulWidget {
  const CommunityAccountScreen({
    super.key,
    required this.session,
    required this.onBrowse,
  });

  final CommunitySession session;
  final VoidCallback onBrowse;

  @override
  State<CommunityAccountScreen> createState() => _CommunityAccountScreenState();
}

class _CommunityAccountScreenState extends State<CommunityAccountScreen> {
  CommunitySession get _session => widget.session;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    // Refresh on entry so decisions made by an organizer are visible here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _session.refresh();
    });
  }

  Future<void> _changePassword() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ChangePasswordPage(api: _session.api)),
    );
    if (changed == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Password updated.')));
    }
  }

  Future<void> _editMatch(Map<String, dynamic> match, bool details) async {
    if (!details) {
      final saved = await editScoreboard(
        context,
        match,
        onSave: (fields) =>
            _session.api.post('/api/matches/${match['id']}/score', fields),
      );
      if (saved == true && mounted) await _session.refresh();
      return;
    }
    final fields = await editMatchDetails(context, match);
    if (fields == null || !mounted || _working) return;
    setState(() => _working = true);
    try {
      await _session.api.post('/api/matches/${match['id']}/details', fields);
      await _session.refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StateError
                  ? error.message
                  : 'Could not update the scoreboard.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _deleteScoreboard(int id) async {
    if (_working ||
        !await confirmRemoval(context, 'this scoreboard') ||
        !mounted) {
      return;
    }
    setState(() => _working = true);
    try {
      await _session.api.post('/api/matches/$id/delete');
      await _session.refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StateError
                  ? error.message
                  : 'Could not delete the scoreboard.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _signOut() async {
    try {
      await _session.signOut();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not sign out. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Account'),
        actions: [
          ListenableBuilder(
            listenable: _session,
            builder: (context, child) => IconButton(
              tooltip: 'Refresh account',
              onPressed: _session.loading ? null : _session.refresh,
              icon: const Icon(Icons.refresh),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _session,
          builder: (context, child) {
            final user = _session.user;
            final text = Theme.of(context).textTheme;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_session.loading) const LinearProgressIndicator(),
                    if (_session.error case final error?) Text(error),
                    if (user == null) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Sign in to apply for tournaments or publish scores.',
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilledButton(
                          onPressed: _session.loading
                              ? null
                              : () => signInToCommunity(context, _session),
                          child: const Text('Sign in or create account'),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      Text(user['name'] as String, style: text.headlineSmall),
                      Text("Account ID: ${user['id']}"),
                      if (user['moderator'] == true)
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      AdminUsersScreen(api: _session.api),
                                ),
                              ),
                              icon: const Icon(Icons.manage_accounts_outlined),
                              label: const Text('Manage users'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ModerationScreen(api: _session.api),
                                ),
                              ),
                              icon: const Icon(Icons.flag_outlined),
                              label: const Text('Review reports'),
                            ),
                          ],
                        ),
                      if (user['contact'] case final String contact) ...[
                        Text(
                          user['contactType'] == 'phone'
                              ? 'Phone number'
                              : 'Email address',
                        ),
                        Text(contact),
                        const Text('Your sign-in contact is private.'),
                      ] else if (user['username']
                          case final String username) ...[
                        const Text('Username'),
                        Text('@$username'),
                      ],
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          onPressed: _session.loading ? null : _signOut,
                          child: const Text('Sign out'),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton(
                          onPressed: _session.loading ? null : _changePassword,
                          child: const Text('Change password'),
                        ),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton(
                          onPressed: _session.loading
                              ? null
                              : () => Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        RecoveryCodePage(api: _session.api),
                                  ),
                                ),
                          child: const Text('Recovery code'),
                        ),
                      ),
                      Text('Where your data is saved', style: text.titleLarge),
                      const Text(
                        'Account details, tournament applications and published scores are saved in the app server’s database. Personal stats, training and practice scorecards are saved in this browser.',
                      ),
                      const SizedBox(height: 20),
                      Text('My applications', style: text.titleLarge),
                      if (_session.applications.isEmpty)
                        const Text(
                          'You haven’t applied for any tournaments yet.',
                        ),
                      for (final entry in _session.applications)
                        Card(
                          child: ListTile(
                            title: Text(entry['name'] as String),
                            subtitle: Text(
                              [
                                '${entry['team']} • ${entry['city']} • ${entry['date']}',
                                if ((entry['decision_note'] as String? ?? '')
                                    .isNotEmpty)
                                  'Organizer: ${entry['decision_note']}',
                                if (entry['decided_at'] case final String value)
                                  'Updated ${MaterialLocalizations.of(context).formatShortDate(DateTime.parse(value).toLocal())}',
                              ].join('\n'),
                            ),
                            trailing: Text(entry['status'] as String),
                          ),
                        ),
                      const SizedBox(height: 20),
                      Text('My published tournaments', style: text.titleLarge),
                      if (_session.tournaments.isEmpty)
                        const Text(
                          'You haven’t published any tournaments yet.',
                        ),
                      for (final tournament in _session.tournaments)
                        Card(
                          child: ListTile(
                            title: Text(tournament['name'] as String),
                            subtitle: Text(
                              '${tournament['city']} • ${tournament['date']}',
                            ),
                            trailing: Text(tournament['status'] as String),
                          ),
                        ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton(
                          onPressed: widget.onBrowse,
                          child: const Text('Browse tournaments'),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text('My scoreboards', style: text.titleLarge),
                      if (_session.scoreboards.isEmpty)
                        const Text('You haven’t posted any scoreboards yet.'),
                      for (final match in _session.scoreboards)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.scoreboard_outlined),
                            title: Text('${match['home']} vs ${match['away']}'),
                            subtitle: Text(
                              [
                                '${match['city']} • ${match['venue']} • ${match['date']} • ${match['status']}',
                                if (matchStartTimeLabel(context, match)
                                    case final String startTime)
                                  startTime,
                                if ((match['home_score'] as String).isNotEmpty)
                                  '${match['home']}: ${match['home_score']}',
                                if ((match['away_score'] as String).isNotEmpty)
                                  '${match['away']}: ${match['away_score']}',
                                if (scoreboardOutcomeLabel(
                                      match['outcome'],
                                      match,
                                    )
                                    case final String result)
                                  result,
                              ].join('\n'),
                            ),
                            trailing: PopupMenuButton<String>(
                              tooltip: 'Manage scoreboard',
                              enabled: !_working && !_session.loading,
                              onSelected: (action) {
                                if (action == 'delete') {
                                  _deleteScoreboard(match['id'] as int);
                                } else {
                                  _editMatch(match, action == 'details');
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'score',
                                  child: Text('Update scoreboard'),
                                ),
                                PopupMenuItem(
                                  value: 'details',
                                  child: Text('Edit match details'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete scoreboard'),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
