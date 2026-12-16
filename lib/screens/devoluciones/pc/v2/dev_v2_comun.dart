// lib/screens/devoluciones/pc/v2/dev_v2_comun.dart
//
// Piezas que comparten las pantallas nuevas de Devoluciones en el computador
// (mostrador, cambio, inventario e historial): motivos, fechas cortas,
// avatar del cliente, borde de recibo, la balanza y las cuentas del día.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../models/devolucion_model.dart';
import '../../../../widgets/tablero_pc.dart';
import '../../movil/devoluciones_reglas.dart';

// ── Colores propios (sobre la paleta TPc) ─────────────────────

class DV {
  DV._();
  // Lo que vuelve a la tienda: ámbar.
  static const traeFondo = Color(0xFFFFFBEB);
  static const traeBorde = Color(0xFFFDE68A);
  static const trae = Color(0xFFB45309);
  // Lo que se lleva: azul.
  static const llevaFondo = Color(0xFFF0F9FF);
  static const llevaBorde = Color(0xFFBAE6FD);
  static const lleva = Color(0xFF0369A1);
  static const llevaVivo = Color(0xFF0EA5E9);
  // Recibo de papel.
  static const papel = Color(0xFFFFFDF7);
  static const papelBorde = Color(0xFFF1E7CF);
  static const tintaPapel = Color(0xFF3D3A33);
  static const avatares = [
    Color(0xFF10B981), Color(0xFF0EA5E9), Color(0xFFF59E0B), Color(0xFFEC4899),
    Color(0xFF14B8A6), Color(0xFFEF4444), Color(0xFF84CC16),
  ];
}

// ── Motivos ───────────────────────────────────────────────────

/// Por qué lo trae (van en el «motivo» de cada producto).
const motivosDev = ['Talla', 'Avería o daño', 'No le gustó', 'Regalo', 'Otro'];

bool esAveria(String m) => m == 'Avería o daño';

/// Motivo de una devolución ya hecha, para agrupar en «Por qué devuelven».
String motivoDe(DevolucionModel d) {
  for (final x in d.detalles) {
    final m = x.motivo.trim().toLowerCase();
    if (m.isEmpty) continue;
    for (final k in motivosDev) {
      if (m.startsWith(k.toLowerCase())) return k;
    }
    if (m.contains('talla')) return 'Talla';
    if (m.contains('daño') || m.contains('dano') || m.contains('aver') || m.contains('defect')) return 'Avería o daño';
    if (m.contains('gust')) return 'No le gustó';
    return 'Otro';
  }
  if (d.motivoCambio == 'averia' || d.detalles.any((x) => x.aAverias)) return 'Avería o daño';
  return d.tipo == 'cambio' ? 'Otro' : 'No le gustó';
}

// ── Fechas ────────────────────────────────────────────────────

const _dias = ['', 'lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _diasLargos = ['', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _mesesC = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

String horaSola(DateTime f) {
  final h = f.hour % 12 == 0 ? 12 : f.hour % 12;
  return '$h:${f.minute.toString().padLeft(2, '0')}';
}

/// «hoy 11:40», «ayer 10:15», «sáb 12 · 4:30» o «20 nov».
String cuandoTarjeta(DateTime f, DateTime hoy) {
  if (mismoDia(f, hoy)) return 'hoy ${horaSola(f)}';
  if (mismoDia(f, hoy.subtract(const Duration(days: 1)))) return 'ayer ${horaSola(f)}';
  if (hoy.difference(f).inDays < 7) return '${_dias[f.weekday]} ${f.day} · ${horaSola(f)}';
  return '${f.day} ${_mesesC[f.month]}';
}

/// «compró hoy 9:40», «compró ayer», «compró hace 5 días».
String hace(DateTime f, DateTime hoy) {
  final d = DateTime(hoy.year, hoy.month, hoy.day).difference(DateTime(f.year, f.month, f.day)).inDays;
  if (d <= 0) return 'hoy ${horaCorta(f)}';
  if (d == 1) return 'ayer ${horaCorta(f)}';
  return 'hace $d días';
}

/// «hoy», «ayer», «hace 5 días» (sin la hora).
String haceCorto(DateTime f, DateTime hoy) {
  final d = DateTime(hoy.year, hoy.month, hoy.day).difference(DateTime(f.year, f.month, f.day)).inDays;
  if (d <= 0) return 'hoy';
  if (d == 1) return 'ayer';
  return 'hace $d días';
}

/// «HOY · MARTES 15», «AYER · LUNES 14», «SÁBADO 12».
String tituloDia(DateTime f, DateTime hoy) {
  final base = '${_diasLargos[f.weekday]} ${f.day}';
  if (mismoDia(f, hoy)) return 'hoy · $base'.toUpperCase();
  if (mismoDia(f, hoy.subtract(const Duration(days: 1)))) return 'ayer · $base'.toUpperCase();
  return (f.year == hoy.year && f.month == hoy.month ? base : '$base ${_mesesC[f.month]}').toUpperCase();
}

String fechaRecibo(DateTime f) =>
    '${f.day} ${_mesesC[f.month]} ${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}';

// ── Cliente ───────────────────────────────────────────────────

bool esConsumidorFinal(String n) {
  final t = n.trim().toLowerCase();
  return t.isEmpty || t.startsWith('consumidor');
}

String nombreCliente(String n) => esConsumidorFinal(n) ? 'Consumidor final' : n.trim();

String iniciales(String n) {
  if (esConsumidorFinal(n)) return 'CF';
  final p = n.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  return (p.first[0] + (p.length > 1 ? p[1][0] : '')).toUpperCase();
}

/// Primer nombre: «Ana Gómez» → «Ana»; consumidor final → «El cliente».
String primerNombre(String n) => esConsumidorFinal(n) ? 'El cliente' : n.trim().split(RegExp(r'\s+')).first;

class AvatarDev extends StatelessWidget {
  final String nombre;
  final double tam;
  const AvatarDev(this.nombre, {super.key, this.tam = 22});

  @override
  Widget build(BuildContext context) {
    final cf = esConsumidorFinal(nombre);
    final color = cf ? const Color(0xFF94A3B8) : DV.avatares[nombre.trim().hashCode.abs() % DV.avatares.length];
    return Container(
      width: tam,
      height: tam,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(iniciales(nombre), style: fT(tam * .36, FontWeight.w800, Colors.white)),
    );
  }
}

// ── Recibo de papel ───────────────────────────────────────────

/// Borde de abajo en zigzag (como un recibo cortado).
class BordeRecibo extends StatelessWidget {
  final Color color;
  final Color borde;
  const BordeRecibo({super.key, this.color = DV.papel, this.borde = DV.papelBorde});

  @override
  Widget build(BuildContext context) => SizedBox(height: 7, child: CustomPaint(painter: _Zigzag(color, borde)));
}

class _Zigzag extends CustomPainter {
  final Color color, borde;
  _Zigzag(this.color, this.borde);
  @override
  void paint(Canvas c, Size s) {
    const paso = 10.0;
    final p = Path()..moveTo(0, 0);
    var x = 0.0;
    while (x < s.width) {
      p.lineTo(math.min(x + paso / 2, s.width), s.height);
      p.lineTo(math.min(x + paso, s.width), 0);
      x += paso;
    }
    p.close();
    c.drawPath(p, Paint()..color = color);
    final l = Path()..moveTo(0, 0);
    x = 0;
    while (x < s.width) {
      l.lineTo(math.min(x + paso / 2, s.width), s.height);
      l.lineTo(math.min(x + paso, s.width), 0);
      x += paso;
    }
    c.drawPath(l, Paint()
      ..color = borde
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(covariant _Zigzag o) => o.color != color;
}

// ── La balanza ────────────────────────────────────────────────

/// Dos platos: a la izquierda lo que trae, a la derecha lo que se lleva.
/// Baja el lado que pesa más (inclinación máxima ~11°).
class Balanza extends StatelessWidget {
  final double trae, lleva;
  final String etiquetaTrae;
  const Balanza({super.key, required this.trae, required this.lleva, this.etiquetaTrae = 'TRAE'});

  double get angulo {
    final m = math.max(trae, lleva);
    if (m <= 0) return 0;
    return ((lleva - trae) / m).clamp(-1.0, 1.0) * .2;
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: angulo),
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutBack,
        builder: (_, a, _) => LayoutBuilder(builder: (_, c) {
          final w = c.maxWidth;
          const h = 150.0;
          final cx = w / 2;
          const top = 26.0;
          final brazo = w * .36;
          final izq = Offset(cx - brazo * math.cos(a), top - brazo * math.sin(a));
          final der = Offset(cx + brazo * math.cos(a), top + brazo * math.sin(a));
          const cuerda = 50.0;
          Widget etiqueta(Offset o, String t, double v, Color col) => Positioned(
                left: o.dx - 60,
                width: 120,
                top: o.dy + cuerda + 20,
                child: Column(children: [
                  Text(t, style: fT(10.5, FontWeight.w800, col, espacio: .5)),
                  Text(pesosT(v), style: fT(15, FontWeight.w800, TPc.tinta)),
                ]),
              );
          return SizedBox(
            height: h,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: CustomPaint(painter: _BalanzaPainter(a, brazo, top, cuerda))),
              etiqueta(izq, etiquetaTrae, trae, DV.trae),
              etiqueta(der, 'SE LLEVA', lleva, DV.lleva),
            ]),
          );
        }),
      );
}

class _BalanzaPainter extends CustomPainter {
  final double a, brazo, top, cuerda;
  _BalanzaPainter(this.a, this.brazo, this.top, this.cuerda);

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2;
    final poste = Paint()..color = const Color(0xFF94A3B8);
    // Poste y base.
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(cx - 3, top, 6, s.height - top - 8), const Radius.circular(3)), poste);
    final base = Path()
      ..moveTo(cx - 36, s.height)
      ..lineTo(cx + 36, s.height)
      ..lineTo(cx + 24, s.height - 9)
      ..lineTo(cx - 24, s.height - 9)
      ..close();
    c.drawPath(base, Paint()..color = const Color(0xFFCBD5E1));
    // Brazo.
    final izq = Offset(cx - brazo * math.cos(a), top - brazo * math.sin(a));
    final der = Offset(cx + brazo * math.cos(a), top + brazo * math.sin(a));
    c.drawLine(izq, der, Paint()
      ..color = const Color(0xFF475569)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round);
    // Platos.
    void plato(Offset o, Color col) {
      final hilo = Paint()
        ..color = const Color(0xFF94A3B8)
        ..strokeWidth = 1.3;
      final fondo = Offset(o.dx, o.dy + cuerda);
      c.drawLine(o, fondo.translate(-34, 0), hilo);
      c.drawLine(o, fondo.translate(34, 0), hilo);
      final r = Rect.fromCenter(center: fondo.translate(0, 2), width: 80, height: 26);
      c.drawArc(r, 0, math.pi, true, Paint()..color = col.withValues(alpha: .14));
      c.drawArc(r, 0, math.pi, false, Paint()
        ..color = col
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4);
      c.drawLine(fondo.translate(-40, 2), fondo.translate(40, 2), Paint()
        ..color = col
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round);
    }

    plato(izq, DV.trae);
    plato(der, DV.llevaVivo);
    c.drawCircle(Offset(cx, top), 7, Paint()..color = TPc.ambarVivo);
    c.drawCircle(Offset(cx, top), 7, Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant _BalanzaPainter o) => o.a != a || o.brazo != brazo;
}

// ── Cuentas del día ───────────────────────────────────────────

/// Plata que salió (reembolsos y vueltas de cambios), que entró (diferencias
/// cobradas) y lo que quedó en bonos. No cuenta las canceladas.
class PlataDevs {
  final double salio, entro, bonos;
  final int cambios, devoluciones, averias;
  const PlataDevs({this.salio = 0, this.entro = 0, this.bonos = 0, this.cambios = 0, this.devoluciones = 0, this.averias = 0});
}

PlataDevs plataDevs(Iterable<DevolucionModel> l) {
  double salio = 0, entro = 0, bonos = 0;
  var cam = 0, dev = 0, av = 0;
  for (final d in l) {
    if (d.estado == 'cancelada') continue;
    d.tipo == 'cambio' ? cam++ : dev++;
    bonos += d.aBono;
    for (final x in d.detalles) {
      if (x.aAverias) av++;
    }
    if (d.tipo == 'cambio') {
      final t = (d.tipoDiferencia ?? '').toLowerCase();
      if (t == 'cobrar') entro += d.diferencia ?? 0;
      if (t == 'devolver') salio += d.diferencia ?? 0;
    } else {
      salio += d.reembolsado;
    }
  }
  return PlataDevs(salio: salio, entro: entro, bonos: bonos, cambios: cam, devoluciones: dev, averias: av);
}

/// «Laura Gustin», o «Consumidor final».
String quienDev(DevolucionModel d) => nombreCliente(d.clienteNombre);

/// Lo de la derecha en una fila: «+ $4.000», «− $59.900», «bono $95.000» o «exacto».
(String, Color) montoFila(DevolucionModel d) {
  if (d.estado == 'cancelada') return ('cancelada', TPc.tintaTenue);
  final m = montoDev(d);
  return switch (m.sentido) {
    Sentido.entra => ('+ ${pesosT(d.diferencia ?? 0)}', TPc.verde),
    Sentido.sale => ('− ${pesosT(d.tipo == 'cambio' ? (d.diferencia ?? 0) : d.reembolsado)}', TPc.rojo),
    Sentido.bono => ('bono ${pesosT(d.aBono > 0 ? d.aBono : (d.diferencia ?? 0))}', TPc.verde),
    Sentido.deuda => ('a su deuda ${pesosT(d.abonadoCredito)}', TPc.ambar),
    Sentido.nada => ('exacto', TPc.tinta),
  };
}
