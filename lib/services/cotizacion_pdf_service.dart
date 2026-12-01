// lib/services/cotizacion_pdf_service.dart
//
// PDF de cotización (carta) a partir del carrito del POS, en el estilo
// carta común (carta_pdf.dart). No crea ninguna venta ni mueve stock: es
// solo un documento informativo.

import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../models/item_carrito.dart';
import 'documento_service.dart';
import 'pdf/carta_pdf.dart';

class CotizacionPdfService {
  static final _fmtTs = DateFormat('yyyyMMdd-HHmmss');

  /// Días que vale la cotización.
  static const diasValidez = 30;

  static Future<void> generarCotizacion({
    required List<ItemCarrito> items,
    required double            descuento,
    required double            total,
    required String            empresaNombre,
    required String            tiendaNombre,
    required String            cajeroNombre,
    String?                    clienteNombre,
  }) async {
    final ahora = DateTime.now();
    final numero = 'COT-${_fmtTs.format(ahora)}';
    final bytes = await cotizacionBytes(
      items: items, descuento: descuento, total: total,
      empresaNombre: empresaNombre, tiendaNombre: tiendaNombre,
      cajeroNombre: cajeroNombre, clienteNombre: clienteNombre,
      numero: numero, fecha: ahora,
    );
    // Queda en Documentos (antes se perdía al cerrarla).
    try {
      await DocumentoService.instance.guardarCotizacion(bytes: bytes, numero: numero);
    } catch (_) {}
    // Antes en el celular no abría (usaba "xdg-open").
    await abrirPdfCarta(bytes, '$numero.pdf');
  }

  static Future<Uint8List> cotizacionBytes({
    required List<ItemCarrito> items,
    required double            descuento,
    required double            total,
    required String            empresaNombre,
    required String            tiendaNombre,
    required String            cajeroNombre,
    String?                    clienteNombre,
    required String            numero,
    required DateTime          fecha,
  }) async {
    final c = await Carta.cargar();
    final vence = fecha.add(const Duration(days: diasValidez));
    final subtotal = items.fold<double>(0, (s, i) => s + i.subtotal);
    final unidades = items.fold<int>(0, (s, i) => s + i.cantidad);
    // Lo que se ahorra frente al precio normal (mayoreo o precio especial).
    final ahorroItems = items.fold<double>(0, (s, i) =>
        s + (i.producto.precio > i.precioUnitario ? (i.producto.precio - i.precioUnitario) * i.cantidad : 0));
    final ahorro = ahorroItems + descuento;
    final cliente = (clienteNombre ?? '').trim();

    final filas = <List<String>>[];
    for (final (n, i) in items.indexed) {
      final p = i.producto;
      final nota = [
        if (p.referencia.isNotEmpty) 'Ref. ${p.referencia}',
        if (i.aplicaMayoreo) 'Precio por mayor',
        if (!i.aplicaMayoreo && i.precioUnitario < p.precio) 'Precio especial',
      ].join(' · ');
      final rebajado = i.precioUnitario < p.precio;
      filas.add([
        '${n + 1}',
        nota.isEmpty ? p.nombre : '${p.nombre}\n$nota',
        '${i.cantidad}',
        rebajado ? '${pesos(i.precioUnitario)}\nantes ${pesos(p.precio)}' : pesos(i.precioUnitario),
        pesos(i.subtotal),
      ]);
    }

    final empresa = empresaNombre.trim();
    return c.documento(
      tienda: tiendaNombre,
      meta: empresa.isNotEmpty && empresa.toLowerCase() != tiendaNombre.trim().toLowerCase() ? empresa : '',
      meta2: cajeroNombre.trim().isEmpty ? '' : 'Atendido por ${cajeroNombre.trim()}',
      tipo: 'COTIZACIÓN',
      numero: numero,
      fecha: '${fechaCorta(fecha)} · ${horaCorta(fecha)}',
      estado: 'VÁLIDA HASTA ${fechaCorta(vence).toUpperCase()}',
      tonoEstado: 'v',
      pie: 'Cotización $numero · no es factura ni tiene validez fiscal',
      contenido: [
        c.kpis([
          Kpi('Total cotizado', pesos(total), tono: 'v'),
          Kpi('Productos', '${items.length}', sub: '$unidades unidades'),
          if (ahorro > 0) Kpi('Ahorro', pesos(ahorro), sub: 'frente al precio normal'),
          Kpi('Válida hasta', fechaCorta(vence), sub: '$diasValidez días'),
        ]),
        c.datos([
          ('Cliente', cliente.isEmpty ? 'Cliente general' : cliente),
          ('Atendido por', cajeroNombre.trim()),
          ('Fecha', fechaCorta(fecha)),
        ]),
        c.seccion('Productos cotizados', sub: '${items.length} referencias'),
        c.tabla(
          const [
            Col('#', ancho: .35),
            Col('Producto', ancho: 4),
            Col('Cant.', ancho: .7, derecha: true),
            Col('Precio unit.', ancho: 1.4, derecha: true),
            Col('Subtotal', ancho: 1.4, derecha: true),
          ],
          filas,
          // Con descuento el total va abajo (subtotal − descuento).
          total: ['', descuento > 0 ? 'Subtotal' : 'Total', '$unidades', '', pesos(subtotal)],
        ),
        c.totalGrande('Total', total, antes: [
          if (descuento > 0) ('Descuento', '−${pesos(descuento)}'),
        ]),
        c.nota(
          'Precios sujetos a disponibilidad de inventario. Esta cotización no es una factura '
          'ni tiene validez fiscal; vale hasta el ${fechaCorta(vence)}.',
          titulo: 'Condiciones',
        ),
      ],
    );
  }
}
