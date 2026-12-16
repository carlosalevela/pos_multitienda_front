// Reportes en el computador: arma la lista con todo lo del día (ventas,
// abonos, bonos vendidos, cambios, gastos y anuladas) y los totales que se
// muestran alrededor. Sin widgets: solo datos, para poder probarlo solo.

import '../../../models/contabilidad_models.dart';

/// Qué es cada fila de la lista.
enum TipoMov { venta, abono, bono, cambio, gasto, anulada }

/// Una fila de la lista del día.
class Movimiento {
  final TipoMov tipo;
  final DateTime? hora;
  final String numero;
  final String quien;
  final String detalle;
  final String pagoTitulo;
  final String pagoSub;

  /// Forma de pago para el ícono: efectivo, tarjeta, transferencia, bono,
  /// mixto, anulada, gasto, credito.
  final String medio;

  /// Valor que se muestra (negativo: gasto o plata devuelta).
  final double valor;

  /// Con signo «+» (lo que se cobró en un cambio).
  final bool conMas;

  /// Cuentas por las que entró la plata (para filtrar desde «Por dónde
  /// entró la plata»).
  final Set<String> cuentas;

  /// La venta, el abono, la devolución o el gasto tal como llegó.
  final Object? origen;

  const Movimiento({
    required this.tipo,
    required this.hora,
    required this.numero,
    required this.quien,
    required this.detalle,
    required this.pagoTitulo,
    required this.pagoSub,
    required this.medio,
    required this.valor,
    this.conMas = false,
    this.cuentas = const {},
    this.origen,
  });

  String get tipoTexto => switch (tipo) {
        TipoMov.venta => 'Venta',
        TipoMov.abono => 'Abono separado',
        TipoMov.bono => 'Bono vendido',
        TipoMov.cambio => (origen is Map && _s((origen as Map)['tipo']) == 'devolucion') ? 'Devolución' : 'Cambio',
        TipoMov.gasto => 'Gasto',
        TipoMov.anulada => 'Anulada',
      };
}

/// Una cuenta en «Por dónde entró la plata».
class CuentaDia {
  final String nombre;

  /// efectivo, tarjeta, transferencia (para el ícono).
  final String medio;
  double total = 0;
  int ventas = 0, abonos = 0, bonos = 0, cambios = 0;
  CuentaDia(this.nombre, this.medio);

  String get detalle {
    String n(int c, String uno, String varios) => '$c ${c == 1 ? uno : varios}';
    final p = [
      if (ventas > 0) n(ventas, 'venta', 'ventas'),
      if (abonos > 0) n(abonos, 'abono', 'abonos'),
      if (bonos > 0) n(bonos, 'bono vendido', 'bonos vendidos'),
      if (cambios > 0) n(cambios, 'cambio', 'cambios'),
    ];
    if (p.isEmpty) return '';
    if (p.length == 1) return p.first;
    return '${p.sublist(0, p.length - 1).join(', ')} y ${p.last}';
  }
}

/// Una categoría en «Qué se vendió más hoy».
class CategoriaDia {
  final String nombre;
  double total = 0;
  double unidades = 0;
  int ventas = 0;
  CategoriaDia(this.nombre);
}

double _n(dynamic v) => v == null ? 0 : (double.tryParse(v.toString()) ?? 0);
String _s(dynamic v) => v?.toString().trim() ?? '';
DateTime? _h(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

String _pesos(num v) {
  final r = v.round();
  final t = r.abs().toString();
  final b = StringBuffer(r < 0 ? '-\$' : r'$');
  for (var i = 0; i < t.length; i++) {
    if (i > 0 && (t.length - i) % 3 == 0) b.write('.');
    b.write(t[i]);
  }
  return b.toString();
}

String _medioTexto(String m) => switch (m) {
      'efectivo' => 'Efectivo',
      'tarjeta' => 'Tarjeta',
      'transferencia' => 'Transferencia',
      'credito' => 'Fiado',
      'bono' => 'Bono',
      _ => m.isEmpty ? 'Efectivo' : '${m[0].toUpperCase()}${m.substring(1)}',
    };

/// Nombre de la cuenta en «Por dónde entró la plata».
String cuentaDe(String medio, String cuenta) {
  if (medio == 'efectivo' || medio.isEmpty) return 'Efectivo';
  if (cuenta.isNotEmpty) return cuenta;
  return medio == 'tarjeta' ? 'Datáfono' : 'Transferencia';
}

bool esBonoVendido(Map v) => v['bono_vendido'] != null;
bool _anulada(Map v) => _s(v['estado']) == 'anulada';

/// Lo que se llevó: «Blusa lino ×2, Collar perla».
String _lleva(Map v) {
  final d = v['detalles'] is List ? v['detalles'] as List : const [];
  final p = <String>[];
  for (final x in d) {
    if (x is! Map) continue;
    final c = _n(x['cantidad']);
    final nombre = _s(x['producto_nombre']);
    if (nombre.isEmpty) continue;
    p.add(c > 1 ? '$nombre ×${c == c.roundToDouble() ? c.toInt() : c}' : nombre);
  }
  return p.join(', ');
}

String _quien(String c) {
  if (c.isEmpty || c.toLowerCase() == 'consumidor final' || c == '—') return 'Consumidor final';
  return c;
}

/// Pedazos de plata de una venta: (medio, cuenta, monto). El bono no es
/// plata: va aparte.
List<(String, String, double)> partesVenta(Map v) {
  final metodo = _s(v['metodo_pago']);
  final cuenta = _s(v['cuenta_destino_nombre']);
  final pagos = v['pagos'] is List ? (v['pagos'] as List).whereType<Map>().toList() : const <Map>[];
  if (pagos.isNotEmpty && (metodo == 'mixto' || metodo.startsWith('bono'))) {
    return [
      for (final p in pagos)
        (_s(p['metodo']), _s(p['metodo']) == 'efectivo' ? '' : cuenta, _n(p['monto'])),
    ];
  }
  if (metodo == 'bono') return [('bono', '', _n(v['total']))];
  return [(metodo.isEmpty ? 'efectivo' : metodo, cuenta, _n(v['total']))];
}

Movimiento _deVenta(Map v) {
  final anulada = _anulada(v);
  final bono = esBonoVendido(v);
  final metodo = _s(v['metodo_pago']);
  final cuenta = _s(v['cuenta_destino_nombre']);
  final total = _n(v['total']);
  final partes = partesVenta(v);

  String titulo, sub, medio;
  if (anulada) {
    titulo = 'Anulada';
    sub = _s(v['empleado_nombre']).isEmpty ? 'Se anuló' : 'por ${_s(v['empleado_nombre'])}';
    medio = 'anulada';
  } else if (metodo == 'efectivo' || metodo.isEmpty) {
    final rec = _n(v['monto_recibido']);
    titulo = 'Efectivo';
    sub = rec > total + .5 ? 'Recibió ${_pesos(rec)}' : 'Exacto';
    medio = 'efectivo';
  } else if (metodo == 'tarjeta' || metodo == 'transferencia') {
    titulo = _medioTexto(metodo);
    sub = cuentaDe(metodo, cuenta);
    if (sub == titulo) sub = '';
    medio = metodo;
  } else if (metodo == 'credito') {
    titulo = 'Fiado';
    sub = 'Queda debiendo';
    medio = 'credito';
  } else {
    // Mixto o con bono: «Bono + efectivo», «Efectivo + tarjeta».
    final nombres = <String>[];
    final pedazos = <String>[];
    for (final (m, c, monto) in partes) {
      final t = _medioTexto(m);
      if (!nombres.contains(t)) nombres.add(t);
      final quien = m == 'bono'
          ? _s((v['bono_info'] as Map?)?['codigo']).isNotEmpty
              ? _s((v['bono_info'] as Map?)?['codigo'])
              : 'Bono'
          : m == 'efectivo'
              ? 'ef.'
              : cuentaDe(m, c);
      pedazos.add('$quien ${_pesos(monto)}');
    }
    nombres.sort((a, b) => a == 'Bono' ? -1 : (b == 'Bono' ? 1 : 0));
    titulo = nombres.isEmpty
        ? _medioTexto(metodo)
        : [nombres.first, ...nombres.skip(1).map((e) => e.toLowerCase())].join(' + ');
    sub = pedazos.join(' · ');
    medio = metodo.startsWith('bono') ? 'bono' : 'mixto';
  }

  final cuentas = <String>{
    if (!anulada)
      for (final (m, c, _) in partes)
        if (m != 'bono') cuentaDe(m, c),
  };

  final bonoCod = _s((v['bono_vendido'] as Map?)?['codigo']);
  return Movimiento(
    tipo: anulada ? TipoMov.anulada : (bono ? TipoMov.bono : TipoMov.venta),
    hora: _h(v['created_at']),
    numero: bono && bonoCod.isNotEmpty ? bonoCod : _s(v['numero_factura']),
    quien: _quien(_s(v['cliente_nombre'])),
    detalle: bono
        ? 'Bono de regalo · ${_s(v['numero_factura'])}'
        : (anulada && _s(v['observaciones']).isNotEmpty && !_s(v['observaciones']).startsWith('Bono'))
            ? _s(v['observaciones'])
            : _lleva(v),
    pagoTitulo: titulo,
    pagoSub: sub,
    medio: medio,
    valor: total,
    cuentas: cuentas,
    origen: v,
  );
}

/// El separado de un abono: la lista del día manda `separado_id`;
/// la del separado, `separado`.
String separadoDe(Map a) {
  final v = a['separado_id'] ?? a['separado'];
  return v?.toString().trim() ?? '';
}

Movimiento _deAbono(Map a) {
  final metodo = _s(a['metodo_pago']).isEmpty ? 'efectivo' : _s(a['metodo_pago']);
  final cuenta = _s(a['cuenta_nombre']);
  final sep = separadoDe(a);
  final emp = _s(a['empleado_nombre']);
  return Movimiento(
    tipo: TipoMov.abono,
    hora: _h(a['created_at']),
    numero: sep.isEmpty ? 'Abono' : 'SEP-$sep',
    quien: _quien(_s(a['cliente_nombre'])),
    detalle: emp.isEmpty ? 'Abono a su separado' : 'Abono a su separado · atendió $emp',
    pagoTitulo: _medioTexto(metodo),
    pagoSub: metodo == 'efectivo' ? 'Entró al cajón' : cuentaDe(metodo, cuenta),
    medio: metodo,
    valor: _n(a['monto']),
    cuentas: {cuentaDe(metodo, cuenta)},
    origen: a,
  );
}

Movimiento _deDevolucion(Map d) {
  final tipo = _s(d['tipo']);
  final tdif = _s(d['tipo_diferencia']);
  final dif = _n(d['diferencia']);
  final ref = _s(d['venta_numero']);
  final metodo = _s(d['metodo_pago_diferencia']).isEmpty ? 'efectivo' : _s(d['metodo_pago_diferencia']);
  final cuenta = _s(d['cuenta_destino_nombre']);
  final deRef = ref.isEmpty ? '' : ' de $ref';

  double valor;
  bool mas = false;
  String detalle, titulo, sub, medio = metodo;
  var cuentas = <String>{};
  if (tipo == 'devolucion') {
    final aBono = d['a_bono'] == true;
    final metDev = _s(d['metodo_devolucion']).isEmpty ? 'efectivo' : _s(d['metodo_devolucion']);
    valor = aBono ? 0 : -_n(d['total_devuelto']);
    detalle = 'Devolución$deRef';
    titulo = aBono ? 'A bono' : _medioTexto(metDev);
    sub = aBono ? 'Le quedó saldo a favor' : 'Le devolvimos la plata';
    medio = aBono ? 'bono' : metDev;
  } else if (tdif == 'cobrar') {
    valor = dif;
    mas = true;
    detalle = 'Cambio$deRef · pagó la diferencia';
    titulo = _medioTexto(metodo);
    sub = metodo == 'efectivo' ? 'Entró al cajón' : cuentaDe(metodo, cuenta);
    cuentas = {cuentaDe(metodo, cuenta)};
  } else if (tdif == 'devolver') {
    valor = -dif;
    detalle = 'Cambio$deRef · le devolvimos';
    titulo = _medioTexto(metodo);
    sub = 'Salió de la plata';
  } else {
    valor = 0;
    detalle = 'Cambio$deRef · mismo valor';
    titulo = 'Sin plata';
    sub = 'Cambio exacto';
    medio = 'cambio';
  }
  return Movimiento(
    tipo: TipoMov.cambio,
    hora: _h(d['created_at']),
    numero: 'DEV-${_s(d['id'])}',
    quien: _quien(_s(d['cliente_nombre'])),
    detalle: detalle,
    pagoTitulo: titulo,
    pagoSub: sub,
    medio: medio,
    valor: valor,
    conMas: mas && valor > 0,
    cuentas: cuentas,
    origen: d,
  );
}

Movimiento _deGasto(Gasto g) {
  final quien = g.descripcion.trim().isNotEmpty ? g.descripcion.trim() : (g.categoria.isEmpty ? 'Gasto' : g.categoria);
  final cat = g.categoria.isEmpty ? '' : '${g.categoria} · ';
  return Movimiento(
    tipo: TipoMov.gasto,
    hora: _h(g.createdAt),
    numero: 'Gasto',
    quien: quien,
    detalle: '${cat}lo sacó ${g.empleadoNombre}',
    pagoTitulo: _medioTexto(g.metodoPago),
    pagoSub: g.metodoPago == 'efectivo' ? 'Salió del cajón' : 'Salió de la cuenta',
    medio: 'gasto',
    valor: -g.monto,
    origen: g,
  );
}

/// Todo lo del día ya armado: la lista y los totales.
class ReporteDia {
  final List<Movimiento> movimientos;
  final List<Map<String, dynamic>> ventas;
  final List<Map<String, dynamic>> abonos;
  final List<Map<String, dynamic>> devoluciones;
  final List<Gasto> gastos;

  /// Bonos de otra tienda registrados ese día (es un dato: no es plata).
  final double otraTienda;
  final int otraTiendaCant;

  ReporteDia._(this.movimientos, this.ventas, this.abonos, this.devoluciones, this.gastos, this.otraTienda,
      this.otraTiendaCant);

  factory ReporteDia.armar({
    required List<Map<String, dynamic>> ventas,
    List<Map<String, dynamic>> abonos = const [],
    List<Map<String, dynamic>> devoluciones = const [],
    List<Gasto> gastos = const [],
    double otraTienda = 0,
    int otraTiendaCant = 0,
  }) {
    final devs = devoluciones.where((d) => _s(d['estado']) != 'cancelada').toList();
    final movs = <Movimiento>[
      ...ventas.map(_deVenta),
      ...abonos.map(_deAbono),
      ...devs.map(_deDevolucion),
      ...gastos.map(_deGasto),
    ]..sort((a, b) {
        final x = a.hora, y = b.hora;
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return y.compareTo(x);
      });
    return ReporteDia._(movs, ventas, abonos, devs, gastos, otraTienda, otraTiendaCant);
  }

  Iterable<Map<String, dynamic>> get _ventasReales =>
      ventas.where((v) => !_anulada(v) && !esBonoVendido(v));

  /// Lo vendido: ventas de productos (sin anuladas ni compras de bono).
  double get vendido => _ventasReales.fold(0.0, (s, v) => s + _n(v['total']));
  int get numVentas => _ventasReales.length;
  int get numAnuladas => ventas.where(_anulada).length;
  double get porVenta => numVentas == 0 ? 0 : vendido / numVentas;

  double get abonosTotal => abonos.fold(0.0, (s, a) => s + _n(a['monto']));
  int get numAbonos => abonos.length;

  double get gastosTotal => gastos.fold(0.0, (s, g) => s + g.monto);
  int get numGastos => gastos.length;

  Iterable<Map<String, dynamic>> get _bonosVendidos => ventas.where((v) => !_anulada(v) && esBonoVendido(v));
  double get bonosVendidos => _bonosVendidos.fold(0.0, (s, v) => s + _n(v['total']));
  int get numBonosVendidos => _bonosVendidos.length;

  /// Lo que se pagó con bonos (no es plata que entró).
  double get pagadoConBonos {
    var t = 0.0;
    for (final v in _ventasReales) {
      for (final (m, _, monto) in partesVenta(v)) {
        if (m == 'bono') t += monto;
      }
    }
    return t;
  }

  /// Cambios: lo cobrado menos lo devuelto en plata.
  double get cambiosNeto =>
      movimientos.where((m) => m.tipo == TipoMov.cambio).fold(0.0, (s, m) => s + m.valor);
  int get numCambios => devoluciones.length;

  /// Por dónde entró la plata: ventas, bonos vendidos, abonos y lo cobrado
  /// en cambios, por cuenta. El efectivo va primero si hubo.
  List<CuentaDia> get cuentas {
    final m = <String, CuentaDia>{};
    CuentaDia c(String medio, String cuenta) {
      final nombre = cuentaDe(medio, cuenta);
      return m.putIfAbsent(nombre, () => CuentaDia(nombre, medio == 'efectivo' || medio.isEmpty ? 'efectivo' : medio));
    }

    for (final v in ventas.where((v) => !_anulada(v))) {
      final bono = esBonoVendido(v);
      final vistas = <String>{};
      for (final (medio, cuenta, monto) in partesVenta(v)) {
        if (medio == 'bono' || medio == 'credito' || monto == 0) continue;
        final x = c(medio, cuenta)..total += monto;
        if (vistas.add(x.nombre)) bono ? x.bonos++ : x.ventas++;
      }
    }
    for (final a in abonos) {
      final metodo = _s(a['metodo_pago']).isEmpty ? 'efectivo' : _s(a['metodo_pago']);
      c(metodo, _s(a['cuenta_nombre']))
        ..total += _n(a['monto'])
        ..abonos += 1;
    }
    for (final d in devoluciones) {
      if (_s(d['tipo']) != 'cambio' || _s(d['tipo_diferencia']) != 'cobrar') continue;
      final metodo = _s(d['metodo_pago_diferencia']).isEmpty ? 'efectivo' : _s(d['metodo_pago_diferencia']);
      c(metodo, _s(d['cuenta_destino_nombre']))
        ..total += _n(d['diferencia'])
        ..cambios += 1;
    }
    final l = m.values.where((x) => x.total.abs() >= 1).toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    return l;
  }

  double get totalEntro => cuentas.fold(0.0, (s, c) => s + c.total);

  /// Qué se vendió más: por categoría, de mayor a menor plata. Si hay más
  /// de [max], las últimas se juntan en «Otras».
  List<CategoriaDia> categorias({int max = 3}) {
    final m = <String, CategoriaDia>{};
    for (final v in _ventasReales) {
      final vistas = <String>{};
      final d = v['detalles'] is List ? v['detalles'] as List : const [];
      for (final x in d) {
        if (x is! Map) continue;
        final nombre = _s(x['categoria_nombre']).isEmpty ? 'Sin categoría' : _s(x['categoria_nombre']);
        final c = m.putIfAbsent(nombre, () => CategoriaDia(nombre))
          ..total += _n(x['subtotal'])
          ..unidades += _n(x['cantidad']);
        if (vistas.add(nombre)) c.ventas++;
      }
    }
    final l = m.values.toList()..sort((a, b) => b.total.compareTo(a.total));
    if (l.length <= max) return l;
    final otras = CategoriaDia('Otras (${l.length - max + 1})');
    for (final c in l.skip(max - 1)) {
      otras
        ..total += c.total
        ..unidades += c.unidades
        ..ventas += c.ventas;
    }
    return [...l.take(max - 1), otras];
  }

  /// Cuántas filas hay de cada tipo (los cambios incluyen devoluciones).
  int cuantos(TipoMov? t) => t == null ? movimientos.length : movimientos.where((m) => m.tipo == t).length;

  /// La lista filtrada por tipo, por cuenta y por lo que se escribió.
  List<Movimiento> filtrar({TipoMov? tipo, String? cuenta, String texto = ''}) {
    final q = texto.trim().toLowerCase();
    return movimientos.where((m) {
      if (tipo != null && m.tipo != tipo) return false;
      if (cuenta != null && !m.cuentas.contains(cuenta)) return false;
      if (q.isNotEmpty &&
          !m.numero.toLowerCase().contains(q) &&
          !m.quien.toLowerCase().contains(q) &&
          !m.detalle.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
  }
}
