// lib/screens/caja/caja_tiendas_escritorio.dart
//
// «Caja de las tiendas» para el administrador en el computador:
// qué cajas están abiertas ahora, cómo cerraron y qué faltantes revisar.
import 'package:flutter/material.dart';

import '../../core/dashboard_cache.dart';
import '../../services/caja_service.dart';
import '../../services/tienda_service.dart';
import '../admin_inicio/dock_escritorio.dart' show IconoModulo;
import 'caja_dashboard_admin.dart' show mostrarHistorialCierres;
import 'widgets/caja_estilo.dart';

class CajaTiendasEscritorio extends StatefulWidget {
  /// Para las pruebas: la hora de «ahora».
  final DateTime? ahora;
  const CajaTiendasEscritorio({super.key, this.ahora});

  @override
  State<CajaTiendasEscritorio> createState() => _CajaTiendasEscritorioState();
}

class _CajaTiendasEscritorioState extends State<CajaTiendasEscritorio> {
  final _svc = CajaService();

  String _periodo = 'mensual';
  int? _tiendaId;
  bool _cargando = true;
  String? _error;

  List<Map<String, dynamic>> _tiendas = [];
  Map<String, dynamic> _kpis = {};
  List<Map<String, dynamic>> _alertas = [];
  List<Map<String, dynamic>> _abiertas = [];
  List<Map<String, dynamic>> _cerradas = [];

  DateTime get _ahora => widget.ahora ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = _kpis.isEmpty;
      _error = null;
    });
    cajaTiendasCache ??= await TiendaService().getTiendasSimple();
    final res = await Future.wait([
      _svc.getDashboardCaja(periodo: _periodo, tiendaId: _tiendaId),
      _svc.getHistorialSesiones(estado: 'abierta', tiendaId: _tiendaId, limit: 50),
      _svc.getHistorialSesiones(estado: 'cerrada', tiendaId: _tiendaId, limit: 40),
    ]);
    if (!mounted) return;
    final dash = res[0];
    if (dash['success'] != true) {
      setState(() {
        _cargando = false;
        _error = dash['error']?.toString() ?? 'No se pudo cargar la caja de las tiendas.';
      });
      return;
    }
    final d = Map<String, dynamic>.from(dash['data'] as Map);
    setState(() {
      _cargando = false;
      _tiendas = cajaTiendasCache ?? [];
      _kpis = Map<String, dynamic>.from(d['kpis'] as Map? ?? {});
      _alertas = List<Map<String, dynamic>>.from(d['alertas_faltantes'] ?? []);
      _abiertas = List<Map<String, dynamic>>.from(res[1]['items'] as List);
      _cerradas = List<Map<String, dynamic>>.from(res[2]['items'] as List);
    });
  }

  void _cambiar({String? periodo, int? tienda, bool todas = false}) {
    setState(() {
      if (periodo != null) _periodo = periodo;
      if (todas) _tiendaId = null;
      if (tienda != null) _tiendaId = tienda;
    });
    _cargar();
  }

  DateTime get _inicioPeriodo {
    final hoy = DateTime(_ahora.year, _ahora.month, _ahora.day);
    return _periodo == 'semanal' ? hoy.subtract(Duration(days: hoy.weekday - 1)) : DateTime(hoy.year, hoy.month);
  }

  String get _textoPeriodo => _periodo == 'semanal' ? 'esta semana' : 'este mes';

  /// Faltantes cerrados dentro del periodo elegido.
  List<Map<String, dynamic>> get _faltantes {
    final desde = _inicioPeriodo;
    return [
      for (final a in _alertas)
        if ((fechaDe('${a['fecha_cierre'] ?? a['fecha'] ?? ''}') ?? DateTime(2000)).isAfter(desde)) a,
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: CJ.fondo,
      child: _cargando
          ? const Center(child: CircularProgressIndicator(color: CJ.verde))
          : _error != null
              ? _vistaError()
              : SingleChildScrollView(
                  key: const Key('caja_tiendas'),
                  padding: const EdgeInsets.fromLTRB(40, 22, 40, 24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _cabecera(),
                    const SizedBox(height: 16),
                    _cifras(),
                    const SizedBox(height: 14),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(flex: 100, child: _cajasAhora()),
                      const SizedBox(width: 14),
                      Expanded(flex: 115, child: _ultimosCierres()),
                      const SizedBox(width: 14),
                      Expanded(flex: 85, child: _faltantesPorRevisar()),
                    ]),
                  ]),
                ),
    );
  }

  Widget _vistaError() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const IconoModulo(icono: 'caja', fondo: Color(0xFFCCFBF1), tam: 56),
          const SizedBox(height: 14),
          Text(_error!, style: ct(14, color: CJ.tinta2)),
          const SizedBox(height: 14),
          BotonBorde('Reintentar', icono: Icons.refresh_rounded, color: CJ.verde, onTap: _cargar),
        ]),
      );

  // ── Encabezado con filtros ──
  Widget _cabecera() {
    final nombreTienda = _tiendaId == null
        ? 'Todas las tiendas'
        : '${_tiendas.firstWhere((t) => t['id'] == _tiendaId, orElse: () => {'nombre': 'Tienda'})['nombre']}';
    Widget opcion(String valor, String texto) {
      final sel = _periodo == valor;
      return InkWell(
        key: Key('periodo_$valor'),
        onTap: sel ? null : () => _cambiar(periodo: valor),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(color: sel ? CJ.verde : null, borderRadius: BorderRadius.circular(8)),
          child: Text(texto, style: ct(13, w: sel ? FontWeight.w700 : FontWeight.w600, color: sel ? CJ.blanco : CJ.tinta2)),
        ),
      );
    }

    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      const IconoModulo(icono: 'caja', fondo: Color(0xFFCCFBF1), tam: 48),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Caja de las tiendas', style: ct(26, w: FontWeight.w800, color: CJ.oscuro, ls: -.4, h: 1.15)),
          const SizedBox(height: 3),
          Text('Qué cajas están abiertas, cómo cerraron y qué faltantes revisar',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(13.5, color: CJ.tinta2)),
        ]),
      ),
      const SizedBox(width: 12),
      if (_tiendas.length > 1) ...[
        PopupMenuButton<int>(
          key: const Key('caja_filtro_tienda'),
          tooltip: 'Elegir tienda',
          color: CJ.blanco,
          onSelected: (id) => id == -1 ? _cambiar(todas: true) : _cambiar(tienda: id),
          itemBuilder: (_) => [
            PopupMenuItem(value: -1, child: Text('Todas las tiendas', style: ct(13.5))),
            for (final t in _tiendas)
              PopupMenuItem(value: t['id'] as int, child: Text('${t['nombre']}', style: ct(13.5))),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: CJ.blanco,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: CJ.borde2),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(nombreTienda, style: ct(13.5, w: FontWeight.w600)),
              const SizedBox(width: 8),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: CJ.tinta2),
            ]),
          ),
        ),
        const SizedBox(width: 10),
      ],
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: CJ.blanco,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: CJ.borde2),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          opcion('semanal', 'Esta semana'),
          opcion('mensual', 'Este mes'),
        ]),
      ),
      const SizedBox(width: 6),
      IconButton(
        tooltip: 'Actualizar',
        onPressed: _cargar,
        icon: const Icon(Icons.refresh_rounded, color: CJ.verde),
      ),
    ]);
  }

  // ── Las tres cifras de arriba ──
  Widget _cifras() {
    double valor(String k) => _num(_kpis[k]);
    final faltante = valor('total_discrepancias');
    final nTiendas = (_kpis['num_tiendas_con_faltante'] as num?)?.toInt() ?? 0;
    final nCierres = _faltantes.length;
    final cuantas = _tiendaId != null ? 'en esta tienda' : 'en ${_tiendas.isEmpty ? 'las' : 'las ${_tiendas.length}'} tiendas';

    Widget cifra(String icono, Color fondo, String nombre, double valor, String detalle, {Color? colorDetalle}) =>
        Expanded(
          child: TarjetaCaja(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                IconoModulo(icono: icono, fondo: fondo, tam: 44),
                const SizedBox(width: 12),
                Expanded(child: Text(nombre, style: ct(13.5, w: FontWeight.w700, color: CJ.tinta2))),
              ]),
              const SizedBox(height: 14),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(plata(valor), style: ct(30, w: FontWeight.w800, ls: -.6)),
              ),
              const SizedBox(height: 4),
              Text(detalle, style: ct(13, color: colorDetalle ?? CJ.tinta2)),
            ]),
          ),
        );

    return Row(children: [
      cifra('vender', const Color(0xFFD1FAE5), 'Vendido $_textoPeriodo', valor('total_cash_flow'), cuantas),
      const SizedBox(width: 14),
      cifra('caja', const Color(0xFFCCFBF1), 'Faltantes $_textoPeriodo', faltante,
          faltante == 0
              ? 'todos los cierres cuadraron o sobró'
              : 'en $nTiendas tienda${nTiendas == 1 ? '' : 's'}'
                  '${nCierres > 0 ? ' · $nCierres cierre${nCierres == 1 ? '' : 's'}' : ''}',
          colorDetalle: faltante == 0 ? CJ.verde : CJ.ambar2),
      const SizedBox(width: 14),
      cifra('contabilidad', const Color(0xFFFEF3C7), 'Quedó este mes', valor('net_profit'),
          'lo vendido menos los gastos'),
    ]);
  }

  // ── Cajas ahora: una tarjetita por tienda ──
  Widget _cajasAhora() {
    final tiendas = _tiendaId == null ? _tiendas : _tiendas.where((t) => t['id'] == _tiendaId).toList();
    Map<String, dynamic>? abiertaDe(int id) {
      for (final s in _abiertas) {
        if (s['tienda'] == id) return s;
      }
      return null;
    }

    Map<String, dynamic>? ultimoCierreDe(int id) {
      for (final s in _cerradas) {
        if (s['tienda'] == id) return s;
      }
      return null;
    }

    final tarjetas = [
      for (final t in tiendas)
        _TarjetaTienda(
          key: Key('tienda_caja_${t['id']}'),
          nombre: '${t['nombre']}',
          abierta: abiertaDe(t['id'] as int),
          ultimoCierre: ultimoCierreDe(t['id'] as int),
          ahora: _ahora,
        ),
    ];
    final abiertas = tiendas.where((t) => abiertaDe(t['id'] as int) != null).length;

    return SeccionCaja(
      titulo: 'Cajas ahora',
      derecha: Text('$abiertas abierta${abiertas == 1 ? '' : 's'} de ${tiendas.length}', style: ct(12.5, color: CJ.gris2)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: tarjetas.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(8),
                child: Text('No hay tiendas para mostrar.', style: ct(13, color: CJ.gris2)),
              )
            : Column(children: [
                for (var i = 0; i < tarjetas.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: 10),
                  IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: tarjetas[i]),
                      const SizedBox(width: 10),
                      Expanded(child: i + 1 < tarjetas.length ? tarjetas[i + 1] : const SizedBox()),
                    ]),
                  ),
                ],
              ]),
      ),
    );
  }

  // ── Últimos cierres, agrupados por día ──
  Widget _ultimosCierres() {
    final lista = _cerradas.take(5).toList();
    var ok = 0, falto = 0, sobro = 0;
    for (final s in lista) {
      final d = _num(s['diferencia']);
      if (d.abs() < 1) {
        ok++;
      } else if (d < 0) {
        falto++;
      } else {
        sobro++;
      }
    }
    final filas = <Widget>[];
    String? diaPrevio;
    for (final s in lista) {
      final cerro = fechaDe('${s['fecha_cierre'] ?? s['fecha_apertura'] ?? ''}');
      final dia = cerro == null ? '' : cuandoCerro(cerro, ahora: _ahora).split(' · ').first.toUpperCase();
      if (dia != diaPrevio) {
        filas.add(Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 2),
          child: Text(dia, style: ct(11, w: FontWeight.w800, color: CJ.gris2, ls: .8)),
        ));
        diaPrevio = dia;
      }
      filas.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: _FilaCierre(
          key: Key('cierre_${s['id']}'),
          tienda: '${s['tienda_nombre'] ?? 'Tienda'}',
          persona: '${s['empleado_nombre'] ?? ''}',
          detalle: '${cerro == null ? '' : '${horaCorta(cerro)} · '}vendió ${plata(_num(s['ventas_total']))}',
          diferencia: _num(s['diferencia']),
          onTap: () => mostrarHistorialCierres(context, tiendaId: _tiendaId, abrirId: s['id'] as int),
        ),
      ));
    }

    final total = ok + falto + sobro;
    return SeccionCaja(
      titulo: 'Últimos cierres',
      derecha: InkWell(
        key: const Key('cierres_ver_todos'),
        onTap: () => mostrarHistorialCierres(context, tiendaId: _tiendaId),
        child: Text('Ver todos los cierres →', style: ct(12.5, w: FontWeight.w700, color: CJ.verde)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: lista.isEmpty
            ? Text('Todavía no hay cierres.', style: ct(13, color: CJ.gris2))
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: CJ.linea, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: SizedBox(
                          height: 8,
                          child: Row(children: [
                            for (final (n, c) in [(ok, const Color(0xFF059669)), (falto, const Color(0xFFF59E0B)), (sobro, const Color(0xFF38BDF8))])
                              if (n > 0) Expanded(flex: n, child: ColoredBox(color: c, child: const SizedBox.expand())),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: '$ok cuadr${ok == 1 ? 'ó' : 'aron'}', style: ct(12, w: FontWeight.w700, color: CJ.verde)),
                      TextSpan(text: ' · $falto faltó · $sobro sobró'),
                    ]), style: ct(12, color: CJ.tinta2)),
                  ]),
                ),
                if (total > 0) ...filas,
              ]),
      ),
    );
  }

  // ── Faltantes por revisar ──
  Widget _faltantesPorRevisar() {
    final lista = _faltantes;
    final total = (_kpis['total_discrepancias'] as num?)?.toDouble() ?? 0;
    final porTienda = <String, double>{};
    for (final a in lista) {
      porTienda['${a['tienda']}'] = (porTienda['${a['tienda']}'] ?? 0) + _num(a['diferencia']).abs();
    }
    final orden = porTienda.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final mayor = orden.isEmpty ? 1.0 : orden.first.value;

    return SeccionCaja(
      titulo: 'Faltantes por revisar',
      derecha: Text(_textoPeriodo, style: ct(12.5, color: CJ.gris2)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: lista.isEmpty && total == 0
            ? Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: CJ.verdeFondo, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  const Text('🎉', style: TextStyle(fontSize: 24)),
                  const SizedBox(width: 12),
                  Expanded(child: Text('No faltó plata en ningún cierre $_textoPeriodo.',
                      style: ct(13.5, w: FontWeight.w600, color: CJ.verde))),
                ]),
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFFEF3C7), Color(0xFFFFFBEB)]),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(children: [
                    const Text('⚠️', style: TextStyle(fontSize: 24)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(plata(total), style: ct(22, w: FontWeight.w800, color: CJ.ambar2, ls: -.4)),
                        ),
                        Text('faltó en ${lista.length} cierre${lista.length == 1 ? '' : 's'} $_textoPeriodo',
                            style: ct(12, color: CJ.ambar)),
                      ]),
                    ),
                  ]),
                ),
                if (orden.length > 1) ...[
                  const SizedBox(height: 12),
                  for (final e in orden.take(4)) ...[
                    Row(children: [
                      Expanded(child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: ct(12.5, w: FontWeight.w700))),
                      Text('−${plata(e.value)}', style: ct(12.5, w: FontWeight.w800, color: CJ.ambar2)),
                    ]),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (e.value / mayor).clamp(0.04, 1.0),
                        minHeight: 7,
                        backgroundColor: CJ.ambarFondo,
                        color: const Color(0xFFF59E0B),
                      ),
                    ),
                    const SizedBox(height: 9),
                  ],
                ] else
                  const SizedBox(height: 6),
                for (final a in lista.take(5))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: _FilaFaltante(
                      key: Key('faltante_${a['sesion_id']}'),
                      tienda: '${a['tienda']}',
                      persona: '${a['empleado'] ?? ''}',
                      cuando: _cuandoFalto(a),
                      valor: _num(a['diferencia']).abs(),
                      onTap: () => mostrarHistorialCierres(context, tiendaId: _tiendaId, abrirId: a['sesion_id'] as int),
                    ),
                  ),
              ]),
      ),
    );
  }

  String _cuandoFalto(Map<String, dynamic> a) {
    final d = fechaDe('${a['fecha_cierre'] ?? a['fecha'] ?? ''}');
    if (d == null) return '';
    final dia = cuandoCerro(d, ahora: _ahora).split(' · ').first;
    return dia == 'Hoy' ? 'cierre de hoy' : dia == 'Ayer' ? 'cierre de ayer' : 'cierre del ${dia.toLowerCase()}';
  }
}

double _num(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

const _coloresPersona = [
  [Color(0xFF059669), Color(0xFF0D9488)],
  [Color(0xFF3B82F6), Color(0xFF0D9488)],
  [Color(0xFFF59E0B), Color(0xFFE11D48)],
  [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
  [Color(0xFFEC4899), Color(0xFFF59E0B)],
];

/// Circulito con la inicial del cajero (siempre del mismo color para la misma persona).
class _Inicial extends StatelessWidget {
  final String nombre;
  final double lado;
  final Color? borde;
  final bool gris;
  const _Inicial(this.nombre, {this.lado = 24, this.borde, this.gris = false});

  @override
  Widget build(BuildContext context) {
    final n = nombre.trim();
    final colores = _coloresPersona[n.codeUnits.fold<int>(0, (a, b) => a + b) % _coloresPersona.length];
    return Container(
      width: lado, height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: gris ? null : LinearGradient(colors: colores),
        color: gris ? const Color(0xFF94A3B8) : null,
        border: borde == null ? null : Border.all(color: borde!, width: 2),
      ),
      child: Text(n.isEmpty ? '?' : n[0].toUpperCase(),
          style: ct(lado * .44, w: FontWeight.w800, color: CJ.blanco)),
    );
  }
}

/// Ícono de tienda con la inicial del cajero en la esquina.
class _TiendaConPersona extends StatelessWidget {
  final String persona;
  final double tam;
  final Color fondoBorde;
  const _TiendaConPersona({required this.persona, this.tam = 38, this.fondoBorde = CJ.blanco});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: tam + 5, height: tam + 5,
        child: Stack(children: [
          IconoModulo(icono: 'inicio', fondo: const Color(0xFFD1FAE5), tam: tam),
          if (persona.trim().isNotEmpty)
            Positioned(right: 0, bottom: 0, child: _Inicial(persona, lado: 20, borde: fondoBorde)),
        ]),
      );
}

class _TarjetaTienda extends StatelessWidget {
  final String nombre;
  final Map<String, dynamic>? abierta;
  final Map<String, dynamic>? ultimoCierre;
  final DateTime ahora;
  const _TarjetaTienda({super.key, required this.nombre, this.abierta, this.ultimoCierre, required this.ahora});

  @override
  Widget build(BuildContext context) {
    final ab = abierta != null;
    final s = abierta ?? ultimoCierre;
    final persona = '${s?['empleado_nombre'] ?? ''}'.trim();
    final borde = ab ? CJ.menta : const Color(0xFFE2E8E5);
    String desde = 'sin cierres recientes';
    String abajoIzq = '';
    String valor = '—';
    Color colorValor = CJ.tinta;
    if (ab) {
      final ap = fechaDe('${abierta!['fecha_apertura'] ?? ''}');
      desde = ap == null ? 'caja abierta' : 'desde ${desdeCuando(ap, ahora: ahora)}';
      abajoIzq = 'en el turno';
      valor = plata(_num(abierta!['ventas_total']));
      colorValor = CJ.verde;
    } else if (ultimoCierre != null) {
      final c = fechaDe('${ultimoCierre!['fecha_cierre'] ?? ''}');
      desde = c == null ? 'cerrada' : 'cerró ${cuandoCerro(c, ahora: ahora).replaceFirst(' · ', ' ').toLowerCase()}';
      abajoIzq = 'último cierre';
      final (t, _, color) = estadoCierre(_num(ultimoCierre!['diferencia']));
      valor = t;
      colorValor = color;
    }

    final icono = IconoModulo(icono: 'inicio', fondo: const Color(0xFFD1FAE5), tam: 46);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: ab
            ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [Color(0xFFECFDF5), Color(0xFFFFFFFF)], stops: [0, .7])
            : null,
        color: ab ? null : const Color(0xFFF8FAF9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borde, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ab
              ? icono
              : Opacity(
                  opacity: .55,
                  child: ColorFiltered(
                    colorFilter: const ColorFilter.matrix([
                      .2126, .7152, .0722, 0, 0, .2126, .7152, .0722, 0, 0,
                      .2126, .7152, .0722, 0, 0, 0, 0, 0, 1, 0,
                    ]),
                    child: icono,
                  ),
                ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: ab ? CJ.mentaTexto : const Color(0xFFEEF2F0),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 7, height: 7,
                decoration: BoxDecoration(
                  color: ab ? const Color(0xFF22C55E) : const Color(0xFFA7B3AD),
                  shape: BoxShape.circle,
                  boxShadow: ab ? const [BoxShadow(color: Color(0x4022C55E), spreadRadius: 3)] : null,
                ),
              ),
              const SizedBox(width: 5),
              Text(ab ? 'Abierta' : 'Cerrada',
                  style: ct(11.5, w: FontWeight.w800, color: ab ? CJ.verde : CJ.gris2)),
            ]),
          ),
        ]),
        const SizedBox(height: 9),
        Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: ct(14.5, w: FontWeight.w800, color: ab ? CJ.tinta : CJ.tinta2)),
        const SizedBox(height: 7),
        Row(children: [
          persona.isEmpty
              ? Container(
                  width: 24, height: 24, alignment: Alignment.center,
                  decoration: const BoxDecoration(color: Color(0xFFEEF2F0), shape: BoxShape.circle),
                  child: const Text('💤', style: TextStyle(fontSize: 12)),
                )
              : _Inicial(persona, gris: !ab),
          const SizedBox(width: 7),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(persona.isEmpty ? 'Nadie' : primerNombre(persona), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: ct(12, color: CJ.tinta2)),
              Text(desde, maxLines: 1, overflow: TextOverflow.ellipsis, style: ct(12, color: CJ.gris2)),
            ]),
          ),
        ]),
        const Spacer(),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: borde))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Text(abajoIzq, style: ct(11.5, color: CJ.gris2))),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(valor, style: ct(15, w: FontWeight.w800, color: colorValor)),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Un cierre: tienda, cajero, hora, lo vendido, cómo cerró y el botón del reporte.
class _FilaCierre extends StatelessWidget {
  final String tienda, persona, detalle;
  final double diferencia;
  final VoidCallback onTap;
  const _FilaCierre({super.key, required this.tienda, required this.persona, required this.detalle,
      required this.diferencia, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final (texto, fondo, color) = estadoCierre(diferencia);
    final (icono, colorIcono) = diferencia.abs() < 1
        ? (Icons.check_rounded, const Color(0xFF059669))
        : diferencia < 0
            ? (Icons.arrow_downward_rounded, const Color(0xFFD97706))
            : (Icons.arrow_upward_rounded, const Color(0xFF0284C7));
    return Material(
      color: CJ.blanco,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: const Color(0xFFE7F6EF)),
          ),
          child: Row(children: [
            _TiendaConPersona(persona: persona),
            const SizedBox(width: 11),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: tienda, style: ct(13.5, w: FontWeight.w800)),
                    if (persona.isNotEmpty)
                      TextSpan(text: ' · ${primerNombre(persona)}', style: ct(13.5, color: CJ.gris2)),
                  ]),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                ),
                Row(children: [
                  const Icon(Icons.schedule_rounded, size: 13, color: CJ.gris2),
                  const SizedBox(width: 4),
                  Expanded(child: Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: ct(12, color: CJ.gris2))),
                ]),
              ]),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(6, 5, 10, 5),
              decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 18, height: 18,
                  decoration: BoxDecoration(color: colorIcono, shape: BoxShape.circle),
                  child: Icon(icono, size: 12, color: CJ.blanco),
                ),
                const SizedBox(width: 5),
                Text(texto, style: ct(12, w: FontWeight.w800, color: color)),
              ]),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Ver el reporte del cierre',
              child: Container(
                width: 32, height: 32,
                decoration: BoxDecoration(
                  color: CJ.verdeFondo,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: CJ.borde2),
                ),
                child: const Icon(Icons.description_outlined, size: 16, color: CJ.verde),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Un faltante: tienda, cajero, cuándo y cuánto.
class _FilaFaltante extends StatelessWidget {
  final String tienda, persona, cuando;
  final double valor;
  final VoidCallback onTap;
  const _FilaFaltante({super.key, required this.tienda, required this.persona, required this.cuando,
      required this.valor, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: CJ.ambarClaro,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Row(children: [
              _TiendaConPersona(persona: persona, tam: 34, fondoBorde: CJ.ambarClaro),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: tienda, style: ct(13, w: FontWeight.w800)),
                      if (persona.isNotEmpty && persona != '—')
                        TextSpan(text: ' · ${primerNombre(persona)}', style: ct(13, color: CJ.gris2)),
                    ]),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                  ),
                  Row(children: [
                    const Icon(Icons.event_outlined, size: 13, color: CJ.gris2),
                    const SizedBox(width: 4),
                    Expanded(child: Text(cuando, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: ct(11.5, color: CJ.gris2))),
                  ]),
                ]),
              ),
              const SizedBox(width: 6),
              Container(
                width: 18, height: 18,
                decoration: const BoxDecoration(color: Color(0xFFD97706), shape: BoxShape.circle),
                child: const Icon(Icons.arrow_downward_rounded, size: 12, color: CJ.blanco),
              ),
              const SizedBox(width: 4),
              Text(plata(valor), style: ct(14, w: FontWeight.w800, color: CJ.ambar2)),
            ]),
          ),
        ),
      );
}
