import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

class ProviderScoreboard extends StatelessWidget {
  const ProviderScoreboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 280,
        height: 540,
        child: HtmlElementView.fromTagName(
          tagName: 'iframe',
          onElementCreated: (element) {
            final frame = element as web.HTMLIFrameElement;
            frame
              ..title = 'IPL.com cricket fixtures and scores'
              ..src = 'https://www.ipl.com/widget/matchlist';
            frame.setAttribute(
              'sandbox',
              'allow-scripts allow-same-origin allow-popups',
            );
            frame.style.border = '0';
          },
        ),
      ),
    );
  }
}
