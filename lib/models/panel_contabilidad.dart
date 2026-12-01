// Panel de contabilidad del celular (día, mes o año), de
// GET /contabilidad/reportes/panel/. Ver contabilidad/panel.py en el servidor.

double _d(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? 0}') ?? 0.0;
int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? 0}') ?? 0;
List<Map<String, dynamic>> _l(dynamic v) =>
    (v as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

enum TipoPanel { dia, semana, mes, anio, rango }

String claveTipo(TipoPanel t) => switch (t) {
      TipoPanel.dia => 'dia',
      TipoPanel.semana => 'semana',
      TipoPanel.mes => 'mes',
      TipoPanel.anio => 'anio',
      TipoPanel.rango => 'rango',
    };

class ResultadoPanel {
  final double vendido, cambiosDevoluciones, costo, gastos, averias, ganancia;
  const ResultadoPanel({required this.vendido, required this.cambiosDevoluciones,
      required this.costo, required this.gastos, required this.averias, required this.ganancia});
  factory ResultadoPanel.fromJson(Map<String, dynamic> j) => ResultadoPanel(
        vendido: _d(j['vendido']), cambiosDevoluciones: _d(j['cambios_devoluciones']),
        costo: _d(j['costo']), gastos: _d(j['gastos']), averias: _d(j['averias']),
        ganancia: _d(j['ganancia']));
}

class PlataMedio {
  final String medio;
  /// ventas = de productos; bonos = compra de bonos por este medio.
  final double ventas, bonos, abonos, cambios, total;
  const PlataMedio(this.medio, this.ventas, this.abonos, this.cambios, this.total, {this.bonos = 0});
  factory PlataMedio.fromJson(Map<String, dynamic> j) => PlataMedio(
      '${j['medio']}', _d(j['ventas']), _d(j['abonos']), _d(j['cambios']), _d(j['total']),
      bonos: _d(j['bonos']));
}

class CierrePanel {
  final int id;
  final String fecha, empleado;
  final double diferencia;
  const CierrePanel(this.id, this.fecha, this.empleado, this.diferencia);
}

class PuntoEvolucion {
  /// Hora (día), día del mes (mes) o número de mes (año).
  final int clave;
  final double total;
  final int cantidad;
  // Solo en el año:
  final String nombre;
  final double cambios, gastos, ganancia;
  /// Semana y rango: el día.
  final DateTime? fecha;
  const PuntoEvolucion({required this.clave, required this.total, required this.cantidad,
      this.nombre = '', this.cambios = 0, this.gastos = 0, this.ganancia = 0, this.fecha});
  factory PuntoEvolucion.fromJson(Map<String, dynamic> j) => PuntoEvolucion(
        clave: _i(j['clave']),
        total: _d(j['total'] ?? j['vendido']),
        cantidad: _i(j['cantidad']),
        nombre: '${j['nombre'] ?? ''}',
        cambios: _d(j['cambios']),
        gastos: _d(j['gastos']),
        ganancia: _d(j['ganancia']),
        fecha: j['fecha'] == null ? null : DateTime.tryParse('${j['fecha']}'),
      );
}

class ProductoPanel {
  final String nombre;
  final double cantidad, vendido, ganancia, margen;
  final bool tieneCosto;
  const ProductoPanel(this.nombre, this.cantidad, this.vendido, this.ganancia, this.margen, this.tieneCosto);
}

class AlertaPanel {
  final String nivel, texto;
  const AlertaPanel(this.nivel, this.texto);
}

class PanelContabilidad {
  final TipoPanel tipo;
  final DateTime desde, hasta;
  final String etiqueta;
  final double vendido, ticket;
  final int numVentas;
  final String compEtiqueta;
  final double compVendido;
  final double? compPct;
  final ResultadoPanel resultado;
  final int porCada100;
  final List<PlataMedio> plata;
  /// bonos = bonos redimidos (productos pagados con bono).
  final double plataNueva, bonos, credito;
  /// Compra de bonos: plata que entró, no es venta todavía.
  final double bonosVendidos;
  final int bonosVendidosCantidad;
  final double efEntro, efGastos, efDevuelto, efEsperado;
  final int cierresTotal, cierresExactos, sobrantes, faltantes;
  final double sobranteTotal, faltanteTotal;
  final List<CierrePanel> cierres;
  final double abonosTotal;
  final int abonosCantidad;
  final List<Map<String, dynamic>> abonos;
  final int separadosCantidad;
  final double separadosTotal;
  final List<Map<String, dynamic>> separados;
  final int cambiosCantidad;
  final double cambiosEfecto, cambiosCobrado;
  final int devolucionesCantidad;
  final double devolucionesPlata;
  final List<Map<String, dynamic>> gastos;
  final List<PuntoEvolucion> evolucion;
  final List<ProductoPanel> productos;
  final List<Map<String, dynamic>> vendedores;
  final List<AlertaPanel> alertas;
  final List<Map<String, dynamic>> cajasAbiertas;

  const PanelContabilidad({
    required this.tipo, required this.desde, required this.hasta, required this.etiqueta,
    required this.vendido, required this.ticket, required this.numVentas,
    required this.compEtiqueta, required this.compVendido, required this.compPct,
    required this.resultado, required this.porCada100,
    required this.plata, required this.plataNueva, required this.bonos, required this.credito,
    this.bonosVendidos = 0, this.bonosVendidosCantidad = 0,
    required this.efEntro, required this.efGastos, required this.efDevuelto, required this.efEsperado,
    required this.cierresTotal, required this.cierresExactos, required this.sobrantes,
    required this.faltantes, required this.sobranteTotal, required this.faltanteTotal,
    required this.cierres, required this.abonosTotal, required this.abonosCantidad,
    required this.abonos, required this.separadosCantidad, required this.separadosTotal,
    required this.separados, required this.cambiosCantidad, required this.cambiosEfecto,
    required this.cambiosCobrado, required this.devolucionesCantidad, required this.devolucionesPlata,
    required this.gastos, required this.evolucion, required this.productos,
    required this.vendedores, required this.alertas, required this.cajasAbiertas,
  });

  factory PanelContabilidad.fromJson(Map<String, dynamic> j) {
    final comp = Map<String, dynamic>.from(j['comparativo'] as Map? ?? {});
    final ef = Map<String, dynamic>.from(j['cuadre_efectivo'] as Map? ?? {});
    final ci = Map<String, dynamic>.from(j['cierres'] as Map? ?? {});
    final ab = Map<String, dynamic>.from(j['abonos'] as Map? ?? {});
    final se = Map<String, dynamic>.from(j['separados'] as Map? ?? {});
    final ca = Map<String, dynamic>.from(j['cambios'] as Map? ?? {});
    final de = Map<String, dynamic>.from(j['devoluciones'] as Map? ?? {});
    final bv = Map<String, dynamic>.from(j['bonos_vendidos'] as Map? ?? {});
    return PanelContabilidad(
      tipo: switch ('${j['tipo']}') {
        'semana' => TipoPanel.semana, 'mes' => TipoPanel.mes, 'anio' => TipoPanel.anio,
        'rango' => TipoPanel.rango, _ => TipoPanel.dia },
      desde: DateTime.parse('${j['desde']}'),
      hasta: DateTime.parse('${j['hasta']}'),
      etiqueta: '${j['etiqueta'] ?? ''}',
      vendido: _d(j['vendido']),
      ticket: _d(j['ticket']),
      numVentas: _i(j['num_ventas']),
      compEtiqueta: '${comp['etiqueta'] ?? ''}',
      compVendido: _d(comp['vendido']),
      compPct: comp['pct'] == null ? null : _d(comp['pct']),
      resultado: ResultadoPanel.fromJson(Map<String, dynamic>.from(j['resultado'] as Map? ?? {})),
      porCada100: _i(j['por_cada_100']),
      plata: _l(j['plata']).map(PlataMedio.fromJson).toList(),
      plataNueva: _d(j['plata_nueva']),
      bonos: _d(j['bonos_redimidos'] ?? j['bonos']),
      bonosVendidos: _d(bv['total']),
      bonosVendidosCantidad: _i(bv['cantidad']),
      credito: _d(j['credito']),
      efEntro: _d(ef['entro']),
      efGastos: _d(ef['gastos']),
      efDevuelto: _d(ef['devuelto']),
      efEsperado: _d(ef['esperado']),
      cierresTotal: _i(ci['total']),
      cierresExactos: _i(ci['exactos']),
      sobrantes: _i(ci['sobrantes']),
      faltantes: _i(ci['faltantes']),
      sobranteTotal: _d(ci['sobrante_total']),
      faltanteTotal: _d(ci['faltante_total']),
      cierres: _l(ci['lista'])
          .map((c) => CierrePanel(_i(c['id']), '${c['fecha']}', '${c['empleado']}', _d(c['diferencia'])))
          .toList(),
      abonosTotal: _d(ab['total']),
      abonosCantidad: _i(ab['cantidad']),
      abonos: _l(ab['lista']),
      separadosCantidad: _i(se['cantidad']),
      separadosTotal: _d(se['total']),
      separados: _l(se['lista']),
      cambiosCantidad: _i(ca['cantidad']),
      cambiosEfecto: _d(ca['efecto']),
      cambiosCobrado: _d(ca['cobrado']),
      devolucionesCantidad: _i(de['cantidad']),
      devolucionesPlata: _d(de['plata']),
      gastos: _l(j['gastos']),
      evolucion: _l(j['evolucion']).map(PuntoEvolucion.fromJson).toList(),
      productos: _l(j['productos'])
          .map((p) => ProductoPanel('${p['nombre']}', _d(p['cantidad']), _d(p['vendido']),
              _d(p['ganancia']), _d(p['margen']), p['tiene_costo'] == true))
          .toList(),
      vendedores: _l(j['vendedores']),
      alertas: _l(j['alertas']).map((a) => AlertaPanel('${a['nivel']}', '${a['texto']}')).toList(),
      cajasAbiertas: _l(j['advertencia_cajas_abiertas']),
    );
  }
}
