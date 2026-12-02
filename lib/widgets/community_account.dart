import 'package:material_ui/material_ui.dart';

import '../services/community_api.dart';
import '../services/community_session.dart';
import '../screens/change_password_page.dart';
import 'app_information.dart';
import 'stadium_backdrop.dart';

Future<bool> signInToCommunity(
  BuildContext context,
  CommunitySession session,
) async {
  final signedIn = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      settings: const RouteSettings(name: '/sign-in'),
      builder: (_) => CommunityLoginPage(api: session.api),
    ),
  );
  if (signedIn != true) return false;
  await session.refresh();
  return session.user != null;
}

class CommunityLoginPage extends StatefulWidget {
  const CommunityLoginPage({
    super.key,
    required this.api,
    this.onAuthenticated,
  });

  final CommunityApi api;
  final Future<void> Function()? onAuthenticated;

  @override
  State<CommunityLoginPage> createState() => _CommunityLoginPageState();
}

class _CommunityLoginPageState extends State<CommunityLoginPage> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _phone = false;
  bool _saving = false;
  bool _showPassword = false;
  bool _acceptTerms = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final username = _username.text.trim();
    final password = _password.text;
    final name = _name.text.trim();
    if (_register && name.isEmpty) {
      setState(() => _error = 'Enter a public display name.');
      return;
    }
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = 'Enter your sign-in details and password.');
      return;
    }
    if (_register && password.length < 10) {
      setState(() => _error = 'Use a password with at least 10 characters.');
      return;
    }
    if (_register && !_acceptTerms) {
      setState(() => _error = 'Accept the terms and conditions to register.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.post(_register ? '/api/register' : '/api/login', {
        (_register ? 'contact' : 'identifier'): username,
        'password': password,
        if (_register) 'name': name,
        if (_register) 'termsVersion': termsVersion,
      });
      final onAuthenticated = widget.onAuthenticated;
      if (onAuthenticated != null) {
        await onAuthenticated();
      } else if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is StateError
            ? error.message
            : 'Could not connect. Try again.';
        _saving = false;
      });
    }
  }

  Future<void> _recover() async {
    final reset = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ChangePasswordPage(api: widget.api, recovery: true),
      ),
    );
    if (reset == true && mounted) {
      _password.clear();
      setState(() => _error = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password reset. Sign in with your new password.'),
        ),
      );
    }
  }

  void _changeMode() {
    setState(() {
      _register = !_register;
      _username.clear();
      _showPassword = false;
      _acceptTerms = false;
      _error = null;
    });
    _password.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final form = Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Image.asset(
                  'assets/overfield-mark.png',
                  width: 52,
                  semanticLabel: 'Overfield Cricket',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _register ? 'Create your account' : 'Welcome back',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              const Text('Use your Overfield Cricket account.'),
              const SizedBox(height: 20),
              if (_register) ...[
                TextField(
                  controller: _name,
                  enabled: !_saving,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  decoration: const InputDecoration(
                    labelText: 'Public display name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final phone in [false, true])
                      ChoiceChip(
                        label: Text(phone ? 'Phone' : 'Email'),
                        selected: _phone == phone,
                        onSelected: _saving
                            ? null
                            : (_) {
                                if (_phone == phone) return;
                                setState(() {
                                  _phone = phone;
                                  _username.clear();
                                  _error = null;
                                });
                              },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: _username,
                keyboardType: !_register
                    ? TextInputType.text
                    : _phone
                    ? TextInputType.phone
                    : TextInputType.emailAddress,
                enabled: !_saving,
                textInputAction: TextInputAction.next,
                autofillHints: [
                  !_register
                      ? AutofillHints.username
                      : _phone
                      ? AutofillHints.telephoneNumber
                      : AutofillHints.email,
                ],
                decoration: InputDecoration(
                  labelText: !_register
                      ? 'Email, phone, or username'
                      : _phone
                      ? 'Phone number'
                      : 'Email address',
                  helperText: _register && _phone
                      ? 'Include your country code, for example +91.'
                      : null,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                enabled: !_saving,
                obscureText: !_showPassword,
                enableSuggestions: false,
                autocorrect: false,
                textInputAction: TextInputAction.done,
                autofillHints: [
                  _register
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                ],
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  helperText: _register ? 'At least 10 characters' : null,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _showPassword ? 'Hide password' : 'Show password',
                    onPressed: _saving
                        ? null
                        : () => setState(() => _showPassword = !_showPassword),
                    icon: Icon(
                      _showPassword ? Icons.visibility_off : Icons.visibility,
                    ),
                  ),
                ),
              ),
              if (!_register)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: _saving ? null : _recover,
                    child: const Text('Forgot password?'),
                  ),
                ),
              if (_register)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('I accept the terms and conditions'),
                  value: _acceptTerms,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() {
                          _acceptTerms = value ?? false;
                          _error = null;
                        }),
                ),
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(
                  _saving
                      ? 'Connecting…'
                      : (_register ? 'Register' : 'Sign in'),
                ),
              ),
              TextButton(
                onPressed: _saving ? null : _changeMode,
                child: Text(
                  _register ? 'Use existing account' : 'Create account',
                ),
              ),
              const Divider(),
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: InstallAppButton(),
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => showTerms(context),
                    child: const Text('Terms and conditions'),
                  ),
                  TextButton(
                    onPressed: () => showPrivacy(context),
                    child: const Text('Privacy and data'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Sign in'),
          backgroundColor: const Color(0xFF0E251D),
          foregroundColor: const Color(0xFFF1F8EC),
          titleTextStyle: theme.textTheme.titleLarge?.copyWith(
            color: const Color(0xFFF1F8EC),
          ),
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 850;
            return StadiumBackdrop(
              alignment: wide
                  ? const Alignment(.25, .55)
                  : const Alignment(.42, .32),
              scrim: wide
                  ? const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Color(0x66071C15),
                        Color(0x40071C15),
                        Color(0xCF071C15),
                      ],
                    )
                  : null,
              child: SafeArea(
                child: Scrollbar(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: wide ? 40 : 16,
                      vertical: wide ? 32 : 26,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - (wide ? 64 : 52))
                            .clamp(0.0, double.infinity),
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1120),
                          child: wide
                              ? Row(
                                  children: [
                                    SizedBox(width: 442, child: form),
                                    Expanded(
                                      child: Padding(
                                        padding:
                                            const EdgeInsetsDirectional.only(
                                              start: 48,
                                            ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Overfield Cricket',
                                              style: theme
                                                  .textTheme
                                                  .displayMedium
                                                  ?.copyWith(
                                                    color: const Color(
                                                      0xFFF3FAEF,
                                                    ),
                                                    fontWeight: FontWeight.w800,
                                                    height: 1.05,
                                                  ),
                                            ),
                                            const SizedBox(height: 16),
                                            Text(
                                              'Follow your club, find your next tournament, and keep a record of every innings.',
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                    color: const Color(
                                                      0xFFD7EBDD,
                                                    ),
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              : ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 440,
                                  ),
                                  child: form,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
