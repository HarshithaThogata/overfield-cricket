import 'package:material_ui/material_ui.dart';

import '../services/community_api.dart';

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({
    super.key,
    required this.api,
    this.recovery = false,
  });

  final CommunityApi api;
  final bool recovery;

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _current = TextEditingController();
  final _identifier = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _identifier.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (_next.text.length < 10 || _next.text != _confirm.text) {
      setState(
        () => _error = _next.text.length < 10
            ? 'Use at least 10 characters for your new password.'
            : 'The new passwords do not match.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.post(
        widget.recovery ? '/api/recover' : '/api/account/password',
        {
          if (widget.recovery) ...{
            'identifier': _identifier.text,
            'code': _current.text,
          } else
            'currentPassword': _current.text,
          'newPassword': _next.text,
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error is StateError
            ? error.message
            : 'Could not update the password. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.recovery ? 'Reset password' : 'Change password'),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    widget.recovery
                        ? 'Enter the one-time recovery code you saved earlier.'
                        : 'Changing your password signs out other sessions and invalidates your recovery code.',
                  ),
                  const SizedBox(height: 16),
                  for (final (field, label) in [
                    if (widget.recovery)
                      (_identifier, 'Email, phone, or username'),
                    (
                      _current,
                      widget.recovery ? 'Recovery code' : 'Current password',
                    ),
                    (_next, 'New password'),
                    (_confirm, 'Confirm new password'),
                  ]) ...[
                    TextField(
                      controller: field,
                      enabled: !_saving,
                      obscureText: field != _identifier,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: field == _confirm
                          ? TextInputAction.done
                          : TextInputAction.next,
                      onSubmitted: field == _confirm ? (_) => _submit() : null,
                      decoration: InputDecoration(
                        labelText: label,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_error case final error?)
                    Semantics(liveRegion: true, child: Text(error)),
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: Text(_saving ? 'Saving…' : 'Save password'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
