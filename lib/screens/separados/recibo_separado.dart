// lib/screens/separados/recibo_separado.dart
//
// Recibo de un separado recién creado: a la impresora térmica si hay una
// (USB en la web o la guardada en Windows) y si no, el PDF para imprimir.
// Siempre guarda la copia en PDF. Se imprime la copia del cliente y, si se
// pide, la del comercio (con la firma del cliente).

import 'dart:async';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart' show PaperSize;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/separado.dart';
import '../../providers/config_provider.dart';
import '../../services/recibo_pdf_service.dart';
import '../../services/thermal_printer_service.dart';
import '../../services/windows_printer_service.dart';

enum CopiasSep { ninguna, cliente, clienteYComercio }

extension CopiasSepX on CopiasSep {
  String get texto => switch (this) {
        CopiasSep.ninguna => 'No imprimir',
        CopiasSep.cliente => 'Solo cliente',
        CopiasSep.clienteYComercio => 'Cliente + comercio',
      };
  /// Qué copias salen, en orden.
  List<String> get copias => switch (this) {
        CopiasSep.ninguna => const [],
        CopiasSep.cliente => const ['cliente'],
        CopiasSep.clienteYComercio => const ['cliente', 'comercio'],
      };
}

const _prefCopias = 'separado_copias_recibo';

/// La última opción que se usó (la primera vez: solo cliente).
Future<CopiasSep> copiasGuardadas() async {
  try {
    final p = await SharedPreferences.getInstance();
    final i = p.getInt(_prefCopias);
    return i != null && i >= 0 && i < CopiasSep.values.length ? CopiasSep.values[i] : CopiasSep.cliente;
  } catch (_) {
    return CopiasSep.cliente;
  }
}

Future<void> guardarCopias(CopiasSep c) async {
  try {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_prefCopias, c.index);
  } catch (_) {}
}

Future<void> imprimirReciboSeparado(Separado s,
    {required String empresa, required ConfigProvider cfg, CopiasSep copias = CopiasSep.cliente}) async {
  final nombre = empresa.isNotEmpty ? empresa : s.tiendaNombre;
  Future<void> pdf({bool soloGuardar = false, List<String> lista = const []}) => ReciboPdfService.imprimirSeparado(
        separado: s, empresaNombre: nombre, soloGuardar: soloGuardar, copias: lista,
        nit: cfg.nit, direccion: cfg.direccion, telefono: cfg.telefono);

  final lista = copias.copias;
  // La copia guardada en el celular/PC siempre es la del cliente.
  if (lista.isEmpty) return pdf(soloGuardar: true, lista: const ['cliente']);

  final papel = cfg.tipoPapel == '58mm' ? PaperSize.mm58 : PaperSize.mm80;
  Future<List<int>> bytes(String copia) => ThermalPrinterService.buildSeparadoRecibo(s,
      empresaNombre: nombre, paperSize: papel, nit: cfg.nit, direccion: cfg.direccion, telefono: cfg.telefono,
      copia: copia);

  if (ThermalPrinterService.isWebUsbSupported) {
    try {
      final dev = await ThermalPrinterService.getAutoDevice();
      if (dev != null) {
        for (final c in lista) {
          await ThermalPrinterService.printBytes(dev, await bytes(c));
        }
        unawaited(pdf(soloGuardar: true, lista: const ['cliente']));
        return;
      }
    } catch (_) {}
  } else if (!kIsWeb && await WindowsPrinterService.hasSavedPrinter()) {
    try {
      for (final c in lista) {
        await WindowsPrinterService.printRaw(await bytes(c));
      }
      unawaited(pdf(soloGuardar: true, lista: const ['cliente']));
      return;
    } catch (_) {}
  }
  // Sin impresora térmica: un PDF con una hoja por copia.
  await pdf(lista: lista);
}
