import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../theme.dart';

/// Cualquier elemento presionable: escala sutil (0.97) para confirmar el toque.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.97,
    this.semanticLabel});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final String? semanticLabel;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  void _set(bool v) { if (_down != v) setState(() => _down = v); }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      button: true, enabled: enabled, label: widget.semanticLabel,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _set(true) : null,
          onTapUp: enabled ? (_) => _set(false) : null,
          onTapCancel: enabled ? () => _set(false) : null,
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _down ? widget.scale : 1,
            duration: UTMotion.press,
            curve: UTMotion.easeOut,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

enum ButtonKind { primary, secondary, light }

class AppButton extends StatelessWidget {
  const AppButton(this.label, {super.key, this.icon, this.onTap,
    this.kind = ButtonKind.primary, this.loading = false, this.expand = true});
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final ButtonKind kind;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    UTTheme.watch(context);
    final (bg, fg, border) = switch (kind) {
      ButtonKind.primary => (UTColors.green, Colors.white, Colors.transparent),
      ButtonKind.secondary => (UTColors.surface, UTColors.deep, UTColors.line),
      ButtonKind.light => (Colors.white, const Color(0xFF066B5B), Colors.transparent),
    };
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedSwitcher(
          duration: UTMotion.fast,
          switchInCurve: UTMotion.easeOut,
          transitionBuilder: (c, a) => FadeTransition(opacity: a,
              child: ScaleTransition(scale: Tween(begin: .9, end: 1.0).animate(a), child: c)),
          child: loading
              ? SizedBox(key: const ValueKey('l'), width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg))
              : icon == null ? const SizedBox(key: ValueKey('n'))
              : Icon(icon, key: const ValueKey('i'), size: 18, color: fg),
        ),
        if (icon != null || loading) const SizedBox(width: 8),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 14.5))),
      ],
    );
    return Pressable(
      onTap: loading ? null : onTap,
      child: AnimatedOpacity(
        opacity: onTap == null ? .5 : 1,
        duration: UTMotion.fast,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
            boxShadow: kind == ButtonKind.primary ? [
              BoxShadow(color: UTColors.green.withValues(alpha: .28),
                  blurRadius: 14, offset: const Offset(0, 6), spreadRadius: -4),
            ] : null,
          ),
          child: content,
        ),
      ),
    );
  }
}

/// Superficie base: blanco y borde fino. Sin sombra difuminada: era casi
/// invisible (4 % de opacidad) y en listas largas el blur se pinta en cada
/// tarjeta durante el scroll, lo que en gama media cuesta cuadros.
class Surface extends StatelessWidget {
  const Surface({super.key, required this.child, this.padding = const EdgeInsets.all(16),
    this.onTap, this.radius = 20, this.color});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;
  /// Por defecto, [UTColors.surface] (blanco o gris oscuro según el modo).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    UTTheme.watch(context);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? UTColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: UTColors.line),
      ),
      child: child,
    );
    return onTap == null ? box : Pressable(onTap: onTap, scale: .98, child: box);
  }
}

class Note extends StatefulWidget {
  const Note(this.text, {super.key, this.warning = false});
  final String text;
  final bool warning;
  @override
  State<Note> createState() => _NoteState();
}

class _NoteState extends State<Note> {
  bool _visible = true;

  @override
  void didUpdateWidget(covariant Note oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.warning != widget.warning) {
      _visible = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final dark = UTTheme.watch(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
      decoration: BoxDecoration(
        color: widget.warning ? UTColors.warnBg : UTColors.pale,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(widget.warning ? Icons.info_outline_rounded : Icons.verified_outlined, size: 18,
            color: widget.warning ? (dark ? const Color(0xFFE0A24E) : const Color(0xFFB27222))
                : dark ? UTColors.brand : UTColors.green),
        const SizedBox(width: 10),
        Expanded(child: Text(widget.text, style: TextStyle(fontSize: 12.5, height: 1.45,
            color: widget.warning ? UTColors.warnFg : UTColors.dark))),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Cerrar aviso',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.close_rounded, size: 18,
              color: widget.warning ? UTColors.warnFg : UTColors.dark),
          onPressed: () => setState(() => _visible = false),
        ),
      ]),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    UTTheme.watch(context);
    return _content();
  }

  Widget _content() => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(children: [
      Expanded(child: Text(title, style: UTText.section)),
      if (action != null) Pressable(onTap: onAction, child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(action!, style: const TextStyle(color: UTColors.green,
              fontWeight: FontWeight.w700, fontSize: 13)),
          const Icon(Icons.chevron_right_rounded, size: 18, color: UTColors.green),
        ]),
      )),
    ]),
  );
}

class PageHeader extends StatelessWidget {
  const PageHeader(this.title, this.subtitle, {super.key, this.eyebrow});
  final String title;
  final String subtitle;
  final String? eyebrow;
  @override
  Widget build(BuildContext context) {
    UTTheme.watch(context);
    return _content();
  }

  Widget _content() => Padding(
    padding: const EdgeInsets.only(bottom: 20, top: 4),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (eyebrow != null) ...[Text(eyebrow!.toUpperCase(), style: UTText.eyebrow),
        const SizedBox(height: 8)],
      Text(title, style: UTText.display),
      const SizedBox(height: 8),
      Text(subtitle, style: UTText.body),
    ]),
  );
}

class CodeBadge extends StatelessWidget {
  const CodeBadge(this.code, this.color, {super.key, this.size = 40});
  final String code;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(size * .3),
    ),
    alignment: Alignment.center,
    child: Text(code, style: TextStyle(color: color, fontWeight: FontWeight.w800,
        fontSize: size * .38, letterSpacing: -.3)),
  );
}

/// Pastilla de filtro con transición de color corta.
class FilterPill extends StatelessWidget {
  const FilterPill(this.label, {super.key, required this.selected, required this.onTap,
    this.dot, this.compact = false});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dot;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    UTTheme.watch(context);
    return _content();
  }

  Widget _content() => Pressable(
    onTap: onTap,
    scale: .95,
    child: AnimatedContainer(
      duration: UTMotion.fast,
      curve: Curves.ease,
      padding: EdgeInsets.symmetric(horizontal: compact ? 11 : 14, vertical: compact ? 7 : 9),
      decoration: BoxDecoration(
        color: selected ? UTColors.green : UTColors.surface,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: selected ? UTColors.green : UTColors.line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot != null) ...[
          Container(width: 7, height: 7, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 7),
        ],
        Text(label, style: TextStyle(fontSize: compact ? 12 : 13, fontWeight: FontWeight.w600,
            color: selected ? Colors.white : UTColors.ink)),
      ]),
    ),
  );
}

/// Entrada escalonada: aparece una sola vez al montar (fade + 8 px).
class FadeIn extends StatefulWidget {
  const FadeIn({super.key, required this.child, this.index = 0, this.offset = 8,
    this.animate = true});
  final Widget child;
  final int index;
  final double offset;

  /// Solo se lee al montar. En false (o a partir del 8.º elemento) no se crea
  /// animación: el hijo se pinta directo, sin capas extra.
  final bool animate;
  @override
  State<FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<FadeIn> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  Animation<double>? _a;
  Animation<Offset>? _slide;

  @override
  void initState() {
    super.initState();
    if (!widget.animate || widget.index >= 8) return;
    final c = _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
    final a = _a = CurvedAnimation(parent: c, curve: UTMotion.easeOut);
    _slide = a.drive(Tween(begin: Offset(0, widget.offset), end: Offset.zero));
    // Escalonado corto (40 ms) y con tope, para no bloquear la sensación de velocidad.
    final delay = Duration(milliseconds: 40 * math.min(widget.index, 6));
    Future.delayed(delay, () { if (mounted) c.forward(); });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (UTMotion.reduced(context)) _c?.value = 1;
  }

  @override
  void dispose() { _c?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    if (a == null) return widget.child;
    // FadeTransition opera en la capa de render (sin reconstruir el hijo ni
    // abrir un saveLayer completo como el widget Opacity animado).
    return FadeTransition(
      opacity: a,
      child: AnimatedBuilder(
        animation: _slide!,
        child: widget.child,
        builder: (context, child) => Transform.translate(offset: _slide!.value, child: child),
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile(this.value, this.label, {super.key, this.icon});
  final String value;
  final String label;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    UTTheme.watch(context);
    return _content();
  }

  Widget _content() => Surface(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (icon != null) ...[Icon(icon, size: 18, color: UTColors.green), const SizedBox(height: 10)],
      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800,
          color: UTColors.deep, fontFeatures: UTText.tabular, letterSpacing: -.3)),
      const SizedBox(height: 3),
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: UTText.small),
    ]),
  );
}

/// Punto cardinal en español para un rumbo (0° = norte).
String cardinalName(double deg) {
  const names = ['N', 'NE', 'E', 'SE', 'S', 'SO', 'O', 'NO'];
  return names[(((deg % 360) + 22.5) ~/ 45) % 8];
}

/// Diferencia angular con signo en (-180, 180]: positivo = a la derecha.
double signedAngle(double from, double to) {
  var d = (to - from) % 360;
  if (d > 180) d -= 360;
  return d;
}

/// Brújula real: la rosa gira con el teléfono (la "N" siempre apunta al norte
/// magnético) y una flecha señala el destino. El rumbo del sensor se suaviza
/// en cada cuadro con un filtro exponencial, como la inercia de una aguja
/// física, en lugar de saltar entre lecturas.
class CompassDial extends StatefulWidget {
  const CompassDial({super.key, required this.heading, this.bearing, this.size = 300});

  /// Rumbo del teléfono en grados desde el norte (null = sin sensor).
  final ValueListenable<double?> heading;

  /// Rumbo hacia el destino desde el norte (null = sin destino calculado).
  final double? bearing;
  final double size;

  @override
  State<CompassDial> createState() => _CompassDialState();
}

class _CompassDialState extends State<CompassDial> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final ValueNotifier<double> _shown = ValueNotifier<double>(0);
  double? _target; // Acumulado sin "envolver": gira siempre por el camino corto.
  Duration _last = Duration.zero;
  bool _aligned = false;
  bool _hasHeading = false;

  @override
  void initState() {
    super.initState();
    widget.heading.addListener(_onHeading);
    _hasHeading = widget.heading.value != null;
    final h = widget.heading.value;
    if (h != null) {
      _target = h;
      _shown.value = h;
    }
  }

  @override
  void didUpdateWidget(CompassDial old) {
    super.didUpdateWidget(old);
    if (old.heading != widget.heading) {
      old.heading.removeListener(_onHeading);
      widget.heading.addListener(_onHeading);
    }
    if (old.bearing != widget.bearing) {
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _checkAligned(); });
    }
  }

  void _onHeading() {
    if (!mounted) return;
    final h = widget.heading.value;
    if ((h != null) != _hasHeading) setState(() => _hasHeading = h != null);
    if (h == null) return;
    if (_target == null) {
      _target = h;
      _shown.value = h;
    } else {
      _target = _target! + signedAngle(_target!, h);
    }
    if (UTMotion.reduced(context)) {
      _shown.value = _target!;
      _checkAligned();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final diff = _target! - _shown.value;
    if (diff.abs() < .05) {
      _shown.value = _target!;
      _ticker.stop();
    } else {
      // Constante de ~110 ms: responde rápido pero sin temblar.
      _shown.value += diff * (1 - math.exp(-dt * 9));
    }
    _checkAligned();
  }

  void _checkAligned() {
    final b = widget.bearing;
    final aligned = b != null && _hasHeading && signedAngle(_shown.value, b).abs() <= 12;
    if (aligned == _aligned) return;
    if (aligned) HapticFeedback.selectionClick();
    setState(() => _aligned = aligned);
  }

  @override
  void dispose() {
    widget.heading.removeListener(_onHeading);
    _ticker.dispose();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = UTTheme.watch(context);
    final size = widget.size;
    final card = size * .84;
    final bearing = widget.bearing;
    final arrowColor = _aligned ? UTColors.green : UTColors.orange;
    return Semantics(
      label: _hasHeading ? 'Brújula' : 'Brújula sin sensor disponible',
      child: SizedBox.square(dimension: size, child: Stack(alignment: Alignment.center, children: [
        RepaintBoundary(child: CustomPaint(size: Size.square(size), painter: _BezelPainter(_aligned))),
        // La rosa se pinta una sola vez; girarla solo transforma su capa.
        ValueListenableBuilder<double>(
          valueListenable: _shown,
          child: RepaintBoundary(child: CustomPaint(size: Size.square(card), painter: _CardPainter(dark))),
          builder: (context, v, child) => Transform.rotate(angle: -v * math.pi / 180, child: child),
        ),
        ValueListenableBuilder<double>(
          valueListenable: _shown,
          builder: (context, v, _) => bearing == null
              // Sin destino: aguja clásica norte/sur.
              ? Transform.rotate(angle: -v * math.pi / 180,
                  child: CustomPaint(size: Size.square(card * .62), painter: _NeedlePainter()))
              : Transform.rotate(angle: (bearing - v) * math.pi / 180,
                  child: CustomPaint(size: Size.square(card * .78),
                      painter: _TargetArrowPainter(arrowColor))),
        ),
        IgnorePointer(child: AnimatedOpacity(
          opacity: _hasHeading ? 0 : 1,
          duration: UTMotion.base,
          child: Container(
            width: card * .62, height: card * .62,
            decoration: BoxDecoration(shape: BoxShape.circle,
                color: UTColors.surface.withValues(alpha: .9)),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(20),
            child: Text('Esperando la brújula del teléfono…',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: UTColors.muted)),
          ),
        )),
        Container(width: 18, height: 18, decoration: BoxDecoration(
          color: Colors.white, shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF373435), width: 4),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)])),
      ])),
    );
  }
}

/// Bisel fijo con la línea de fe (triángulo superior): marca hacia dónde
/// apunta el teléfono.
class _BezelPainter extends CustomPainter {
  _BezelPainter(this.aligned);
  final bool aligned;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c + const Offset(0, 6), r - 4, Paint()
      ..color = const Color(0x26000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    canvas.drawCircle(c, r, Paint()..shader = const LinearGradient(
      colors: [Color(0xFF0B8A74), UTColors.forest],
      begin: Alignment.topLeft, end: Alignment.bottomRight,
    ).createShader(Offset.zero & size));
    canvas.drawCircle(c, r - 2, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: .25));
    final lubber = Path()
      ..moveTo(c.dx, c.dy - r * .84 + 6)
      ..lineTo(c.dx - 9, c.dy - r + 4)
      ..lineTo(c.dx + 9, c.dy - r + 4)
      ..close();
    canvas.drawPath(lubber, Paint()..color = aligned ? const Color(0xFF7CF0C9) : UTColors.orange);
  }
  @override
  bool shouldRepaint(_BezelPainter o) => o.aligned != aligned;
}

/// Rosa de los vientos: marcas cada 2°, números cada 30°, cardinales e
/// intercardinales orientados hacia el centro, como una brújula de campo.
class _CardPainter extends CustomPainter {
  _CardPainter(this.dark);
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..shader = RadialGradient(
      colors: dark ? const [Color(0xFF1E2825), Color(0xFF141B18)]
          : const [Colors.white, Color(0xFFEFF4F2)],
    ).createShader(Rect.fromCircle(center: c, radius: r)));

    final tickSoft = dark ? const Color(0xFF8C9A95) : const Color(0xFF7C8A85);
    final minor = Paint()..strokeWidth = 1..color = dark ? const Color(0xFF4A5752) : const Color(0xFFB9C6C1);
    final mid = Paint()..strokeWidth = 1.6..strokeCap = StrokeCap.round..color = tickSoft;
    final major = Paint()..strokeWidth = 2.4..strokeCap = StrokeCap.round..color = UTColors.deep;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    for (var d = 0; d < 360; d += 2) {
      final isMajor = d % 30 == 0, isMid = d % 10 == 0;
      final len = isMajor ? 13.0 : isMid ? 9.0 : 5.0;
      canvas.drawLine(Offset(0, -r + 5), Offset(0, -r + 5 + len),
          d == 0 ? (Paint()..strokeWidth = 3..strokeCap = StrokeCap.round..color = const Color(0xFFD7262E))
              : isMajor ? major : isMid ? mid : minor);
      canvas.rotate(2 * math.pi / 180);
    }
    canvas.restore();

    void label(String text, double deg, double radius, TextStyle style) {
      final tp = TextPainter(text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr)..layout();
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(deg * math.pi / 180);
      tp.paint(canvas, Offset(-tp.width / 2, -radius));
      canvas.restore();
    }

    final numStyle = TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600,
        color: UTColors.muted, fontFeatures: UTText.tabular);
    for (var d = 30; d < 360; d += 30) {
      if (d % 90 != 0) label('$d', d.toDouble(), r - 21, numStyle);
    }
    final cardinal = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: UTColors.deep);
    label('N', 0, r - 22, cardinal.copyWith(color: dark ? const Color(0xFFFF5A60) : const Color(0xFFD7262E)));
    label('E', 90, r - 22, cardinal);
    label('S', 180, r - 22, cardinal);
    label('O', 270, r - 22, cardinal);
    final inter = TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: tickSoft);
    label('NE', 45, r - 42, inter);
    label('SE', 135, r - 42, inter);
    label('SO', 225, r - 42, inter);
    label('NO', 315, r - 42, inter);

    // Estrella de 8 puntas tenue al centro.
    final star = Path();
    for (var i = 0; i < 16; i++) {
      final a = i * math.pi / 8;
      final rr = i.isEven ? r * (i % 4 == 0 ? .5 : .32) : r * .09;
      final p = c + Offset(math.sin(a) * rr, -math.cos(a) * rr);
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    canvas.drawPath(star, Paint()..color = UTColors.pale);
    canvas.drawCircle(c, r * .5, Paint()..style = PaintingStyle.stroke..strokeWidth = 1
      ..color = dark ? const Color(0xFF2E3A36) : const Color(0xFFD5E1DC));
  }
  @override
  bool shouldRepaint(_CardPainter o) => o.dark != dark;
}

/// Flecha hacia el destino; cambia a verde al ir en la dirección correcta.
class _TargetArrowPainter extends CustomPainter {
  _TargetArrowPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final h = size.height / 2;
    final head = Path()
      ..moveTo(c.dx, c.dy - h)
      ..lineTo(c.dx + 17, c.dy - h + 32)
      ..lineTo(c.dx + 5, c.dy - h + 27)
      ..lineTo(c.dx + 5, c.dy)
      ..lineTo(c.dx - 5, c.dy)
      ..lineTo(c.dx - 5, c.dy - h + 27)
      ..lineTo(c.dx - 17, c.dy - h + 32)
      ..close();
    canvas.drawShadow(head, Colors.black, 3, false);
    canvas.drawPath(head, Paint()..color = color);
    canvas.drawLine(c, c + Offset(0, h * .4), Paint()..strokeWidth = 6..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: .35));
  }
  @override
  bool shouldRepaint(_TargetArrowPainter o) => o.color != color;
}

/// Aguja clásica: roja al norte, gris al sur.
class _NeedlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final h = size.height / 2;
    Path half(double dir) => Path()
      ..moveTo(c.dx, c.dy + dir * h)
      ..lineTo(c.dx + 11, c.dy)
      ..lineTo(c.dx - 11, c.dy)
      ..close();
    canvas.drawShadow(half(-1), Colors.black, 3, false);
    canvas.drawPath(half(-1), Paint()..color = const Color(0xFFD7262E));
    canvas.drawPath(half(1), Paint()..color = const Color(0xFFB9C6C1));
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Edificio visto desde tu posición: rumbo (desde el norte) y distancia.
class RadarBlip {
  const RadarBlip({required this.bearing, required this.meters, required this.label,
    this.nearest = false});
  final double bearing;
  final double meters;
  final String label;
  final bool nearest;
}

/// Pantalla de radar: barrido giratorio y los edificios como puntos verdes
/// que se encienden cuando el barrido pasa sobre ellos y se apagan poco a
/// poco, como un radar real. Tú estás en el centro; si hay brújula, el
/// radar se orienta hacia donde apunta el teléfono.
class RadarScope extends StatefulWidget {
  const RadarScope({super.key, required this.active, required this.blips,
    this.heading, this.size = 240});
  final bool active;
  final List<RadarBlip> blips;
  final ValueListenable<double?>? heading;
  final double size;
  @override
  State<RadarScope> createState() => _RadarScopeState();
}

class _RadarScopeState extends State<RadarScope> with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(vsync: this,
      duration: const Duration(milliseconds: 3200));
  // Entrada de los puntos al encender (aparecen desde el centro).
  double _reveal = 0;

  void _sync() {
    final run = widget.active && !UTMotion.reduced(context);
    if (run && !_sweep.isAnimating) _sweep.repeat();
    if (!run && _sweep.isAnimating) _sweep.stop();
  }

  @override
  void didChangeDependencies() { super.didChangeDependencies(); _sync(); }

  @override
  void didUpdateWidget(RadarScope old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _reveal = 0;
    _sync();
  }

  @override
  void dispose() { _sweep.dispose(); super.dispose(); }

  /// Alcance redondeado que deja ver los ~5 edificios más cercanos.
  double get _range {
    if (widget.blips.isEmpty) return 200;
    final sorted = widget.blips.map((b) => b.meters).toList()..sort();
    final ref = sorted[math.min(4, sorted.length - 1)] * 1.25;
    const steps = <double>[100, 150, 200, 300, 500, 750, 1000, 2000, 5000, 10000, 20000];
    return steps.firstWhere((s) => s >= ref, orElse: () => 50000);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = UTMotion.reduced(context);
    return Semantics(
      label: widget.active
          ? 'Radar activo, ${widget.blips.length} lugares detectados'
          : 'Radar apagado',
      child: RepaintBoundary(child: TweenAnimationBuilder<double>(
        key: ValueKey(widget.active),
        tween: Tween(begin: reduced ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 700),
        curve: UTMotion.easeOut,
        builder: (context, reveal, _) {
          _reveal = reveal;
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _ScopePainter(
              sweep: _sweep,
              heading: widget.heading,
              active: widget.active,
              blips: widget.blips,
              range: _range,
              reveal: _reveal,
              still: reduced,
            ),
          );
        },
      )),
    );
  }
}

class _ScopePainter extends CustomPainter {
  _ScopePainter({required this.sweep, required this.heading, required this.active,
    required this.blips, required this.range, required this.reveal, required this.still})
      : super(repaint: Listenable.merge([sweep, if (heading != null) heading]));

  final Animation<double> sweep;
  final ValueListenable<double?>? heading;
  final bool active;
  final List<RadarBlip> blips;
  final double range;
  final double reveal;
  final bool still;

  static const _green = Color(0xFF3DF5B4);
  static final Map<String, TextPainter> _labels = {};

  TextPainter _label(String text) => _labels.putIfAbsent(text, () => TextPainter(
    text: TextSpan(text: text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800,
        color: Colors.white)),
    textDirection: TextDirection.ltr)..layout());

  static String _fmt(double m) => m >= 1000
      ? '${(m / 1000).toStringAsFixed(m >= 10000 ? 0 : 1)} km' : '${m.toStringAsFixed(0)} m';

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final rot = heading?.value ?? 0; // Arriba = hacia donde apunta el teléfono.

    // Fondo y retícula.
    canvas.drawCircle(c, r, Paint()..shader = const RadialGradient(
      colors: [Color(0xFF0C4A3F), Color(0xFF052820)],
    ).createShader(Rect.fromCircle(center: c, radius: r)));
    final grid = Paint()..style = PaintingStyle.stroke..strokeWidth = 1
      ..color = _green.withValues(alpha: active ? .16 : .08);
    for (final f in [1 / 3, 2 / 3, 1.0]) {
      canvas.drawCircle(c, r * f - (f == 1 ? 1 : 0), grid);
    }
    canvas.drawLine(c - Offset(r, 0), c + Offset(r, 0), grid);
    canvas.drawLine(c - Offset(0, r), c + Offset(0, r), grid);

    // Marca del norte en el borde.
    final na = -rot * math.pi / 180;
    final np = c + Offset(math.sin(na), -math.cos(na)) * (r - 11);
    final n = TextPainter(text: TextSpan(text: 'N', style: TextStyle(fontSize: 11,
        fontWeight: FontWeight.w800, color: UTColors.orange.withValues(alpha: active ? 1 : .5))),
        textDirection: TextDirection.ltr)..layout();
    n.paint(canvas, np - Offset(n.width / 2, n.height / 2));

    if (!active) {
      _center(canvas, c, false);
      return;
    }

    // Barrido: cuña con degradado que deja estela.
    final t = still ? .999 : sweep.value;
    final sweepDeg = t * 360; // 0 = arriba, sentido horario.
    final s = (sweepDeg - 90) * math.pi / 180; // Ángulo del lienzo.
    const tail = math.pi / 2.2;
    final wedge = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(wedge, s - tail, tail, true, Paint()..shader = SweepGradient(
      startAngle: 0, endAngle: tail,
      colors: [_green.withValues(alpha: 0), _green.withValues(alpha: .34)],
      transform: GradientRotation(s - tail),
    ).createShader(wedge));
    canvas.drawLine(c, c + Offset(math.cos(s), math.sin(s)) * r, Paint()
      ..strokeWidth = 2..color = _green.withValues(alpha: .85));

    // Edificios.
    for (final b in blips) {
      final rel = b.bearing - rot;
      final a = rel * math.pi / 180;
      final inRange = b.meters <= range;
      final dist = (inRange ? b.meters / range : 1.0) * (r - 18) * reveal;
      final p = c + Offset(math.sin(a), -math.cos(a)) * dist;
      // Qué tan reciente fue el paso del barrido sobre este punto (1 = ahora).
      final since = ((sweepDeg - rel) % 360 + 360) % 360;
      final glow = still ? 1.0 : math.pow(1 - since / 360, 2.2).toDouble();
      final base = inRange ? 1.0 : .45;
      if (since < 70 && !still) {
        // Onda al ser detectado.
        final k = since / 70;
        canvas.drawCircle(p, 5 + 14 * k, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5
          ..color = _green.withValues(alpha: (1 - k) * .7 * base));
      }
      final dotR = (b.nearest ? 6.5 : 4.5) + 2 * glow;
      canvas.drawCircle(p, dotR + 5, Paint()..color = _green.withValues(alpha: .22 * glow * base)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawCircle(p, dotR, Paint()..color = _green.withValues(alpha: (.35 + .65 * glow) * base));
      if (b.nearest) {
        canvas.drawCircle(p, dotR + 3, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5
          ..color = Colors.white.withValues(alpha: .5 + .5 * glow));
      }
      if (glow > .25 || b.nearest) {
        final tp = _label(b.label);
        canvas.saveLayer(null, Paint()..color = Colors.white.withValues(
            alpha: (b.nearest ? math.max(glow, .6) : glow).clamp(0.0, 1.0) * base));
        tp.paint(canvas, p + Offset(dotR + 3, -tp.height / 2));
        canvas.restore();
      }
    }

    _center(canvas, c, true);
    // Alcance del anillo exterior.
    final rl = TextPainter(text: TextSpan(text: _fmt(range), style: TextStyle(fontSize: 9.5,
        fontWeight: FontWeight.w700, color: _green.withValues(alpha: .7))),
        textDirection: TextDirection.ltr)..layout();
    rl.paint(canvas, c + Offset(r * .72, r * .72) - Offset(rl.width / 2, rl.height / 2));
  }

  void _center(Canvas canvas, Offset c, bool on) {
    canvas.drawCircle(c, 9, Paint()..color = Colors.white.withValues(alpha: on ? .25 : .1));
    canvas.drawCircle(c, 5, Paint()..color = on ? Colors.white : Colors.white54);
  }

  @override
  bool shouldRepaint(_ScopePainter o) => o.active != active || o.blips != blips ||
      o.range != range || o.reveal != reveal || o.still != still;
}

