// lib/screens/etiquetas/imprimir_rollo.dart
//
// Imprime una lista de etiquetas (varias mercancías, cada una con su
// cantidad) con lo que quedó guardado en la pantalla de Etiquetas: el diseño,
// la impresora, el protocolo y el rollo (por fila, espacio y borde).

import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/etiqueta_service.dart';
import '../../services/raw_label_printer.dart';

/// Cómo está armado el rollo, según lo último guardado al imprimir.
class RolloGuardado {
  final int    cols;
  final double separacionMm;
  final double margenMm;
  final String? impresora;
  final String protocolo;
  final bool   negrita;
  const RolloGuardado({
    required this.cols, required this.separacionMm, required this.margenMm,
    required this.impresora, required this.protocolo, required this.negrita,
  });

  static Future<RolloGuardado> cargar() async {
    final p = await SharedPreferences.getInstance();
    return RolloGuardado(
      cols:         p.getInt('etiqueta_driver_cols_v1') ?? 1,
      separacionMm: p.getDouble('etiqueta_rollo_sep_v1') ?? 2.0,
      margenMm:     p.getDouble('etiqueta_rollo_margen_v1') ?? 0.8,
      impresora:    p.getString('etiqueta_printer_v1'),
      protocolo:    p.getString('etiqueta_lang_v1') ?? 'Driver',
      negrita:      p.getBool('etiqueta_negrita_v1') ?? true,
    );
  }

  String get descripcion =>
      '${impresora ?? 'Sin impresora elegida'} · $cols por fila';
}

/// Convierte una etiqueta de Reorganizar ({nombre, codigo, precio}) al
/// producto que entiende el servicio de etiquetas.
Map<String, dynamic> productoDeEtiqueta(Map<String, dynamic> e) => {
      'id':            e['id'],
      'nombre':        e['nombre'],
      'codigo_barras': e['codigo'],
      'precio_venta':  e['precio'],
    };

/// Imprime [items]. Devuelve null si se mandó a imprimir, o el error.
Future<String?> imprimirEtiquetasRollo(List<LoteItem> items) async {
  final lista = items.where((i) => i.cantidad > 0).toList();
  if (lista.isEmpty) return 'No hay etiquetas para imprimir.';
  try {
    final servicio  = EtiquetaService();
    final plantilla = await servicio.cargarPlantilla();
    final rollo     = await RolloGuardado.cargar();
    final total     = lista.fold<int>(0, (a, i) => a + i.cantidad);
    final nombre    = 'Etiquetas nuevas — $total';
    final windows   = !kIsWeb && Platform.isWindows;

    // ZPL / TSPL: comandos directos, un producto a la vez.
    if (windows && rollo.impresora != null && rollo.protocolo != 'Driver') {
      RawLabelPrinter.printerLanguage = rollo.protocolo;
      for (final i in lista) {
        await RawLabelPrinter.printLabel(rollo.impresora!, plantilla, i.producto, i.cantidad);
      }
      return null;
    }

    final cols   = windows ? rollo.cols : 1;
    final ancho  = EtiquetaService.anchoRolloMm(plantilla,
        cols: cols, separacionMm: rollo.separacionMm, margenMm: rollo.margenMm);
    final formato = PdfPageFormat(ancho * PdfPageFormat.mm,
        plantilla.altoMm * PdfPageFormat.mm, marginAll: 0);
    Future<Uint8List> pdf(PdfPageFormat _) => servicio.generarPdfRolloFilas(
        plantilla, lista,
        cols: cols, separacionMm: rollo.separacionMm, margenMm: rollo.margenMm,
        negritaForzada: rollo.negrita);

    if (windows && rollo.impresora != null) {
      try {
        RawLabelPrinter.setDriverPaperSize(rollo.impresora!, ancho, plantilla.altoMm);
      } catch (e) {
        debugPrint('setDriverPaperSize falló: $e');
      }
      final impresoras = await Printing.listPrinters();
      final n = rollo.impresora!.trim().toLowerCase();
      Printer? impresora;
      for (final p in impresoras) {
        if (p.name.trim().toLowerCase() == n) impresora = p;
      }
      if (impresora != null) {
        await Printing.directPrintPdf(printer: impresora, onLayout: pdf,
            name: nombre, format: formato, usePrinterSettings: true);
        return null;
      }
    }
    await Printing.layoutPdf(name: nombre, format: formato, onLayout: pdf);
    return null;
  } catch (e) {
    return 'No se pudo imprimir: $e';
  }
}
