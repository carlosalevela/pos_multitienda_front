// lib/screens/login/cielo_del_dia.dart
//
// El cielo del login: los colores siguen la hora del celular o computador.
// De madrugada verde clarito, al mediodía cálido, al atardecer naranja y de
// noche un verde petróleo opaco con luna y estrellas. Entre una hora y otra
// los colores pasan poco a poco. Los textos (saludo, título, mensaje)
// cambian por tramos.
//
//   cieloDe(hora)        → los colores de esa hora
//   textosDe(hora)       → saludo, título y mensaje
//   CieloVivo            → vuelve a leer la hora cada minuto y al volver a la app
//   PintorCielo          → dibuja fondo, sol o luna, estrellas, colinas y la tiendita

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Hora que usa el cielo. Las pruebas la cambian.
DateTime Function() relojCielo = DateTime.now;

enum Momento { amanecer, manana, mediodia, atardecer, noche }

double _horas(DateTime t) => t.hour + t.minute / 60;

Momento momentoDe(DateTime t) {
  final h = _horas(t);
  if (h >= 5 && h < 8) return Momento.amanecer;
  if (h >= 8 && h < 12) return Momento.manana;
  if (h >= 12 && h < 16) return Momento.mediodia;
  if (h >= 16 && h < 19) return Momento.atardecer;
  return Momento.noche;
}

String saludoDe(DateTime t) {
  final h = t.hour;
  if (h >= 5 && h < 12) return 'Buenos días';
  if (h >= 12 && h < 19) return 'Buenas tardes';
  return 'Buenas noches';
}

/// «6:15 a. m.»
String horaCorta(DateTime t) {
  final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h12:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'a. m.' : 'p. m.'}';
}

const _dias = ['Domingo', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'];
const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
    'septiembre', 'octubre', 'noviembre', 'diciembre'];

/// «Sábado, 12 de diciembre»
String fechaLarga(DateTime t) => '${_dias[t.weekday % 7]}, ${t.day} de ${_meses[t.month - 1]}';

/// «Sábado, 12 de dic» (para el celular, donde cabe menos)
String fechaCorta(DateTime t) =>
    '${_dias[t.weekday % 7]}, ${t.day} de ${_meses[t.month - 1].substring(0, 3)}';

class TextosCielo {
  final String saludo, titulo1, titulo2, mensaje;
  const TextosCielo(this.saludo, this.titulo1, this.titulo2, this.mensaje);
}

TextosCielo textosDe(DateTime t) {
  final s = saludoDe(t);
  return switch (momentoDe(t)) {
    Momento.amanecer => TextosCielo(s, '¿Listos', 'para hoy?', 'Llegaste temprano. ¡Arranca fuerte, el turno es tuyo!'),
    Momento.manana => TextosCielo(s, '¿Listos', 'para hoy?', '¡Que las ventas de hoy superen las de ayer!'),
    Momento.mediodia => TextosCielo(s, '¡Buen ritmo,', 'sigue así!', 'Medio turno hecho. Hidrátate y a seguir vendiendo.'),
    Momento.atardecer => TextosCielo(s, 'Recta', 'final del día', 'Ya casi. Cuando termines, cuenta el cajón con calma.'),
    Momento.noche => TextosCielo(s, '¿Cerramos', 'bien el día?', 'Turno de noche. Cuenta el efectivo antes de cerrar la caja.'),
  };
}

/// Los colores de una hora.
class Cielo {
  final Color arriba, medio, abajo;   // el fondo, de arriba hacia abajo
  final Color astro;                  // sol o luna
  final Color colina1, colina2;
  final Color tinta, sub;             // textos encima del cielo
  final Color acento;                 // segunda línea del título encima del cielo
  final double noche;                 // 0 = día, 1 = noche (estrellas y ventanas)
  const Cielo({
    required this.arriba, required this.medio, required this.abajo, required this.astro,
    required this.colina1, required this.colina2, required this.tinta, required this.sub,
    required this.acento, required this.noche,
  });

  bool get oscuro => noche >= .5;
  /// Las pastillas y tarjetas «de vidrio» encima del cielo.
  Color get vidrio => oscuro ? const Color(0x1FFFFFFF) : const Color(0xB8FFFFFF);
  Color get vidrioBorde => oscuro ? const Color(0x33FFFFFF) : const Color(0xF2FFFFFF);
  LinearGradient get degradado => LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [arriba, medio, abajo]);

  static Cielo mezcla(Cielo a, Cielo b, double t) {
    Color l(Color x, Color y) => Color.lerp(x, y, t)!;
    final n = a.noche + (b.noche - a.noche) * t;
    // Los textos no se mezclan (en la mitad quedarían grises sobre gris):
    // se toman del lado que tenga el fondo más parecido.
    final textos = (n >= .5) == a.oscuro ? a : b;
    return Cielo(
      arriba: l(a.arriba, b.arriba), medio: l(a.medio, b.medio), abajo: l(a.abajo, b.abajo),
      astro: l(a.astro, b.astro), colina1: l(a.colina1, b.colina1), colina2: l(a.colina2, b.colina2),
      tinta: textos.tinta, sub: textos.sub, acento: textos.acento, noche: n,
    );
  }
}

const _amanecer = Cielo(
  arriba: Color(0xFFCFEFE0), medio: Color(0xFFE6F8EE), abajo: Color(0xFFFFE4C7), astro: Color(0xFFFFC98A),
  colina1: Color(0xFFB7E4CC), colina2: Color(0xFF9AD7B8), tinta: Color(0xFF064E3B), sub: Color(0xFF0F6E55),
  acento: Color(0xFF047857), noche: 0);
const _manana = Cielo(
  arriba: Color(0xFFBDEED6), medio: Color(0xFFDDF8EA), abajo: Color(0xFFF3FFF8), astro: Color(0xFFFFE08A),
  colina1: Color(0xFFA8E6C7), colina2: Color(0xFF7FD6AB), tinta: Color(0xFF064E3B), sub: Color(0xFF0F6E55),
  acento: Color(0xFF047857), noche: 0);
const _mediodia = Cielo(
  arriba: Color(0xFFFFEFC2), medio: Color(0xFFFFF7DF), abajo: Color(0xFFE7F8EE), astro: Color(0xFFFFCF5C),
  colina1: Color(0xFFC9EBC9), colina2: Color(0xFFA3DDB0), tinta: Color(0xFF3F3A0E), sub: Color(0xFF6B5A12),
  acento: Color(0xFFA15C07), noche: 0);
const _atardecer = Cielo(
  arriba: Color(0xFFF9A77E), medio: Color(0xFFFFC79B), abajo: Color(0xFFFBE6CF), astro: Color(0xFFFF8F4D),
  colina1: Color(0xFFE7B48F), colina2: Color(0xFFC98E6B), tinta: Color(0xFF5A2410), sub: Color(0xFF7A3A1C),
  acento: Color(0xFFB9400E), noche: 0);
const _noche = Cielo(
  arriba: Color(0xFF17262A), medio: Color(0xFF22353A), abajo: Color(0xFF34494A), astro: Color(0xFFE9EEDC),
  colina1: Color(0xFF2C4442), colina2: Color(0xFF1F3533), tinta: Color(0xFFE6F0EA), sub: Color(0xFFA9C2B8),
  acento: Color(0xFF7FD9B5), noche: 1);

/// Cada color está «completo» a esa hora; entre dos, se mezclan.
const _puntos = <(double, Cielo)>[
  (0, _noche), (4.75, _noche), (6.25, _amanecer), (9.5, _manana), (13.5, _mediodia),
  (17.25, _atardecer), (19.5, _noche), (24, _noche),
];

Cielo cieloDe(DateTime t) {
  final h = _horas(t);
  for (var i = 0; i < _puntos.length - 1; i++) {
    final (h0, a) = _puntos[i];
    final (h1, b) = _puntos[i + 1];
    if (h >= h0 && h <= h1) return Cielo.mezcla(a, b, h1 == h0 ? 0 : (h - h0) / (h1 - h0));
  }
  return _noche;
}

/// Las tarjetas blancas de abajo (celular) toman un toque del momento.
class TarjetaCielo {
  final Color fondo, borde, pastilla, pastillaBorde, pastillaTexto, titulo, acento;
  const TarjetaCielo(this.fondo, this.borde, this.pastilla, this.pastillaBorde, this.pastillaTexto, this.titulo, this.acento);
}

TarjetaCielo tarjetaDe(DateTime t) => switch (momentoDe(t)) {
      Momento.amanecer || Momento.manana => const TarjetaCielo(Colors.white, Color(0xFFBFE9D3), Color(0xFFECFDF5),
          Color(0xFFA7F3D0), Color(0xFF047857), Color(0xFF064E3B), Color(0xFF059669)),
      Momento.mediodia => const TarjetaCielo(Colors.white, Color(0xFFF3DFA6), Color(0xFFFEF6DA),
          Color(0xFFF5D98A), Color(0xFF92400E), Color(0xFF3F3A0E), Color(0xFFB45309)),
      Momento.atardecer => const TarjetaCielo(Color(0xFFFFFCF8), Color(0xFFF6D2B5), Color(0xFFFFEBDD),
          Color(0xFFF8C3A0), Color(0xFF9A3412), Color(0xFF5A2410), Color(0xFFC2410C)),
      Momento.noche => const TarjetaCielo(Color(0xFFF2F5F3), Color(0xFFC9D6D0), Color(0xFFE3ECEA),
          Color(0xFFB9CCC6), Color(0xFF134E4A), Color(0xFF064E3B), Color(0xFF0F766E)),
    };

IconData iconoDe(DateTime t) =>
    momentoDe(t) == Momento.noche ? Icons.dark_mode_outlined : Icons.wb_sunny_outlined;

// ══════════════════════════════════════════════════════════════
// Lee la hora cada minuto y al volver a la app
// ══════════════════════════════════════════════════════════════

class CieloVivo extends StatefulWidget {
  final Widget Function(BuildContext context, DateTime ahora) builder;
  const CieloVivo({super.key, required this.builder});

  @override
  State<CieloVivo> createState() => _CieloVivoState();
}

class _CieloVivoState extends State<CieloVivo> with WidgetsBindingObserver {
  Timer? _cada;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cada = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _cada?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, relojCielo());
}

// ══════════════════════════════════════════════════════════════
// El dibujo
// ══════════════════════════════════════════════════════════════

/// Dibuja el cielo en todo su tamaño.
///   zonaSol: por dónde pasa el sol (fracciones del tamaño). Sale por la
///            izquierda abajo, sube y baja por la derecha.
///   luna:    dónde va la luna (fracciones).
///   altoColinas: alto de las colinas en px.
///   tienda:  centro de la tiendita (fracción del ancho), o null sin tienda.
class PintorCielo extends CustomPainter {
  final DateTime hora;
  final Rect zonaSol;
  final Offset luna;
  final double tamAstro;
  final double altoColinas;
  final double? tienda;
  final double tamTienda;

  PintorCielo({
    required this.hora,
    this.zonaSol = const Rect.fromLTRB(.08, .06, .88, .5),
    this.luna = const Offset(.74, .12),
    this.tamAstro = 60,
    this.altoColinas = 110,
    this.tienda,
    this.tamTienda = 120,
  });

  @override
  void paint(Canvas canvas, Size s) {
    final c = cieloDe(hora);
    final todo = Offset.zero & s;
    canvas.drawRect(todo, Paint()..shader = c.degradado.createShader(todo));

    // Estrellas: aparecen con la noche.
    if (c.noche > 0) {
      final p = Paint()..color = const Color(0xFFF4F7EE).withValues(alpha: .7 * c.noche);
      for (final (x, y, r) in _estrellas) {
        canvas.drawCircle(Offset(x * s.width, y * (s.height - altoColinas)), r, p);
      }
    }

    // Sol (de día) o luna (de noche).
    final h = _horas(hora);
    const sale = 5.5, entra = 19.25;
    if (h >= sale && h < entra) {
      final avance = (h - sale) / (entra - sale);
      final x = zonaSol.left + (zonaSol.right - zonaSol.left) * avance;
      final y = zonaSol.bottom - (zonaSol.bottom - zonaSol.top) * math.sin(math.pi * avance);
      _sol(canvas, Offset(x * s.width, y * s.height), tamAstro / 2, c.astro);
    } else {
      _luna(canvas, Offset(luna.dx * s.width, luna.dy * s.height), tamAstro * .42, c.astro, c.arriba);
    }

    // Colinas.
    final w = s.width, base = s.height, a = altoColinas;
    final c1 = Path()
      ..moveTo(0, base - a * .57)
      ..cubicTo(w * .15, base - a * .86, w * .32, base - a * .79, w * .49, base - a * .58)
      ..cubicTo(w * .66, base - a * .4, w * .82, base - a * .75, w, base - a * .82)
      ..lineTo(w, base)
      ..lineTo(0, base)
      ..close();
    canvas.drawPath(c1, Paint()..color = c.colina1);
    if (tienda != null) _tienda(canvas, Offset(tienda! * w, base - a * .55), c);
    final c2 = Path()
      ..moveTo(0, base - a * .29)
      ..cubicTo(w * .18, base - a * .54, w * .36, base - a * .43, w * .54, base - a * .3)
      ..cubicTo(w * .72, base - a * .2, w * .86, base - a * .48, w, base - a * .5)
      ..lineTo(w, base)
      ..lineTo(0, base)
      ..close();
    canvas.drawPath(c2, Paint()..color = c.colina2);
  }

  void _sol(Canvas canvas, Offset o, double r, Color color) {
    canvas.drawCircle(o, r * 2.4, Paint()
      ..shader = RadialGradient(colors: [color.withValues(alpha: .45), color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: o, radius: r * 2.4)));
    canvas.drawCircle(o, r * 1.4, Paint()..color = color.withValues(alpha: .22));
    canvas.drawCircle(o, r, Paint()..color = color);
  }

  void _luna(Canvas canvas, Offset o, double r, Color color, Color cielo) {
    canvas.drawCircle(o, r * 2.2, Paint()
      ..shader = RadialGradient(colors: [color.withValues(alpha: .16), color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: o, radius: r * 2.2)));
    final media = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: o, radius: r)),
      Path()..addOval(Rect.fromCircle(center: o + Offset(r * .55, -r * .25), radius: r)),
    );
    canvas.drawPath(media, Paint()..color = color);
  }

  /// La tiendita con toldo verde; de noche, las ventanas prendidas.
  void _tienda(Canvas canvas, Offset piso, Cielo c) {
    final k = tamTienda / 120;
    canvas.save();
    canvas.translate(piso.dx - 60 * k, piso.dy - 92 * k);
    canvas.scale(k);
    final ventana = Color.lerp(const Color(0xFFE8F6EE), const Color(0xFFFFD27A), c.noche)!;
    if (c.noche > 0) {
      canvas.drawOval(const Rect.fromLTWH(-10, 18, 140, 80),
          Paint()..color = const Color(0xFFFFD27A).withValues(alpha: .18 * c.noche));
    }
    final cuerpo = Color.lerp(Colors.white, const Color(0xFF2E4A45), c.noche)!;
    final techo = Color.lerp(const Color(0xFF0B7A53), const Color(0xFF1F3A35), c.noche)!;
    canvas.drawRRect(RRect.fromLTRBR(14, 36, 106, 92, const Radius.circular(3)), Paint()..color = cuerpo);
    canvas.drawPath(Path()..moveTo(8, 36)..lineTo(18, 18)..lineTo(102, 18)..lineTo(112, 36)..close(),
        Paint()..color = techo);
    for (var i = 0; i < 8; i++) {
      final x = 8.0 + i * 13;
      canvas.drawPath(
          Path()..moveTo(x, 36)..quadraticBezierTo(x + 6.5, 46, x + 13, 36)..close(),
          Paint()..color = i.isOdd ? Colors.white : techo);
    }
    canvas.drawRRect(RRect.fromLTRBR(24, 52, 58, 76, const Radius.circular(2)), Paint()..color = ventana);
    canvas.drawRRect(RRect.fromLTRBR(68, 50, 94, 92, const Radius.circular(2)),
        Paint()..color = ventana.withValues(alpha: .9));
    canvas.restore();
  }

  @override
  bool shouldRepaint(PintorCielo o) =>
      o.hora != hora || o.zonaSol != zonaSol || o.luna != luna || o.tamAstro != tamAstro ||
      o.altoColinas != altoColinas || o.tienda != tienda || o.tamTienda != tamTienda;
}

const _estrellas = <(double, double, double)>[
  (.06, .08, 1.5), (.15, .2, 1), (.26, .05, 1), (.39, .14, 1.5), (.1, .42, 1), (.48, .34, 1),
  (.67, .07, 1), (.75, .23, 1.5), (.87, .11, 1), (.94, .3, 1), (.33, .29, 1), (.58, .18, 1),
  (.21, .55, 1), (.83, .46, 1), (.52, .6, 1),
];
