import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pos_multitienda_app/services/etiqueta_service.dart';

const _dir = String.fromEnvironment('SHOT_DIR');

Map<String, dynamic> _prod(String nombre, String codigo, num precio) =>
    {'nombre': nombre, 'codigo_barras': codigo, 'precio_venta': precio};

void main() {
  final p = PlantillaEtiqueta.defaults();
  final items = [
    LoteItem(producto: _prod('Collar perla corazón', '10000012', 44900)),
    LoteItem(producto: _prod('Arete argolla dorada', '10000013', 24900)),
    LoteItem(producto: _prod('Pulsera tejida azul', '10000014', 19900), cantidad: 2),
  ];

  test('la plantilla nueva sale centrada y una vieja sin estilo también', () {
    expect(p.estilo, 'centrado');
    final vieja = PlantillaEtiqueta.fromJson({'anchoMm': 32, 'altoMm': 15});
    expect(vieja.estilo, 'centrado');
    final libre = PlantillaEtiqueta.fromJson(p.copyWith(estilo: 'libre').toJson());
    expect(libre.estilo, 'libre');
  });

  test('el rollo de 3 deja el espacio entre etiquetas', () {
    expect(EtiquetaService.anchoRolloMm(p, cols: 3, separacionMm: 2, margenMm: 0.8),
        closeTo(101.6, 0.001));
    expect(EtiquetaService.anchoRolloMm(p), 32);
  });

  test('las barras miden un número entero de puntos y caben', () {
    final w = EtiquetaService.anchoBarrasMm(pw.Barcode.code128(), '10000012', 29 * 0.92);
    expect(w, lessThanOrEqualTo(29 * 0.92));
    expect(w, greaterThan(12));
    final puntos = w * 203 / 25.4;
    expect((puntos - puntos.round()).abs(), lessThan(0.001));
  });

  test('una página por fila del rollo, del ancho del rollo', () async {
    final bytes = await EtiquetaService().generarPdfRolloFilas(p, items,
        cols: 3, separacionMm: 2, margenMm: 0.8, marco: true);
    final txt = String.fromCharCodes(bytes);
    // 4 etiquetas en filas de 3 → 2 páginas.
    expect(RegExp(r'/Type\s*/Page\b').allMatches(txt).length, 2);
    final caja = RegExp(r'/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)').firstMatch(txt)!;
    expect(double.parse(caja[1]!) / PdfPageFormat.mm, closeTo(101.6, 0.01));
    expect(double.parse(caja[2]!) / PdfPageFormat.mm, closeTo(15, 0.01));
    if (_dir.isNotEmpty) {
      File('$_dir/rollo_3.pdf').writeAsBytesSync(bytes);
      final una = await EtiquetaService().generarPdfRolloFilas(p, items.take(1).toList());
      File('$_dir/etiqueta_1.pdf').writeAsBytesSync(una);
    }
  });
}
