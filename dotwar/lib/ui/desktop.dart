import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'design.dart';

const desktopBreakpoint = 860.0;
const tabletBreakpoint = 600.0;

bool isDesktopLayout(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width >= desktopBreakpoint ||
      size.shortestSide >= tabletBreakpoint;
}

bool isPortraitTabletLayout(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width >= tabletBreakpoint && size.height >= size.width;
}

class DesktopBody extends StatelessWidget {
  const DesktopBody({
    super.key,
    required this.child,
    this.maxWidth = 1320,
    this.scroll = true,
  });

  final Widget child;
  final double maxWidth;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = isPortraitTabletLayout(context) ? 24.0 : 32.0;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        24,
        horizontalPadding,
        28,
      ),
      child: child,
    );
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: scroll ? SingleChildScrollView(child: content) : content,
        ),
      ),
    );
  }
}

class DesktopCard extends StatelessWidget {
  const DesktopCard({
    super.key,
    required this.child,
    this.label,
    this.icon,
    this.action,
    this.padding = const EdgeInsets.all(22),
  });

  final Widget child;
  final String? label;
  final IconData? icon;
  final Widget? action;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: p.dark ? const Color(0xff222020) : const Color(0xfffffdfa),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: p.line),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: padding,
        child: label == null
            ? child
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 20, color: p.red),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Text(
                          label!,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 19,
                          ),
                        ),
                      ),
                      if (action != null) ...[
                        const SizedBox(width: 8),
                        action!,
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),
                  child,
                ],
              ),
      ),
    );
  }
}

class DesktopColumns extends StatelessWidget {
  const DesktopColumns({
    super.key,
    required this.primary,
    required this.secondary,
    this.primaryFlex = 3,
    this.secondaryFlex = 2,
  });

  final Widget primary, secondary;
  final int primaryFlex, secondaryFlex;

  @override
  Widget build(BuildContext context) {
    if (isPortraitTabletLayout(context)) {
      return desktopStack([primary, const SizedBox(height: 20), secondary]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: primaryFlex, child: primary),
        const SizedBox(width: 20),
        Expanded(flex: secondaryFlex, child: secondary),
      ],
    );
  }
}

Widget desktopStack(List<Widget> children) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: children,
);

class DesktopEntry extends StatelessWidget {
  const DesktopEntry({super.key, required this.children, this.showcase = true});

  final List<Widget> children;
  final bool showcase;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => DesktopBody(
      maxWidth: showcase ? 1120 : 640,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: math.max(0, constraints.maxHeight - 52),
        ),
        child: Center(
          child: showcase
              ? DesktopColumns(
                  primary: TerritoryBanner(
                    stacked: !isPortraitTabletLayout(context),
                  ),
                  secondary: DesktopCard(
                    padding: const EdgeInsets.all(28),
                    child: desktopStack(children),
                  ),
                  primaryFlex: 5,
                  secondaryFlex: 4,
                )
              : DesktopCard(
                  padding: const EdgeInsets.all(28),
                  child: desktopStack(children),
                ),
        ),
      ),
    ),
  );
}

class TerritoryBanner extends StatelessWidget {
  const TerritoryBanner({super.key, this.stacked = false});

  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final copy = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Твой ход.\nТвоя территория.',
          style: TextStyle(
            color: const Color(0xfffaf3ed),
            fontSize: stacked ? 40 : 47,
            height: 1.05,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.7,
          ),
        ),
        const SizedBox(height: 15),
        const Text(
          'Соединяйте точки, захватывайте территорию и играйте с друзьями.',
          style: TextStyle(
            color: Color(0xffe1c9c7),
            height: 1.45,
            fontSize: 15,
          ),
        ),
      ],
    );
    const art = TerritoryArtwork();
    return ClipRRect(
      borderRadius: BorderRadius.circular(23),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff201a1d), Color(0xff451f28)],
          ),
        ),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 238, child: art),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(30, 4, 30, 32),
                    child: copy,
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 30, 4, 30),
                      child: copy,
                    ),
                  ),
                  const Expanded(
                    flex: 4,
                    child: SizedBox(height: 252, child: art),
                  ),
                ],
              ),
      ),
    );
  }
}

class TerritoryArtwork extends StatelessWidget {
  const TerritoryArtwork({super.key});

  @override
  Widget build(BuildContext context) =>
      const ExcludeSemantics(child: CustomPaint(painter: _TerritoryPainter()));
}

class _TerritoryPainter extends CustomPainter {
  const _TerritoryPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final step = math.min(size.width / 11, size.height / 9);
    final origin = Offset(
      (size.width - step * 9) / 2,
      (size.height - step * 7) / 2,
    );
    Offset at(int x, int y) => origin + Offset(x * step, y * step);
    final grid = Paint()
      ..color = const Color(0x28fff0ea)
      ..strokeWidth = 1;
    for (var x = 0; x <= 9; x++) {
      canvas.drawLine(at(x, 0), at(x, 7), grid);
    }
    for (var y = 0; y <= 7; y++) {
      canvas.drawLine(at(0, y), at(9, y), grid);
    }

    void territory(List<(int, int)> points, Color color) {
      final vertices = points.map((point) => at(point.$1, point.$2)).toList();
      final wall = Path()..addPolygon(vertices, true);
      canvas.drawPath(wall, Paint()..color = color.withValues(alpha: .17));
      canvas.drawPath(
        wall,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2,
      );
      for (final vertex in vertices) {
        canvas.drawCircle(vertex, step * .14, Paint()..color = color);
      }
    }

    const coral = Color(0xfffa7079);
    const cream = Color(0xffffe0c1);
    territory([(1, 3), (3, 1), (5, 1), (6, 3), (4, 5), (2, 5)], coral);
    territory([(5, 6), (7, 4), (8, 4), (9, 6), (8, 7), (7, 7)], cream);
    for (final (x, y, color) in [
      (2, 1, cream),
      (4, 2, cream),
      (3, 3, cream),
      (7, 2, coral),
      (6, 5, coral),
      (8, 5, coral),
      (1, 6, cream),
    ]) {
      canvas.drawCircle(at(x, y), step * .14, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_TerritoryPainter oldDelegate) => false;
}
