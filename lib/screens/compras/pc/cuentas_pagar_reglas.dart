// lib/screens/compras/pc/cuentas_pagar_reglas.dart
//
// Cuentas por pagar compacta: lo que se debe a crédito, agrupado por
// proveedor, con lo vencido primero. Datos de `GET cuentas-pagar/`
// ({compras, por_recibir}).

enum FiltroDeuda { todo, vencidas, semana }

const nombresFiltroDeuda = {
  FiltroDeuda.todo: 'Todo lo que debes',
  FiltroDeuda.vencidas: 'Solo vencidas',
  FiltroDeuda.semana: 'Vence esta semana',
};

double _n(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime? _f(Object? v) => v == null ? null : DateTime.tryParse('$v');

/// Días que faltan para pagar (negativo = ya pasó). null si no tiene fecha.
int? diasParaPagar(Map<String, dynamic> c, DateTime hoy) {
  final v = _f(c['fecha_vencimiento']);
  return v == null ? null : _dia(v).difference(_dia(hoy)).inDays;
}

bool vencida(Map<String, dynamic> c, DateTime hoy) => (diasParaPagar(c, hoy) ?? 1) < 0;
bool venceEnSemana(Map<String, dynamic> c, DateTime hoy) {
  final d = diasParaPagar(c, hoy);
  return d != null && d >= 0 && d <= 7;
}

/// «hace 12 días», «hoy», «mañana», «en 5 días».
String cuandoVence(int dias) => switch (dias) {
      < -1 => 'hace ${-dias} días',
      -1 => 'ayer',
      0 => 'hoy',
      1 => 'mañana',
      _ => 'en $dias días',
    };

bool cumpleDeuda(Map<String, dynamic> c, FiltroDeuda f, String q, DateTime hoy) {
  final ok = switch (f) {
    FiltroDeuda.todo => true,
    FiltroDeuda.vencidas => vencida(c, hoy),
    FiltroDeuda.semana => venceEnSemana(c, hoy),
  };
  if (!ok) return false;
  final t = q.trim().toLowerCase();
  return t.isEmpty ||
      '${c['proveedor_nombre'] ?? ''}'.toLowerCase().contains(t) ||
      '${c['numero_orden'] ?? ''}'.toLowerCase().contains(t);
}

class GrupoDeuda {
  final Object? proveedorId;
  final String proveedor;
  final List<Map<String, dynamic>> compras;
  GrupoDeuda(this.proveedorId, this.proveedor, this.compras);

  double get total => compras.fold(0, (s, c) => s + _n(c['total']));
  int vencidas(DateTime hoy) => compras.where((c) => vencida(c, hoy)).length;

  /// La fecha para pagar más cercana (la más vieja si hay vencidas).
  DateTime? get proxima {
    DateTime? m;
    for (final c in compras) {
      final v = _f(c['fecha_vencimiento']);
      if (v != null && (m == null || v.isBefore(m))) m = v;
    }
    return m;
  }
}

/// Agrupa por proveedor. Primero los que tienen vencidas; luego por la fecha
/// más cercana. Dentro de cada uno, por fecha para pagar.
List<GrupoDeuda> agruparDeudas(List<Map<String, dynamic>> compras, DateTime hoy) {
  final por = <Object?, GrupoDeuda>{};
  for (final c in compras) {
    por.putIfAbsent(c['proveedor_id'], () => GrupoDeuda(c['proveedor_id'], '${c['proveedor_nombre'] ?? ''}', [])).compras.add(c);
  }
  final lejos = DateTime(9999);
  for (final g in por.values) {
    g.compras.sort((a, b) => (_f(a['fecha_vencimiento']) ?? lejos).compareTo(_f(b['fecha_vencimiento']) ?? lejos));
  }
  return por.values.toList()
    ..sort((a, b) {
      final v = (b.vencidas(hoy) > 0 ? 1 : 0) - (a.vencidas(hoy) > 0 ? 1 : 0);
      if (v != 0) return v;
      return (a.proxima ?? lejos).compareTo(b.proxima ?? lejos);
    });
}

({
  double debes, int ordenes, int proveedores,
  double vencido, int nVencidas, int? masVieja,
  double semana, int nSemana, DateTime? primeraSemana,
  double enCamino, int nEnCamino,
}) numerosDeudas(List<Map<String, dynamic>> compras, List<Map<String, dynamic>> porRecibir, DateTime hoy) {
  var debes = 0.0, venc = 0.0, sem = 0.0;
  var nv = 0, ns = 0;
  int? vieja;
  DateTime? primera;
  final provs = <Object?>{};
  for (final c in compras) {
    final t = _n(c['total']);
    debes += t;
    provs.add(c['proveedor_id']);
    final d = diasParaPagar(c, hoy);
    if (d != null && d < 0) {
      venc += t;
      nv++;
      if (vieja == null || -d > vieja) vieja = -d;
    } else if (venceEnSemana(c, hoy)) {
      sem += t;
      ns++;
      final v = _f(c['fecha_vencimiento'])!;
      if (primera == null || v.isBefore(primera)) primera = v;
    }
  }
  return (
    debes: debes, ordenes: compras.length, proveedores: provs.length,
    vencido: venc, nVencidas: nv, masVieja: vieja,
    semana: sem, nSemana: ns, primeraSemana: primera,
    enCamino: porRecibir.fold(0.0, (s, c) => s + _n(c['total'])), nEnCamino: porRecibir.length,
  );
}
