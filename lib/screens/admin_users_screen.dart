import 'package:material_ui/material_ui.dart';

import '../services/community_api.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key, required this.api});

  final CommunityApi api;

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  final _search = TextEditingController();
  final _cursors = [0];
  String _query = '';
  late Future<CommunityRecord> _users = _load();
  bool _working = false;

  Future<CommunityRecord> _load() => widget.api.get(
    Uri(
      path: '/api/admin/users',
      queryParameters: {'after': '${_cursors.last}', 'q': _query},
    ).toString(),
  );

  void _refresh() => setState(() => _users = _load());

  void _applySearch() {
    _query = _search.text.trim();
    _cursors
      ..clear()
      ..add(0);
    _refresh();
  }

  Future<void> _viewContact(CommunityRecord user) async {
    final contactRequest = widget.api.get(
      '/api/admin/users/${user['id']}/contact',
    );
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('${user['name']} · account contact'),
        content: FutureBuilder<CommunityRecord>(
          future: contactRequest,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Text('Could not load the contact.');
            }
            if (!snapshot.hasData) return const LinearProgressIndicator();
            final contact = snapshot.data!['contact'] as String?;
            if (contact == null) {
              return const Text('This account has no saved sign-in contact.');
            }
            final label = snapshot.data!['contactType'] == 'phone'
                ? 'Phone number'
                : 'Email address';
            return SelectableText('$label\n$contact');
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _changeStatus(CommunityRecord user) async {
    if (_working) return;
    final suspended = user['suspended_at'] != null;
    final name = user['name'] as String;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(suspended ? 'Restore $name?' : 'Suspend $name?'),
        content: Text(
          suspended ? 'This player will be able to sign in again.' : 'This signs the player out on every device and prevents sign-in until you restore the account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(suspended ? 'Restore account' : 'Suspend account'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _working = true);
    try {
      await widget.api.post('/api/admin/users/${user['id']}/status', {
        'action': suspended ? 'restore' : 'suspend',
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(suspended ? 'Account restored.' : 'Account suspended.'),
        ),
      );
      _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StateError
                  ? error.message
                  : 'Could not update this account.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Widget _userCard(CommunityRecord user) {
    final suspended = user['suspended_at'] != null;
    final moderator = user['moderator'] == true;
    final text = Theme.of(context).textTheme;
    final joined = DateTime.tryParse(user['created_at'] as String? ?? '');
    final date = joined == null
        ? 'Sign-up date unavailable'
        : 'Joined ${MaterialLocalizations.of(context).formatShortDate(joined.toLocal())}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(user['name'] as String, style: text.titleMedium),
            Text(
              "Account #${user['id']} · ${suspended ? 'Suspended' : 'Active'}${moderator ? ' · Moderator' : ''}",
            ),
            Text(date),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: _working ? null : () => _viewContact(user),
                  child: const Text('View contact'),
                ),
                if (!moderator)
                  OutlinedButton(
                    onPressed: _working ? null : () => _changeStatus(user),
                    child: Text(
                      suspended ? 'Restore account' : 'Suspend account',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Manage users')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: FutureBuilder<CommunityRecord>(
            future: _users,
            builder: (context, snapshot) {
              final users =
                  (snapshot.data?['users'] as List<dynamic>? ?? const [])
                      .cast<CommunityRecord>();
              final next = snapshot.data?['next'] as int?;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextField(
                    controller: _search,
                    maxLength: 70,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _applySearch(),
                    decoration: InputDecoration(
                      labelText: 'Search name or account ID',
                      counterText: '',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: _applySearch,
                        tooltip: 'Search accounts',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (snapshot.connectionState != ConnectionState.done)
                    const LinearProgressIndicator()
                  else if (snapshot.hasError)
                    TextButton(
                      onPressed: _refresh,
                      child: const Text('Could not load accounts. Retry'),
                    )
                  else ...[
                    if (users.isEmpty) const Text('No matching accounts.'),
                    for (final user in users) _userCard(user),
                    if (_cursors.length > 1 || next != null)
                      Wrap(
                        spacing: 8,
                        children: [
                          if (_cursors.length > 1)
                            TextButton(
                              onPressed: () {
                                _cursors.removeLast();
                                _refresh();
                              },
                              child: const Text('Previous page'),
                            ),
                          if (next != null)
                            TextButton(
                              onPressed: () {
                                _cursors.add(next);
                                _refresh();
                              },
                              child: const Text('Next page'),
                            ),
                        ],
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
