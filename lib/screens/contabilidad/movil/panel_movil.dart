// Dashboard de contabilidad en el celular: día, mes y año.
//
// Cada pantalla contesta, en este orden: ¿cuánto vendí?, ¿cuánto me quedó de
// verdad?, ¿por dónde entró la plata?, ¿cuadró la caja? y ¿qué y quién vendió?
// Solo dibuja: los datos y los toques llegan de DashboardMovil.

import 'package:flutter/material.dart';

import '../../../models/panel_contabilidad.dart';
import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import '../../inventario/widgets/inventario_movil.dart' show formatoCompacto;

enum VistaMovil { dia, semana, mes, anio, rango }

const _mesesLargos = ['', 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _inicialMes = ['E', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String _corta(DateTime d) => '${d.day} ${_mesesLargos[d.month].substring(0, 3)}';

/// "Hoy · sábado 14 de noviembre", "9 nov – 15 nov", "Noviembre 2026", "2026".
/// Rango: de [f] a [hasta].
String tituloPeriodo(VistaMovil v, DateTime f, DateTime hoy, {DateTime? hasta}) {
  switch (v) {
    case VistaMovil.mes:
      return '${_cap(_mesesLargos[f.month])} ${f.year}';
    case VistaMovil.anio:
      return '${f.year}';
    case VistaMovil.semana:
      final ini = DateTime(f.year, f.month, f.day - (f.weekday - 1));
      final fin = DateTime(ini.year, ini.month, ini.day + 6);
      final actual = !hoy.isBefore(ini) && !hoy.isAfter(fin);
      return '${actual ? 'Esta semana · ' : ''}${_corta(ini)} – ${_corta(fin)}';
    case VistaMovil.rango:
      final h = hasta ?? f;
      return '${_corta(f)} – ${_corta(h)}${h.year != hoy.year ? ' ${h.year}' : ''}';
    default:
      final esHoy = f.year == hoy.year && f.month == hoy.month && f.day == hoy.day;
      final t = '${_dias[f.weekday - 1]} ${f.day} de ${_mesesLargos[f.month]}';
      return esHoy ? 'Hoy · $t' : _cap(t);
  }
}

String _medio(String m) => switch (m) {
      'efectivo' => 'Efectivo',
      'tarjeta' => 'Tarjeta',
      'transferencia' => 'Transferencia',
      _ => _cap(m),
    };

Color _colorMedio(String m) => switch (m) {
      'efectivo' => CM.verde,
      'tarjeta' => const Color(0xFF6366F1),
      'transferencia' => const Color(0xFF0EA5E9),
      _ => CM.gris2,
    };

String _hora(int h) => h == 0 ? '12 a. m.' : h < 12 ? '$h a. m.' : h == 12 ? '12 p. m.' : '${h - 12} p. m.';

// ── Encabezado: período y fecha ────────────────────────────────

class EncabezadoPanelMovil extends StatelessWidget {
  final VistaMovil vista;
  final String titulo;
  final bool puedeSiguiente;
  final ValueChanged<VistaMovil> onVista;
  final VoidCallback? onAnterior, onSiguiente, onTocarFecha;

  const EncabezadoPanelMovil({super.key, required this.vista, required this.titulo,
      required this.puedeSiguiente, required this.onVista,
      this.onAnterior, this.onSiguiente, this.onTocarFecha});

  @override
  Widget build(BuildContext context) {
    const conFecha = true;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            for (final (v, t) in const [
              (VistaMovil.dia, 'Día'), (VistaMovil.semana, 'Semana'), (VistaMovil.mes, 'Mes'),
              (VistaMovil.anio, 'Año'), (VistaMovil.rango, 'Rango')])
              Expanded(
                child: Semantics(
                  button: true, selected: v == vista,
                  child: GestureDetector(
                    onTap: () => onVista(v),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                          color: v == vista ? CM.verde : Colors.transparent,
                          borderRadius: BorderRadius.circular(9)),
                      alignment: Alignment.center,
                      child: Text(t, style: cf(size: 12, w: FontWeight.w700,
                          color: v == vista ? Colors.white : CM.verdeOs)),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        if (conFecha) ...[
          const SizedBox(height: 8),
          Row(children: [
            _flecha(Icons.chevron_left_rounded, 'Anterior', onAnterior),
            Expanded(
              child: InkWell(
                onTap: onTocarFecha,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Flexible(child: Text(titulo, overflow: TextOverflow.ellipsis,
                        style: cf(size: 13.5, w: FontWeight.w800, color: CM.oscuro))),
                    if (onTocarFecha != null) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.calendar_today_rounded, size: 13, color: CM.verdeOs),
                    ],
                  ]),
                ),
              ),
            ),
            _flecha(Icons.chevron_right_rounded, 'Siguiente', puedeSiguiente ? onSiguiente : null),
          ]),
        ],
      ]),
    );
  }

  Widget _flecha(IconData i, String tip, VoidCallback? f) => Semantics(
        button: true, label: tip,
        child: InkWell(
          onTap: f,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 36, height: 36,
            decoration: BoxDecoration(border: Border.all(color: CM.borde),
                borderRadius: BorderRadius.circular(10), color: Colors.white),
            child: Icon(i, size: 20, color: f == null ? CM.borde2 : CM.verdeOs),
          ),
        ),
      );
}

// ── Contenido ─────────────────────────────────────────────────

class PanelMovil extends StatelessWidget {
  final PanelContabilidad? panel;
  final bool cargando, error;
  final VoidCallback onReintentar;
  final ValueChanged<DateTime>? onAbrirDia;
  final ValueChanged<int>? onAbrirMes;

  const PanelMovil({super.key, required this.panel, required this.cargando, required this.error,
      required this.onReintentar, this.onAbrirDia, this.onAbrirMes});

  @override
  Widget build(BuildContext context) {
    final p = panel;
    if (p == null) {
      if (error && !cargando) return _estado(Icons.cloud_off_rounded, 'No se pudo cargar',
          'Revisa la conexión e intenta de nuevo.', boton: true);
      return const Center(child: CircularProgressIndicator(color: CM.verde));
    }
    final hijos = <Widget>[
      _hero(p),
      if (p.bonosVendidosCantidad > 0) _bonosVendidos(p),
      if (p.cajasAbiertas.isNotEmpty)
        _aviso('Hay ${p.cajasAbiertas.length == 1 ? 'una caja abierta' : '${p.cajasAbiertas.length} cajas abiertas'}'
            ' (${p.cajasAbiertas.map((c) => c['tienda']).toSet().join(', ')}): lo de hoy puede cambiar.',
            medio: true),
      for (final a in p.alertas) _aviso(a.texto, medio: a.nivel != 'alto'),
      _cascada(p),
      _evolucion(context, p),
      _plata(p),
      _cierres(p),
      _kpis(p),
      if (p.productos.isNotEmpty) _productos(p),
      if (p.vendedores.isNotEmpty) _vendedores(p),
      _movimientos(context, p),
      if (p.tipo == TipoPanel.anio) _tablaAnio(p),
      Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 16),
        child: Text(
          switch (p.tipo) {
            TipoPanel.dia => 'Desliza hacia abajo para actualizar',
            TipoPanel.semana || TipoPanel.rango => 'Toca un día de la gráfica para abrir ese día',
            TipoPanel.mes => 'Toca un día del calendario para abrir ese día',
            TipoPanel.anio => 'Toca un mes de la gráfica para abrir ese mes',
          },
          textAlign: TextAlign.center, style: cf(size: 11, color: CM.gris2)),
      ),
    ];
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      itemCount: hijos.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) => hijos[i],
    );
  }

  Widget _estado(IconData i, String t, String s, {bool boton = false}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(i, size: 40, color: CM.borde2),
            const SizedBox(height: 10),
            Text(t, style: cf(size: 15, w: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(s, textAlign: TextAlign.center, style: cf(size: 12.5, color: CM.gris)),
            if (boton) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onReintentar,
                style: FilledButton.styleFrom(backgroundColor: CM.verde),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text('Reintentar', style: cf(size: 13, w: FontWeight.w700, color: Colors.white)),
              ),
            ],
          ]),
        ),
      );

  // ── Piezas ──

  static Widget _caja(Widget child, {EdgeInsets padding = const EdgeInsets.all(12)}) => Container(
        padding: padding,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CM.borde, width: 1.5)),
        child: child,
      );

  static Widget _titulo(String t, {String? sub}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text(t, style: cf(size: 13, w: FontWeight.w800, color: CM.oscuro))),
          if (sub != null)
            Flexible(child: Text(sub, textAlign: TextAlign.right,
                style: cf(size: 11, w: FontWeight.w600, color: CM.gris2))),
        ]),
      );

  static Widget _aviso(String texto, {bool medio = false, bool ok = false}) => Container(
        padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
        decoration: BoxDecoration(
          color: ok ? const Color(0xFFECFDF5) : const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: ok ? CM.borde2 : const Color(0xFFFED7AA), width: 1.5),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded, size: 17,
              color: ok ? CM.verdeOs : (medio ? CM.ambar : const Color(0xFFC2410C))),
          const SizedBox(width: 8),
          Expanded(child: Text(texto, style: cf(size: 12.5, h: 1.35,
              color: ok ? const Color(0xFF065F46) : const Color(0xFF7C2D12)))),
        ]),
      );

  Widget _hero(PanelContabilidad p) {
    final r = p.resultado;
    final etiqueta = switch (p.tipo) {
      TipoPanel.dia => 'VENDIDO',
      TipoPanel.semana => 'VENDIDO EN LA SEMANA',
      TipoPanel.rango => 'VENDIDO EN EL PERÍODO',
      TipoPanel.mes => 'VENDIDO EN ${_mesesLargos[p.desde.month].toUpperCase()}',
      TipoPanel.anio => 'VENDIDO EN ${p.desde.year}',
    } + (p.bonosVendidosCantidad > 0 ? ' (PRODUCTOS)' : '');
    String? comp;
    if (p.compPct != null) {
      final sube = p.compPct! >= 0;
      comp = '${sube ? '▲' : '▼'} ${p.compPct!.abs().toStringAsFixed(p.compPct!.abs() < 10 ? 1 : 0)}% vs ${p.compEtiqueta}';
    } else if (p.vendido > 0 || p.compVendido == 0) {
      comp = '${_cap(p.compEtiqueta)}: sin ventas';
    }
    final pc = p.porCada100;
    final gananciaPill = r.ganancia < 0
        ? 'en rojo'
        : pc >= 100 ? 'los cambios sumaron'
        : pc > 0 ? '\$$pc de cada \$100' : null;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(colors: [CM.oscuro, CM.verdeOs],
            begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(etiqueta, style: cf(size: 10.5, w: FontWeight.w700, color: const Color(0xCCFFFFFF), ls: .8)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
          child: Text(pesosCO(p.vendido), style: cf(size: 30, w: FontWeight.w800, color: Colors.white, ls: -.5)),
        ),
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('${p.numVentas} venta${p.numVentas == 1 ? '' : 's'}'
              '${p.numVentas > 0 ? ' · ticket ${pesosCO(p.ticket)}' : ''}',
              style: cf(size: 12, color: const Color(0xF2FFFFFF))),
          if (comp != null) _pildora(comp),
        ]),
        Container(height: 1, color: const Color(0x33FFFFFF), margin: const EdgeInsets.symmetric(vertical: 10)),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Te quedó (ganancia real)', style: cf(size: 11, color: const Color(0xD9FFFFFF))),
            Text(pesosCO(r.ganancia), style: cf(size: 19, w: FontWeight.w800,
                color: r.ganancia < 0 ? const Color(0xFFFECDD3) : Colors.white)),
          ])),
          if (gananciaPill != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: r.ganancia < 0 ? const Color(0xFFFECDD3) : CM.borde2,
                  borderRadius: BorderRadius.circular(8)),
              child: Text(gananciaPill, style: cf(size: 11, w: FontWeight.w700,
                  color: r.ganancia < 0 ? CM.rojo : CM.oscuro)),
            ),
        ]),
      ]),
    );
  }

  /// Compra de bonos: entra la plata, pero no es venta hasta que se gaste.
  Widget _bonosVendidos(PanelContabilidad p) => Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFDE68A), width: 1.5)),
        child: Row(children: [
          Container(
            width: 32, height: 32, alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.card_giftcard_rounded, size: 18, color: CM.ambar),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Bonos vendidos: ${p.bonosVendidosCantidad}',
                style: cf(size: 13, w: FontWeight.w800, color: const Color(0xFF92400E))),
            Text('Entró la plata; cuenta como venta cuando se gasten.',
                style: cf(size: 11.5, color: const Color(0xFF78350F), h: 1.3)),
          ])),
          const SizedBox(width: 8),
          Text(pesosCO(p.bonosVendidos), style: cf(size: 14, w: FontWeight.w800, color: const Color(0xFF92400E))),
        ]),
      );

  static Widget _pildora(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0x22FFFFFF), borderRadius: BorderRadius.circular(8)),
        child: Text(t, style: cf(size: 11.5, w: FontWeight.w700, color: Colors.white)),
      );

  Widget _cascada(PanelContabilidad p) {
    final r = p.resultado;
    final base = r.vendido <= 0 ? 1.0 : r.vendido;
    var corrido = 1.0;
    Widget fila(String k, double v, {bool resta = true, bool siempre = false}) {
      if (v == 0 && !siempre) return const SizedBox.shrink();
      final suma = !resta || v < 0;
      final ancho = (v.abs() / base).clamp(0.0, 1.0);
      final ini = suma ? corrido : (corrido - ancho).clamp(0.0, 1.0);
      corrido = suma ? corrido : ini;
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(k, style: cf(size: 12, color: const Color(0xFF334155)))),
            Text('${suma ? '+' : '−'} ${pesosCO(v.abs())}',
                style: cf(size: 12, w: FontWeight.w800, color: suma ? CM.verdeOs : CM.rojo)),
          ]),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 7,
              child: LayoutBuilder(builder: (_, c) => Stack(children: [
                Container(color: const Color(0xFFF1F5F9)),
                Positioned(
                  left: c.maxWidth * (suma ? 0 : ini), width: c.maxWidth * (suma ? ancho.clamp(.01, 1.0) : ancho),
                  top: 0, bottom: 0,
                  child: Container(decoration: BoxDecoration(
                      color: suma ? const Color(0xFF6EE7B7) : const Color(0xFFFDA4AF),
                      borderRadius: BorderRadius.circular(4))),
                ),
              ])),
            ),
          ),
        ]),
      );
    }

    return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('¿De dónde sale la ganancia?', sub: 'lo vendido menos lo que costó'),
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Vendido', style: cf(size: 12, color: const Color(0xFF334155)))),
            Text(pesosCO(r.vendido), style: cf(size: 12, w: FontWeight.w800)),
          ]),
          const SizedBox(height: 3),
          Container(height: 7, decoration: BoxDecoration(color: CM.verde, borderRadius: BorderRadius.circular(4))),
        ]),
      ),
      fila(r.cambiosDevoluciones < 0
              ? (p.devolucionesCantidad > 0
                  ? 'Cambios y devoluciones (sumaron)'
                  : 'Cambios (la clienta pagó diferencia)')
              : 'Cambios y devoluciones${p.devolucionesCantidad + p.cambiosCantidad > 0 ? ' (${p.devolucionesCantidad + p.cambiosCantidad})' : ''}',
          r.cambiosDevoluciones),
      fila('Costo de la mercancía', r.costo),
      fila(p.gastos.isEmpty ? 'Gastos'
              : 'Gastos (${p.gastos.take(2).map((g) => '${g['categoria']}'.toLowerCase()).join(', ')})',
          r.gastos),
      fila('Averías', r.averias),
      Container(
        padding: const EdgeInsets.only(top: 7),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: CM.borde2, width: 1.5))),
        child: Row(children: [
          Expanded(child: Text('= Ganancia', style: cf(size: 13, w: FontWeight.w800, color: CM.oscuro))),
          Text(pesosCO(r.ganancia), style: cf(size: 13, w: FontWeight.w800,
              color: r.ganancia < 0 ? CM.rojo : CM.oscuro)),
        ]),
      ),
      if (r.costo == 0 && r.vendido > 0)
        _nota('No hay costo registrado para lo vendido: la ganancia sale igual a lo vendido. '
            'Pon el precio de compra en los productos para verla real.'),
    ]));
  }

  static Widget _nota(String t) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
        decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(9)),
        child: Text(t, style: cf(size: 11, color: CM.gris2, h: 1.4)),
      );

  Widget _evolucion(BuildContext context, PanelContabilidad p) => switch (p.tipo) {
        TipoPanel.dia => _horas(p),
        TipoPanel.semana || TipoPanel.rango => _diasPeriodo(p),
        TipoPanel.mes => _calendario(p),
        TipoPanel.anio => _meses(p),
      };

  /// Semana y rango: una barra por día (también los que no vendieron).
  Widget _diasPeriodo(PanelContabilidad p) {
    final ds = p.evolucion;
    if (ds.isEmpty) return const SizedBox.shrink();
    final max = ds.map((d) => d.total).reduce((a, b) => a > b ? a : b);
    final pico = max > 0 ? ds.firstWhere((d) => d.total == max) : null;
    final conVentas = ds.where((d) => d.total > 0).length;
    final pocos = ds.length <= 7;
    const ini = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    String etiqueta(PuntoEvolucion d) {
      final f = d.fecha;
      if (f == null) return '${d.clave}';
      return pocos ? '${ini[f.weekday - 1]} ${f.day}' : '${f.day}';
    }

    return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('Día por día', sub: pico?.fecha == null ? null : 'pico: ${_dias[pico!.fecha!.weekday - 1]} ${pico.fecha!.day}'),
      SizedBox(
        height: 96,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final d in ds)
            Expanded(child: Semantics(
              button: onAbrirDia != null && d.fecha != null,
              label: '${d.fecha == null ? d.clave : '${_dias[d.fecha!.weekday - 1]} ${d.fecha!.day}'}: '
                  '${d.total > 0 ? pesosCO(d.total) : 'sin ventas'}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onAbrirDia == null || d.fecha == null ? null : () => onAbrirDia!(d.fecha!),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: pocos ? 3 : 1),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (pocos && d.total > 0)
                      FittedBox(child: Text(formatoCompacto(d.total),
                          style: cf(size: 9.5, w: FontWeight.w800, color: CM.oscuro))),
                    const SizedBox(height: 2),
                    Container(
                      height: d.total <= 0 || max <= 0 ? 3 : (d.total / max * 76).clamp(4.0, 76.0),
                      decoration: BoxDecoration(
                        color: d.total <= 0 ? const Color(0xFFE2E8F0) : d == pico ? CM.verde : const Color(0xFF6EE7B7),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                      ),
                    ),
                  ]),
                ),
              ),
            )),
        ]),
      ),
      const SizedBox(height: 4),
      Row(children: [
        for (final (i, d) in ds.indexed)
          Expanded(child: Text(
            pocos || i == 0 || i == ds.length - 1 || (d.fecha?.day ?? 0) % 5 == 0 ? etiqueta(d) : '',
            textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.clip,
            style: cf(size: pocos ? 10 : 8.5, w: d == pico ? FontWeight.w800 : FontWeight.w600,
                color: d == pico ? CM.tinta : CM.gris2))),
      ]),
      if (pocos)
        Row(children: [
          for (final d in ds)
            Expanded(child: Text(d.cantidad > 0 ? '${d.cantidad}' : '–', textAlign: TextAlign.center,
                style: cf(size: 9.5, color: CM.gris2))),
        ]),
      _nota(conVentas == 0
          ? 'Sin ventas en estos días.'
          : 'Se vendió $conVentas de ${ds.length} días.'
              '${pico != null && p.vendido > 0 ? ' El ${_dias[pico.fecha!.weekday - 1]} ${pico.fecha!.day} hizo el '
                  '${(pico.total / p.vendido * 100).round()}% del período.' : ''}'),
    ]));
  }

  Widget _horas(PanelContabilidad p) {
    final hs = p.evolucion;
    if (hs.isEmpty) {
      return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('¿A qué hora se vendió?'),
        Text('Sin ventas este día.', style: cf(size: 12, color: CM.gris2)),
      ]));
    }
    final max = hs.map((h) => h.total).reduce((a, b) => a > b ? a : b);
    final pico = hs.firstWhere((h) => h.total == max);
    return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('¿A qué hora se vendió?', sub: 'pico ${_hora(pico.clave)}'),
      SizedBox(
        height: 84,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final h in hs)
            Expanded(child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Semantics(
                label: '${_hora(h.clave)}: ${pesosCO(h.total)}, ${h.cantidad} ventas',
                child: FractionallySizedBox(
                  heightFactor: max <= 0 ? 0 : (h.total / max).clamp(.04, 1.0),
                  alignment: Alignment.bottomCenter,
                  child: Container(decoration: BoxDecoration(
                      color: h == pico ? CM.verde : CM.borde2,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(5)))),
                ),
              ),
            )),
        ]),
      ),
      const SizedBox(height: 4),
      Row(children: [
        for (final h in hs)
          Expanded(child: Text(
            hs.length <= 4 ? '${_hora(h.clave)}\n${formatoCompacto(h.total)} · ${h.cantidad}'
                : _hora(h.clave).replaceAll(' a. m.', 'a').replaceAll(' p. m.', 'p'),
            textAlign: TextAlign.center, maxLines: 2,
            style: cf(size: 9.5, color: CM.gris2, w: h == pico ? FontWeight.w800 : FontWeight.w500))),
      ]),
    ]));
  }

  Widget _calendario(PanelContabilidad p) {
    final ini = DateTime(p.desde.year, p.desde.month, 1);
    final diasMes = DateTime(ini.year, ini.month + 1, 0).day;
    final por = {for (final d in p.evolucion) d.clave: d};
    final max = p.evolucion.isEmpty ? 0.0 : p.evolucion.map((d) => d.total).reduce((a, b) => a > b ? a : b);
    final mejor = p.evolucion.isEmpty ? null : p.evolucion.firstWhere((d) => d.total == max);
    final conVentas = p.evolucion.where((d) => d.total > 0).length;
    final celdas = <Widget>[
      for (final d in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
        Center(child: Text(d, style: cf(size: 10, w: FontWeight.w700, color: CM.gris2))),
      for (var i = 1; i < ini.weekday; i++) const SizedBox.shrink(),
      for (var dia = 1; dia <= diasMes; dia++) _celdaDia(ini, dia, por[dia], max),
    ];
    return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('Día por día', sub: 'más verde = más ventas'),
      GridView.count(
        crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 4, crossAxisSpacing: 4, childAspectRatio: 1,
        children: celdas,
      ),
      if (mejor != null && max > 0)
        _nota('Mejor día: ${_dias[DateTime(ini.year, ini.month, mejor.clave).weekday - 1]} ${mejor.clave} '
            'con ${pesosCO(mejor.total)}'
            '${p.vendido > 0 ? ' (${(mejor.total / p.vendido * 100).round()}% del mes)' : ''}. '
            'Se vendió en $conVentas de ${p.hasta.day} días; '
            'promedio por día con ventas: ${pesosCO(conVentas == 0 ? 0 : p.vendido / conVentas)}.')
      else
        _nota('Sin ventas este mes.'),
    ]));
  }

  Widget _celdaDia(DateTime ini, int dia, PuntoEvolucion? d, double max) {
    final v = d?.total ?? 0;
    final nivel = v <= 0 || max <= 0 ? 0 : v / max > .66 ? 3 : v / max > .25 ? 2 : 1;
    final fondo = const [Color(0xFFF1F5F9), Color(0xFFD1FAE5), Color(0xFF6EE7B7), CM.verde][nivel];
    final fecha = DateTime(ini.year, ini.month, dia);
    return Semantics(
      button: onAbrirDia != null,
      label: 'Día $dia${v > 0 ? ': ${pesosCO(v)}' : ', sin ventas'}',
      child: InkWell(
        onTap: onAbrirDia == null ? null : () => onAbrirDia!(fecha),
        borderRadius: BorderRadius.circular(7),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 3, 4, 3),
          decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(7)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$dia', style: cf(size: 9.5, color: nivel == 3 ? const Color(0xFFECFDF5) : CM.gris2)),
            const Spacer(),
            if (v > 0)
              Align(alignment: Alignment.bottomRight, child: FittedBox(child: Text(formatoCompacto(v),
                  style: cf(size: 9, w: FontWeight.w800, color: nivel == 3 ? Colors.white : CM.oscuro)))),
          ]),
        ),
      ),
    );
  }

  Widget _meses(PanelContabilidad p) {
    final ms = p.evolucion;
    final maxAbs = ms.isEmpty ? 0.0 : ms.map((m) => m.ganancia.abs()).reduce((a, b) => a > b ? a : b);
    final mejor = ms.where((m) => m.ganancia > 0).fold<PuntoEvolucion?>(null,
        (a, b) => a == null || b.ganancia > a.ganancia ? b : a);
    final rojos = ms.where((m) => m.ganancia < 0).toList();
    return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('Mes a mes', sub: 'ganancia de cada mes'),
      const SizedBox(height: 14),
      SizedBox(
        height: 118,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final m in ms)
            Expanded(child: Semantics(
              button: onAbrirMes != null,
              label: '${m.nombre}: ganancia ${pesosCO(m.ganancia)}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onAbrirMes == null ? null : () => onAbrirMes!(m.clave),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (m.ganancia != 0)
                      FittedBox(child: Text(
                          '${m.ganancia < 0 ? '−' : ''}${formatoCompacto(m.ganancia.abs())}',
                          style: cf(size: 9, w: FontWeight.w800, color: m.ganancia < 0 ? CM.rojo : CM.oscuro))),
                    const SizedBox(height: 2),
                    Container(
                      height: maxAbs <= 0 ? 0 : (m.ganancia.abs() / maxAbs * 92).clamp(m.ganancia == 0 ? 0.0 : 3.0, 92.0),
                      decoration: BoxDecoration(
                        color: m.ganancia < 0 ? const Color(0xFFFDA4AF)
                            : m == mejor ? CM.verde : const Color(0xFF6EE7B7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ]),
                ),
              ),
            )),
        ]),
      ),
      Container(height: 1, color: const Color(0xFFE2E8F0)),
      const SizedBox(height: 4),
      Row(children: [
        for (var i = 0; i < ms.length; i++)
          Expanded(child: Text(_inicialMes[(ms[i].clave - 1) % 12], textAlign: TextAlign.center,
              style: cf(size: 9.5, color: CM.gris2))),
      ]),
      if (mejor != null || rojos.isNotEmpty)
        _nota([
          if (mejor != null) 'Mejor mes: ${mejor.nombre.toLowerCase()}.',
          if (rojos.isNotEmpty)
            '${rojos.map((m) => m.nombre).join(' y ')} ${rojos.length == 1 ? 'quedó' : 'quedaron'} en rojo'
                '${rojos.length == 1 && rojos.first.total > 0 ? ': se vendieron ${pesosCO(rojos.first.total)}' : ''}.',
        ].join(' ')),
    ]));
  }

  Widget _plata(PanelContabilidad p) {
    final total = p.plataNueva <= 0 ? 1.0 : p.plataNueva;
    return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('¿Por dónde entró la plata?',
          sub: p.bonosVendidos > 0 ? 'ventas + bonos + abonos' : 'ventas + abonos'),
      if (p.plata.isEmpty)
        Text('No entró plata en este período.', style: cf(size: 12, color: CM.gris2))
      else ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(height: 12, child: Row(children: [
            for (final (i, m) in p.plata.indexed) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(flex: (m.total / total * 1000).round().clamp(1, 1000),
                  child: Container(color: _colorMedio(m.medio))),
            ],
          ])),
        ),
        const SizedBox(height: 9),
        for (final m in p.plata) _filaMedio(m),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            Expanded(child: Text('Plata nueva', style: cf(size: 12.5, w: FontWeight.w800))),
            Text(pesosCO(p.plataNueva), style: cf(size: 12.5, w: FontWeight.w800)),
          ]),
        ),
      ],
      if (p.bonos > 0 || p.credito > 0 || p.bonosVendidos > 0)
        _nota([
          if (p.bonosVendidos > 0) 'Incluye ${pesosCO(p.bonosVendidos)} de bonos vendidos.',
          if (p.bonos > 0) 'Aparte, ${pesosCO(p.bonos)} en productos se '
              'pagaron con bonos (bonos redimidos): esa plata entró el día que se vendió el bono, '
              'por eso no se suma otra vez.',
          if (p.credito > 0) '${pesosCO(p.credito)} se vendieron a crédito: entran cuando el cliente abona.',
        ].join(' ')),
    ]));
  }

  Widget _filaMedio(PlataMedio m) {
    final partes = [
      if (m.ventas > 0) 'ventas ${pesosCO(m.ventas)}',
      if (m.bonos > 0) 'bonos ${pesosCO(m.bonos)}',
      if (m.abonos > 0) 'abonos ${pesosCO(m.abonos)}',
      if (m.cambios > 0) 'cambios ${pesosCO(m.cambios)}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(
            color: _colorMedio(m.medio), borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 7),
        Expanded(child: Text.rich(TextSpan(children: [
          TextSpan(text: _medio(m.medio), style: cf(size: 12, color: const Color(0xFF334155))),
          if (partes.length > 1)
            TextSpan(text: '  ${partes.join(' + ')}', style: cf(size: 10.5, color: CM.gris2)),
        ]), maxLines: 2)),
        Text(pesosCO(m.total), style: cf(size: 12, w: FontWeight.w800)),
      ]),
    );
  }

  Widget _cierres(PanelContabilidad p) {
    if (p.cierresTotal == 0) {
      return _aviso(p.tipo == TipoPanel.dia
          ? 'Aún no hay cierres de caja de este día.'
          : 'No hay cierres de caja en este período.', medio: true);
    }
    final dia = p.tipo == TipoPanel.dia;
    if (p.sobrantes == 0 && p.faltantes == 0) {
      final quien = p.cierres.map((c) => c.empleado).toSet().join(', ');
      return _aviso(
          dia
              ? 'Caja cuadrada. ${p.cierresTotal} cierre${p.cierresTotal == 1 ? '' : 's'}'
                  '${quien.isEmpty ? '' : ' de $quien'}, ${p.cierresTotal == 1 ? 'exacto' : 'todos exactos'}.'
                  ' Efectivo que debía quedar: ${pesosCO(p.efEsperado)}.'
              : 'Caja cuadrada: los ${p.cierresTotal} cierres salieron exactos.',
          ok: true);
    }
    Widget chip(String t, Color fondo, Color tinta) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(8)),
          child: Text(t, style: cf(size: 11, w: FontWeight.w700, color: tinta)),
        );
    return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('Cierres de caja', sub: '${p.cierresTotal} cierre${p.cierresTotal == 1 ? '' : 's'}'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        if (p.cierresExactos > 0)
          chip('${p.cierresExactos} exacto${p.cierresExactos == 1 ? '' : 's'}', const Color(0xFFD1FAE5), const Color(0xFF065F46)),
        if (p.sobrantes > 0)
          chip('${p.sobrantes} sobrante${p.sobrantes == 1 ? '' : 's'} +${pesosCO(p.sobranteTotal)}',
              const Color(0xFFFEF3C7), const Color(0xFF92400E)),
        if (p.faltantes > 0)
          chip('${p.faltantes} faltante${p.faltantes == 1 ? '' : 's'} −${pesosCO(p.faltanteTotal.abs())}',
              const Color(0xFFFFE4E6), const Color(0xFF9F1239)),
      ]),
      const SizedBox(height: 4),
      for (final c in p.cierres.where((c) => c.diferencia.abs() >= 1))
        _fila(
          titulo: '${_fechaCorta(c.fecha)} · ${c.empleado}',
          detalle: c.diferencia > 0 ? 'Sobrante' : 'Faltante',
          valor: '${c.diferencia > 0 ? '+' : '−'}${pesosCO(c.diferencia.abs())}',
          colorValor: c.diferencia > 0 ? CM.ambar : CM.rojo,
        ),
      if (dia) _nota('Efectivo que debía quedar en el día: ${pesosCO(p.efEsperado)} '
          '(entró ${pesosCO(p.efEntro)} − gastos ${pesosCO(p.efGastos)}'
          '${p.efDevuelto > 0 ? ' − devuelto ${pesosCO(p.efDevuelto)}' : ''}).'),
    ]));
  }

  static String _fechaCorta(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return iso;
    return '${d.day} ${_mesesLargos[d.month].substring(0, 3)}';
  }

  Widget _kpis(PanelContabilidad p) {
    Widget k(String t, String v, String s) => Expanded(child: Container(
          padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CM.borde, width: 1.5)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: cf(size: 10.5, w: FontWeight.w700, color: CM.gris)),
            const SizedBox(height: 2),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                child: Text(v, style: cf(size: 16, w: FontWeight.w800))),
            Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 10.5, color: CM.gris2)),
          ]),
        ));
    final clientas = p.abonos.map((a) => a['cliente']).toSet().length;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      k('Abonos recibidos', pesosCO(p.abonosTotal),
          '${p.abonosCantidad} abono${p.abonosCantidad == 1 ? '' : 's'}'
          '${clientas > 0 ? ' · $clientas cliente${clientas == 1 ? '' : 's'}' : ''}'),
      const SizedBox(width: 8),
      p.tipo == TipoPanel.dia
          ? k('Separados nuevos', '${p.separadosCantidad}',
              p.separadosCantidad == 0 ? 'ninguno' : 'por ${pesosCO(p.separadosTotal)}')
          : k('Gastos', pesosCO(p.resultado.gastos),
              p.vendido > 0 ? '${(p.resultado.gastos / p.vendido * 100).toStringAsFixed(1).replaceAll('.', ',')}% de lo vendido'
                  : 'del período'),
    ]);
  }

  Widget _productos(PanelContabilidad p) => _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo(p.tipo == TipoPanel.dia ? 'Lo más vendido' : 'Productos que más dejan',
            sub: 'con su ganancia'),
        for (final (i, x) in p.productos.indexed)
          _fila(
            rank: '${i + 1}',
            titulo: x.nombre,
            detalle: '${_num(x.cantidad)} und · vendido ${pesosCO(x.vendido)}',
            valor: pesosCO(x.ganancia),
            sub: x.tieneCosto ? 'gana ${x.margen.round()}%' : 'sin costo',
            ultimo: i == p.productos.length - 1,
          ),
      ]));

  static String _num(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  Widget _vendedores(PanelContabilidad p) => _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titulo('Quién vendió'),
        for (final (i, v) in p.vendedores.indexed)
          _fila(
            rank: _iniciales('${v['nombre']}'),
            titulo: '${v['nombre']}',
            detalle: '${v['ventas']} venta${v['ventas'] == 1 ? '' : 's'}'
                '${p.vendido > 0 ? ' · ${((v['total'] as num) / p.vendido * 100).round()}% de lo vendido' : ''}',
            valor: pesosCO((v['total'] as num).toDouble()),
            ultimo: i == p.vendedores.length - 1,
          ),
      ]));

  static String _iniciales(String n) {
    final ps = n.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (ps.isEmpty) return '—';
    return (ps.first[0] + (ps.length > 1 ? ps[1][0] : '')).toUpperCase();
  }

  Widget _movimientos(BuildContext context, PanelContabilidad p) {
    final filas = <Widget>[];
    void add(IconData i, String t, String d, String? v, List<(String, String)> detalle, String tituloHoja) {
      filas.add(_fila(
        icono: i, titulo: t, detalle: d, valor: v, flecha: detalle.isNotEmpty,
        onTap: detalle.isEmpty ? null : () => _hoja(context, tituloHoja, detalle),
      ));
    }

    if (p.abonosCantidad > 0) {
      final nombres = p.abonos.map((a) => '${a['cliente']}').toSet().take(2).join(', ');
      add(Icons.payments_outlined, 'Abonos', '${p.abonosCantidad} · $nombres', pesosCO(p.abonosTotal),
          [for (final a in p.abonos) ('${a['cliente']} · ${_medio('${a['metodo']}').toLowerCase()}',
              pesosCO((a['monto'] as num).toDouble()))],
          'Abonos');
    }
    if (p.cambiosCantidad > 0) {
      add(Icons.swap_horiz_rounded, 'Cambios',
          '${p.cambiosCantidad}${p.cambiosCobrado > 0 ? ' · pagaron ${pesosCO(p.cambiosCobrado)} de diferencia' : ''}',
          '${p.cambiosEfecto >= 0 ? '+' : '−'}${pesosCO(p.cambiosEfecto.abs())}', const [], '');
    }
    if (p.devolucionesCantidad > 0) {
      add(Icons.undo_rounded, 'Devoluciones', '${p.devolucionesCantidad} · se devolvió plata',
          '−${pesosCO(p.devolucionesPlata)}', const [], '');
    }
    if (p.gastos.isNotEmpty) {
      add(Icons.receipt_long_outlined, 'Gastos',
          p.gastos.take(2).map((g) => '${g['categoria']}').join(', '), pesosCO(p.resultado.gastos),
          [for (final g in p.gastos) ('${g['categoria']} (${g['cantidad']})', pesosCO((g['total'] as num).toDouble()))],
          'Gastos por categoría');
    }
    if (p.separadosCantidad > 0) {
      add(Icons.schedule_rounded, 'Separados nuevos',
          '${p.separadosCantidad} separado${p.separadosCantidad == 1 ? '' : 's'}', pesosCO(p.separadosTotal),
          [for (final s in p.separados) ('${s['cliente']}', pesosCO((s['total'] as num).toDouble()))],
          'Separados nuevos');
    }
    if (filas.isEmpty) return const SizedBox.shrink();
    return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('Movimientos', sub: 'toca para ver el detalle'),
      ...filas,
    ]));
  }

  static void _hoja(BuildContext context, String titulo, List<(String, String)> filas) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .75),
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 8),
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)))),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
              child: Text(titulo, style: cf(size: 16, w: FontWeight.w800)),
            ),
            Flexible(child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              children: [
                for (final (i, (k, v)) in filas.indexed)
                  _fila(titulo: k, valor: v, ultimo: i == filas.length - 1),
              ],
            )),
          ]),
        ),
      ),
    );
  }

  static Widget _fila({String? rank, IconData? icono, required String titulo, String? detalle,
      String? valor, String? sub, Color? colorValor, bool ultimo = false, bool flecha = false,
      VoidCallback? onTap}) {
    final w = Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: ultimo ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
      child: Row(children: [
        if (rank != null || icono != null) ...[
          Container(
            width: 26, height: 26, alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(8)),
            child: icono != null ? Icon(icono, size: 15, color: CM.verdeOs)
                : Text(rank!, style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs)),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12.5, w: FontWeight.w700)),
          if (detalle != null)
            Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11, color: CM.gris2)),
        ])),
        const SizedBox(width: 8),
        if (valor != null)
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(valor, style: cf(size: 12.5, w: FontWeight.w800, color: colorValor ?? CM.tinta)),
            if (sub != null) Text(sub, style: cf(size: 10.5, w: FontWeight.w600, color: CM.verdeOs)),
          ]),
        if (flecha) const Padding(padding: EdgeInsets.only(left: 4),
            child: Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF94A3B8))),
      ]),
    );
    return onTap == null ? w : InkWell(onTap: onTap, child: w);
  }

  Widget _tablaAnio(PanelContabilidad p) {
    final con = p.evolucion.where((m) => m.total != 0 || m.cambios != 0 || m.gastos != 0 || m.ganancia != 0).toList();
    final sin = p.evolucion.where((m) => !con.contains(m) && m.clave <= (p.hasta.year == p.desde.year ? p.hasta.month : 12)).toList();
    TextStyle th = cf(size: 10, w: FontWeight.w700, color: CM.gris2);
    TextStyle td = cf(size: 11);
    Widget celda(String t, TextStyle s, {bool izq = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Text(t, textAlign: izq ? TextAlign.left : TextAlign.right, style: s));
    String c(double v) => '${v < 0 ? '−' : ''}${formatoCompacto(v.abs())}';
    final tot = (
      p.evolucion.fold<double>(0, (a, m) => a + m.total),
      p.evolucion.fold<double>(0, (a, m) => a + m.cambios),
      p.evolucion.fold<double>(0, (a, m) => a + m.gastos),
      p.evolucion.fold<double>(0, (a, m) => a + m.ganancia),
    );
    return _caja(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('Mes por mes', sub: 'K = miles · M = millones'),
      Table(
        columnWidths: const {0: FlexColumnWidth(1.25)},
        children: [
          TableRow(
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0)))),
            children: [celda('Mes', th, izq: true), celda('Vendido', th), celda('Camb./dev.', th),
              celda('Gastos', th), celda('Ganancia', th)]),
          for (final m in con)
            TableRow(children: [
              celda(m.nombre, td, izq: true),
              celda(c(m.total), td),
              celda(m.cambios < 0 ? '+${c(-m.cambios)}' : c(m.cambios), td),
              celda(c(m.gastos), td),
              celda(c(m.ganancia), m.ganancia < 0 ? cf(size: 11, w: FontWeight.w700, color: CM.rojo) : td),
            ]),
          TableRow(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: CM.borde2, width: 1.5))),
            children: [
              celda('Total', cf(size: 11, w: FontWeight.w800), izq: true),
              celda(c(tot.$1), cf(size: 11, w: FontWeight.w800)),
              celda(tot.$2 < 0 ? '+${c(-tot.$2)}' : c(tot.$2), cf(size: 11, w: FontWeight.w800)),
              celda(c(tot.$3), cf(size: 11, w: FontWeight.w800)),
              celda(c(tot.$4), cf(size: 11, w: FontWeight.w800, color: tot.$4 < 0 ? CM.rojo : CM.tinta)),
            ]),
        ],
      ),
      if (sin.isNotEmpty)
        _nota('Sin movimiento: ${sin.map((m) => m.nombre.substring(0, 3).toLowerCase()).join(', ')}.'),
    ]));
  }
}
