// lib/widgets/tablero_pc.dart
//
// Piezas del estilo «tablero» del computador (Clientes, Separados, Cierre,
// Abonar): íconos propios de dos tonos, fondo de puntitos, cifras con franja
// de color y rayado, encabezados de tarjeta y de grupo.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

class TPc {
  TPc._();
  static const fondo = Color(0xFFECFDF5);
  static const borde = Color(0xFFD1FAE5);
  static const bordeFuerte = Color(0xFFA7F3D0);
  static const suave = Color(0xFFF8FDFB);
  static const filaSuave = Color(0xFFF0FDF8);
  static const verde = Color(0xFF047857);
  static const verdeVivo = Color(0xFF10B981);
  static const verdeClaro = Color(0xFF6EE7B7);
  static const tinta = Color(0xFF0F1A14);
  static const tintaSuave = Color(0xFF3F5249);
  static const tintaTenue = Color(0xFF6B7A73);
  static const ambar = Color(0xFFB45309);
  static const ambarOscuro = Color(0xFF92400E);
  static const ambarVivo = Color(0xFFF59E0B);
  static const ambarFondo = Color(0xFFFFFBEB);
  static const ambarSuave = Color(0xFFFEF3C7);
  static const ambarBorde = Color(0xFFFDE68A);
  static const rojo = Color(0xFFBE123C);
  static const rojoVivo = Color(0xFFE11D48);
  static const rojoFondo = Color(0xFFFFF1F2);
  static const rojoSuave = Color(0xFFFFE4E6);
  static const rojoBorde = Color(0xFFFECDD3);
  static const morado = Color(0xFF8B5CF6);
  static const moradoFondo = Color(0xFFF5F3FF);
  static const azul = Color(0xFF0EA5E9);
  static const azulFondo = Color(0xFFE0F2FE);
  static const teal = Color(0xFF0D9488);
  static const tealFondo = Color(0xFFCCFBF1);
}

TextStyle fT(double t, FontWeight w, Color c, {double? alto, double? espacio, TextDecoration? deco}) =>
    GoogleFonts.inter(fontSize: t, fontWeight: w, color: c, height: alto, letterSpacing: espacio, decoration: deco);

/// Etiqueta pequeña en mayúscula («LE FALTA»).
TextStyle fEtiqueta([Color c = TPc.tintaTenue]) => fT(10.5, FontWeight.w800, c, espacio: .5);

/// «$1.234.567».
String pesosT(num v) {
  final r = v.round();
  final n = r.abs().toString();
  final b = StringBuffer(r < 0 ? '-\$' : r'$');
  for (var i = 0; i < n.length; i++) {
    if (i > 0 && (n.length - i) % 3 == 0) b.write('.');
    b.write(n[i]);
  }
  return b.toString();
}

/// Ícono propio (`assets/iconos/<nombre>.svg`) sobre un cuadrito de color.
/// Ej.: `IconoPropio('sep_cobrar')`, `IconoPropio('cierre_efectivo')`.
class IconoPropio extends StatelessWidget {
  final String nombre;
  final double tam;
  final Color fondo;
  final double? radio;
  final bool sombra;
  const IconoPropio(this.nombre, {super.key, this.tam = 40, this.fondo = Colors.white, this.radio, this.sombra = true});

  @override
  Widget build(BuildContext context) => Container(
        width: tam,
        height: tam,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(radio ?? tam * .28),
          boxShadow: sombra ? const [BoxShadow(color: Color(0x1A064E3B), blurRadius: 8, offset: Offset(0, 3))] : null,
        ),
        child: SvgPicture.asset('assets/iconos/$nombre.svg', width: tam * .72, height: tam * .72),
      );
}

/// Fondo verde clarito con puntitos (la «textura» de las pantallas).
class FondoPuntos extends StatelessWidget {
  final Widget child;
  const FondoPuntos({super.key, required this.child});

  @override
  Widget build(BuildContext context) => CustomPaint(painter: const _PuntosPainter(), child: child);
}

class _PuntosPainter extends CustomPainter {
  const _PuntosPainter();
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = TPc.fondo);
    final p = Paint()..color = const Color(0x17047857);
    for (var y = 8.0; y < s.height; y += 16) {
      for (var x = 8.0; x < s.width; x += 16) {
        c.drawCircle(Offset(x, y), 1, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Rayas en diagonal (135°) de un color, para adornar esquinas.
class Rayas extends StatelessWidget {
  final Color color;
  final double paso;
  const Rayas(this.color, {super.key, this.paso = 9});

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _RayasPainter(color, paso));
}

class _RayasPainter extends CustomPainter {
  final Color color;
  final double paso;
  _RayasPainter(this.color, this.paso);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2;
    c.save();
    c.clipRect(Offset.zero & s);
    for (var x = -s.height; x < s.width + s.height; x += paso) {
      c.drawLine(Offset(x, 0), Offset(x + s.height, s.height), p);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _RayasPainter old) => old.color != color;
}

/// Línea punteada horizontal (entre el título de un grupo y su total).
class LineaPunteada extends StatelessWidget {
  final Color color;
  const LineaPunteada({super.key, this.color = TPc.borde});

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 1, child: CustomPaint(painter: _PunteadaPainter(color), size: const Size(double.infinity, 1)));
}

class _PunteadaPainter extends CustomPainter {
  final Color color;
  _PunteadaPainter(this.color);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = color;
    for (var x = 0.0; x < s.width; x += 8) {
      c.drawRect(Rect.fromLTWH(x, 0, math.min(4, s.width - x), 1), p);
    }
  }

  @override
  bool shouldRepaint(covariant _PunteadaPainter old) => false;
}

/// Tarjeta blanca grande del tablero.
BoxDecoration tarjetaT({Color color = Colors.white, Color borde = TPc.borde, double radio = 18}) => BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radio),
      border: Border.all(color: borde),
      boxShadow: const [
        BoxShadow(color: Color(0x0A064E3B), blurRadius: 2, offset: Offset(0, 1)),
        BoxShadow(color: Color(0x0D064E3B), blurRadius: 20, offset: Offset(0, 8)),
      ],
    );

/// Cifra de arriba: franja de color, rayado en la esquina, ícono y número.
class CifraT extends StatelessWidget {
  final String icono;
  final Color fondoIcono;
  final Color acento;
  final String titulo;
  final String valor;
  final String detalle;
  final Color colorValor;
  final Color tinte;
  final Color borde;
  const CifraT({
    super.key,
    required this.icono,
    required this.fondoIcono,
    required this.acento,
    required this.titulo,
    required this.valor,
    required this.detalle,
    this.colorValor = TPc.tinta,
    this.tinte = Colors.white,
    this.borde = TPc.borde,
  });

  @override
  Widget build(BuildContext context) => Container(
        height: 88,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: tinte,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borde),
          boxShadow: const [BoxShadow(color: Color(0x0D064E3B), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Stack(children: [
          Positioned(left: 0, right: 0, top: 0, height: 4, child: ColoredBox(color: acento)),
          Positioned(
            right: -18,
            bottom: -18,
            width: 96,
            height: 96,
            child: ClipOval(child: Rayas(acento.withValues(alpha: .14))),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
            child: Row(children: [
              IconoPropio(icono, tam: 46, fondo: fondoIcono, radio: 13),
              const SizedBox(width: 13),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w800, TPc.tintaTenue, espacio: .5)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(valor, style: fT(23, FontWeight.w800, colorValor, espacio: -.5)),
                  ),
                  Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
                ]),
              ),
            ]),
          ),
        ]),
      );
}

/// Encabezado de una tarjeta: ícono, título y algo a la derecha.
class CabezaT extends StatelessWidget {
  final String icono;
  final Color fondo;
  final String titulo;
  final String? derecha;
  final VoidCallback? onDerecha;
  final Widget? extra;
  const CabezaT({super.key, required this.icono, required this.fondo, required this.titulo, this.derecha, this.onDerecha, this.extra});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF8FDFB), Colors.white]),
          border: Border(bottom: BorderSide(color: TPc.fondo)),
        ),
        child: Row(children: [
          IconoPropio(icono, tam: 30, fondo: fondo, radio: 9),
          const SizedBox(width: 10),
          Expanded(child: Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(14.5, FontWeight.w800, TPc.tinta))),
          ?extra,
          if (derecha != null)
            InkWell(
              onTap: onDerecha,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(derecha!, style: fT(11.5, FontWeight.w700, TPc.verde)),
              ),
            ),
        ]),
      );
}

/// Título de un grupo dentro de una tabla: ícono, nombre, cantidad, nota,
/// línea punteada y el total a la derecha.
class GrupoT extends StatelessWidget {
  final String icono;
  final Color fondo;
  final String titulo;
  final int? cantidad;
  final String nota;
  final Widget? derecha;
  const GrupoT({super.key, required this.icono, required this.fondo, required this.titulo, this.cantidad, this.nota = '', this.derecha});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
        child: Row(children: [
          IconoPropio(icono, tam: 24, fondo: fondo, radio: 7, sombra: false),
          const SizedBox(width: 9),
          Text(titulo, style: fT(12.5, FontWeight.w800, TPc.tinta)),
          if (cantidad != null) ...[
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99)),
              child: Text('$cantidad', style: fT(11.5, FontWeight.w800, TPc.tinta)),
            ),
          ],
          if (nota.isNotEmpty) ...[
            const SizedBox(width: 7),
            // Sin Flexible: si no, se reparte el espacio a medias con la línea.
            Text('· $nota', maxLines: 1, style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
          ],
          const SizedBox(width: 10),
          const Expanded(child: LineaPunteada()),
          if (derecha != null) ...[const SizedBox(width: 10), derecha!],
        ]),
      );
}

/// Franja vertical de color a la izquierda de una fila.
class FranjaFila extends StatelessWidget {
  final Color color;
  const FranjaFila(this.color, {super.key});

  @override
  Widget build(BuildContext context) => Positioned(
        left: 8,
        top: 9,
        bottom: 9,
        width: 4,
        child: DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99))),
      );
}

/// Pastilla de texto («debe $120.000», «★ Oro»).
class PastillaT extends StatelessWidget {
  final String texto;
  final Color fondo;
  final Color color;
  final Color? borde;
  const PastillaT(this.texto, {super.key, required this.fondo, required this.color, this.borde});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(99),
          border: borde == null ? null : Border.all(color: borde!),
        ),
        child: Text(texto, maxLines: 1, style: fT(11.5, FontWeight.w800, color)),
      );
}

/// Botón blanco con borde («Historial», «← Caja»).
class BotonBlancoT extends StatelessWidget {
  final String texto;
  final Widget? icono;
  final VoidCallback? onTap;
  final Color color;
  final Color borde;
  final double alto;
  const BotonBlancoT({super.key, required this.texto, this.icono, this.onTap, this.color = TPc.tintaSuave, this.borde = TPc.borde, this.alto = 44});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13), side: BorderSide(color: borde, width: 1.2)),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          child: SizedBox(
            height: alto,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icono != null) ...[icono!, const SizedBox(width: 8)],
                Text(texto, style: fT(13, FontWeight.w700, color)),
              ]),
            ),
          ),
        ),
      );
}

/// Columnas de una sola serie: la última va resaltada con su número en una
/// etiqueta; las demás con el número suave arriba. Guías punteadas.
class BarrasMes extends StatelessWidget {
  final List<(String, num)> datos;
  final double alto;
  final String Function(num)? etiqueta;
  const BarrasMes({super.key, required this.datos, this.alto = 70, this.etiqueta});

  @override
  Widget build(BuildContext context) {
    final maximo = datos.fold<num>(0, (m, d) => d.$2 > m ? d.$2 : m);
    final tope = maximo <= 0 ? 1 : maximo;
    String et(num v) => etiqueta?.call(v) ?? '$v';
    return SizedBox(
      height: alto + 44,
      child: Stack(children: [
        for (final g in [.5, 1.0])
          Positioned(left: 0, right: 0, bottom: 20 + alto * g, child: const LineaPunteada()),
        Positioned.fill(
          child: Container(
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: TPc.bordeFuerte))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < datos.length; i++)
                Expanded(child: _col(datos[i], i == datos.length - 1, tope, et)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _col((String, num) d, bool ultimo, num tope, String Function(num) et) {
    final h = math.max(3.0, d.$2 / tope * alto);
    return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
      ultimo
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: TPc.verde, borderRadius: BorderRadius.circular(6)),
              child: Text(et(d.$2), maxLines: 1, softWrap: false, style: fT(11, FontWeight.w800, Colors.white)),
            )
          : Text(et(d.$2), maxLines: 1, softWrap: false, style: fT(10.5, FontWeight.w500, TPc.tintaTenue)),
      const SizedBox(height: 4),
      FractionallySizedBox(
        widthFactor: .6,
        child: Container(
          height: h,
          constraints: const BoxConstraints(maxWidth: 26),
          decoration: BoxDecoration(
            color: ultimo ? TPc.verde : TPc.verdeClaro,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ),
      ),
      SizedBox(
        height: 16,
        child: Text(d.$1, style: fT(11, ultimo ? FontWeight.w800 : FontWeight.w500, ultimo ? TPc.tinta : TPc.tintaTenue)),
      ),
    ]);
  }
}
