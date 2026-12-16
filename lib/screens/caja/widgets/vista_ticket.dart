// Dibuja en pantalla un recibo a partir de los MISMOS bytes que se le mandan
// a la impresora térmica (ESC/POS). Así la vista previa del cierre es igual
// a lo que sale en el papel: mismas líneas, negritas, tamaños y columnas.
//
// Entiende lo que usa esc_pos_utils_plus: posición absoluta (ESC $),
// alineación (ESC a), negrita (ESC E), tamaño (GS !) y saltos de línea.
// Lo demás (corte, cajón, tabla de letras) se salta.

import 'package:flutter/material.dart';

class _Tramo {
  final double? x;          // en puntos de la impresora; null = sigue al anterior
  final bool negrita;
  final int ancho, alto;    // multiplicadores de tamaño (1 = normal)
  final int alinear;        // 0 izquierda · 1 centro · 2 derecha
  final StringBuffer texto = StringBuffer();
  _Tramo(this.x, this.negrita, this.ancho, this.alto, this.alinear);
}

class LineaTicket {
  final List<_Tramo> _tramos;
  LineaTicket._(this._tramos);

  /// El texto de la línea (para buscarlo en pruebas o leerlo en voz alta).
  String get texto => _tramos.map((t) => t.texto.toString()).join(' ').trim();
  int get alto => _tramos.fold(1, (m, t) => t.alto > m ? t.alto : m);
}

/// Pasa los bytes ESC/POS a líneas.
List<LineaTicket> leerTicket(List<int> b) {
  final lineas = <LineaTicket>[];
  var tramos = <_Tramo>[];
  var negrita = false, ancho = 1, alto = 1, alinear = 0;
  double? pos;

  void nuevaLinea() {
    lineas.add(LineaTicket._(tramos));
    tramos = <_Tramo>[];
    pos = null;
  }

  int sig(int i) => i < b.length ? b[i] : 0;

  var i = 0;
  while (i < b.length) {
    final c = b[i];
    if (c == 0x1B) {                       // ESC
      final k = sig(i + 1);
      switch (k) {
        case 0x40:                         // @ reiniciar
          negrita = false; ancho = 1; alto = 1; alinear = 0;
          i += 2;
        case 0x61:                         // a alinear ('0','1','2' o 0,1,2)
          final n = sig(i + 2);
          alinear = (n >= 0x30 ? n - 0x30 : n).clamp(0, 2);
          i += 3;
        case 0x45:                         // E negrita
          negrita = sig(i + 2) & 1 == 1;
          i += 3;
        case 0x24:                         // $ posición absoluta
          pos = (sig(i + 2) + sig(i + 3) * 256).toDouble();
          i += 4;
        case 0x21:                         // ! tamaño (modo de impresión)
          final n = sig(i + 2);
          ancho = n & 0x20 != 0 ? 2 : 1;
          alto = n & 0x10 != 0 ? 2 : 1;
          negrita = n & 0x08 != 0;
          i += 3;
        case 0x64:                         // d n: imprimir y avanzar n líneas
          final n = sig(i + 2);
          nuevaLinea();
          for (var j = 1; j < n; j++) {
            nuevaLinea();
          }
          i += 3;
        case 0x70:                         // p: abrir cajón
          i += 5;
        case 0x42:                         // B: pitido
          i += 4;
        case 0x32:                         // 2: interlineado normal
          i += 2;
        default:                           // t, M, -, G, V, {, R, 3, J, e…: un dato
          i += 3;
      }
      continue;
    }
    if (c == 0x1D) {                       // GS
      final k = sig(i + 1);
      switch (k) {
        case 0x21:                         // ! tamaño
          final n = sig(i + 2);
          ancho = (n >> 4) + 1;
          alto = (n & 0x0F) + 1;
          i += 3;
        case 0x56:                         // V corte
          final m = sig(i + 2);
          i += (m == 65 || m == 66) ? 4 : 3;
        case 0x28:                         // ( L / ( k: bloque con largo
          final largo = sig(i + 3) + sig(i + 4) * 256;
          i += 5 + largo;
        case 0x76:                         // v 0: imagen
          final x = sig(i + 4) + sig(i + 5) * 256;
          final y = sig(i + 6) + sig(i + 7) * 256;
          i += 8 + x * y;
        case 0x4C:                         // L margen
        case 0x57:                         // W ancho
          i += 4;
        default:                           // B, H, h, w, f…: un dato
          i += 3;
      }
      continue;
    }
    if (c == 0x1C) {                       // FS . / FS & (kanji)
      i += 2;
      continue;
    }
    if (c == 0x0A) {
      nuevaLinea();
      i++;
      continue;
    }
    if (c < 0x20) {
      i++;
      continue;
    }
    // Letra: sigue en el tramo actual si nada cambió.
    final ultimo = tramos.isEmpty ? null : tramos.last;
    if (pos != null || ultimo == null || ultimo.negrita != negrita ||
        ultimo.ancho != ancho || ultimo.alto != alto) {
      tramos.add(_Tramo(pos, negrita, ancho, alto, alinear));
      pos = null;
    }
    tramos.last.texto.writeCharCode(c);    // Latin-1: el byte es la letra
    i++;
  }
  if (tramos.isNotEmpty) nuevaLinea();
  // Sin las líneas en blanco del final (antes del corte).
  while (lineas.isNotEmpty && lineas.last.texto.isEmpty) {
    lineas.removeLast();
  }
  return lineas;
}

/// El recibo dibujado. [puntos]: ancho del papel en puntos (576 = 80 mm,
/// 384 = 58 mm); 48 o 32 letras por línea.
class VistaTicket extends StatelessWidget {
  final List<int> bytes;
  final double ancho;
  final int puntos;
  const VistaTicket({super.key, required this.bytes, this.ancho = 260, this.puntos = 576});

  @override
  Widget build(BuildContext context) {
    final lineas = leerTicket(bytes);
    final escala = ancho / puntos;
    final alto = lineas.fold<double>(0, (s, l) => s + _altoLinea(l) * escala);
    return Semantics(
      label: lineas.map((l) => l.texto).join('\n'),
      child: CustomPaint(
        size: Size(ancho, alto),
        painter: _PintorTicket(lineas, escala, puntos),
      ),
    );
  }
}

double _altoLinea(LineaTicket l) => 6 + 24.0 * l.alto;

class _PintorTicket extends CustomPainter {
  final List<LineaTicket> lineas;
  final double escala;
  final int puntos;
  _PintorTicket(this.lineas, this.escala, this.puntos);

  static const _tinta = Color(0xFF1A1A1A);

  @override
  void paint(Canvas canvas, Size size) {
    final letra = puntos / (puntos == 384 ? 32 : 48);   // 12 puntos por letra
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    var y = 0.0;
    for (final l in lineas) {
      final altoL = _altoLinea(l) * escala;
      // Una sola pieza al comienzo: la alinea la impresora (ESC a).
      final unaSola = l._tramos.length == 1 && (l._tramos.first.x ?? 0) == 0;
      var x = 0.0;
      for (final t in l._tramos) {
        final txt = t.texto.toString();
        if (txt.isEmpty) continue;
        final anchoT = txt.length * letra * t.ancho;
        if (unaSola && t.alinear == 1) {
          x = (puntos - anchoT) / 2;
        } else if (unaSola && t.alinear == 2) {
          x = puntos - anchoT;
        } else if (t.x != null) {
          x = t.x!;
        }
        if (x < 0) x = 0;
        final tp = TextPainter(
          text: TextSpan(
            text: txt,
            style: TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: const ['Consolas', 'Courier New'],
              fontSize: 20.0 * t.alto * escala,
              fontWeight: t.negrita ? FontWeight.w700 : FontWeight.w400,
              color: _tinta,
              height: 1,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        // Se estira o encoge a lo ancho para que cada letra mida lo mismo
        // que en la impresora, sin importar la letra de la pantalla.
        final objetivo = anchoT * escala;
        final sx = tp.width > 0 ? objetivo / tp.width : 1.0;
        canvas.save();
        canvas.translate(x * escala, y + altoL - tp.height - 3 * escala);
        canvas.scale(sx, 1);
        tp.paint(canvas, Offset.zero);
        canvas.restore();
        x += anchoT;
      }
      y += altoL;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PintorTicket o) => o.lineas != lineas || o.escala != escala;
}
