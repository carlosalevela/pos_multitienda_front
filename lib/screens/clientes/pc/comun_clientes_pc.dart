import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/cliente.dart';

/// Colores y piezas que comparten la lista, la ventana de cliente nuevo y la
/// ficha del cliente en el computador.
class CPc {
  CPc._();
  static const fondo = Color(0xFFECFDF5);
  static const borde = Color(0xFFD1FAE5);
  static const bordeFuerte = Color(0xFFA7F3D0);
  static const suave = Color(0xFFF8FDFB);
  static const verde = Color(0xFF047857);
  static const verdeVivo = Color(0xFF10B981);
  static const tinta = Color(0xFF0F1A14);
  static const tintaSuave = Color(0xFF3F5249);
  static const tintaTenue = Color(0xFF6B7A73);
  static const ambar = Color(0xFFB45309);
  static const ambarOscuro = Color(0xFF92400E);
  static const ambarFondo = Color(0xFFFFFBEB);
  static const ambarBorde = Color(0xFFFDE68A);
  static const morado = Color(0xFF7C3AED);
  static const rojo = Color(0xFFBE123C);
}

TextStyle fPc(double t, FontWeight w, Color c, {double? alto, double? espacio, TextDecoration? deco}) =>
    GoogleFonts.inter(fontSize: t, fontWeight: w, color: c, height: alto, letterSpacing: espacio, decoration: deco);

const _paleta = [
  Color(0xFF8B5CF6), Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFF10B981),
  Color(0xFF3B82F6), Color(0xFF14B8A6), Color(0xFFF43F5E), Color(0xFF6366F1),
  Color(0xFF0EA5E9), Color(0xFFD946EF), Color(0xFF84CC16), Color(0xFFF97316),
  Color(0xFF06B6D4),
];

/// El color de cada cliente sale de su nombre: siempre el mismo.
Color colorDeNombre(String nombre) {
  final t = nombre.trim().toLowerCase();
  if (t.isEmpty) return _paleta[3];
  var h = 0;
  for (final u in t.codeUnits) {
    h = (h * 31 + u) & 0x7fffffff;
  }
  return _paleta[h % _paleta.length];
}

Color colorCliente(Cliente c) => colorDeNombre(c.nombreCompleto);

/// «Laura Gustin» → «LG»; «Laura» → «LA».
String inicialesDe(String nombre, [String apellido = '']) {
  final partes = '$nombre $apellido'.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return '?';
  if (partes.length == 1) {
    final p = partes.first;
    return (p.length >= 2 ? p.substring(0, 2) : p).toUpperCase();
  }
  final segundo = apellido.trim().isNotEmpty ? apellido.trim() : partes[1];
  return '${partes.first[0]}${segundo[0]}'.toUpperCase();
}

/// Círculo de color con las iniciales.
class AvatarCliente extends StatelessWidget {
  final String iniciales;
  final Color color;
  final double tam;
  final bool aro;
  const AvatarCliente({super.key, required this.iniciales, required this.color, this.tam = 42, this.aro = false});

  @override
  Widget build(BuildContext context) => Container(
        width: tam,
        height: tam,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: aro ? Border.all(color: Colors.white, width: tam * .055) : null,
          boxShadow: [BoxShadow(color: color.withValues(alpha: .33), blurRadius: tam * .2, offset: Offset(0, tam * .07))],
        ),
        child: Text(iniciales, style: fPc(tam * .33, FontWeight.w800, Colors.white)),
      );
}

/// Botón verde fuerte (degradado), como «Nuevo cliente» o «Venderle».
class BotonVerdePc extends StatelessWidget {
  final String texto;
  final IconData icono;
  final VoidCallback? onTap;
  final double alto;
  const BotonVerdePc({super.key, required this.texto, required this.icono, this.onTap, this.alto = 44});

  @override
  Widget build(BuildContext context) {
    final activo = onTap != null;
    return Opacity(
      opacity: activo ? 1 : .5,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          height: alto,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [CPc.verde, CPc.verdeVivo]),
            borderRadius: BorderRadius.circular(13),
            boxShadow: const [BoxShadow(color: Color(0x40047857), blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icono, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Text(texto, style: fPc(14.5, FontWeight.w800, Colors.white)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tarjeta blanca de borde suave.
BoxDecoration tarjetaPc({Color color = Colors.white, Color borde = CPc.borde, double radio = 18}) => BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radio),
      border: Border.all(color: borde),
      boxShadow: const [BoxShadow(color: Color(0x0A064E3B), blurRadius: 6, offset: Offset(0, 2))],
    );

const mesesPc = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
    'septiembre', 'octubre', 'noviembre', 'diciembre'];
const mesesCortosPc = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const diasPc = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

/// «2 dic» (y el año si no es este).
String fechaCortaPc(DateTime f, DateTime hoy) =>
    '${f.day} ${mesesCortosPc[f.month - 1]}${f.year == hoy.year ? '' : ' ${f.year}'}';

DateTime soloDia(DateTime f) => DateTime(f.year, f.month, f.day);

/// Cómo se dice el método de pago.
String nombreMetodo(String m) => switch (m) {
      'efectivo' => 'efectivo',
      'tarjeta' => 'tarjeta',
      'transferencia' => 'transferencia',
      'mixto' => 'varias formas',
      'credito' => 'fiado',
      'bono' => 'bono',
      'bono_efectivo' => 'bono y efectivo',
      'bono_tarjeta' => 'bono y tarjeta',
      'bono_transferencia' => 'bono y transferencia',
      '' => 'sin dato',
      _ => m.replaceAll('_', ' '),
    };
