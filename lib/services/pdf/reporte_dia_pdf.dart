// Reporte del día (carta) en el estilo común (carta_pdf.dart): cuánto se
// vendió, cómo entró la plata, lo más vendido, cada venta, cambios y
// devoluciones, abonos, gastos y el resultado del día.
// Los números son los mismos de la pantalla de Reportes (ReportesProvider).

import 'dart:typed_data';

import '../../models/contabilidad_models.dart';
import '../../providers/reportes_provider.dart';
import 'carta_pdf.dart';

double _n(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
String _t(dynamic v) => v?.toString().trim() ?? '';

String _hora(dynamic iso) {
  final s = _t(iso);
  final d = DateTime.tryParse(s);
  if (d != null) return horaCorta(d.isUtc ? d.toLocal() : d);
  return s.length >= 16 ? s.substring(11, 16) : '';
}

String _signo(double v) => v > 0 ? '+${pesos(v)}' : pesos(v);

String metodoLegible(String m) => switch (m.toLowerCase().trim()) {
      'efectivo' => 'Efectivo',
      'transferencia' => 'Transferencia',
      'tarjeta' => 'Tarjeta',
      'nequi' => 'Nequi',
      'daviplata' => 'DaviPlata',
      'mixto' => 'Mixto',
      'bono' => 'Bono',
      'bono_efectivo' => 'Bono + efectivo',
      'credito' || 'crédito' => 'Crédito',
      '' => '—',
      final o => '${o[0].toUpperCase()}${o.substring(1)}',
    };

Future<Uint8List> reporteDiaBytes({
  required ReportesProvider rep,
  required String fecha,          // yyyy-MM-dd
  required String tiendaNombre,
  required String empresaNombre,
  List<Gasto> gastos = const [],
}) async {
  final c = await Carta.cargar();
  final dia = DateTime.tryParse(fecha) ?? DateTime.now();
  final totalGastos = gastos.fold(0.0, (s, g) => s + g.monto);
  final impacto = rep.impactoCajaDevoluciones; // negativo si salió plata
  final resultado = rep.totalNeto - totalGastos;
  final empresa = empresaNombre.trim();

  // ── Cómo entró la plata ──
  final metodos = rep.totalPorMetodo.entries.where((e) => e.value != 0).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final totalMetodos = metodos.fold(0.0, (s, e) => s + e.value);
  final cuentas = rep.totalPorCuenta;

  // ── Ventas ──
  final ventas = [...rep.ventas]
    ..sort((a, b) => _t(a['created_at']).compareTo(_t(b['created_at'])));
  final filasVentas = <List<String>>[];
  for (final v in ventas) {
    final anulada = v['estado'] == 'anulada';
    final desc = _n(v['descuento_total']);
    final notas = [
      if (anulada) 'ANULADA',
      if (_t(v['cuenta_destino_nombre']).isNotEmpty) _t(v['cuenta_destino_nombre']),
      if (desc > 0) 'desc. ${pesos(desc)}',
    ].join(' · ');
    final cliente = _t(v['cliente_nombre']).isEmpty ? 'Consumidor final' : _t(v['cliente_nombre']);
    filasVentas.add([
      notas.isEmpty ? _t(v['numero_factura']) : '${_t(v['numero_factura'])}\n$notas',
      _hora(v['created_at']),
      cliente,
      _t(v['empleado_nombre']).isEmpty ? '—' : _t(v['empleado_nombre']).split(' ').first,
      metodoLegible(_t(v['metodo_pago'])),
      anulada ? '(${pesos(_n(v['total']))})' : pesos(_n(v['total'])),
    ]);
  }

  // ── Cambios y devoluciones ──
  final devs = rep.devoluciones.where((d) => _t(d['estado']).toLowerCase() != 'cancelada').toList()
    ..sort((a, b) => _t(a['created_at']).compareTo(_t(b['created_at'])));
  final abonos = [...rep.abonos]..sort((a, b) => _t(a['created_at']).compareTo(_t(b['created_at'])));
  final filasDevs = <List<String>>[];
  for (final d in devs) {
    String lista(List? xs) => (xs ?? const [])
        .whereType<Map>()
        .map((p) => '${_t(p['producto_nombre']).isNotEmpty ? _t(p['producto_nombre']) : _t(p['producto'] ?? p['nombre'])}'
            ' ×${cantidad(_n(p['cantidad']))}')
        .join(', ');
    final devueltos = lista((d['detalles'] ?? d['productos_devueltos']) as List?);
    final entregados = lista(d['reemplazos'] as List?);
    final cambio = _t(d['tipo']) == 'cambio';
    final efecto = rep.impactoCaja(d);
    filasDevs.add([
      '${cambio ? 'Cambio' : 'Devolución'}\n${_t(d['venta_numero']).isNotEmpty ? _t(d['venta_numero']) : 'DEV-${d['id']}'}',
      _hora(d['created_at']),
      cambio && entregados.isNotEmpty ? '$devueltos\nentregó: $entregados' : devueltos,
      pesos(_n(d['total_devuelto'])),
      efecto == 0 ? 'Exacto' : _signo(efecto),
    ]);
  }

  // ── Resumen de arriba ──
  final kpis = [
    Kpi('Vendido neto', pesos(rep.totalNeto), tono: 'v',
        sub: impacto != 0 ? 'bruto ${pesos(rep.totalDia)}' : '${rep.totalVentas} ventas'),
    Kpi('Ventas', '${rep.totalVentas}',
        sub: 'ticket ${pesos(rep.ticketPromedio)}${rep.totalAnuladas > 0 ? ' · ${rep.totalAnuladas} anul.' : ''}'),
    if (rep.cantidadAbonos > 0)
      Kpi('Abonos', pesos(rep.totalAbonos), sub: '${rep.cantidadAbonos} a separados')
    else
      Kpi('Descuentos', pesos(rep.totalDescuentos), sub: 'dados en ventas'),
    if (gastos.isNotEmpty)
      Kpi('Neto menos gastos', pesos(resultado),
          tono: resultado >= 0 ? '' : 'r', sub: 'gastos ${pesos(totalGastos)}')
    else
      Kpi('Cambios y dev.', '${devs.length}', sub: impacto != 0 ? pesos(impacto) : 'sin efecto en caja'),
  ];

  return c.documento(
    tienda: tiendaNombre,
    meta: empresa.isNotEmpty && empresa.toLowerCase() != tiendaNombre.trim().toLowerCase() ? empresa : '',
    meta2: fechaLarga(dia),
    tipo: 'REPORTE DEL DÍA',
    numero: fechaCorta(dia),
    fecha: 'Generado ${fechaCorta(DateTime.now())} · ${horaCorta(DateTime.now())}',
    pie: 'Reporte del día · $tiendaNombre · ${fechaCorta(dia)}',
    contenido: [
      c.kpis(kpis),

      if (metodos.isNotEmpty) ...[
        c.seccion('Cómo entró la plata', sub: 'ventas, abonos y cobros de cambios'),
        c.tabla(
          const [Col('Medio', ancho: 3), Col('Total', ancho: 1.4, derecha: true), Col('Parte', ancho: .8, derecha: true)],
          [
            for (final e in metodos)
              [
                metodoLegible(e.key),
                pesos(e.value),
                totalMetodos > 0 ? '${(e.value / totalMetodos * 100).round()}%' : '—',
              ],
          ],
          total: ['Total', pesos(totalMetodos), '100%'],
        ),
        if (cuentas.isNotEmpty) ...[
          c.seccion('A qué cuenta llegó', sub: 'transferencias y datáfono'),
          c.tabla(
            const [Col('Cuenta', ancho: 3), Col('Movimientos', ancho: 1, derecha: true), Col('Total', ancho: 1.4, derecha: true)],
            [for (final x in cuentas) [_t(x['nombre']), '${x['movimientos']}', pesos(_n(x['total']))]],
          ),
        ],
      ],

      if (rep.topProductos.isNotEmpty) ...[
        c.seccion('Lo más vendido', sub: 'por valor'),
        c.tabla(
          const [Col('#', ancho: .35), Col('Producto', ancho: 4), Col('Unid.', ancho: .8, derecha: true), Col('Total', ancho: 1.4, derecha: true)],
          [
            for (final (i, p) in rep.topProductos.indexed)
              ['${i + 1}', _t(p['nombre']), cantidad(_n(p['cantidad'])), pesos(_n(p['subtotal']))],
          ],
        ),
      ],

      c.seccion('Ventas del día', sub: '${rep.totalVentas} ventas${rep.totalAnuladas > 0 ? ' · ${rep.totalAnuladas} anuladas (no suman)' : ''}'),
      c.tabla(
        const [
          Col('Factura', ancho: 1.5),
          Col('Hora', ancho: .9),
          Col('Cliente', ancho: 2.2),
          Col('Vendedor', ancho: 1.1),
          Col('Medio', ancho: 1.1),
          Col('Total', ancho: 1.2, derecha: true),
        ],
        filasVentas,
        total: ['Total', '', '', '', '', pesos(rep.totalDia)],
      ),

      if (devs.isNotEmpty) ...[
        c.seccion('Cambios y devoluciones', sub: '${devs.length} en el día'),
        c.tabla(
          const [
            Col('Tipo', ancho: 1.3),
            Col('Hora', ancho: .9),
            Col('Productos', ancho: 3.6),
            Col('Valor', ancho: 1.1, derecha: true),
            Col('En caja', ancho: 1.1, derecha: true),
          ],
          filasDevs,
          total: ['Total', '', '', pesos(rep.totalDevueltoProductos), _signo(impacto)],
        ),
      ],

      if (rep.abonos.isNotEmpty) ...[
        c.seccion('Abonos a separados', sub: '${rep.cantidadAbonos} abonos'),
        c.tabla(
          const [
            Col('Separado', ancho: 1.1),
            Col('Hora', ancho: .9),
            Col('Cliente', ancho: 2.4),
            Col('Atendió', ancho: 1.3),
            Col('Medio', ancho: 1.1),
            Col('Monto', ancho: 1.2, derecha: true),
          ],
          [
            for (final a in abonos)
              [
                'SEP-${a['separado_id']}',
                _hora(a['created_at']),
                _t(a['cliente_nombre']).isEmpty ? '—' : _t(a['cliente_nombre']),
                _t(a['empleado_nombre']).isEmpty ? '—' : _t(a['empleado_nombre']).split(' ').first,
                _t(a['cuenta_nombre']).isNotEmpty
                    ? '${metodoLegible(_t(a['metodo_pago']))}\n${_t(a['cuenta_nombre'])}'
                    : metodoLegible(_t(a['metodo_pago'])),
                pesos(_n(a['monto'])),
              ],
          ],
          total: ['Total', '', '', '', '', pesos(rep.totalAbonos)],
        ),
      ],

      if (gastos.isNotEmpty) ...[
        c.seccion('Gastos', sub: '${gastos.length} registrados'),
        c.tabla(
          const [
            Col('Hora', ancho: .9),
            Col('Descripción', ancho: 3),
            Col('Categoría', ancho: 1.3),
            Col('Medio', ancho: 1.1),
            Col('Monto', ancho: 1.2, derecha: true),
          ],
          [
            for (final g in gastos)
              [
                _hora(g.createdAt),
                g.empleadoNombre.isEmpty ? g.descripcion : '${g.descripcion}\n${g.empleadoNombre}',
                g.categoria,
                metodoLegible(g.metodoPago),
                pesos(g.monto),
              ],
          ],
          total: ['Total', '', '', '', pesos(totalGastos)],
        ),
      ],

      c.totalGrande(gastos.isEmpty ? 'Vendido neto' : 'Neto menos gastos',
          gastos.isEmpty ? rep.totalNeto : resultado,
          antes: [
            ('Ventas', pesos(rep.totalDia)),
            if (impacto != 0) ('Cambios y devoluciones', _signo(impacto)),
            if (gastos.isNotEmpty) ('Gastos', '−${pesos(totalGastos)}'),
          ]),
      if (rep.cantidadAbonos > 0)
        c.nota('Los abonos a separados (${pesos(rep.totalAbonos)}) entraron a caja y no están sumados en las ventas.'),
    ],
  );
}
