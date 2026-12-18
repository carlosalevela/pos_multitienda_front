// Formatos diarios en el computador (diseño v3.3 aprobado el 2026-12-17):
// a la izquierda los turnos del mes; a la derecha el turno elegido con sus
// cuadros, la planilla de 14 conceptos (como en el papel), la nota y por
// dónde entró la plata. Paleta análoga del verde; el rojo, solo lo que resta.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/sesion_historial.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/caja_service.dart';
import '../../../widgets/tablero_pc.dart';
import 'acciones_formato.dart';
import 'formato_vista.dart';
import 'planilla_grande_pc.dart';

TextStyle _t(double t, FontWeight w, Color c, {bool num = false, double? alto, double? esp}) {
  final s = fT(t, w, c, alto: alto, espacio: esp);
  return num ? s.copyWith(fontFeatures: const [FontFeature.tabularFigures()]) : s;
}

class FormatosEscritorio extends StatefulWidget {
  /// Para las pruebas: el mes que se abre.
  final DateTime? mesInicial;
  const FormatosEscritorio({super.key, this.mesInicial});

  @override
  State<FormatosEscritorio> createState() => _FormatosEscritorioState();
}

class _FormatosEscritorioState extends State<FormatosEscritorio> {
  final _service = CajaService();
  late DateTime _mes;
  List<SesionHistorial> _turnos = [];
  bool _cargando = true;
  bool _error = false;
  Cuadre? _filtro;
  int? _selId;
  final _vistas = <int, VistaTurno>{};
  bool _cargandoDetalle = false;
  bool _errorDetalle = false;
  AccionFormato? _accion;
  int _pedido = 0;

  @override
  void initState() {
    super.initState();
    final h = widget.mesInicial ?? DateTime.now();
    _mes = DateTime(h.year, h.month);
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargarMes());
  }

  bool get _esMesActual {
    final h = DateTime.now();
    return _mes.year == h.year && _mes.month == h.month;
  }

  String _iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _cargarMes() async {
    final pedido = ++_pedido;
    setState(() {
      _cargando = true;
      _error = false;
    });
    final auth = context.read<AuthProvider>();
    final r = await _service.getHistorialSesiones(
      tiendaId: auth.tiendaId > 0 ? auth.tiendaId : null,
      estado: 'cerrada',
      misSesiones: auth.rol == 'cajero',
      desde: _iso(DateTime(_mes.year, _mes.month, 1)),
      hasta: _iso(DateTime(_mes.year, _mes.month + 1, 0)),
      limit: 100,
    );
    if (!mounted || pedido != _pedido) return;
    final items = (r['items'] as List<Map<String, dynamic>>).map(SesionHistorial.fromJson).toList();
    final turnos = turnosDelMes(items, _mes);
    setState(() {
      _cargando = false;
      _error = r['error'] == true;
      _turnos = turnos;
      _filtro = null;
      _selId = turnos.isEmpty ? null : turnos.first.id;
    });
    if (_selId != null) unawaited(_abrir(_selId!));
  }

  void _cambiarMes(int delta) {
    setState(() => _mes = DateTime(_mes.year, _mes.month + delta));
    _cargarMes();
  }

  Future<void> _abrir(int id) async {
    setState(() {
      _selId = id;
      _errorDetalle = false;
    });
    if (_vistas.containsKey(id)) return;
    setState(() => _cargandoDetalle = true);
    VistaTurno? vista;
    try {
      final r = await _service.getDetalleSesion(id).timeout(const Duration(seconds: 15));
      if (r['success'] == true && r['data'] != null) {
        vista = VistaTurno.de(SesionHistorial.fromJson(r['data'] as Map<String, dynamic>));
      }
    } catch (e) {
      debugPrint('[Formatos] detalle $id: $e');
    }
    if (!mounted || _selId != id) return;
    setState(() {
      _cargandoDetalle = false;
      if (vista != null) {
        _vistas[id] = vista;
      } else {
        _errorDetalle = true;
      }
    });
  }

  Future<void> _hacer(AccionFormato a) async {
    final v = _vistas[_selId];
    if (v == null || _accion != null) return;
    setState(() => _accion = a);
    try {
      await hacerAccion(context, v, a);
    } finally {
      if (mounted) setState(() => _accion = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: FV.fondo,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 440, child: _izquierda()),
        const SizedBox(width: 14),
        Expanded(child: _derecha()),
      ]),
    );
  }

  // ══════════ Izquierda ══════════

  Widget _tarjeta({required Widget child, EdgeInsets padding = const EdgeInsets.all(16)}) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: FV.borde),
          borderRadius: BorderRadius.circular(18),
        ),
        child: child,
      );

  Widget _izquierda() {
    final visibles = _filtro == null ? _turnos : _turnos.where((t) => cuadreDe(t.diferencia) == _filtro).toList();
    return _tarjeta(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const IconoPropio('formatos', tam: 44, fondo: FV.cuadroFondo, sombra: false),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Formatos diarios', style: _t(20, FontWeight.w800, FV.tinta)),
              Text('Un formato por cada turno cerrado', style: _t(12.5, FontWeight.w400, FV.tinta2)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        _mesYResumen(),
        const SizedBox(height: 12),
        _filtros(),
        const SizedBox(height: 12),
        Expanded(child: _lista(visibles)),
      ]),
    );
  }

  Widget _mesYResumen() {
    final r = resumenMes(_turnos);
    Widget flecha(String t, Key k, VoidCallback? f) => SizedBox(
          width: 32,
          height: 32,
          child: Material(
            color: f == null ? FV.encabezado : Colors.white,
            shape: RoundedRectangleBorder(
                side: BorderSide(color: f == null ? FV.fondo : FV.borde), borderRadius: BorderRadius.circular(9)),
            child: InkWell(
              key: k,
              onTap: f,
              borderRadius: BorderRadius.circular(9),
              child: Center(
                  child: Text(t, style: _t(18, FontWeight.w800, f == null ? const Color(0xFFC2CEC8) : FV.verde))),
            ),
          ),
        );
    Widget dato(String t, String v, Color punto, Color tinta, {bool linea = true}) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
            decoration: BoxDecoration(border: linea ? const Border(left: BorderSide(color: FV.borde)) : null),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: punto, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Flexible(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: fEtiqueta(FV.tinta2))),
              ]),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(v, style: _t(19, FontWeight.w800, tinta, num: true)),
              ),
            ]),
          ),
        );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(border: Border.all(color: FV.borde), borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: const BoxDecoration(color: FV.encabezado, border: Border(bottom: BorderSide(color: FV.borde))),
          child: Row(children: [
            flecha('‹', const Key('fmt_mes_ant'), () => _cambiarMes(-1)),
            Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const IconoPropio('sep_calendario', tam: 22, fondo: Colors.transparent, sombra: false),
                const SizedBox(width: 6),
                Text('${mesesF[_mes.month][0].toUpperCase()}${mesesF[_mes.month].substring(1)} ${_mes.year}',
                    key: const Key('fmt_mes'), style: _t(15, FontWeight.w800, FV.tinta)),
              ]),
            ),
            flecha('›', const Key('fmt_mes_sig'), _esMesActual ? null : () => _cambiarMes(1)),
          ]),
        ),
        Row(children: [
          dato('TURNOS', '${r.turnos}', const Color(0xFF0D9488), FV.tinta, linea: false),
          dato('VENDIERON', plataCorta(r.vendido), FV.cuadro, FV.tinta),
          dato('SIN CUADRAR', '${r.sinCuadrar}', FV.falto, r.sinCuadrar > 0 ? FV.faltoTinta : FV.tinta),
        ]),
      ]),
    );
  }

  Widget _filtros() {
    final r = resumenMes(_turnos);
    Widget f(String t, int n, Cuadre? c, Color? punto, int flex) {
      final on = _filtro == c;
      return Expanded(
        flex: flex,
        child: GestureDetector(
          key: Key('fmt_filtro_${c?.name ?? 'todos'}'),
          onTap: () => setState(() => _filtro = c),
          child: Container(
            height: 32,
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              boxShadow: on ? const [BoxShadow(color: Color(0x240F1A14), blurRadius: 4, offset: Offset(0, 1))] : null,
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (punto != null) ...[
                Container(width: 8, height: 8, decoration: BoxDecoration(color: punto, shape: BoxShape.circle)),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '$t ', style: _t(12.5, FontWeight.w700, on ? FV.tinta : FV.tinta2)),
                    TextSpan(text: '$n', style: _t(12.5, FontWeight.w700, on ? FV.verde : const Color(0xFF8A9A92))),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ]),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xFFE7F8EF), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        f('Todos', r.turnos, null, null, 8),
        const SizedBox(width: 4),
        f('Cuadraron', r.porCuadre[Cuadre.cuadro]!, Cuadre.cuadro, FV.cuadro, 13),
        const SizedBox(width: 4),
        f('Sobró', r.porCuadre[Cuadre.sobro]!, Cuadre.sobro, FV.sobro, 10),
        const SizedBox(width: 4),
        f('Faltó', r.porCuadre[Cuadre.falto]!, Cuadre.falto, FV.falto, 10),
      ]),
    );
  }

  Widget _lista(List<SesionHistorial> visibles) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator(color: FV.verde));
    }
    if (_error) {
      return _aviso(
        'cierre_alerta',
        'No se pudieron cargar los turnos',
        'Revisa el internet e intenta otra vez.',
        boton: _botonChico('Reintentar', const Key('fmt_reintentar'), _cargarMes),
      );
    }
    if (_turnos.isEmpty) {
      return _aviso('sep_calendario', 'Sin turnos cerrados en ${mesesF[_mes.month]}',
          'Cuando se cierre una caja, su formato aparece aquí.');
    }
    if (visibles.isEmpty) {
      return _aviso('cierre_listo', 'Ningún turno con ese filtro', 'Toca «Todos» para verlos todos.');
    }
    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: visibles.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (_, i) => _filaTurno(visibles[i]),
    );
  }

  Widget _filaTurno(SesionHistorial t) {
    final on = t.id == _selId;
    final c = cuadreDe(t.diferencia);
    final e = estiloCuadre(c);
    final d = diaDelTurno(t);
    final n = ventasDelTurno(t);
    final estado = c == Cuadre.cuadro ? e.texto : '${e.texto} ${plataF(t.diferencia.abs())}';
    return Material(
      color: on ? FV.encabezado : Colors.white,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: on ? FV.tinta : const Color(0xFFE2F5EB)),
        borderRadius: BorderRadius.circular(13),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('fmt_turno_${t.id}'),
        onTap: () => _abrir(t.id),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 4, color: e.punto),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(5, 7, 12, 7),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: const Color(0xFFE7F8EF), borderRadius: BorderRadius.circular(11)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('${d.day}', style: _t(18, FontWeight.w800, FV.tinta, alto: 1)),
                      const SizedBox(height: 2),
                      Text(diasCortos[d.weekday], style: _t(9.5, FontWeight.w800, FV.tinta2, esp: .5)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.empleadoNombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: _t(14, FontWeight.w700, FV.tinta)),
                      const SizedBox(height: 2),
                      Text('${horasTurno(t)} · ${n == 0 ? 'sin ventas' : '$n venta${n == 1 ? '' : 's'}'}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12, FontWeight.w400, FV.tinta2)),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(plataF(t.ventasTotal), style: _t(14.5, FontWeight.w800, FV.tinta, num: true)),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: e.fondo, borderRadius: BorderRadius.circular(99)),
                      child: Text(estado, style: _t(11.5, FontWeight.w800, e.tinta, num: true)),
                    ),
                  ]),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _aviso(String icono, String titulo, String texto, {Widget? boton}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            IconoPropio(icono, tam: 56, fondo: FV.encabezado, sombra: false),
            const SizedBox(height: 12),
            Text(titulo, textAlign: TextAlign.center, style: _t(15, FontWeight.w800, FV.tinta)),
            const SizedBox(height: 4),
            Text(texto, textAlign: TextAlign.center, style: _t(13, FontWeight.w400, FV.tinta2)),
            if (boton != null) ...[const SizedBox(height: 12), boton],
          ]),
        ),
      );

  Widget _botonChico(String t, Key k, VoidCallback f) => OutlinedButton(
        key: k,
        onPressed: f,
        style: OutlinedButton.styleFrom(
          foregroundColor: FV.verde,
          side: const BorderSide(color: FV.bordeFuerte),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        ),
        child: Text(t, style: _t(13, FontWeight.w700, FV.verde)),
      );

  // ══════════ Derecha ══════════

  Widget _derecha() {
    final sel = _turnos.where((t) => t.id == _selId).firstOrNull;
    final v = _selId == null ? null : _vistas[_selId];
    Widget cuerpo;
    if (_cargando) {
      cuerpo = const Center(child: CircularProgressIndicator(color: FV.verde));
    } else if (sel == null) {
      cuerpo = _aviso('formatos', 'Elige un turno', 'Aquí aparece su formato del día.');
    } else if (v == null && _errorDetalle) {
      cuerpo = Column(children: [
        _encabezado(sel, null),
        Expanded(
          child: _aviso('cierre_alerta', 'No se pudo cargar este formato',
              'Sin el detalle del turno los números saldrían incompletos. Revisa el internet.',
              boton: _botonChico('Reintentar', const Key('fmt_detalle_reintentar'), () => _abrir(sel.id))),
        ),
      ]);
    } else if (v == null || _cargandoDetalle && v.turno.id != sel.id) {
      cuerpo = Column(children: [
        _encabezado(sel, null),
        const Expanded(child: Center(child: CircularProgressIndicator(color: FV.verde))),
      ]);
    } else {
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _encabezado(sel, v),
        const SizedBox(height: 12),
        SizedBox(height: 80, child: _cuadros(v)),
        const SizedBox(height: 12),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _planilla(v)),
            const SizedBox(width: 14),
            SizedBox(width: 268, child: _lado(v)),
          ]),
        ),
      ]);
    }
    return _tarjeta(padding: const EdgeInsets.fromLTRB(18, 16, 18, 16), child: cuerpo);
  }

  Widget _encabezado(SesionHistorial t, VistaTurno? v) {
    final listo = v != null;
    Widget boton(AccionFormato a, String texto, String icono, Key k) {
      final ocupado = _accion == a;
      return Padding(
        padding: const EdgeInsets.only(left: 10),
        child: SizedBox(
          height: 40,
          child: OutlinedButton(
            key: k,
            onPressed: listo && _accion == null ? () => _hacer(a) : null,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: FV.borde),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (ocupado)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: FV.verde))
              else
                IconoPropio(icono, tam: 22, fondo: Colors.transparent, sombra: false),
              const SizedBox(width: 8),
              Text(texto, style: _t(13.5, FontWeight.w700, listo ? FV.tinta : FV.apagado)),
            ]),
          ),
        ),
      );
    }

    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tituloDia(diaDelTurno(t)),
              key: const Key('fmt_titulo'), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: _t(22, FontWeight.w800, FV.tinta)),
          const SizedBox(height: 2),
          Text('Turno #${t.id} · ${t.tiendaNombre} · ${t.empleadoNombre}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(13, FontWeight.w400, FV.tinta2)),
        ]),
      ),
      boton(AccionFormato.whatsapp, 'WhatsApp', 'cierre_mensaje', const Key('fmt_whatsapp')),
      boton(AccionFormato.imprimir, 'Imprimir', 'cierre_imprimir', const Key('fmt_imprimir')),
      Padding(
        padding: const EdgeInsets.only(left: 10),
        child: SizedBox(
          height: 40,
          child: FilledButton(
            key: const Key('fmt_grande'),
            onPressed: listo ? () => mostrarPlanillaGrande(context, v) : null,
            style: FilledButton.styleFrom(
              backgroundColor: FV.verde,
              disabledBackgroundColor: const Color(0xFFE5EEEA),
              padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const IconoPropio('cierre_recibo', tam: 26, fondo: Colors.white, radio: 7, sombra: false),
              const SizedBox(width: 8),
              Text('Ver planilla grande', style: _t(13.5, FontWeight.w800, Colors.white)),
            ]),
          ),
        ),
      ),
    ]);
  }

  Widget _cuadros(VistaTurno v) {
    Widget tile(String titulo, String valor, String nota, String icono, Color chip, Color tinta, Key k) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: FV.borde),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              IconoPropio(icono, tam: 44, fondo: chip, sombra: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: fEtiqueta(tinta)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(valor, key: k, style: _t(21, FontWeight.w800, FV.tinta, num: true, alto: 1.2)),
                  ),
                  Text(nota, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12, FontWeight.w400, FV.tinta2)),
                ]),
              ),
            ]),
          ),
        );
    final nv = v.numVentas, na = v.numAbonos, ng = v.numGastos;
    final c = v.cuadre;
    final colores = switch (c) {
      Cuadre.cuadro => const [Color(0xFF064E3B), Color(0xFF047857)],
      Cuadre.sobro => const [Color(0xFF134E4A), Color(0xFF0F766E)],
      Cuadre.falto => const [Color(0xFF9F1239), Color(0xFFBE123C)],
    };
    final titulo = switch (c) { Cuadre.cuadro => 'CUADRÓ EXACTO', Cuadre.sobro => 'SOBRÓ', Cuadre.falto => 'FALTÓ' };
    final valor = c == Cuadre.cuadro ? r'$0' : '${c == Cuadre.sobro ? '+' : '−'}${plataF(v.diferencia.abs())}';
    TextStyle blanco(double t, FontWeight w, {double o = 1}) =>
        _t(t, w, Colors.white.withValues(alpha: o), num: true);
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      tile('VENDIERON', plataF(v.vendido), nv == 0 ? 'sin ventas' : '$nv venta${nv == 1 ? '' : 's'}', 'cierre_venta',
          FV.cuadroFondo, FV.verde, const Key('fmt_vendieron')),
      const SizedBox(width: 10),
      tile('ABONOS', plataF(v.abonos), na == 0 ? 'ninguno' : '$na abono${na == 1 ? '' : 's'}', 'sep_abono',
          FV.sobroFondo, const Color(0xFF0F766E), const Key('fmt_abonos')),
      const SizedBox(width: 10),
      tile('GASTOS', v.gastos == 0 ? r'$0' : '−${plataF(v.gastos)}',
          ng == 0 ? 'ninguno' : '$ng${v.gastoPrincipal.isEmpty ? '' : ' · ${v.gastoPrincipal}'}', 'gastos',
          FV.faltoFondo, FV.rojo, const Key('fmt_gastos')),
      const SizedBox(width: 10),
      Container(
        width: 340,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colores),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Row(children: [
                Expanded(child: Text('Debía haber', style: blanco(12, FontWeight.w400, o: .85))),
                Text(plataF(v.debiaHaber), style: blanco(13.5, FontWeight.w800)),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(child: Text('Contaron', style: blanco(12, FontWeight.w400, o: .85))),
                Text(plataF(v.contaron), style: blanco(13.5, FontWeight.w800)),
              ]),
            ]),
          ),
          Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 14), color: Colors.white.withValues(alpha: .35)),
          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(titulo, style: fEtiqueta(Colors.white.withValues(alpha: .9))),
            Text(valor, key: const Key('fmt_cuadre_valor'), style: blanco(26, FontWeight.w800)),
          ]),
        ]),
      ),
    ]);
  }

  // ── La planilla de 14 conceptos ──

  Widget _planilla(VistaTurno v) {
    final cols = [...v.columnas.map(estiloMedio), (color: FV.oscuro, tinta: FV.oscuro, corto: 'TOTAL', largo: 'Total')];
    final muchas = cols.length > 4;
    final pad = muchas ? 8.0 : 12.0;

    Widget celdaConcepto(Widget w) => muchas ? SizedBox(width: 190, child: w) : Expanded(child: w);
    Widget celdaMonto(Widget w) => muchas ? Expanded(child: w) : SizedBox(width: 130, child: w);

    final cabecera = Container(
      height: 36,
      decoration: const BoxDecoration(color: FV.encabezado, border: Border(bottom: BorderSide(color: FV.borde))),
      child: Row(children: [
        const SizedBox(width: 46),
        celdaConcepto(Text('ASÍ QUEDÓ LA PLANILLA', maxLines: 1, overflow: TextOverflow.ellipsis, style: fEtiqueta(FV.tinta2))),
        SizedBox(width: 40, child: Text('#', textAlign: TextAlign.center, style: fEtiqueta(FV.tinta2))),
        for (final c in cols)
          celdaMonto(Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: c.color, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(c.corto, maxLines: 1, overflow: TextOverflow.fade, softWrap: false,
                    style: _t(muchas ? 10 : 10.5, FontWeight.w800, c.tinta, esp: .4)),
              ),
            ]),
          )),
      ]),
    );

    Widget fila(FilaVista f, int i, double alto) {
      final fondo = f.total
          ? FV.oscuro
          : f.subtotal
              ? const Color(0xFFE7F5EE)
              : i.isOdd
                  ? FV.zebra
                  : Colors.white;
      final conTinta = f.total ? Colors.white : f.vacia ? FV.apagado : FV.tinta;
      final peso = f.total || f.subtotal ? FontWeight.w800 : f.vacia ? FontWeight.w500 : FontWeight.w600;
      final monto = f.total
          ? Colors.white
          : f.resta
              ? FV.rojo
              : f.sobrante
                  ? const Color(0xFF0F766E)
                  : FV.tinta;
      final signo = f.total
          ? FV.menta
          : f.vacia
              ? const Color(0xFFC8D4CE)
              : f.resta
                  ? FV.rojo
                  : FV.verde;
      return Container(
        key: Key('fmt_fila_${f.concepto}'),
        height: alto,
        color: fondo,
        child: Row(children: [
          SizedBox(
            width: 30,
            child: Align(
              alignment: Alignment.centerRight,
              child: Opacity(
                opacity: f.vacia ? .3 : 1,
                child: IconoPropio(iconoConcepto(f.concepto), tam: 22, fondo: Colors.transparent, sombra: false),
              ),
            ),
          ),
          SizedBox(width: 16, child: Text(f.signo, textAlign: TextAlign.center, style: _t(13, FontWeight.w800, signo))),
          celdaConcepto(Text(f.concepto, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(12.5, peso, conTinta))),
          SizedBox(
            width: 40,
            child: Text(f.cantidad == 0 ? '' : '${f.cantidad}',
                textAlign: TextAlign.center, style: _t(12.5, FontWeight.w700, conTinta, num: true)),
          ),
          for (final m in f.montos)
            celdaMonto(Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(m == null ? '' : plataF(m), style: _t(13, peso, monto, num: true)),
              ),
            )),
        ]),
      );
    }

    final sinMov = v.sinMovimiento.map((m) => estiloMedio(m).largo.replaceFirst('Transf. ', '')).toList();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(border: Border.all(color: FV.borde), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        cabecera,
        Expanded(
          child: LayoutBuilder(builder: (_, c) {
            final n = v.filas.length;
            final alto = (c.maxHeight / n).clamp(25.0, 44.0);
            final filas = [for (var i = 0; i < n; i++) fila(v.filas[i], i, alto)];
            return alto * n <= c.maxHeight + .5
                ? Column(children: filas)
                : ListView(padding: EdgeInsets.zero, children: filas);
          }),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          decoration: const BoxDecoration(color: FV.encabezado, border: Border(top: BorderSide(color: FV.borde))),
          child: Text(
            'En gris: sin movimiento ese día.'
            '${sinMov.isEmpty ? '' : ' Columnas sin movimiento: ${sinMov.join(', ')}.'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _t(11.5, FontWeight.w400, FV.tenue),
          ),
        ),
      ]),
    );
  }

  // ── Al lado: horas, nota y por dónde entró la plata ──

  Widget _lado(VistaTurno v) {
    final t = v.turno;
    Widget hora(String etiqueta, String icono, String valor) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
            decoration: BoxDecoration(border: Border.all(color: FV.borde), borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                IconoPropio(icono, tam: 18, fondo: Colors.transparent, sombra: false),
                const SizedBox(width: 6),
                Text(etiqueta, style: fEtiqueta(FV.tinta2)),
              ]),
              const SizedBox(height: 3),
              Text(valor, style: _t(15, FontWeight.w800, FV.tinta, num: true)),
            ]),
          ),
        );
    final a = fechaDe(t.fechaApertura), c = fechaDe(t.fechaCierre);
    final nota = t.observaciones.trim();
    final nombre = t.empleadoNombre.trim().split(' ').first.toUpperCase();
    final total = v.entroTotal;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        hora('ABRIÓ', 'sep_tiempo', a == null ? '—' : horaF(a)),
        const SizedBox(width: 8),
        hora('CERRÓ', 'cierre_listo', c == null ? '—' : horaF(c)),
      ]),
      const SizedBox(height: 10),
      Container(
        key: const Key('fmt_nota'),
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDFA),
          border: Border.all(color: const Color(0xFF99F6E4)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const IconoPropio('cierre_mensaje', tam: 24, fondo: Colors.transparent, sombra: false),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('NOTA DE ${nombre.isEmpty ? 'LA CAJERA' : nombre}', style: fEtiqueta(const Color(0xFF0F766E))),
              const SizedBox(height: 2),
              Text(nota.isEmpty ? 'Sin nota' : '«$nota»',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: _t(13.5, FontWeight.w600, nota.isEmpty ? FV.tenue : FV.tinta, alto: 1.4)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(border: Border.all(color: FV.borde), borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Por dónde entró la plata', style: _t(13, FontWeight.w800, FV.tinta)),
            const SizedBox(height: 8),
            Expanded(
              child: v.entro.isEmpty
                  ? Center(child: Text('Este turno no entró plata', style: _t(12.5, FontWeight.w400, FV.tenue)))
                  : ListView(padding: EdgeInsets.zero, children: [
                      for (final e in v.entro) _barra(e, total),
                    ]),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.only(top: 8),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: FV.bordeFuerte))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Expanded(child: Text('Entró en total', style: _t(12.5, FontWeight.w400, FV.tinta2))),
                Text(plataF(total), key: const Key('fmt_entro_total'), style: _t(18, FontWeight.w800, FV.tinta, num: true)),
              ]),
            ),
          ]),
        ),
      ),
    ]);
  }

  Widget _barra(Entrada e, double total) {
    final s = estiloMedio(e.medio);
    final pct = total <= 0 ? 0.0 : (e.valor / total).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 8),
          Expanded(child: Text(s.largo, maxLines: 1, overflow: TextOverflow.ellipsis, style: _t(13, FontWeight.w600, FV.tinta))),
          Text(plataF(e.valor), style: _t(13, FontWeight.w800, FV.tinta, num: true)),
        ]),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: pct.toDouble(),
            minHeight: 7,
            backgroundColor: const Color(0xFFE7F8EF),
            valueColor: AlwaysStoppedAnimation(s.color),
          ),
        ),
      ]),
    );
  }
}
