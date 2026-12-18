// Imprimir, guardar y enviar por WhatsApp el formato de un turno. Los usan
// la pantalla de Formatos diarios y «Ver planilla grande». El PDF es el
// mismo que manda el cierre de caja (formatoDiarioComoPdf).

import 'dart:io' show File, Platform, Process;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../../services/caja_service.dart';
import '../../../services/documento_service.dart';
import '../../../services/formato_captura.dart';
import 'formato_vista.dart';

enum AccionFormato { whatsapp, imprimir, guardar }

String _dos(int n) => n.toString().padLeft(2, '0');

Future<Uint8List> pdfDelFormato(BuildContext context, VistaTurno v) async {
  final overlay = Overlay.of(context, rootOverlay: true);
  return Uint8List.fromList(await formatoDiarioComoPdf(v.registro, overlay: overlay));
}

String nombreDelFormato(VistaTurno v) =>
    nombreFormatoPdf(v.turno.id, diaDelTurno(v.turno), v.turno.tiendaNombre);

void _aviso(ScaffoldMessengerState? m, String texto, {bool error = false, SnackBarAction? accion}) {
  m?.showSnackBar(SnackBar(
    content: Text(texto),
    backgroundColor: error ? const Color(0xFFBE123C) : FV.verde,
    behavior: SnackBarBehavior.floating,
    action: accion,
    duration: Duration(seconds: error ? 6 : 4),
  ));
}

/// Hace la acción y avisa cómo le fue. Devuelve true si salió bien.
Future<bool> hacerAccion(BuildContext context, VistaTurno v, AccionFormato a) async {
  final m = ScaffoldMessenger.maybeOf(context);
  final Uint8List bytes;
  try {
    bytes = await pdfDelFormato(context, v);
  } catch (e) {
    _aviso(m, 'No se pudo armar el PDF del formato. Intenta otra vez.', error: true);
    return false;
  }
  final nombre = nombreDelFormato(v);
  switch (a) {
    case AccionFormato.whatsapp:
      final res = await CajaService().enviarFormatoDiarioWhatsApp(v.turno.id, bytes, nombre);
      if (res['success'] != true) {
        _aviso(m, 'No se envió por WhatsApp: ${res['error'] ?? 'revisa el internet'}', error: true);
        return false;
      }
      final data = res['data'];
      final n = data is Map ? (data['enviados'] as num?)?.toInt() : null;
      _aviso(m, n == null
          ? 'Formato enviado por WhatsApp'
          : n == 0
              ? 'No hay números para avisar. Revísalos en Configuración.'
              : 'Formato enviado por WhatsApp a $n persona${n == 1 ? '' : 's'}',
          error: n == 0);
      return n != 0;
    case AccionFormato.imprimir:
      try {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: nombre);
        return true;
      } catch (e) {
        _aviso(m, 'No se pudo abrir la impresión: $e', error: true);
        return false;
      }
    case AccionFormato.guardar:
      try {
        if (kIsWeb) {
          await Printing.sharePdf(bytes: bytes, filename: nombre);
          return true;
        }
        final d = diaDelTurno(v.turno);
        final File f = await DocumentoService.instance.guardarFormato(
            bytes: bytes, referencia: '${v.turno.id}_${d.year}${_dos(d.month)}${_dos(d.day)}');
        _aviso(m, 'Guardado en Documentos › Formatos',
            accion: Platform.isWindows
                ? SnackBarAction(
                    label: 'Abrir',
                    textColor: Colors.white,
                    onPressed: () => Process.run('cmd', ['/c', 'start', '', f.path]))
                : null);
        return true;
      } catch (e) {
        _aviso(m, 'No se pudo guardar el PDF: $e', error: true);
        return false;
      }
  }
}
