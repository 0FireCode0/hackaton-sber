import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class Palette {
  const Palette(this.dark);
  final bool dark;
  static Palette of(BuildContext context) =>
      Palette(Theme.of(context).brightness == Brightness.dark);
  Color get bg => dark ? const Color(0xff181818) : const Color(0xfff6f4f0);
  Color get ink => dark ? const Color(0xfff4f1ed) : const Color(0xff222120);
  Color get muted => dark ? const Color(0xffaaa6a1) : const Color(0xff716d67);
  Color get line => dark ? const Color(0xff373532) : const Color(0xffddd9d3);
  Color get tile => dark ? const Color(0xff262524) : const Color(0xffece8e3);
  Color get red => dark ? const Color(0xffd64247) : const Color(0xffb4262d);
  Color player(int i) => switch (i) {
    0 => ink,
    1 => red,
    _ => dark ? const Color(0xff6eb7e1) : const Color(0xff2978a7),
  };
  ThemeData get theme {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: red,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: red,
          onPrimary: Colors.white,
          surface: bg,
          onSurface: ink,
          outline: line,
        );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      dividerColor: line,
      splashFactory: InkRipple.splashFactory,
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: red,
        foregroundColor: Colors.white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: TextStyle(color: muted, fontSize: 17),
        prefixIconColor: ink,
        suffixIconColor: muted,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 19,
          horizontal: 17,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(color: line, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(color: line, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(color: red, width: 1.5),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: ink,
        contentTextStyle: TextStyle(color: bg),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class Mark extends StatelessWidget {
  const Mark({super.key, this.size = 35});
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _MarkPainter(Palette.of(context)),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.palette);
  final Palette palette;
  @override
  void paint(Canvas canvas, Size size) {
    final d = size.width / 3;
    final r = d * .19;
    Offset at(int x, int y) => Offset(d * (x + .5), d * (y + .5));
    final red = Paint()..color = palette.red;
    final ink = Paint()..color = palette.ink;
    final stroke = Paint()
      ..color = palette.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = d * .23
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRect(Rect.fromPoints(at(0, 0), at(1, 1)), stroke);
    for (var y = 0; y < 3; y++) {
      for (var x = 0; x < 3; x++) {
        canvas.drawCircle(at(x, y), r, x < 2 && y < 2 ? red : ink);
      }
    }
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) =>
      oldDelegate.palette.dark != palette.dark;
}

class RoundAction extends StatelessWidget {
  const RoundAction(this.icon, this.label, this.action, {super.key});
  final IconData icon;
  final String label;
  final VoidCallback action;
  @override
  Widget build(BuildContext context) => Material(
    color: Palette.of(context).tile,
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: label,
      onPressed: action,
      icon: Icon(icon, size: 23),
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.caption, this.action});
  final String? caption;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Mark(size: 41),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'DotWar',
              style: TextStyle(
                fontSize: 31,
                fontWeight: FontWeight.w800,
                letterSpacing: -.9,
                height: 1.08,
              ),
            ),
            if (caption != null) ...[
              const SizedBox(height: 5),
              Text(
                caption!,
                style: TextStyle(
                  fontSize: 12,
                  color: Palette.of(context).muted,
                ),
              ),
            ],
          ],
        ),
      ),
      ?action,
    ],
  );
}

class ActionButton extends StatelessWidget {
  const ActionButton(
    this.label,
    this.action, {
    super.key,
    this.icon,
    this.secondary = false,
    this.height = 57,
    this.isDestructive = false,
  });
  final String label;
  final VoidCallback? action;
  final IconData? icon;
  final bool secondary;
  final double height;
  final bool isDestructive;
  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
    );
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 9)],
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, height)),
      shape: WidgetStatePropertyAll(shape),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      textStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: secondary ? 15 : 18, fontWeight: FontWeight.w700),
      ),
    );
    return SizedBox(
      width: double.infinity,
      child: secondary
          ? OutlinedButton(
              onPressed: action,
              style: style.copyWith(
                foregroundColor: isDestructive
                    ? WidgetStatePropertyAll(palette.red)
                    : WidgetStatePropertyAll(palette.ink),
                side: WidgetStatePropertyAll(
                  BorderSide(color: palette.line, width: 1.2),
                ),
              ),
              child: content,
            )
          : FilledButton(onPressed: action, style: style, child: content),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(15),
    this.onTap,
    this.shadow = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool shadow;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final radius = BorderRadius.circular(18);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: p.bg,
        border: Border.all(color: p.line, width: 1.2),
        boxShadow: shadow && !p.dark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .055),
                  offset: const Offset(0, 4),
                  blurRadius: 6,
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.children,
    this.maxWidth = 440,
    this.fill = true,
    this.top = 0,
    this.bottom = 20,
    this.desktopAside,
  });
  final List<Widget> children;
  final double maxWidth, top, bottom;
  final bool fill;
  final Widget? desktopAside;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final desktop = desktopAside != null && constraints.maxWidth >= 800;
        final content = Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      desktop ? 24 : 18,
                      top,
                      desktop ? 24 : 18,
                      bottom,
                    ),
                    sliver: fill
                        ? SliverFillRemaining(
                            hasScrollBody: false,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: children,
                            ),
                          )
                        : SliverList.list(children: children),
                  ),
                ],
              ),
            ),
          ),
        );
        if (!desktop) return content;
        final p = Palette.of(context);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: p.line, width: 1.2),
                  gradient: p.dark
                      ? LinearGradient(
                          colors: [
                            p.bg.withValues(alpha: .95),
                            p.bg.withValues(alpha: .7),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : LinearGradient(
                          colors: [
                            p.tile.withValues(alpha: .5),
                            p.bg.withValues(alpha: .9),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 340,
                      decoration: BoxDecoration(
                        color: p.dark
                            ? p.bg.withValues(alpha: .35)
                            : p.tile.withValues(alpha: .7),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(28),
                          bottomLeft: Radius.circular(28),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Center(child: desktopAside!),
                      ),
                    ),
                    VerticalDivider(width: 1, thickness: 1, color: p.line),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: content,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class BrandShowcase extends StatelessWidget {
  const BrandShowcase({super.key});
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Mark(size: 142),
          const SizedBox(height: 24),
          title('Твой ход.\nТвоя территория.', fontSize: 42),
          const SizedBox(height: 14),
          muted(
            context,
            'Захватывайте территории и играйте с друзьями',
            center: true,
            size: 17,
          ),
        ],
      ),
    ),
  );
}

Widget title(String value, {double fontSize = 29}) => Text(
  value,
  textAlign: TextAlign.center,
  style: TextStyle(
    fontSize: fontSize,
    fontWeight: FontWeight.w700,
    height: 1.18,
    letterSpacing: -.65,
  ),
);

Widget muted(
  BuildContext context,
  String text, {
  bool center = false,
  double size = 15,
}) => Text(
  text,
  textAlign: center ? TextAlign.center : TextAlign.start,
  style: TextStyle(
    fontSize: size,
    height: 1.35,
    color: Palette.of(context).muted,
  ),
);

void toast(BuildContext context, Object value) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(value.toString())));
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, this.value = '', this.size = 44});
  final String value;
  final double size;
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: ColoredBox(
          color: p.tile,
          child: value.isEmpty
              ? Icon(
                  Icons.person_outline_rounded,
                  size: size * .53,
                  color: p.ink,
                )
              : Image.memory(
                  base64Decode(value),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      Icon(Icons.person_outline_rounded, size: size * .53),
                ),
        ),
      ),
    );
  }
}

class Field extends StatefulWidget {
  const Field(
    this.controller,
    this.label,
    this.icon, {
    super.key,
    this.password = false,
    this.type,
    this.trailing,
    this.maxLength,
    this.onSubmit,
  });
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool password;
  final TextInputType? type;
  final Widget? trailing;
  final int? maxLength;
  final VoidCallback? onSubmit;
  @override
  State<Field> createState() => _FieldState();
}

class _FieldState extends State<Field> {
  bool _show = false;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.controller,
    builder: (context, value, _) {
      final hasText = value.text.isNotEmpty;
      return TextField(
        controller: widget.controller,
        keyboardType: widget.type,
        obscureText: widget.password && !_show,
        autocorrect: !widget.password,
        enableSuggestions: !widget.password,
        onSubmitted: widget.onSubmit == null ? null : (_) => widget.onSubmit!(),
        inputFormatters: [
          if (widget.maxLength != null)
            LengthLimitingTextInputFormatter(widget.maxLength),
        ],
        decoration: InputDecoration(
          hintText: widget.label,
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 9, right: 8),
            child: Icon(widget.icon, size: 23),
          ),
          suffixIcon: widget.password && hasText
              ? IconButton(
                  tooltip: _show ? 'Скрыть пароль' : 'Показать пароль',
                  onPressed: () => setState(() => _show = !_show),
                  iconSize: 22,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 36,
                    height: 36,
                  ),
                  icon: Icon(
                    _show
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 22,
                  ),
                )
              : widget.trailing,
        ),
      );
    },
  );
}

String dateLabel(String value) {
  final date = DateTime.tryParse(value)?.toLocal();
  if (date == null) return '';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(date.day)}.${two(date.month)}.${date.year}  ${two(date.hour)}:${two(date.minute)}';
}

double headerInset(BuildContext context) =>
    math.max(25, math.min(48, MediaQuery.sizeOf(context).height * .057));
