// lib/services/compras_pdf_service.dart
//
// PDFs de la orden de compra y de la recepción de mercancía, en el estilo
// carta común (carta_pdf.dart). Se guardan en DocumentoService y se abren:
// en el celular el diálogo de imprimir/compartir, en el computador el visor.

import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import 'documento_service.dart';
import 'pdf/carta_pdf.dart';

double _n(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
String _t(dynamic v) => v?.toString().trim() ?? '';

DateTime? _fecha(dynamic iso) {
  final s = _t(iso);
  if (s.isEmpty) return null;
  return DateTime.tryParse(s)?.toLocal();
}

String _fechaHora(DateTime? d) => d == null ? '' : '${fechaCorta(d)} · ${horaCorta(d)}';

class ComprasPDFService {
  ComprasPDFService._();
  static final instance = ComprasPDFService._();

  // ── Orden de compra ───────────────────────────────────────

  /// Genera, guarda y abre el PDF de una orden de compra.
  /// [compra] es el Map devuelto por la API (CompraSerializer).
  Future<void> abrirOrdenCompra(Map<String, dynamic> compra) async {
    final bytes = await ordenCompraBytes(compra);
    final numero = _t(compra['numero_orden']).isEmpty ? 'OC' : _t(compra['numero_orden']);
    await DocumentoService.instance.guardarOrdenCompra(bytes: bytes, numeroOrden: numero);
    await abrirPdfCarta(bytes, 'orden_compra_$numero.pdf');
  }

  // ── Recepción ─────────────────────────────────────────────

  /// Genera, guarda y abre el recibo de recepción.
  /// [resultado] es lo que devuelve RecibirCompraView ('productos', 'tienda').
  Future<void> abrirRecepcion({
    required Map<String, dynamic> compra,
    required Map<String, dynamic> resultado,
  }) async {
    final bytes = await recepcionBytes(compra, resultado);
    final numero = _t(compra['numero_orden']).isEmpty ? 'OC' : _t(compra['numero_orden']);
    await DocumentoService.instance.guardarRecepcion(bytes: bytes, numeroOrden: numero);
    await abrirPdfCarta(bytes, 'recepcion_$numero.pdf');
  }

  // ─────────────────────────── GENERADORES ─────────────────

  static String _tienda(Map<String, dynamic> compra, [Map<String, dynamic>? resultado]) {
    final t = _t(resultado?['tienda']).isNotEmpty ? _t(resultado?['tienda']) : _t(compra['tienda_nombre']);
    return t.isEmpty ? 'Varias tiendas' : t;
  }

  static List<pw.Widget> _credito(Carta c, Map<String, dynamic> compra) {
    if (compra['a_credito'] != true) return [];
    final vence = _fecha(compra['fecha_vencimiento']);
    final pagado = compra['pagado'] == true;
    return [
      c.nota(
        pagado
            ? 'Compra a crédito, ya pagada al proveedor.'
            : 'Compra a crédito${vence != null ? ': vence el ${fechaCorta(vence)}' : ''}. '
                'Queda en Por pagar hasta que se le pague al proveedor.',
        titulo: 'Crédito con el proveedor',
        tono: pagado ? 'v' : 'a',
      ),
    ];
  }

  /// "Contado", "Crédito · vence 31 dic 2026" o "Crédito · pagada".
  static String _pago(Map<String, dynamic> compra) {
    if (compra['a_credito'] != true) return 'Contado';
    if (compra['pagado'] == true) return 'Crédito · pagada';
    final vence = _fecha(compra['fecha_vencimiento']);
    return vence == null ? 'Crédito' : 'Crédito · vence ${fechaCorta(vence)}';
  }

  static Future<Uint8List> ordenCompraBytes(Map<String, dynamic> compra) async {
    final c = await Carta.cargar();
    final detalles = (compra['detalles'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final numero = _t(compra['numero_orden']).isEmpty ? '—' : _t(compra['numero_orden']);
    final fecha = _fecha(compra['fecha_orden']);
    final estado = _t(compra['estado']);
    final obs = _t(compra['observaciones']);

    var unidades = 0.0, totalCalc = 0.0, nuevos = 0;
    final filas = <List<String>>[];
    final notas = <String?>[];
    for (final (i, d) in detalles.indexed) {
      final cant = _n(d['cantidad']);
      final precio = _n(d['precio_unitario']);
      final sub = d['subtotal'] != null ? _n(d['subtotal']) : cant * precio;
      final venta = _n(d['precio_venta']);
      final libre = d['producto'] == null && _t(d['nombre_libre']).isNotEmpty;
      unidades += cant;
      totalCalc += sub;
      if (libre) nuevos++;
      final nombre = _t(d['producto_nombre']).isNotEmpty ? _t(d['producto_nombre']) : _t(d['nombre_libre']);
      filas.add([
        '${i + 1}',
        nombre.isEmpty ? '—' : nombre,
        _t(d['categoria_nombre']).isEmpty ? '—' : _t(d['categoria_nombre']),
        cantidad(cant),
        pesos(precio),
        venta > 0 ? pesos(venta) : '—',
        pesos(sub),
      ]);
      final reparto = ((d['distribuciones'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .where((x) => _n(x['cantidad']) > 0)
          .map((x) => '${_t(x['tienda_nombre'])}: ${cantidad(_n(x['cantidad']))}')
          .join(' · ');
      final extra = [if (libre) 'Producto nuevo', if (reparto.isNotEmpty) reparto].join(' · ');
      notas.add(extra.isEmpty ? null : extra);
    }
    final total = compra['total'] != null ? _n(compra['total']) : totalCalc;

    final tabla = c.tabla(
      const [
        Col('#', ancho: .35),
        Col('Producto', ancho: 3.2),
        Col('Categoría', ancho: 1.4),
        Col('Cant.', ancho: .7, derecha: true),
        Col('Costo unit.', ancho: 1.2, derecha: true),
        Col('Precio venta', ancho: 1.2, derecha: true),
        Col('Subtotal', ancho: 1.3, derecha: true),
      ],
      [for (final (i, f) in filas.indexed) notas[i] == null ? f : [f[0], '${f[1]}\n${notas[i]}', ...f.sublist(2)]],
      total: ['', 'Total', '', cantidad(unidades), '', '', pesos(total)],
    );

    return c.documento(
      tienda: _tienda(compra),
      meta: 'Proveedor: ${_t(compra['proveedor_nombre']).isEmpty ? '—' : _t(compra['proveedor_nombre'])}',
      meta2: _t(compra['empleado_nombre']).isEmpty ? '' : 'Elaborada por ${_t(compra['empleado_nombre'])}',
      tipo: 'ORDEN DE COMPRA',
      numero: numero,
      fecha: _fechaHora(fecha),
      estado: switch (estado) {
        'recibida' => 'RECIBIDA',
        'parcial' => 'RECIBIDA EN PARTE',
        'cancelada' => 'CANCELADA',
        'pendiente' => 'PENDIENTE',
        _ => '',
      },
      tonoEstado: switch (estado) { 'recibida' => 'v', 'cancelada' => 'r', _ => 'a' },
      pie: 'Orden de compra $numero · ${_t(compra['proveedor_nombre'])}',
      contenido: [
        c.kpis([
          Kpi('Total de la orden', pesos(total), tono: 'v'),
          Kpi('Productos', '${detalles.length}', sub: nuevos == 1 ? '1 nuevo' : (nuevos > 1 ? '$nuevos nuevos' : 'referencias')),
          Kpi('Unidades', cantidad(unidades)),
          Kpi('Pago', compra['a_credito'] == true ? 'Crédito' : 'Contado',
              sub: compra['a_credito'] == true && _fecha(compra['fecha_vencimiento']) != null
                  ? 'vence ${fechaCorta(_fecha(compra['fecha_vencimiento'])!)}'
                  : ''),
        ]),
        c.datos([
          ('Proveedor', _t(compra['proveedor_nombre'])),
          ('Tienda de destino', _tienda(compra)),
          ('Elaborada por', _t(compra['empleado_nombre'])),
          ('Fecha', fecha == null ? '' : fechaCorta(fecha)),
        ]),
        c.seccion('Productos pedidos', sub: '${detalles.length} referencias'),
        tabla,
        c.totalGrande('Total', total),
        ..._credito(c, compra),
        if (obs.isNotEmpty) c.nota(obs, titulo: 'Observaciones'),
        c.firmas(['Elaboró', 'Aprobó', 'Proveedor']),
      ],
    );
  }

  static Future<Uint8List> recepcionBytes(Map<String, dynamic> compra, Map<String, dynamic> resultado) async {
    final c = await Carta.cargar();
    final productos = (resultado['productos'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final numero = _t(compra['numero_orden']).isEmpty ? '—' : _t(compra['numero_orden']);
    // Recién recibida (trae «estado»): es ahora. [compra] es la orden como
    // estaba antes, y en una segunda entrega traería la fecha de la primera.
    final recibida = resultado.containsKey('estado')
        ? DateTime.now()
        : (_fecha(compra['fecha_recepcion']) ?? DateTime.now());
    final parcial = _t(resultado['estado']) == 'parcial';
    final pedida = _fecha(compra['fecha_orden']);

    var unidades = 0.0, costoTotal = 0.0, ventaTotal = 0.0, nuevos = 0;
    final filas = <List<String>>[];
    for (final (i, p) in productos.indexed) {
      final cant = _n(p['cantidad_recibida']);
      final costo = _n(p['precio_compra']);
      final venta = _n(p['precio_venta']);
      final nuevo = p['es_nuevo'] == true;
      unidades += cant;
      costoTotal += cant * costo;
      ventaTotal += cant * venta;
      if (nuevo) nuevos++;
      final reparto = ((p['distribucion'] as List?) ?? const []).map((e) => e.toString()).join(' · ');
      final nota = [
        if (nuevo) 'Nuevo',
        if (_t(p['codigo_barras']).isNotEmpty) 'Cód. ${_t(p['codigo_barras'])}',
        if (reparto.isNotEmpty) reparto,
      ].join(' · ');
      final margen = venta > 0 && costo > 0 ? '${((venta - costo) / venta * 100).round()}%' : '—';
      filas.add([
        '${i + 1}',
        nota.isEmpty ? _t(p['producto']) : '${_t(p['producto'])}\n$nota',
        cantidad(cant),
        pesos(costo),
        venta > 0 ? pesos(venta) : '—',
        margen,
        p['stock_actual'] != null ? cantidad(_n(p['stock_actual'])) : '—',
      ]);
    }
    // Lo que llegó en esta entrega, no el total de la orden.
    final total = resultado['valor_recibido'] != null ? _n(resultado['valor_recibido']) : costoTotal;
    final margenTotal = ventaTotal > 0 ? ((ventaTotal - costoTotal) / ventaTotal * 100).round() : null;

    return c.documento(
      tienda: _tienda(compra, resultado),
      meta: 'Proveedor: ${_t(compra['proveedor_nombre']).isEmpty ? '—' : _t(compra['proveedor_nombre'])}',
      meta2: [
        if (pedida != null) 'Orden del ${fechaCorta(pedida)}',
        if (_t(compra['empleado_nombre']).isNotEmpty) 'pedida por ${_t(compra['empleado_nombre'])}',
      ].join(' · '),
      tipo: 'RECEPCIÓN DE MERCANCÍA',
      numero: numero,
      fecha: _fechaHora(recibida),
      estado: parcial ? 'RECIBIDA EN PARTE' : 'RECIBIDA',
      tonoEstado: parcial ? 'a' : 'v',
      pie: 'Recepción $numero · ${_t(compra['proveedor_nombre'])}',
      contenido: [
        c.kpis([
          Kpi('Costo recibido', pesos(total), tono: 'v'),
          Kpi('Unidades', cantidad(unidades), sub: productos.length == 1 ? '1 producto' : '${productos.length} productos'),
          Kpi('Valor a precio venta', ventaTotal > 0 ? pesos(ventaTotal) : '—',
              sub: margenTotal != null ? 'margen $margenTotal%' : ''),
          Kpi('Productos nuevos', '$nuevos', sub: nuevos > 0 ? 'creados al recibir' : 'todos existían'),
        ]),
        c.datos([
          ('Proveedor', _t(compra['proveedor_nombre'])),
          ('Tienda', _tienda(compra, resultado)),
          ('Recibida', fechaCorta(recibida)),
          ('Pago', _pago(compra)),
        ]),
        if (parcial)
          c.nota('Llegó una parte del pedido. Lo que falta sigue pendiente en la orden $numero.',
              titulo: 'Faltan productos', tono: 'a'),
        c.seccion('Mercancía recibida', sub: 'entró al inventario'),
        c.tabla(
          const [
            Col('#', ancho: .35),
            Col('Producto', ancho: 3.4),
            Col('Cant.', ancho: .7, derecha: true),
            Col('Costo', ancho: 1.1, derecha: true),
            Col('Precio venta', ancho: 1.2, derecha: true),
            Col('Margen', ancho: .8, derecha: true),
            Col('Stock', ancho: .8, derecha: true),
          ],
          filas,
          total: ['', 'Total', cantidad(unidades), pesos(costoTotal), ventaTotal > 0 ? pesos(ventaTotal) : '', '', ''],
        ),
        // El costo ya está arriba y en el total de la tabla: sin recuadro
        // repetido, las firmas caben en la misma hoja.
        c.firmas(['Entregó (proveedor)', 'Recibió']),
      ],
    );
  }
}
