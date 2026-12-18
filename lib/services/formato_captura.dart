// lib/services/formato_captura.dart
//
// El Registro de Movimiento Diario como PDF: se dibuja la misma hoja que se
// ve en pantalla (RegistroMovimientoDiario) fuera de la vista y se pasa a
// PDF como imagen. Lo usan el cierre de caja (envío automático) y Formatos
// diarios (imprimir, guardar y WhatsApp), así sale igual en todos lados.
// Si no hay dónde dibujarla, cae al PDF dibujado a mano.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../screens/caja/widgets/registro_movimiento_diario.dart';
import 'formato_pdf_service.dart';

Future<List<int>> formatoDiarioComoPdf(
  RegistroMovimientoData data, {
  OverlayState? overlay,
}) async {
  if (overlay == null || !overlay.mounted) return generarFormatoDiarioPdf(data);
  final key = GlobalKey();
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      top: 0,
      left: -1310.0,
      child: SizedBox(
        width: 1240,
        child: RepaintBoundary(
          key: key,
          child: Material(
            elevation: 0,
            color: Colors.white,
            child: RegistroMovimientoDiario(data: data),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    // Dos cuadros: el primero la dibuja, el segundo ya tiene las letras.
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await WidgetsBinding.instance.endOfFrame;
    final ro = key.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary) return generarFormatoDiarioPdf(data);
    final img = await ro.toImage(pixelRatio: 2.0);
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final png = byteData!.buffer.asUint8List();
    final pageW = PdfPageFormat.a4.landscape.width;
    final pageH = img.height * pageW / img.width;
    final pdf = pw.Document();
    pdf.addPage(pw.Page(
      pageFormat: PdfPageFormat(pageW, pageH),
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Image(pw.MemoryImage(png)),
    ));
    return await pdf.save();
  } finally {
    entry.remove();
  }
}

/// «REGISTRO_114_2026-12-14_Consentida_Boutique_27.pdf»
String nombreFormatoPdf(int sesionId, DateTime fecha, String tienda) {
  String dos(int n) => n.toString().padLeft(2, '0');
  return 'REGISTRO_${sesionId}_${fecha.year}-${dos(fecha.month)}-${dos(fecha.day)}_'
      '${tienda.replaceAll(' ', '_')}.pdf';
}
