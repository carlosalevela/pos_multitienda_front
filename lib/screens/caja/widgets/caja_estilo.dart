import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../models/sesion_historial.dart';
import '../../admin_inicio/dock_escritorio.dart' show IconoModulo;

/// Colores de la caja del cajero (computador).
class CJ {
  static const fondo      = Color(0xFFECFDF5);
  static const oscuro     = Color(0xFF064E3B);
  static const verde      = Color(0xFF047857);
  static const verde2     = Color(0xFF047857);
  static const menta      = Color(0xFF6EE7B7);
  static const mentaClara = Color(0xFFA7F3D0);
  static const mentaTexto = Color(0xFFD1FAE5);
  static const verdeFondo = Color(0xFFECFDF5);
  static const blanco     = Color(0xFFFFFFFF);
  static const cabecera   = Color(0xFFFFFFFF);
  static const borde      = Color(0xFFD1FAE5);
  static const borde2     = Color(0xFFA7F3D0);
  static const linea      = Color(0xFFF0FDF8);
  static const tinta      = Color(0xFF0F1A14);
  static const tinta2     = Color(0xFF3F5249);
  static const gris       = Color(0xFF4F5F57);
  static const gris2      = Color(0xFF6B7A73);
  static const ambar      = Color(0xFF92400E);
  static const ambar2     = Color(0xFFB45309);
  static const ambarFondo = Color(0xFFFEF3C7);
  static const ambarBorde = Color(0xFFFCD34D);
  static const ambarClaro = Color(0xFFFFFBEB);
  static const azul       = Color(0xFF075985);
  static const azulFondo  = Color(0xFFE0F2FE);
  static const tarjeta    = Color(0xFF1D4ED8);
  static const tarjetaF   = Color(0xFFDBEAFE);
  static const transf     = Color(0xFF6D28D9);
  static const transfF    = Color(0xFFEDE9FE);
  static const rojo       = Color(0xFF991B1B);
  static const rojoFondo  = Color(0xFFFEE2E2);
}

TextStyle ct(double size, {FontWeight w = FontWeight.w400, Color color = CJ.tinta,
        double? h, double? ls}) =>
    GoogleFonts.inter(fontSize: size, fontWeight: w, color: color, height: h, letterSpacing: ls);

final _miles = NumberFormat('#,##0', 'es_CO');

/// $1.246.500 (con puntos de miles, como se escribe aquí).
String plata(double v) => '${v < 0 ? '−' : ''}\$${_miles.format(v.abs().round())}';

/// Lee lo que el cajero escribió: «1.246.500», «1246500» o «$ 1.246.500».
/// Los puntos y comas son de miles (la plata aquí no lleva centavos).
/// Antes «200.000» se leía como 200 y «1.246.500» se cortaba a 1,246.
double? leerMonto(String texto) {
  final digitos = texto.replaceAll(RegExp(r'[^0-9]'), '');
  if (digitos.isEmpty) return null;
  return double.tryParse(digitos);
}

/// Deja escribir solo números y les pone los puntos de miles mientras se
/// escribe: 1246500 → 1.246.500.
class MontoFormatter extends TextInputFormatter {
  const MontoFormatter();

  static String formatear(String digitos) {
    final d = digitos.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (d.isEmpty) return '';
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && (d.length - i) % 3 == 0) b.write('.');
      b.write(d[i]);
    }
    return b.toString();
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digitos = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitos.length > 12) digitos = digitos.substring(0, 12);
    // Cuántos dígitos había antes del cursor, para dejarlo en el mismo sitio.
    final cursor = newValue.selection.end.clamp(0, newValue.text.length);
    final antes = newValue.text.substring(0, cursor).replaceAll(RegExp(r'[^0-9]'), '').length;
    final texto = formatear(digitos);
    var pos = 0, vistos = 0;
    final quitados = digitos.length - digitos.replaceFirst(RegExp(r'^0+(?=\d)'), '').length;
    final objetivo = (antes - quitados).clamp(0, texto.length);
    while (pos < texto.length && vistos < objetivo) {
      if (texto[pos] != '.') vistos++;
      pos++;
    }
    return TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: pos));
  }
}

/// Cómo terminó un cierre: Cuadró / Faltó / Sobró, con sus colores.
(String, Color, Color) estadoCierre(double diferencia) {
  if (diferencia.abs() < 1) return ('Cuadró', CJ.verdeFondo, CJ.verde);
  if (diferencia < 0) return ('Faltó ${plata(-diferencia)}', CJ.ambarFondo, CJ.ambar);
  return ('Sobró ${plata(diferencia)}', CJ.azulFondo, CJ.azul);
}

const _mesesCortos = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _mesesLargos = ['', 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const _diasCortos = ['', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
const _diasLargos = ['', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

/// 8:02 a. m.
String horaCorta(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// sábado 12 de diciembre
String fechaLarga(DateTime d) => '${_diasLargos[d.weekday]} ${d.day} de ${_mesesLargos[d.month]}';

/// «Ayer · 8:05 p. m.», «Hoy · …» o «Mié 9 dic · 8:12 p. m.»
String cuandoCerro(DateTime d, {DateTime? ahora}) {
  final hoy = ahora ?? DateTime.now();
  final dia = DateTime(d.year, d.month, d.day);
  final dias = DateTime(hoy.year, hoy.month, hoy.day).difference(dia).inDays;
  final cuando = dias == 0 ? 'Hoy' : dias == 1 ? 'Ayer'
      : '${_diasCortos[d.weekday]} ${d.day} ${_mesesCortos[d.month]}';
  return '$cuando · ${horaCorta(d)}';
}

/// 3 h 20 min · 2 días
String duracion(Duration d) {
  if (d.inHours >= 24) return '${d.inDays} día${d.inDays == 1 ? '' : 's'}';
  final h = d.inHours, m = d.inMinutes % 60;
  return h > 0 ? '$h h $m min' : '$m min';
}

/// «8:02 a. m.» si fue hoy; «12 dic · 8:02 a. m.» si fue otro día.
String desdeCuando(DateTime d, {DateTime? ahora}) {
  final hoy = ahora ?? DateTime.now();
  if (d.year == hoy.year && d.month == hoy.month && d.day == hoy.day) return horaCorta(d);
  return 'el ${d.day} ${_mesesCortos[d.month]} · ${horaCorta(d)}';
}

String saludo(DateTime d) => d.hour < 12 ? 'Buenos días' : d.hour < 19 ? 'Buenas tardes' : 'Buenas noches';

DateTime? fechaDe(String s) {
  if (s.isEmpty) return null;
  try {
    return DateTime.parse(s).toLocal();
  } catch (_) {
    return null;
  }
}

/// Primer nombre: «Ana María Pérez» → «Ana».
String primerNombre(String n) => n.trim().split(RegExp(r'\s+')).first;

// ── Piezas visuales ──────────────────────────────────────────

/// Cuadrito de color con un ícono.
class IconoTile extends StatelessWidget {
  final IconData icono;
  final Color fondo, color;
  final double lado;
  const IconoTile(this.icono, {super.key, required this.fondo, required this.color, this.lado = 30});

  @override
  Widget build(BuildContext context) => Container(
        width: lado, height: lado,
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(lado * .3)),
        child: Icon(icono, size: lado * .55, color: color),
      );
}

/// Tarjeta blanca con encabezado (ícono, título y algo a la derecha).
class SeccionCaja extends StatelessWidget {
  final IconoTile? icono;
  final String titulo;
  final String? subtitulo;
  final Widget? derecha;
  final Widget child;
  final Widget? pie;
  const SeccionCaja({super.key, this.icono, required this.titulo, this.subtitulo,
      this.derecha, required this.child, this.pie});

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: CJ.blanco,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: CJ.borde),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
            decoration: const BoxDecoration(
              color: CJ.cabecera,
              border: Border(bottom: BorderSide(color: CJ.linea)),
            ),
            child: Row(children: [
              if (icono != null) ...[icono!, const SizedBox(width: 10)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: ct(15, w: FontWeight.w800)),
                  if (subtitulo != null) Text(subtitulo!, style: ct(12.5, color: CJ.gris)),
                ]),
              ),
              if (derecha != null) derecha!,
            ]),
          ),
          child,
          if (pie != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              decoration: const BoxDecoration(
                color: CJ.cabecera,
                border: Border(top: BorderSide(color: CJ.linea)),
              ),
              child: pie,
            ),
        ]),
      );
}

/// Etiqueta de color (estado de un cierre, categoría de gasto…).
class ChipCaja extends StatelessWidget {
  final String texto;
  final Color fondo, color;
  const ChipCaja(this.texto, {super.key, required this.fondo, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(8)),
        child: Text(texto, style: ct(12, w: FontWeight.w700, color: color)),
      );
}

/// Botón blanco con borde (Abrir cajón, Probar, Volver a contar…).
class BotonBorde extends StatelessWidget {
  final String texto;
  final IconData? icono;
  final VoidCallback? onTap;
  final double alto;
  final Color color, borde, fondo;
  const BotonBorde(this.texto, {super.key, this.icono, this.onTap, this.alto = 40,
      this.color = CJ.tinta, this.borde = CJ.borde2, this.fondo = CJ.blanco});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: alto,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            backgroundColor: fondo,
            foregroundColor: color,
            side: BorderSide(color: borde),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          // Si no cabe, se achica un poco en vez de salirse del botón.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icono != null) ...[Icon(icono, size: 17, color: color == CJ.tinta ? CJ.gris : color), const SizedBox(width: 8)],
              Text(texto, style: ct(13.5, w: FontWeight.w700, color: color)),
            ]),
          ),
        ),
      );
}

/// Botón principal verde menta sobre la barra oscura de abajo.
class BotonMenta extends StatelessWidget {
  final String texto;
  final IconData? icono;
  final bool iconoDespues;
  final VoidCallback? onTap;
  final bool cargando;
  const BotonMenta(this.texto, {super.key, this.icono, this.iconoDespues = false, this.onTap,
      this.cargando = false});

  @override
  Widget build(BuildContext context) {
    final ic = icono == null ? null : Icon(icono, size: 18, color: CJ.oscuro);
    return SizedBox(
      height: 46,
      child: ElevatedButton(
        onPressed: cargando ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: CJ.menta,
          foregroundColor: CJ.oscuro,
          disabledBackgroundColor: CJ.menta.withValues(alpha: .45),
          disabledForegroundColor: CJ.oscuro.withValues(alpha: .6),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: cargando
            ? const SizedBox(width: 20, height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2, color: CJ.oscuro))
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (ic != null && !iconoDespues) ...[ic, const SizedBox(width: 8)],
                Text(texto, style: ct(15, w: FontWeight.w800, color: CJ.oscuro)),
                if (ic != null && iconoDespues) ...[const SizedBox(width: 8), ic],
              ]),
      ),
    );
  }
}

/// Barra verde oscura de abajo, con un texto y los botones.
class BarraAbajo extends StatelessWidget {
  final List<Widget> children;
  const BarraAbajo({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Container(
        color: CJ.oscuro,
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 13),
        child: Row(children: children),
      );
}

/// Pasos 1 Contar · 2 Revisar · 3 Listo.
class PasosCierre extends StatelessWidget {
  final int paso;
  const PasosCierre({super.key, required this.paso});

  @override
  Widget build(BuildContext context) {
    Widget item(int n, String t) {
      final hecho = n < paso, activo = n == paso;
      final circulo = Container(
        width: 22, height: 22,
        decoration: BoxDecoration(
          color: activo ? CJ.menta : hecho ? CJ.verde : CJ.blanco,
          shape: BoxShape.circle,
          border: activo || hecho ? null : Border.all(color: const Color(0xFFC9D5D0)),
        ),
        alignment: Alignment.center,
        child: hecho
            ? const Icon(Icons.check_rounded, size: 14, color: CJ.blanco)
            : Text('$n', style: ct(12, w: FontWeight.w700, color: activo ? CJ.oscuro : CJ.gris)),
      );
      return Container(
        padding: activo ? const EdgeInsets.fromLTRB(6, 6, 14, 6) : const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: activo ? BoxDecoration(color: CJ.oscuro, borderRadius: BorderRadius.circular(20)) : null,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          circulo, const SizedBox(width: 8),
          Text(t, style: ct(13, w: FontWeight.w700,
              color: activo ? CJ.blanco : hecho ? CJ.verde : CJ.gris)),
        ]),
      );
    }

    Widget raya(bool hecha) => Container(width: 24, height: 2, color: hecha ? CJ.verde : const Color(0xFFC9D5D0));
    return Row(mainAxisSize: MainAxisSize.min, children: [
      item(1, 'Contar'), raya(paso > 1), item(2, 'Revisar'), raya(paso > 2), item(3, 'Listo'),
    ]);
  }
}

/// Lista corta de los últimos cierres con su estado (Cuadró / Faltó / Sobró).
class ListaCierres extends StatelessWidget {
  final List<SesionHistorial> cierres;
  final bool cargando;
  final void Function(SesionHistorial)? onTap;
  const ListaCierres({super.key, required this.cierres, this.cargando = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    if (cargando && cierres.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: SizedBox(width: 22, height: 22,
            child: CircularProgressIndicator(strokeWidth: 2, color: CJ.verde))),
      );
    }
    if (cierres.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text('Todavía no tienes cierres. Aquí vas a ver si cuadraron.',
            style: ct(13, color: CJ.gris)),
      );
    }
    return Column(children: [
      for (var i = 0; i < cierres.length; i++)
        InkWell(
          onTap: onTap == null ? null : () => onTap!(cierres[i]),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              border: i == 0 ? null : const Border(top: BorderSide(color: CJ.linea)),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_cuando(cierres[i]), style: ct(13.5, w: FontWeight.w600)),
                  Text('Vendido ${plata(cierres[i].ventasTotal)}', style: ct(12, color: CJ.gris)),
                ]),
              ),
              Builder(builder: (_) {
                final (t, f, c) = estadoCierre(cierres[i].diferencia);
                return ChipCaja(t, fondo: f, color: c);
              }),
            ]),
          ),
        ),
    ]);
  }

  static String _cuando(SesionHistorial s) {
    final d = fechaDe(s.fechaCierre) ?? fechaDe(s.fechaApertura);
    return d == null ? 'Cierre #${s.id}' : cuandoCerro(d);
  }
}

// ── Piezas del rediseño (menta claro, con la barra de módulos) ──

/// Tarjeta blanca con borde menta, como las del Inicio.
class TarjetaCaja extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const TarjetaCaja({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 18)});

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: CJ.blanco,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: CJ.borde),
        ),
        child: child,
      );
}

/// Encabezado de la caja: ícono, título, estado y botones.
class CabeceraCaja extends StatelessWidget {
  final String titulo;
  final String? estado;           // «Abierta» / «Cerrada»
  final bool abierta;
  final String subtitulo;
  final List<Widget> botones;
  const CabeceraCaja({super.key, required this.titulo, this.estado, this.abierta = false,
      required this.subtitulo, this.botones = const []});

  @override
  Widget build(BuildContext context) {
    final color = abierta ? CJ.verde : CJ.ambar2;
    return Row(children: [
      const IconoModulo(icono: 'caja', fondo: Color(0xFFCCFBF1), tam: 48),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: ct(26, w: FontWeight.w800, color: CJ.oscuro, ls: -.4, h: 1.15)),
          const SizedBox(height: 4),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
            if (estado != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: abierta ? CJ.mentaTexto : CJ.ambarFondo,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(estado!, style: ct(12.5, w: FontWeight.w700, color: color)),
                ]),
              ),
            Text(subtitulo, style: ct(13.5, color: CJ.tinta2)),
          ]),
        ]),
      ),
      for (final b in botones) ...[const SizedBox(width: 12), b],
    ]);
  }
}

/// Botón principal verde oscuro (Cerrar caja).
class BotonOscuro extends StatelessWidget {
  final String texto;
  final IconData icono;
  final VoidCallback? onTap;
  const BotonOscuro(this.texto, {super.key, required this.icono, this.onTap});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          boxShadow: const [BoxShadow(color: Color(0x29064E3B), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: SizedBox(
          height: 46,
          child: ElevatedButton.icon(
            onPressed: onTap,
            icon: Icon(icono, size: 18),
            label: Text(texto, style: ct(15, w: FontWeight.w800, color: CJ.blanco)),
            style: ElevatedButton.styleFrom(
              backgroundColor: CJ.oscuro, foregroundColor: CJ.blanco, elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
        ),
      );
}

/// Botón naranja «Probar» (equipos antes de abrir).
class BotonProbar extends StatelessWidget {
  final String texto;
  final VoidCallback? onTap;
  const BotonProbar({super.key, this.texto = 'Probar', this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFD97706)]),
            borderRadius: BorderRadius.circular(11),
            boxShadow: const [BoxShadow(color: Color(0x4DD97706), blurRadius: 10, offset: Offset(0, 4))],
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(11),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.play_arrow_rounded, size: 17, color: CJ.blanco),
                const SizedBox(width: 4),
                Text(texto, style: ct(13, w: FontWeight.w800, color: CJ.blanco)),
              ]),
            ),
          ),
        ),
      );
}

/// Pastilla verde «✓ Lista».
class ChipLista extends StatelessWidget {
  final String texto;
  const ChipLista({super.key, this.texto = 'Lista'});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: CJ.mentaTexto, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.check_rounded, size: 16, color: CJ.verde),
          const SizedBox(width: 5),
          Text(texto, style: ct(13, w: FontWeight.w800, color: const Color(0xFF065F46))),
        ]),
      );
}
