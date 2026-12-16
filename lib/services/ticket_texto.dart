// lib/services/ticket_texto.dart
//
// La impresora térmica solo entiende letras «latinas» (Latin-1: letras,
// tildes, ñ, ¿¡, $, etc.). Si a un recibo le llega un carácter fuera de eso
// —una raya larga «—», una flecha «→», un signo menos «−», comillas curvas
// o un emoji en el nombre de un producto, un gasto o la nota del cierre—
// el armado del recibo se caía con «Contains invalid characters» y no
// imprimía nada.
//
// Aquí cada texto se pasa a algo que la impresora sí entiende: los signos
// conocidos se cambian por su parecido (— → -, → → ->, “ ” → "), las letras
// con adornos raros pierden el adorno, y lo que no tiene parecido (emojis)
// se quita.

import 'dart:convert';

const _parecidos = <int, String>{
  0x2010: '-', 0x2011: '-', 0x2012: '-', 0x2013: '-', 0x2014: '-', 0x2015: '-',
  0x2212: '-', // signo menos
  0x2018: "'", 0x2019: "'", 0x201A: "'", 0x201B: "'", 0x2032: "'",
  0x201C: '"', 0x201D: '"', 0x201E: '"', 0x201F: '"', 0x2033: '"',
  0x2026: '...',
  0x2022: '*', 0x2023: '*', 0x2043: '-', 0x25CF: '*', 0x25AA: '*',
  0x2192: '->', 0x2190: '<-', 0x2194: '<->', 0x21D2: '=>', 0x2794: '->', 0x279C: '->',
  0x2264: '<=', 0x2265: '>=', 0x2260: '!=', 0x2248: '~',
  0x2713: 'v', 0x2714: 'v', 0x2705: 'v', 0x2717: 'x', 0x2718: 'x', 0x274C: 'x',
  0x20AC: 'EUR', 0x2116: 'No.', 0x2122: 'TM',
  0x2009: ' ', 0x200A: ' ', 0x2002: ' ', 0x2003: ' ', 0x202F: ' ', 0x2007: ' ', 0x2008: ' ',
  0x200B: '', 0x200C: '', 0x200D: '', 0x2060: '', 0xFEFF: '', 0xFE0F: '', 0xFE0E: '',
  0x0152: 'OE', 0x0153: 'oe', 0x0160: 'S', 0x0161: 's', 0x017D: 'Z', 0x017E: 'z',
  0x0178: 'Y', 0x0141: 'L', 0x0142: 'l', 0x0131: 'i',
};

/// El texto con solo caracteres que la impresora entiende.
String textoParaTicket(String s) {
  // Atajo: casi siempre ya está bien.
  if (s.runes.every((r) => r <= 0xFF)) return s;
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r <= 0xFF) {
      b.writeCharCode(r);
      continue;
    }
    final p = _parecidos[r];
    if (p != null) {
      b.write(p);
      continue;
    }
    // Letras con adornos fuera de Latin-1 (ā, ě, ș…): sin el adorno.
    final base = _sinAdorno(r);
    if (base != null) b.write(base);
    // Lo demás (emojis, símbolos) se quita.
  }
  return b.toString();
}

String? _sinAdorno(int r) {
  // Latin Extended-A (0100–017F): pares mayúscula/minúscula de letras base.
  const extA = 'AaAaAaCcCcCcCcDdDdEeEeEeEeEeGgGgGgGgHhHhIiIiIiIiIiIiJjKkkLlLlLlLlLlNnNnNnnNnOoOoOoOoRrRrRrSsSsSsSsTtTtTtUuUuUuUuUuUuWwYyYZzZzZzs';
  if (r >= 0x100 && r <= 0x17F) {
    return extA[r - 0x100];
  }
  return null;
}

/// Codificador para el `Generator` de esc_pos_utils: limpia y pasa a Latin-1.
class _CodificadorTicket extends Converter<String, List<int>> {
  const _CodificadorTicket();
  @override
  List<int> convert(String input) => latin1.encode(textoParaTicket(input));
}

class _CodecTicket extends Encoding {
  const _CodecTicket();
  @override
  Converter<String, List<int>> get encoder => const _CodificadorTicket();
  @override
  Converter<List<int>, String> get decoder => latin1.decoder;
  @override
  String get name => 'iso-8859-1';
}

/// Úsalo así: `Generator(paperSize, profile, codec: codecTicket)`.
const Encoding codecTicket = _CodecTicket();
