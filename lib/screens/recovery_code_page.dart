import 'package:material_ui/material_ui.dart';

import '../services/community_api.dart';

class RecoveryCodePage extends StatefulWidget {
  const RecoveryCodePage({super.key, required this.api});
  final CommunityApi api;

  @override
  State<RecoveryCodePage> createState() => _RecoveryCodePageState();
}

class _RecoveryCodePageState extends State<RecoveryCodePage> {
  final _password = TextEditingController();
  String? _code;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await widget.api.postResult('/api/account/recovery-code', {
        'currentPassword': _password.text,
      });
      if (!mounted) return;
      _password.clear();
      setState(() => _code = result['code'] as String);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is StateError
              ? error.message
              : 'Could not create a recovery code.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Recovery code')),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (_code case final code?) ...[
                    const Text(
                      'Save this code somewhere private. It is shown once and can be used once.',
                    ),
                    const SizedBox(height: 12),
                    SelectableText(code),
                  ] else ...[
                    const Text(
                      'Create a code you can use if you forget your password. Creating a new code replaces any previous code.',
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _password,
                      enabled: !_saving,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      onSubmitted: (_) => _generate(),
                      decoration: const InputDecoration(
                        labelText: 'Current password',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_error case final error?)
                      Semantics(liveRegion: true, child: Text(error)),
                    FilledButton(
                      onPressed: _saving ? null : _generate,
                      child: Text(
                        _saving ? 'Creating…' : 'Create recovery code',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
