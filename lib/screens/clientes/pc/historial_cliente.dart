import '../../../models/devolucion_model.dart';
import '../../../models/separado.dart';
import '../../../services/cliente_service.dart';
import '../../../services/devoluciones_service.dart';
import '../../../services/venta_service.dart';
import '../../login/cielo_del_dia.dart' show horaCorta;
import 'comun_clientes_pc.dart';

/// Todo lo que ha pasado con un cliente: compras, separados (con sus abonos),
/// cambios y lo que tiene fiado.
class HistorialCliente {
  /// Ventas como las da `/ventas/lista/`.
  final List<Map<String, dynamic>> ventas;
  final List<Separado> separados;
  final List<DevolucionModel> devoluciones;

  /// Ventas fiadas, como las da `/clientes/{id}/creditos/` (`ventas`).
  final List<Map<String, dynamic>> fiados;
  final double deudaFiado;

  const HistorialCliente({
    this.ventas = const [],
    this.separados = const [],
    this.devoluciones = const [],
    this.fiados = const [],
    this.deudaFiado = 0,
  });

  List<Separado> get separadosActivos {
    final l = separados.where((s) => s.estado == 'activo' && s.saldoPendiente > 0).toList();
    l.sort((a, b) => (a.fechaLimite ?? '9').compareTo(b.fechaLimite ?? '9'));
    return l;
  }

  List<Map<String, dynamic>> get fiadosPendientes =>
      fiados.where((f) => _n(f['saldo_pendiente']) > 0).toList();

  double get debeSeparados => separadosActivos.fold(0.0, (s, e) => s + e.saldoPendiente);
  double get debeTotal => debeSeparados + deudaFiado;

  List<Map<String, dynamic>> get compras => ventas.where((v) => v['estado'] != 'anulada').toList();

  double get totalComprado => compras.fold(0.0, (s, v) => s + _n(v['total']));

  /// Quién lo atiende más (el nombre, solo el primero).
  String? get atiendeMas {
    final cuenta = <String, int>{};
    for (final v in compras) {
      final n = '${v['empleado_nombre'] ?? ''}'.trim();
      if (n.isEmpty) continue;
      final primero = n.split(' ').first;
      cuenta[primero] = (cuenta[primero] ?? 0) + 1;
    }
    if (cuenta.isEmpty) return null;
    return (cuenta.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  }

  /// Las 2 categorías que más compra.
  List<String> get gustos {
    final cuenta = <String, double>{};
    for (final v in compras) {
      for (final d in (v['detalles'] as List? ?? const [])) {
        final c = '${(d as Map)['categoria_nombre'] ?? ''}'.trim();
        if (c.isEmpty) continue;
        cuenta[c] = (cuenta[c] ?? 0) + _n(d['cantidad']).clamp(1, 999);
      }
    }
    final l = cuenta.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return l.take(2).map((e) => e.key.toLowerCase()).toList();
  }

  /// El método con que paga casi siempre (60 % o más de las veces).
  String? get metodoFavorito {
    final cuenta = <String, int>{};
    for (final v in compras) {
      final m = '${v['metodo_pago'] ?? ''}';
      if (m.isEmpty) continue;
      cuenta[m] = (cuenta[m] ?? 0) + 1;
    }
    if (cuenta.isEmpty) return null;
    final top = (cuenta.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first;
    return top.value / compras.length >= .6 ? top.key : null;
  }
}

double _n(Object? v) => double.tryParse('${v ?? 0}') ?? 0;

/// Pide todo a la vez. Si algo falla, lanza el error (se muestra «no se pudo
/// cargar» en vez de un historial vacío que parece real).
Future<HistorialCliente> cargarHistorialCliente(int clienteId) async {
  final ventas = VentaService().listarVentas(clienteId: clienteId, lanzarError: true);
  final separados = ClienteService().getSeparados(clienteId: clienteId);
  final devoluciones = DevolucionesService().getDevoluciones(clienteId: clienteId);
  final creditos = VentaService().getCreditosCliente(clienteId);
  final c = await creditos;
  final datos = c['success'] == true && c['data'] is Map ? Map<String, dynamic>.from(c['data'] as Map) : const <String, dynamic>{};
  return HistorialCliente(
    ventas: await ventas,
    separados: await separados,
    devoluciones: (await devoluciones).where((d) => d.estado != 'cancelada').toList(),
    fiados: [for (final f in (datos['ventas'] as List? ?? const [])) Map<String, dynamic>.from(f as Map)],
    deudaFiado: _n(datos['deuda_total']),
  );
}

enum TipoEvento { compra, abono, separado, cambio }

/// Una línea del historial.
class EventoCliente {
  final TipoEvento tipo;
  final DateTime fecha;
  final String titulo;
  /// Lo que va al lado del título: «2 dic · Jean bota recta».
  final String detalle;
  /// «$89.900», «+ $35.000»…
  final String monto;
  /// Productos (cantidad, nombre, valor) al abrirlo.
  final List<(String, String, String)> lineas;
  /// Lo de abajo al abrirlo: «Pagó en efectivo · FAC-00064 · la atendió Viviana».
  final List<String> pie;
  final bool anulado;
  final bool fiado;

  const EventoCliente({
    required this.tipo,
    required this.fecha,
    required this.titulo,
    required this.detalle,
    required this.monto,
    this.lineas = const [],
    this.pie = const [],
    this.anulado = false,
    this.fiado = false,
  });
}

String _cant(double c) => c == c.roundToDouble() ? c.toInt().toString() : c.toString();

String _productos(List<String> nombres) {
  final l = nombres.where((n) => n.trim().isNotEmpty).toList();
  if (l.isEmpty) return '';
  if (l.length == 1) return l.first;
  if (l.length == 2) return '${l[0]} + ${l[1]}';
  return '${l.first} y ${l.length - 1} más';
}

String _quien(String? n) {
  final t = (n ?? '').trim();
  return t.isEmpty || t == 'Sin empleado' ? '' : t.split(' ').first;
}

/// Todo el historial, del más nuevo al más viejo.
List<EventoCliente> eventosDe(HistorialCliente h, DateTime hoy) {
  final out = <EventoCliente>[];
  final hoyDia = soloDia(hoy);

  String cuando(DateTime f, String resto) {
    final pre = soloDia(f) == hoyDia ? horaCorta(f) : fechaCortaPc(f, hoy);
    return resto.isEmpty ? pre : '$pre · $resto';
  }

  for (final v in h.ventas) {
    final f = DateTime.tryParse('${v['created_at'] ?? ''}')?.toLocal();
    if (f == null) continue;
    final det = [for (final d in (v['detalles'] as List? ?? const [])) Map<String, dynamic>.from(d as Map)];
    final nombres = [for (final d in det) '${d['producto_nombre'] ?? ''}'];
    final anulada = v['estado'] == 'anulada';
    final fiado = v['a_credito'] == true;
    final esHoy = soloDia(f) == hoyDia;
    final resto = esHoy
        ? '${det.length} producto${det.length == 1 ? '' : 's'}'
        : _productos(nombres);
    final metodo = '${v['metodo_pago'] ?? ''}';
    final pagos = [for (final p in (v['pagos'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];
    final comoPago = fiado
        ? 'Quedó fiada'
        : pagos.length > 1
            ? 'Pagó en ${pagos.map((p) => '${nombreMetodo('${p['metodo']}')} ${pesosPc(_n(p['monto']))}').join(' + ')}'
            : 'Pagó en ${nombreMetodo(metodo)}';
    final atendio = _quien(v['empleado_nombre'] as String?);
    out.add(EventoCliente(
      tipo: TipoEvento.compra,
      fecha: f,
      titulo: anulada ? 'Compra anulada' : (fiado ? 'Compra fiada' : 'Compra'),
      detalle: cuando(f, resto),
      monto: pesosPc(_n(v['total'])),
      anulado: anulada,
      fiado: fiado,
      lineas: [
        for (final d in det)
          (_cant(_n(d['cantidad'])), '${d['producto_nombre'] ?? ''}', pesosPc(_n(d['subtotal']))),
      ],
      pie: [
        comoPago,
        [
          if ('${v['numero_factura'] ?? ''}'.isNotEmpty) '${v['numero_factura']}',
          if (atendio.isNotEmpty) 'la atendió $atendio',
        ].join(' · '),
      ].where((t) => t.isNotEmpty).toList(),
    ));
  }

  for (final s in h.separados) {
    final nombres = _productos([for (final d in s.detalles) d.productoNombre]);
    final estado = switch (s.estado) {
      'activo' => s.fechaLimite == null ? '' : 'vence ${_fechaLimite(s.fechaLimite!, hoy)}',
      'cancelado' => 'cancelado',
      _ => 'ya lo pagó',
    };
    out.add(EventoCliente(
      tipo: TipoEvento.separado,
      fecha: s.createdAt.toLocal(),
      titulo: s.estado == 'cancelado' ? 'Separado cancelado' : 'Separó',
      detalle: cuando(s.createdAt.toLocal(), [nombres, estado].where((t) => t.isNotEmpty).join(' · ')),
      monto: pesosPc(s.total),
      anulado: s.estado == 'cancelado',
      lineas: [for (final d in s.detalles) (_cant(d.cantidad), d.productoNombre, pesosPc(d.subtotal))],
      pie: [
        'Ha pagado ${pesosPc(s.abonoAcumulado)} de ${pesosPc(s.total)}'
            '${s.estado == 'activo' && s.saldoPendiente > 0 ? ' · debe ${pesosPc(s.saldoPendiente)}' : ''}',
        if (_quien(s.empleadoNombre).isNotEmpty) 'lo separó ${_quien(s.empleadoNombre)}',
      ],
    ));
    for (final a in s.abonos) {
      final f = a.createdAt.toLocal();
      out.add(EventoCliente(
        tipo: TipoEvento.abono,
        fecha: f,
        titulo: 'Abono al separado',
        detalle: cuando(f, nombres),
        monto: '+ ${pesosPc(a.monto)}',
        pie: [
          'Pagó en ${nombreMetodo(a.metodoPago)}'
              '${_quien(a.empleadoNombre).isNotEmpty ? ' · lo recibió ${_quien(a.empleadoNombre)}' : ''}',
        ],
      ));
    }
  }

  for (final d in h.devoluciones) {
    final f = d.createdAt.toLocal();
    final cambio = d.tipo == 'cambio';
    final llevo = _productos([for (final x in d.detalles) x.productoNombre]);
    final nuevo = _productos([for (final x in d.reemplazos) x.productoNombre]);
    final dif = d.diferencia ?? 0;
    out.add(EventoCliente(
      tipo: TipoEvento.cambio,
      fecha: f,
      titulo: cambio ? 'Cambio' : 'Devolución',
      detalle: cuando(f, cambio && nuevo.isNotEmpty ? '$llevo por $nuevo' : llevo),
      monto: cambio
          ? (dif.abs() < 1 ? r'$0' : '${d.tipoDiferencia == 'cobrar' ? '+' : '−'} ${pesosPc(dif.abs())}')
          : '− ${pesosPc(d.totalDevuelto)}',
      lineas: [
        for (final x in d.detalles) (_cant(x.cantidad), 'Trajo: ${x.productoNombre}', pesosPc(x.subtotal)),
        for (final x in d.reemplazos) (_cant(x.cantidad), 'Se llevó: ${x.productoNombre}', pesosPc(x.subtotal)),
      ],
      pie: [
        [
          if (d.ventaNumero.isNotEmpty) 'De la ${d.ventaNumero}',
          if (_quien(d.empleadoNombre).isNotEmpty) 'lo hizo ${_quien(d.empleadoNombre)}',
        ].join(' · '),
      ].where((t) => t.isNotEmpty).toList(),
    ));
  }

  out.sort((a, b) => b.fecha.compareTo(a.fecha));
  return out;
}

String _fechaLimite(String iso, DateTime hoy) {
  final f = DateTime.tryParse(iso);
  return f == null ? iso : fechaCortaPc(f, hoy);
}

/// «$1.234.500».
String pesosPc(double v) {
  final n = v.round().abs().toString();
  final b = StringBuffer(v.round() < 0 ? '-\$' : r'$');
  for (var i = 0; i < n.length; i++) {
    if (i > 0 && (n.length - i) % 3 == 0) b.write('.');
    b.write(n[i]);
  }
  return b.toString();
}
