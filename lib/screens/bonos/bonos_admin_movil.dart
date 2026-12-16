// Bonos para el admin y el superadmin en el celular: no venden bonos (eso es
// de la caja), los revisan.
//   • Saldo por usar: lo que los clientes aún pueden gastar (la tienda lo debe
//     en mercancía).
//   • Vendidos y usados en el período, los que vencen pronto y el saldo a
//     favor de separados cancelados.
//   • Lista con búsqueda (código, cliente o factura) y estados; al tocar un
//     bono, dónde se vendió, dónde se usó y cancelarlo (con motivo).
//   • La tienda (y la empresa, para el superadmin) se elige en la barra de
//     arriba. Antes el superadmin no veía ningún bono y el admin solo los de
//     su tienda.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/bono.dart';
import '../../providers/auth_provider.dart';
import '../../services/bono_service.dart';
import '../../widgets/encabezado_movil.dart';
import '../clientes/widgets/clientes_movil.dart' show CM, cf;
import '../contabilidad/movil/comun_movil.dart';
import 'bonos_screen.dart';

/// Bonos: el admin y el superadmin en el celular revisan (pantalla nueva);
/// el cajero, y el computador, siguen con la de vender y validar.
class PantallaBonos extends StatelessWidget {
  /// Para ir a la caja («Registrar y usarlo ya» de un bono de otra tienda).
  final void Function(String screen)? onNavigate;
  const PantallaBonos({super.key, this.onNavigate});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final celular = MediaQuery.sizeOf(context).width < 700;
    if (celular && (auth.esAdmin || auth.esSuperadmin)) return const BonosAdminMovil();
    return BonosScreen(onNavigate: onNavigate);
  }
}

String pesosCO(num v) {
  final s = v.abs().round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${v < 0 ? '−' : ''}\$$b';
}

const _mesCorto = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
String _fecha(String iso, {bool anio = false}) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  return '${d.day} ${_mesCorto[d.month]}${anio ? ' ${d.year}' : ''}';
}

String _hora(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

String medioLegible(String m) => switch (m) {
      'efectivo' => 'efectivo',
      'tarjeta' => 'tarjeta',
      'transferencia' || 'nequi' || 'daviplata' => 'transferencia',
      'separado' => 'saldo a favor de un separado',
      'devolucion' => 'saldo a favor de una devolución',
      _ => m,
    };

/// Estados de la lista: (clave del servidor, nombre).
const estadosBono = [
  ('activo', 'Con saldo'),
  ('por_vencer', 'Por vencer'),
  ('redimido', 'Usados'),
  ('vencido', 'Vencidos'),
  ('cancelado', 'Cancelados'),
];

/// Lo que se eligió arriba: empresa (solo superadmin) y tienda; null = todas.
class AlcanceBonos {
  final int? empresaId, tiendaId;
  final String etiqueta;
  const AlcanceBonos(this.empresaId, this.tiendaId, this.etiqueta);
}

class BonosAdminMovil extends StatefulWidget {
  /// Para pruebas: hoy fijo.
  final DateTime? hoy;
  const BonosAdminMovil({super.key, this.hoy});
  @override
  State<BonosAdminMovil> createState() => _BonosAdminMovilState();
}

class _BonosAdminMovilState extends State<BonosAdminMovil> {
  final _svc = BonoService();
  final _resumen = Cargador<Map<String, dynamic>>();
  final _lista = Cargador<List<Bono>>();
  final _buscar = TextEditingController();
  Timer? _espera;
  late DateTime _hoy;
  late Periodo _periodo;
  String _estado = 'activo';
  AlcanceBonos? _alcance;

  bool get _superadmin => context.read<AuthProvider>().esSuperadmin;

  @override
  void initState() {
    super.initState();
    _hoy = hoyLocal(widget.hoy);
    _periodo = Periodo.de(TipoPeriodo.mes, _hoy, _hoy);
    alAparecer(this, () {
      _alcance = AlcanceBonos(null, null, _superadmin ? 'Todas las empresas' : 'Todas las tiendas');
      _ponerEncabezado();
      _cargarTodo();
    });
  }

  @override
  void dispose() {
    _espera?.cancel();
    _buscar.dispose();
    EncabezadoMovil.quitar(this);
    super.dispose();
  }

  void _ponerEncabezado() => EncabezadoMovil.poner(SelectorEncabezado(
        etiqueta: _alcance?.etiqueta ?? 'Todas las tiendas',
        duenio: this,
        onTap: _elegirAlcance,
      ));

  void _cargarTodo() {
    _cargarResumen();
    _cargarLista();
  }

  void _cargarResumen() => _resumen.cargar(this, () => _svc.resumen(
        empresaId: _alcance?.empresaId, tiendaId: _alcance?.tiendaId,
        desde: isoFecha(_periodo.desde), hasta: isoFecha(_periodo.hasta)));

  void _cargarLista() => _lista.cargar(this, () async {
        final r = await _svc.listarBonos(empresaId: _alcance?.empresaId, tiendaId: _alcance?.tiendaId,
            estado: _estado, q: _buscar.text);
        if (r['success'] != true) throw Exception(r['error']);
        return (r['data'] as List).cast<Bono>();
      });

  void _alBuscar(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), _cargarLista);
    setState(() {});
  }

  // ── Elegir empresa y tienda ─────────────────────────────

  Future<void> _elegirAlcance() async {
    final empresas = [for (final e in (_resumen.datos?['empresas'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
    final total = empresas.fold<double>(0, (a, e) => a + numD(e['saldo']));
    final super_ = _superadmin;
    final elegido = await showModalBottomSheet<AlcanceBonos>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        Widget opcion(AlcanceBonos a, String nombre, String valor, {bool sangria = false, bool fuerte = false}) {
          final on = a.empresaId == _alcance?.empresaId && a.tiendaId == _alcance?.tiendaId;
          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Material(
              color: on ? const Color(0xFFECFDF5) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: on ? CM.verde : CM.borde, width: on ? 1.6 : 1.5)),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.of(ctx).pop(a),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(sangria ? 24 : 12, 13, 12, 13),
                  child: Row(children: [
                    Expanded(child: Text(nombre, style: cf(size: 13.5, w: fuerte || on ? FontWeight.w800 : FontWeight.w600,
                        color: on ? CM.oscuro : CM.tinta))),
                    Text(valor, style: cf(size: 12, w: FontWeight.w700, color: on ? CM.oscuro : CM.gris)),
                  ]),
                ),
              ),
            ),
          );
        }

        String saldo(Map e) => numI(e['cantidad']) == 0
            ? 'sin bonos'
            : '${numI(e['cantidad'])} bono${numI(e['cantidad']) == 1 ? '' : 's'} · ${pesosCO(numD(e['saldo']))}';

        return SafeArea(child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .85),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
            Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: CM.borde2, borderRadius: BorderRadius.circular(2)))),
            Text('Ver bonos de…', style: cf(size: 16, w: FontWeight.w800)),
            Text('Con el saldo que cada una tiene por usar', style: cf(size: 12, color: CM.gris)),
            opcion(AlcanceBonos(null, null, super_ ? 'Todas las empresas' : 'Todas las tiendas'),
                super_ ? 'Todas las empresas' : 'Todas las tiendas', pesosCO(total), fuerte: true),
            for (final e in empresas) ...[
              if (super_) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 12, 2, 0),
                  child: Text('${e['nombre']}'.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs, ls: .6)),
                ),
                if ((e['tiendas'] as List).length > 1)
                  opcion(AlcanceBonos(numI(e['id']), null, '${e['nombre']}'), 'Toda la empresa', saldo(e)),
              ],
              for (final t in (e['tiendas'] as List).cast<Map>())
                opcion(AlcanceBonos(super_ ? numI(e['id']) : null, numI(t['id']), '${t['nombre']}'),
                    '${t['nombre']}', saldo(t), sangria: super_ && (e['tiendas'] as List).length > 1),
            ],
          ]),
        ));
      },
    );
    if (elegido == null || !mounted) return;
    setState(() => _alcance = elegido);
    _ponerEncabezado();
    _cargarTodo();
  }

  // ── Vista ───────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SelectorPeriodo(
        periodo: _periodo,
        hoy: _hoy,
        tipos: const [TipoPeriodo.semana, TipoPeriodo.mes, TipoPeriodo.anio, TipoPeriodo.rango],
        onCambio: (p) {
          setState(() => _periodo = p);
          _cargarResumen();
        },
      ),
      Container(height: 1, color: CM.borde),
      Expanded(child: ColoredBox(
        color: CM.fondo,
        child: RefreshIndicator(
          color: CM.verde,
          onRefresh: () async => _cargarTodo(),
          child: _resumen.error
              ? estadoMovil(cargando: false, error: true, onReintentar: _cargarTodo)
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  children: [
                    if (_resumen.datos == null)
                      const Padding(padding: EdgeInsets.all(30),
                          child: Center(child: CircularProgressIndicator(color: CM.verde)))
                    else ..._resumenVista(_resumen.datos!),
                    const SizedBox(height: 12),
                    _campoBuscar(),
                    const SizedBox(height: 8),
                    _filtros(),
                    const SizedBox(height: 8),
                    ..._listaVista(),
                    const SizedBox(height: 10),
                    Text('Los bonos se venden en la caja. Aquí se revisan: cuánto queda, dónde se usaron y cuáles vencen.',
                        textAlign: TextAlign.center, style: cf(size: 11.5, color: CM.gris)),
                  ],
                ),
        ),
      )),
    ]);
  }

  List<Widget> _resumenVista(Map<String, dynamic> r) {
    final porUsar = Map<String, dynamic>.from(r['por_usar'] as Map? ?? {});
    final vend = Map<String, dynamic>.from(r['vendidos'] as Map? ?? {});
    final usados = Map<String, dynamic>.from(r['usados'] as Map? ?? {});
    final pv = Map<String, dynamic>.from(r['por_vencer'] as Map? ?? {});
    final venc = Map<String, dynamic>.from(r['vencidos_con_saldo'] as Map? ?? {});
    final favor = Map<String, dynamic>.from(r['saldo_a_favor'] as Map? ?? {});
    final medios = Map<String, dynamic>.from(vend['por_medio'] as Map? ?? {});
    final nPor = numI(porUsar['cantidad']);
    final periodo = _periodo.tipo == TipoPeriodo.mes
        ? 'en ${_periodo.titulo(_hoy).split(' ').first.toLowerCase()}'
        : 'en el período';
    Widget kpi(String t, Color c, String v, String sub) => Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CM.borde, width: 1.5)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: cf(size: 10.5, w: FontWeight.w800, color: c, ls: .5)),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                child: Text(v, style: cf(size: 18, w: FontWeight.w800))),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11, color: CM.gris)),
          ]),
        );
    final colores = {'efectivo': CM.verde, 'tarjeta': const Color(0xFF4F46E5), 'transferencia': const Color(0xFF0284C7)};
    final totalMedios = medios.values.fold<double>(0, (a, v) => a + numD(v));
    return [
      Container(
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
        decoration: BoxDecoration(color: CM.oscuro, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('SALDO POR USAR EN BONOS', style: cf(size: 11, w: FontWeight.w800, color: CM.borde2, ls: .8)),
          Text(pesosCO(numD(porUsar['total'])), style: cf(size: 30, w: FontWeight.w800, color: Colors.white)),
          Text(nPor == 0
              ? 'No hay bonos con saldo.'
              : 'Lo que los clientes aún pueden gastar en $nPor bono${nPor == 1 ? '' : 's'}. Es plata que ya entró y se debe en mercancía.',
              style: cf(size: 12, color: const Color(0xFFD1FAE5))),
        ]),
      ),
      if (numI(venc['cantidad']) > 0) ...[
        const SizedBox(height: 8),
        avisoMovil('quedaron sin usar en bonos vencidos.',
            negrita: '${pesosCO(numD(venc['total']))} de ${numI(venc['cantidad'])} cliente${numI(venc['cantidad']) == 1 ? '' : 's'}',
            onTap: () { setState(() => _estado = 'vencido'); _cargarLista(); }),
      ],
      const SizedBox(height: 8),
      GridView.count(
        crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 2.05,
        children: [
          kpi('VENDIDOS', CM.verdeOs, pesosCO(numD(vend['total'])),
              '${numI(vend['cantidad'])} bono${numI(vend['cantidad']) == 1 ? '' : 's'} $periodo'),
          kpi('USADOS EN COMPRAS', CM.morado, pesosCO(numD(usados['total'])),
              '${numI(usados['cantidad'])} compra${numI(usados['cantidad']) == 1 ? '' : 's'} con bono'),
          kpi('VENCEN EN 30 DÍAS', CM.ambar, '${numI(pv['cantidad'])}',
              numI(pv['cantidad']) == 0 ? 'ninguno con saldo' : '${pesosCO(numD(pv['total']))} por usar'),
          kpi('SALDO A FAVOR', CM.turq, pesosCO(numD(favor['total'])), 'de separados cancelados'),
        ],
      ),
      if (totalMedios > 0) ...[
        const SizedBox(height: 8),
        cajaMovil(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Cómo pagaron los bonos', style: cf(size: 12, w: FontWeight.w800, color: CM.oscuro)),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(height: 10, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, e) in medios.entries.where((e) => numD(e.value) > 0).indexed) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(flex: (numD(e.value) / totalMedios * 1000).round().clamp(1, 1000),
                    child: ColoredBox(color: colores[e.key] ?? CM.gris2)),
              ],
            ])),
          ),
          const SizedBox(height: 7),
          Wrap(spacing: 14, runSpacing: 4, children: [
            for (final e in medios.entries.where((e) => numD(e.value) > 0))
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(
                    color: colores[e.key] ?? CM.gris2, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 5),
                Text.rich(TextSpan(children: [
                  TextSpan(text: '${e.key[0].toUpperCase()}${e.key.substring(1)} ', style: cf(size: 12, color: const Color(0xFF334155))),
                  TextSpan(text: pesosCO(numD(e.value)), style: cf(size: 12, w: FontWeight.w800)),
                ])),
              ]),
          ]),
        ])),
      ],
    ];
  }

  Widget _campoBuscar() => TextField(
        controller: _buscar,
        onChanged: _alBuscar,
        textInputAction: TextInputAction.search,
        textCapitalization: TextCapitalization.characters,
        style: cf(size: 13.5),
        decoration: InputDecoration(
          hintText: 'Código del bono, cliente o factura',
          hintStyle: cf(size: 13, color: CM.gris2),
          prefixIcon: const Icon(Icons.search_rounded, size: 19, color: CM.gris2),
          suffixIcon: _buscar.text.isEmpty ? null : IconButton(
            tooltip: 'Borrar búsqueda',
            icon: const Icon(Icons.close_rounded, size: 18, color: CM.gris2),
            onPressed: () { _buscar.clear(); _alBuscar(''); },
          ),
          filled: true, fillColor: Colors.white, isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: CM.borde, width: 1.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: CM.verde, width: 1.6)),
        ),
      );

  Widget _filtros() {
    final est = Map<String, dynamic>.from(_resumen.datos?['estados'] as Map? ?? {});
    return SizedBox(
      height: 34,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (final (k, t) in estadosBono)
          if (k != 'por_vencer' || numI(est[k]) > 0 || _estado == k)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () { setState(() => _estado = k); _cargarLista(); },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: _estado == k ? CM.verde : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _estado == k ? CM.verde : CM.borde, width: 1.3)),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: t, style: cf(size: 12, w: FontWeight.w700,
                        color: _estado == k ? Colors.white : const Color(0xFF334155))),
                    if (est.containsKey(k))
                      TextSpan(text: '  ${numI(est[k])}', style: cf(size: 11,
                          color: _estado == k ? const Color(0xD9FFFFFF) : CM.gris2)),
                  ])),
                ),
              ),
            ),
      ]),
    );
  }

  List<Widget> _listaVista() {
    if (_lista.cargando && _lista.datos == null) {
      return [const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: CM.verde)))];
    }
    if (_lista.error) {
      return [cajaMovil(Column(children: [
        Text('No se pudo cargar la lista de bonos', style: cf(size: 13.5, w: FontWeight.w800)),
        const SizedBox(height: 6),
        TextButton(onPressed: _cargarLista,
            child: Text('Reintentar', style: cf(size: 13, w: FontWeight.w700, color: CM.verdeOs))),
      ]))];
    }
    final l = _lista.datos ?? const <Bono>[];
    if (l.isEmpty) {
      final nombre = estadosBono.firstWhere((e) => e.$1 == _estado).$2.toLowerCase();
      return [cajaMovil(Text(
          _buscar.text.trim().isNotEmpty ? 'Ningún bono con “${_buscar.text.trim()}” en $nombre.' : 'No hay bonos $nombre.',
          textAlign: TextAlign.center, style: cf(size: 12.5, color: CM.gris)))];
    }
    return [for (final b in l) Padding(padding: const EdgeInsets.only(bottom: 8), child: _fila(b))];
  }

  Widget _fila(Bono b) {
    final conSaldo = b.saldo > 0 && b.estadoReal == 'activo';
    final pct = b.valorOriginal > 0 ? (b.saldo / b.valorOriginal).clamp(0.0, 1.0) : 0.0;
    final origen = b.esSaldoFavor ? 'saldo a favor' : 'vendido ${_fecha(b.createdAt)} · ${medioLegible(b.metodoPago)}';
    final (chipT, chipF, chipC) = switch (b.estadoReal) {
      'redimido' => ('USADO', const Color(0xFFF1F5F9), CM.gris),
      'vencido' => ('VENCIDO', const Color(0xFFFEF3C7), const Color(0xFF92400E)),
      'cancelado' => ('CANCELADO', const Color(0xFFFFE4E6), CM.rojo),
      _ => ('', Colors.transparent, CM.gris),
    };
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _abrir(b),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: CM.borde, width: 1.5)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(b.codigo, style: cf(size: 14, w: FontWeight.w800, ls: .4)),
                  if (chipT.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: chipF, borderRadius: BorderRadius.circular(5)),
                        child: Text(chipT, style: cf(size: 9.5, w: FontWeight.w800, color: chipC))),
                  ],
                ]),
                Text(origen, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11.5, color: CM.gris)),
                // La tienda en su línea, solo si se ven varias (antes cortaba
                // el medio de pago).
                if (_alcance?.tiendaId == null && b.tiendaOrigenNombre != null)
                  Text(b.tiendaOrigenNombre!, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: cf(size: 11, color: CM.gris2)),
              ])),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(pesosCO(b.saldo), style: cf(size: 16, w: FontWeight.w800, color: conSaldo ? CM.verdeOs : CM.gris2)),
                Text('de ${pesosCO(b.valorOriginal)}', style: cf(size: 11, color: CM.gris2)),
              ]),
            ]),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: pct.toDouble(), minHeight: 6,
                  backgroundColor: const Color(0xFFECFDF5), color: conSaldo ? CM.verde : CM.borde2),
            ),
            const SizedBox(height: 5),
            Row(children: [
              Expanded(child: Text(
                  b.numUsos == 0 ? 'sin usar' : 'usado ${b.numUsos} ${b.numUsos == 1 ? 'vez' : 'veces'}'
                      '${b.ultimoUso != null ? ' · último ${_fecha(b.ultimoUso!)}' : ''}',
                  style: cf(size: 11, color: CM.gris2))),
              Text('vence ${_fecha(b.fechaVencimiento, anio: true)}', style: cf(size: 11, color: CM.gris2)),
            ]),
          ]),
        ),
      ),
    );
  }

  Future<void> _abrir(Bono b) async {
    final cancelado = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => HojaBono(codigo: b.codigo, svc: _svc),
    );
    if (cancelado == true && mounted) _cargarTodo();
  }
}

// ── Detalle de un bono ────────────────────────────────────────

class HojaBono extends StatefulWidget {
  final String codigo;
  final BonoService svc;
  const HojaBono({super.key, required this.codigo, required this.svc});
  @override
  State<HojaBono> createState() => _HojaBonoState();
}

class _HojaBonoState extends State<HojaBono> {
  Bono? _b;
  String? _error;
  bool _cancelando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() { _error = null; _b = null; });
    final r = await widget.svc.detalleBono(widget.codigo);
    if (!mounted) return;
    setState(() => r['success'] == true ? _b = r['data'] as Bono : _error = '${r['error'] ?? 'No se pudo abrir el bono'}');
  }

  Future<void> _cancelar(Bono b) async {
    final motivo = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setL) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Cancelar ${b.codigo}', style: cf(size: 16, w: FontWeight.w800)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('El saldo de ${pesosCO(b.saldo)} queda en \$0 y el bono ya no sirve. No devuelve plata.',
              style: cf(size: 13, color: CM.gris)),
          const SizedBox(height: 12),
          TextField(
            controller: motivo,
            autofocus: true,
            maxLength: 200,
            onChanged: (_) => setL(() {}),
            style: cf(size: 13.5),
            decoration: InputDecoration(
              labelText: 'Por qué se cancela',
              hintText: 'Ej.: se vendió por error',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('Volver', style: cf(size: 13, w: FontWeight.w700, color: CM.gris))),
          FilledButton(
            onPressed: motivo.text.trim().length < 3 ? null : () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: CM.rojo),
            child: Text('Cancelar bono', style: cf(size: 13, w: FontWeight.w800, color: Colors.white)),
          ),
        ],
      )),
    );
    if (ok != true || !mounted) return;
    setState(() => _cancelando = true);
    final r = await widget.svc.cancelarBono(b.codigo, motivo: motivo.text.trim());
    if (!mounted) return;
    setState(() => _cancelando = false);
    if (r['success'] == true) {
      Navigator.pop(context, true);
    } else {
      setState(() => _error = '${r['error'] ?? 'No se pudo cancelar'}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = _b;
    final auth = context.read<AuthProvider>();
    final puedeCancelar = (auth.esAdmin || auth.esSuperadmin) && b != null &&
        (b.estado == 'activo') && b.saldo > 0;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
      child: SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: b == null
            ? SizedBox(height: 220, child: Center(child: _error == null
                ? const CircularProgressIndicator(color: CM.verde)
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center, style: cf(size: 13.5, w: FontWeight.w700, color: CM.rojo)),
                    TextButton(onPressed: _cargar, child: Text('Reintentar', style: cf(size: 13, w: FontWeight.w700, color: CM.verdeOs))),
                  ])))
            : ListView(shrinkWrap: true, children: [
                Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(color: CM.borde2, borderRadius: BorderRadius.circular(2)))),
                Row(children: [
                  Container(width: 40, height: 40, alignment: Alignment.center,
                      decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(11)),
                      child: const Icon(Icons.card_giftcard_rounded, size: 20, color: CM.verdeOs)),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(b.codigo, style: cf(size: 17, w: FontWeight.w800, ls: .4)),
                    Text(_estadoTexto(b), style: cf(size: 11.5, color: CM.gris)),
                  ])),
                  IconButton(
                    tooltip: 'Copiar código',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: b.codigo));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Código copiado')));
                    },
                    style: IconButton.styleFrom(backgroundColor: const Color(0xFFECFDF5)),
                    icon: const Icon(Icons.copy_rounded, size: 18, color: CM.verdeOs),
                  ),
                ]),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
                  decoration: BoxDecoration(color: CM.oscuro, borderRadius: BorderRadius.circular(16)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('LE QUEDA', style: cf(size: 10.5, w: FontWeight.w800, color: CM.borde2, ls: .8)),
                        Text(pesosCO(b.saldo), style: cf(size: 28, w: FontWeight.w800, color: Colors.white)),
                      ])),
                      Text('de ${pesosCO(b.valorOriginal)}\nusado ${pesosCO(b.usado)}', textAlign: TextAlign.right,
                          style: cf(size: 12, color: const Color(0xFFD1FAE5))),
                    ]),
                    const SizedBox(height: 8),
                    ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(
                      value: b.valorOriginal > 0 ? (b.saldo / b.valorOriginal).clamp(0.0, 1.0).toDouble() : 0,
                      minHeight: 6, backgroundColor: Colors.white24, color: const Color(0xFF6EE7B7))),
                  ]),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: CM.borde, width: 1.5)),
                  child: Column(children: [
                    _dato(b.esSaldoFavor ? 'Saldo a favor en' : 'Se vendió en', b.tiendaOrigenNombre ?? '—'),
                    _dato('Cuándo', '${_fecha(b.createdAt)} · ${_hora(b.createdAt)}'),
                    _dato(b.esSaldoFavor ? 'Origen' : 'Pagado con',
                        b.esSaldoFavor ? b.origenSaldoFavor : '${medioLegible(b.metodoPago)}${b.factura != null ? ' · ${b.factura}' : ''}'),
                    _dato('Cliente', b.clienteNombre ?? 'Sin cliente', ultimo: b.canceladoPorNombre == null),
                    if (b.estado == 'cancelado' && b.canceladoPorNombre != null) ...[
                      _dato('Lo canceló', '${b.canceladoPorNombre} · ${_fecha(b.canceladoAt ?? '')}'),
                      _dato('Por qué', b.motivoCancelacion?.isNotEmpty == true ? b.motivoCancelacion! : '—', ultimo: true),
                    ],
                  ]),
                ),
                const SizedBox(height: 12),
                Text(b.usos.isEmpty ? 'TODAVÍA NO SE HA USADO' : 'DÓNDE SE HA USADO',
                    style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs, ls: .6)),
                const SizedBox(height: 6),
                for (final u in b.usos)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: CM.borde, width: 1.5)),
                    child: Row(children: [
                      Container(width: 32, height: 32, alignment: Alignment.center,
                          decoration: BoxDecoration(color: const Color(0xFFF3E8FF), borderRadius: BorderRadius.circular(9)),
                          child: const Icon(Icons.receipt_long_outlined, size: 16, color: Color(0xFF7C3AED))),
                      const SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text([u.factura ?? 'Venta', if (u.tiendaNombre != null) u.tiendaNombre!].join(' · '),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 13, w: FontWeight.w700)),
                        Text('${_fecha(u.createdAt)} · ${_hora(u.createdAt)} · quedó en ${pesosCO(u.saldoDespues)}',
                            style: cf(size: 11.5, color: CM.gris)),
                      ])),
                      Text('−${pesosCO(u.montoUsado)}', style: cf(size: 13.5, w: FontWeight.w800, color: CM.morado)),
                    ]),
                  ),
                if (_error != null) Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_error!, style: cf(size: 12.5, w: FontWeight.w700, color: CM.rojo)),
                ),
                if (puedeCancelar) ...[
                  const SizedBox(height: 12),
                  notaMovil('Cancelar deja el saldo en \$0 y el bono ya no sirve. No devuelve plata. '
                      'Úsalo solo si el bono se vendió por error o se perdió.',
                      fondo: const Color(0xFFFFFBEB), color: const Color(0xFF92400E)),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _cancelando ? null : () => _cancelar(b),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      side: const BorderSide(color: Color(0xFFFECDD3), width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: _cancelando
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: CM.rojo))
                        : Text('Cancelar este bono', style: cf(size: 14, w: FontWeight.w800, color: CM.rojo)),
                  ),
                ],
              ]),
      )),
    );
  }

  String _estadoTexto(Bono b) => switch (b.estadoReal) {
        'activo' => 'Con saldo · vence ${_fecha(b.fechaVencimiento, anio: true)}',
        'redimido' => 'Usado completo',
        'vencido' => 'Venció el ${_fecha(b.fechaVencimiento, anio: true)}',
        'cancelado' => 'Cancelado',
        _ => b.estadoReal,
      };

  Widget _dato(String k, String v, {bool ultimo = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(border: ultimo ? null : const Border(bottom: BorderSide(color: Color(0xFFECFDF5)))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: cf(size: 12.5, color: CM.gris)),
          const SizedBox(width: 12),
          Expanded(child: Text(v, textAlign: TextAlign.right, style: cf(size: 12.5, w: FontWeight.w800))),
        ]),
      );
}
