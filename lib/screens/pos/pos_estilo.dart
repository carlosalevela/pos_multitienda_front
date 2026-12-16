// lib/screens/pos/pos_estilo.dart
//
// Colores y letras del POS del cajero (Vender → Cobrar → Venta lista).

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../clientes/widgets/cliente_contacto.dart' show pesosCO;

class PosC {
  PosC._();
  static const verde       = Color(0xFF10B981);
  static const verdeOscuro = Color(0xFF065F46);
  static const verdeSuave  = Color(0xFFF0FDF4);
  static const verdeBorde  = Color(0xFFA7F3D0);
  static const fondo       = Color(0xFFECFDF5);
  static const tarjeta     = Colors.white;
  static const sup1        = Color(0xFFF0FDF8);
  static const sup2        = Color(0xFFD1FAE5);
  static const sup3        = Color(0xFFD1FAE5);
  static const borde       = Color(0xFFA7F3D0);
  static const texto       = Color(0xFF0F1A14);
  static const textoSub    = Color(0xFF3F5249);
  static const textoSuave  = Color(0xFF6B7A73);
  static const error       = Color(0xFFBA1A1A);
  static const errorFondo  = Color(0xFFFFDAD6);
  static const errorTinta  = Color(0xFF93000A);
  static const ambar       = Color(0xFFF59E0B);
  static const ambarTinta  = Color(0xFF92400E);
}

/// Letra Inter con los tamaños del POS.
TextStyle posT(double size,
        {FontWeight w = FontWeight.w500, Color c = PosC.texto, double? alto,
        TextDecoration? deco, double? espaciado}) =>
    GoogleFonts.inter(
        fontSize: size, fontWeight: w, color: c, height: alto,
        decoration: deco, letterSpacing: espaciado);

String pesos(num v) => pesosCO(v);

/// Botón de un toque (sin efecto de onda), con cursor de mano en el computador.
class PosToque extends StatelessWidget {
  final VoidCallback? onTap;
  final Widget child;
  final String? etiqueta;
  const PosToque({super.key, required this.onTap, required this.child, this.etiqueta});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: etiqueta,
        child: MouseRegion(
          cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: child),
        ),
      );
}
