import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/bono.dart';
import '../../providers/auth_provider.dart';
import '../../providers/config_provider.dart';
import '../../services/recibo_pdf_service.dart';
import '../../services/thermal_printer_service.dart';
import '../../services/windows_printer_service.dart';

/// Imprime el recibo de un bono: en la térmica (USB en la web o la impresora
/// guardada en Windows) o, si no hay, en PDF. [valor] es lo que sale como
/// valor del bono (al reimprimir uno ya usado, lo que le queda).
Future<void> imprimirReciboBono(
  BuildContext context, {
  required Bono bono,
  double? valor,
  String metodoPago = '',
  String numeroFactura = '',
  double montoRecibido = 0,
  double vuelta = 0,
}) async {
  try {
    final config = context.read<ConfigProvider>();
    final auth = context.read<AuthProvider>();
    final tipoPapel = config.tipoPapel;
    final paperSize = tipoPapel == '58mm' ? PaperSize.mm58 : PaperSize.mm80;
    final metodo = metodoPago.isNotEmpty ? metodoPago : bono.metodoPago;
    final factura = numeroFactura.isNotEmpty ? numeroFactura : (bono.factura ?? '');
    final monto = valor ?? bono.valorOriginal;

    Future<List<int>> bytes() => ThermalPrinterService.buildReciboBono(
          codigo: bono.codigo,
          valor: monto,
          metodoPago: metodo,
          montoRecibido: montoRecibido,
          vuelta: vuelta,
          fechaVencimiento: bono.fechaVencimiento,
          tiendaNombre: auth.tiendaNombre,
          cajeroNombre: auth.nombre,
          numeroFactura: factura,
          nit: config.nit,
          direccion: config.direccion,
          telefono: config.telefono,
          mensajePie: config.mensajePie,
          paperSize: paperSize,
        );

    var impreso = false;
    if (tipoPapel != 'pdf' && ThermalPrinterService.isWebUsbSupported) {
      final device = await ThermalPrinterService.getOrRequestDevice();
      if (device != null) {
        await ThermalPrinterService.printBytes(device, await bytes());
        impreso = true;
      }
    } else if (tipoPapel != 'pdf' && !kIsWeb && await WindowsPrinterService.hasSavedPrinter()) {
      await WindowsPrinterService.printRaw(await bytes());
      impreso = true;
    }
    // Sin impresora térmica (o el papel es PDF): sale en PDF.
    if (!impreso) {
      await ReciboPdfService.imprimirBonoRegalo(
        codigo: bono.codigo,
        valor: monto,
        metodoPago: metodo,
        tiendaNombre: auth.tiendaNombre,
        cajeroNombre: auth.nombre,
        numeroFactura: factura,
        montoRecibido: montoRecibido,
        vuelta: vuelta,
        fechaVencimiento: bono.fechaVencimiento,
        nit: config.nit,
        direccion: config.direccion,
        telefono: config.telefono,
      );
    }
  } catch (_) {}
}
