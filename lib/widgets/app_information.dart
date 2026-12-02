import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/email_draft_stub.dart'
    if (dart.library.js_interop) '../services/email_draft_web.dart';
import '../services/web_install_stub.dart'
    if (dart.library.js_interop) '../services/web_install.dart';

const termsVersion = '2026-11-29';
const _supportEmail = 'overfieldcricket@gmail.com';
const _iphoneInstall =
    'On iPhone or iPad, open the website in Safari, tap Share, then Add to Home Screen. Turn on Open as Web App if it appears.';
const _androidInstall =
    'On Android, open the website in Chrome. In the menu, choose Add to Home screen, then Install if offered.';
const _localBetaNote =
    'This beta address works on this computer. Phones and other laptops will need the hosted address.';
bool get _isLocalBeta =>
    const {'127.0.0.1', 'localhost', '::1'}.contains(Uri.base.host);

void showAppInformation(
  BuildContext context,
  String title,
  List<String> paragraphs, {
  Widget? extra,
}) {
  showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: SizedBox(
        width: 445,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final paragraph in paragraphs)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(paragraph),
              ),
            ?extra,
          ],
        ),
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

void showAboutOverfield(BuildContext context) =>
    showAppInformation(context, 'About Overfield Cricket', const [
      'Overfield helps local cricketers find tournaments, follow club matches, and keep track of their game.',
      'Scores and tournament listings are provided by the people running the matches.',
    ], extra: const SupportEmailLink(showCopyButton: true));

class SupportEmailLink extends StatelessWidget {
  const SupportEmailLink({
    super.key,
    this.foregroundColor,
    this.showCopyButton = false,
  });

  final Color? foregroundColor;
  final bool showCopyButton;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: _supportEmail));
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Support email copied.')));
    }
  }

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      TextButton(
        style: TextButton.styleFrom(
          foregroundColor: foregroundColor,
          padding: EdgeInsets.zero,
        ),
        onPressed: () {
          if (!openEmailDraft(Uri(scheme: 'mailto', path: _supportEmail))) {
            _copy(context);
          }
        },
        child: const Text(_supportEmail),
      ),
      if (showCopyButton)
        IconButton(
          tooltip: 'Copy support email',
          onPressed: () => _copy(context),
          icon: const Icon(Icons.copy_outlined),
        ),
    ],
  );
}

void showTerms(BuildContext context) =>
    showAppInformation(context, 'Terms and conditions', const [
      'Overfield Cricket local beta · 29 November 2026',
      'Your account. Use accurate account details and keep your password and recovery code private. You are responsible for activity under your account.',
      'Listings and scores. Post only matches, tournaments, results, photos, and links you have permission to share. Keep listings and scores accurate and update them when plans or results change.',
      'Community conduct. Do not impersonate others, send spam, post scams or harassment, or share someone else’s private information without permission. Overfield may remove listings or restrict accounts that misuse the service.',
      'Tournaments and venues. Organizers control entries and schedules. Confirm eligibility, availability, and any charges directly with the organizer or venue before making plans. A listing or application does not confirm a place or booking.',
      'Coaching and beta availability. AI coaching can make mistakes. Verify its suggestions before trying them. Features and availability can change during the beta.',
    ]);

void showPrivacy(BuildContext context) =>
    showAppInformation(context, 'Privacy and data', const [
      'Personal performance records, practice scorecards, and profile photos are saved in your browser for your account. Account details and published community records are stored on the app server.',
      'Designated moderators can access sign-in contact details for support. The organizer can see the contact details you submit with a tournament application.',
      'AI Coach shows where your question and practice focus are processed. Depending on the available option, this may be your browser, the computer running the phone preview, or Cloudflare. Maps and video links open outside Overfield.',
    ]);

class InstallAppButton extends StatelessWidget {
  const InstallAppButton({super.key, this.style});

  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: style,
    icon: const Icon(Icons.install_mobile_outlined),
    label: const Text('Install the web app'),
    onPressed: () {
      if (promptWebInstall()) return;
      showAppInformation(context, 'Install Overfield Cricket', [
        if (_isLocalBeta) _localBetaNote,
        _iphoneInstall,
        _androidInstall,
        'Laptop: in Chrome, choose More, then Cast, save, and share, then Install page as app. You may also see an Install icon in the address bar.',
        'Open Overfield from the new icon and sign in to use the cricket features.',
      ]);
    },
  );
}

class AppStoreOptions extends StatelessWidget {
  const AppStoreOptions({
    super.key,
    required this.headingColor,
    required this.buttonColor,
    required this.borderColor,
  });

  final Color headingColor;
  final Color buttonColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'Mobile downloads',
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: headingColor, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (store, icon, instructions) in const [
            ('App Store', Icons.phone_iphone, _iphoneInstall),
            ('Google Play', Icons.phone_android, _androidInstall),
          ])
            OutlinedButton.icon(
              icon: Icon(icon),
              label: Text(store),
              style: OutlinedButton.styleFrom(
                foregroundColor: buttonColor,
                backgroundColor: const Color(0xFF193B30),
                side: BorderSide(color: borderColor),
                minimumSize: const Size(0, 40),
              ),
              onPressed: () => showAppInformation(context, store, [
                'Overfield Cricket is currently available as a web app. The $store listing is pending.',
                if (_isLocalBeta) _localBetaNote,
                instructions,
              ]),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        'Store listings pending',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: headingColor),
      ),
    ],
  );
}
