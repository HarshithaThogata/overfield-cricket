import 'package:material_ui/material_ui.dart';

class StadiumBackdrop extends StatelessWidget {
  const StadiumBackdrop({
    super.key,
    required this.child,
    this.alignment = const Alignment(.35, .5),
    this.scrim,
  });

  final Widget child;
  final Alignment alignment;
  final LinearGradient? scrim;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF0E251D),
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: Image.asset(
            'assets/dashboard-stadium.jpg',
            fit: BoxFit.cover,
            alignment: alignment,
            excludeFromSemantics: true,
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient:
                  scrim ??
                  const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xF0091E17),
                      Color(0xA60A2117),
                      Color(0x700B2418),
                    ],
                    stops: [0, .48, 1],
                  ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}
