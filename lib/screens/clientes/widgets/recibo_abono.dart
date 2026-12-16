// lib/screens/clientes/widgets/recibo_abono.dart
//
// Imprimir el recibo de un abono a separado y abrir el cajón. Lo usan la hoja
// de abonar del celular y la ventana de abonar del computador.

import 'dart:async';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart' show PaperSize;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/separado.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/config_provider.dart';
import '../../../services/recibo_pdf_service.dart';
import '../../../services/thermal_printer_service.dart';
import '../../../services/windows_printer_service.dart';

/// Abre el cajón si la impresora tiene uno. Nunca falla.
Future<void> abrirCajonAbono() async {
  try {
    if (ThermalPrinterService.isWebUsbSupported) {
      if (!await ThermalPrinterService.hasCashDrawer()) return;
      final dev = await ThermalPrinterService.getAutoDevice();
      if (dev != null) await ThermalPrinterService.kickDrawer(dev);
    } else if (!kIsWeb && await ThermalPrinterService.hasCashDrawer()) {
      final bytes = await ThermalPrinterService.buildDrawerBytes();
      await WindowsPrinterService.printRaw(bytes);
    }
  } catch (_) {}
}

/// Imprime el recibo del abono en la térmica (o abre el PDF si no hay) y
/// deja siempre el respaldo en PDF.
///
/// [copias]: vacío = un recibo de siempre; si no, 'cliente' y/o 'comercio'
/// (la del comercio lleva la firma del cliente). Con [reimpresion] es un
/// abono ya registrado: dice REIMPRESIÓN, usa su [fecha] y no se guarda otra
/// vez. [separado] es como estaba ANTES de ese abono.
Future<void> imprimirReciboAbono(BuildContext context, Separado separado, double monto, String metodo,
    {List<String> copias = const [], DateTime? fecha, bool reimpresion = false}) async {
  final auth = context.read<AuthProvider>();
  final config = context.read<ConfigProvider>();
  final empresaNombre = auth.empresaNombre.isNotEmpty ? auth.empresaNombre : separado.tiendaNombre;
  final lista = copias.isEmpty ? const <String?>[null] : copias;

  // Deja el respaldo en PDF (local + servidor) sin abrir nada, haya o no
  // impresora térmica, para que el detalle en Reportes no salga vacío.
  Future<void> guardarRespaldo() async {
    if (reimpresion) return;
    try {
      await ReciboPdfService.imprimirReciboAbono(
        separado: separado, monto: monto,
        metodoPago: metodo, empresaNombre: empresaNombre,
        nit: config.nit, direccion: config.direccion,
        telefono: config.telefono,
        abrir: false,
      );
    } catch (_) {}
  }

  Future<List<int>> bytesTermica(String? copia) => ThermalPrinterService.buildReciboAbono(
        separado: separado, monto: monto,
        metodoPago: metodo, empresaNombre: empresaNombre,
        nit: config.nit, direccion: config.direccion, telefono: config.telefono,
        paperSize: config.tipoPapel == '58mm' ? PaperSize.mm58 : PaperSize.mm80,
        fecha: fecha, copia: copia, reimpresion: reimpresion,
      );

  if (ThermalPrinterService.isWebUsbSupported) {
    try {
      final dev = await ThermalPrinterService.getAutoDevice();
      if (dev != null) {
        for (final c in lista) {
          await ThermalPrinterService.printBytes(dev, await bytesTermica(c));
        }
        unawaited(guardarRespaldo());
        return;
      }
    } catch (_) {}
  } else if (!kIsWeb && await WindowsPrinterService.hasSavedPrinter()) {
    try {
      for (final c in lista) {
        await WindowsPrinterService.printRaw(await bytesTermica(c));
      }
      unawaited(guardarRespaldo());
      return;
    } catch (_) {}
  }
  if (!context.mounted) return;
  await ReciboPdfService.imprimirReciboAbono(
    separado: separado, monto: monto,
    metodoPago: metodo, empresaNombre: empresaNombre,
    nit: config.nit, direccion: config.direccion, telefono: config.telefono,
    fecha: fecha, copias: copias, reimpresion: reimpresion,
  );
}

/// Cómo estaba el separado justo antes de [abono]: lo que se había abonado
/// hasta ese momento (para que el recibo diga lo mismo que el original).
Separado antesDelAbono(Separado s, AbonoSeparado abono) {
  final orden = [...s.abonos]..sort((a, b) {
      final c = a.createdAt.compareTo(b.createdAt);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  var antes = 0.0;
  for (final a in orden) {
    if (a.id == abono.id) break;
    antes += a.monto;
  }
  return s.copyWith(abonoAcumulado: antes, saldoPendiente: (s.total - antes).clamp(0.0, double.infinity));
}

/// Vuelve a imprimir un abono ya registrado, con su fecha y sus cuentas.
Future<void> reimprimirAbono(BuildContext context, Separado s, AbonoSeparado abono,
        {List<String> copias = const ['cliente']}) =>
    imprimirReciboAbono(context, antesDelAbono(s, abono), abono.monto, abono.metodoPago,
        copias: copias, fecha: abono.createdAt, reimpresion: true);
