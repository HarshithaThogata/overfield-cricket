import 'package:material_ui/material_ui.dart';

import 'app_information.dart';

const _footerInk = Color(0xFFF4FCF6);
const _footerMuted = Color(0xFFBAD4C6);
const _footerRule = Color(0xFF41695A);

class HomeFooter extends StatelessWidget {
  const HomeFooter({
    super.key,
    required this.onExplore,
    this.onMatches,
    this.onGrounds,
  });

  final VoidCallback onExplore;
  final VoidCallback? onMatches;
  final VoidCallback? onGrounds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF112C24),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _footerRule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 20,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF5E7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Image.asset(
                      'assets/overfield-mark.png',
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      'Overfield Cricket',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: _footerInk,
                      ),
                    ),
                  ),
                ],
              ),
              InstallAppButton(
                style: FilledButton.styleFrom(
                  foregroundColor: const Color(0xFF142C1D),
                  backgroundColor: const Color(0xFFBCECCB),
                  minimumSize: const Size(0, 40),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(color: _footerRule),
          const SizedBox(height: 6),
          Wrap(
            spacing: 36,
            runSpacing: 14,
            children: [
              const AppStoreOptions(
                headingColor: _footerMuted,
                buttonColor: _footerInk,
                borderColor: _footerRule,
              ),
              _FooterLinks(
                title: 'Cricket',
                links: [
                  ('Cricket features', onExplore),
                  if (onMatches case final matches?) ('Match scores', matches),
                  if (onGrounds case final grounds?) ('Find grounds', grounds),
                ],
              ),
              _FooterLinks(
                title: 'Company',
                links: [('About Overfield', () => showAboutOverfield(context))],
                extra: const SupportEmailLink(foregroundColor: _footerInk),
              ),
              _FooterLinks(
                title: 'Legal',
                links: [
                  ('Privacy and data', () => showPrivacy(context)),
                  ('Terms and conditions', () => showTerms(context)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FooterLinks extends StatelessWidget {
  const _FooterLinks({required this.title, required this.links, this.extra});

  final String title;
  final List<(String, VoidCallback)> links;
  final Widget? extra;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: _footerMuted, fontWeight: FontWeight.w700),
      ),
      for (final (label, onTap) in links)
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: _footerInk,
            padding: const EdgeInsets.symmetric(horizontal: 0),
          ),
          child: Text(label),
        ),
      ?extra,
    ],
  );
}
