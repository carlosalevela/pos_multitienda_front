// lib/screens/separados/pc/separados_tablero.dart
//
// Separados en el computador, como tablero: cuatro cifras, la lista por
// grupos (vencidos, vencen esta semana, para entregar, al día) y a la derecha
// los abonos de la semana y lo que se vence. Al tocar uno se abre su panel a
// la derecha. «Historial» muestra los que ya terminaron (entregados y
// cancelados) por mes.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/separado.dart';
import '../../../widgets/tablero_pc.dart';
import '../../clientes/pc/comun_clientes_pc.dart' show AvatarCliente, BotonVerdePc, colorDeNombre, inicialesDe, nombreMetodo;
import '../../clientes/widgets/cliente_contacto.dart' show telefonoBonito;

const _mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _mesesLargos = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre',
    'noviembre', 'diciembre'];
const _diasCortos = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

DateTime _dia(DateTime f) => DateTime(f.year, f.month, f.day);
String _fechaCorta(DateTime f, DateTime hoy) => '${f.day} ${_mesesCortos[f.month - 1]}${f.year == hoy.year ? '' : ' ${f.year}'}';

enum _Grupo { vencidos, semana, entregar, aldia }

enum _FiltroSep { todos, vencidos, semana, entregar }

enum _FiltroHist { todos, entregados, cancelados }

class SeparadosTablero extends StatefulWidget {
  final List<Separado> separados;
  final bool cargando;
  final String? error;
  final Future<void> Function() onRefrescar;
  final ValueChanged<Separado> onAbonar;

  /// Abre la ventana del separado (ahí se entrega, se cambia o se cancela).
  final ValueChanged<Separado> onDetalle;
  final ValueChanged<Separado> onRecordar;
  final ValueChanged<Separado>? onImprimir;
  /// «Cambiar»: corregir cómo se pagó un abono, el producto o la fecha.
  final ValueChanged<Separado>? onCambiar;
  /// Volver a imprimir un abono ya hecho: copias 'cliente' y/o 'comercio'.
  final void Function(Separado s, AbonoSeparado a, List<String> copias)? onReimprimirAbono;

  /// Admin: recordar por WhatsApp a todos los que se vencen.
  final VoidCallback? onRecordarTodos;
  final bool enviandoRecordatorios;
  final DateTime? ahora; // para pruebas

  const SeparadosTablero({
    super.key,
    required this.separados,
    required this.cargando,
    required this.onRefrescar,
    required this.onAbonar,
    required this.onDetalle,
    required this.onRecordar,
    this.error,
    this.onImprimir,
    this.onReimprimirAbono,
    this.onCambiar,
    this.onRecordarTodos,
    this.enviandoRecordatorios = false,
    this.ahora,
  });

  @override
  State<SeparadosTablero> createState() => _SeparadosTableroState();
}

class _SeparadosTableroState extends State<SeparadosTablero> {
  final _buscar = TextEditingController();
  final _foco = FocusNode();
  String _q = '';
  _FiltroSep _filtro = _FiltroSep.todos;
  _FiltroHist _filtroHist = _FiltroHist.todos;
  bool _historial = false;
  bool _histTodo = false;
  int? _abierto;

  DateTime get _ahora => widget.ahora ?? DateTime.now();
  DateTime get _hoy => _dia(_ahora);

  @override
  void dispose() {
    _buscar.dispose();
    _foco.dispose();
    super.dispose();
  }

  // ── Cuentas ─────────────────────────────────────────────

  DateTime? _limite(Separado s) => s.fechaLimite == null ? null : DateTime.tryParse(s.fechaLimite!);

  int? _dias(Separado s) {
    final l = _limite(s);
    return l == null ? null : _dia(l).difference(_hoy).inDays;
  }

  bool _activo(Separado s) => s.esActivo || s.porEntregar;

  _Grupo _grupoDe(Separado s) {
    if (s.porEntregar || (s.esActivo && s.saldoPendiente <= 0)) return _Grupo.entregar;
    final d = _dias(s);
    if (d != null && d < 0) return _Grupo.vencidos;
    if (d != null && d <= 7) return _Grupo.semana;
    return _Grupo.aldia;
  }

  bool _coincide(Separado s) {
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return true;
    final n = q.replaceFirst('sep-', '').replaceFirst('#', '');
    return s.clienteNombre.toLowerCase().contains(q) ||
        '${s.id}' == n ||
        (s.clienteTelefono ?? '').replaceAll(' ', '').contains(q.replaceAll(' ', '')) ||
        s.detalles.any((d) => d.productoNombre.toLowerCase().contains(q));
  }

  String _producto(Separado s) {
    if (s.detalles.isEmpty) return 'Separado #${s.id}';
    final p = s.detalles.first.productoNombre;
    return s.detalles.length == 1 ? p : '$p + ${s.detalles.length - 1} más';
  }

  String _vence(int? d) {
    if (d == null) return 'sin fecha';
    if (d < -1) return 'venció hace ${-d} días';
    if (d == -1) return 'venció ayer';
    if (d == 0) return 'vence hoy';
    if (d == 1) return 'mañana';
    if (d <= 7) return 'en $d días';
    return '';
  }

  String _cant(double c) => c == c.roundToDouble() ? '${c.toInt()}' : c.toStringAsFixed(1);

  // ── Pantalla ────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.f2): _foco.requestFocus},
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(40, 14, 40, 14),
          child: _historial ? _pantallaHistorial() : _pantallaTablero(),
        ),
      ),
    );
  }

  Widget _buscador(String pista) => SizedBox(
        width: 320,
        child: TextField(
          key: const Key('sep_buscar'),
          controller: _buscar,
          focusNode: _foco,
          onChanged: (v) => setState(() => _q = v),
          style: fT(14, FontWeight.w600, TPc.tinta),
          decoration: InputDecoration(
            hintText: pista,
            hintStyle: fT(14, FontWeight.w500, TPc.tintaTenue),
            prefixIcon: const Icon(Icons.search_rounded, color: TPc.verde, size: 20),
            suffixIcon: _q.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Borrar',
                    icon: const Icon(Icons.close_rounded, size: 18, color: TPc.tintaTenue),
                    onPressed: () => setState(() {
                      _buscar.clear();
                      _q = '';
                    }),
                  ),
            filled: true,
            fillColor: Colors.white,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: TPc.bordeFuerte, width: 1.5),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFF34D399), width: 2),
            ),
          ),
        ),
      );

  Widget _chip(String llave, String t, int n, bool on, VoidCallback onTap, {Color? fondo, Color? borde, Color? tinta}) {
    final f = on ? TPc.verde : (fondo ?? Colors.white);
    final b = on ? TPc.verde : (borde ?? TPc.borde);
    final c = on ? Colors.white : (tinta ?? TPc.tintaSuave);
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: InkWell(
        key: Key(llave),
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 7, 8, 7),
          decoration: BoxDecoration(color: f, borderRadius: BorderRadius.circular(99), border: Border.all(color: b)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(t, style: fT(12.5, FontWeight.w700, c)),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: on ? Colors.white.withValues(alpha: .22) : Colors.white,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text('$n', style: fT(12.5, FontWeight.w800, c)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _cuerpoConLado(Widget lista, Widget lado, double anchoLado) => Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: lista),
          const SizedBox(width: 12),
          SizedBox(width: anchoLado, child: lado),
        ]),
      );

  // ════════════ Tablero ════════════

  Widget _pantallaTablero() {
    final activos = widget.separados.where(_activo).toList();
    int n(_Grupo g) => activos.where((s) => _grupoDe(s) == g).length;
    final abierto = activos.where((s) => s.id == _abierto).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        _buscador('Cliente, producto o número'),
        _chip('sep_filtro_todos', 'Todos', activos.length, _filtro == _FiltroSep.todos,
            () => setState(() => _filtro = _FiltroSep.todos)),
        _chip('sep_filtro_vencidos', 'Vencidos', n(_Grupo.vencidos), _filtro == _FiltroSep.vencidos,
            () => setState(() => _filtro = _FiltroSep.vencidos),
            fondo: TPc.rojoFondo, borde: TPc.rojoBorde, tinta: TPc.rojo),
        _chip('sep_filtro_semana', 'Esta semana', n(_Grupo.semana), _filtro == _FiltroSep.semana,
            () => setState(() => _filtro = _FiltroSep.semana),
            fondo: TPc.ambarFondo, borde: TPc.ambarBorde, tinta: TPc.ambarOscuro),
        _chip('sep_filtro_entregar', 'Para entregar', n(_Grupo.entregar), _filtro == _FiltroSep.entregar,
            () => setState(() => _filtro = _FiltroSep.entregar),
            fondo: const Color(0xFFECFDF5), borde: TPc.bordeFuerte, tinta: TPc.verde),
        const Spacer(),
        if (widget.onRecordarTodos != null) ...[
          widget.enviandoRecordatorios
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: TPc.verde)),
                )
              : BotonBlancoT(
                  key: const Key('sep_recordar_todos'),
                  texto: 'Recordarles',
                  icono: const Icon(Icons.chat_outlined, size: 16, color: TPc.tintaSuave),
                  onTap: widget.onRecordarTodos,
                ),
          const SizedBox(width: 8),
        ],
        BotonBlancoT(
          key: const Key('sep_historial'),
          texto: 'Historial',
          icono: const Icon(Icons.history_rounded, size: 16, color: TPc.tintaSuave),
          onTap: () => setState(() {
            _historial = true;
            _abierto = null;
          }),
        ),
      ]),
      const SizedBox(height: 12),
      _cifrasTablero(activos),
      if (widget.error != null) ...[const SizedBox(height: 10), _error(widget.error!)],
      const SizedBox(height: 12),
      _cuerpoConLado(_listaActivos(activos), abierto != null ? _panel(abierto) : _ladoTablero(activos), abierto != null ? 400 : 370),
    ]);
  }

  Widget _error(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: TPc.rojoFondo, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          const Icon(Icons.error_outline, color: TPc.rojo, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: fT(13, FontWeight.w600, TPc.rojo))),
          TextButton(onPressed: widget.onRefrescar, child: const Text('Intentar otra vez')),
        ]),
      );

  /// Abonos de un día (de todos los separados, también los ya terminados).
  List<AbonoSeparado> _abonosDel(DateTime dia) => [
        for (final s in widget.separados)
          for (final a in s.abonos)
            if (_dia(a.createdAt.toLocal()) == dia) a,
      ];

  Widget _cifrasTablero(List<Separado> activos) {
    final debe = activos.fold(0.0, (t, s) => t + s.saldoPendiente);
    final conSaldo = activos.where((s) => s.saldoPendiente > 0).length;
    final hoy = _abonosDel(_hoy);
    final entroHoy = hoy.fold(0.0, (t, a) => t + a.monto);
    final efectivo = hoy.where((a) => a.metodoPago == 'efectivo').length;
    final semana = activos.where((s) => _grupoDe(s) == _Grupo.semana).toList();
    final debeSemana = semana.fold(0.0, (t, s) => t + s.saldoPendiente);
    final productos = activos.fold(0.0, (t, s) => t + s.detalles.fold(0.0, (u, d) => u + d.cantidad));
    final vale = activos.fold(0.0, (t, s) => t + s.total);
    return Row(key: const Key('sep_cifras'), children: [
      Expanded(
        child: CifraT(
          icono: 'sep_cobrar', fondoIcono: TPc.ambarSuave, acento: TPc.ambarVivo,
          titulo: 'Por cobrar', valor: pesosT(debe),
          detalle: 'en $conSaldo separado${conSaldo == 1 ? '' : 's'} activo${conSaldo == 1 ? '' : 's'}',
          colorValor: debe > 0 ? TPc.ambar : TPc.tinta,
          tinte: debe > 0 ? TPc.ambarFondo : Colors.white,
          borde: debe > 0 ? TPc.ambarBorde : TPc.borde,
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: CifraT(
          icono: 'sep_abono', fondoIcono: const Color(0xFFECFDF5), acento: TPc.verdeVivo,
          titulo: 'Abonos de hoy', valor: pesosT(entroHoy),
          detalle: hoy.isEmpty
              ? 'todavía ninguno'
              : '${hoy.length} abono${hoy.length == 1 ? '' : 's'} · $efectivo en efectivo',
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: CifraT(
          icono: 'sep_vence', fondoIcono: const Color(0xFFFFF7ED), acento: const Color(0xFFF97316),
          titulo: 'Vencen esta semana', valor: '${semana.length}',
          detalle: semana.isEmpty ? 'ninguno' : '${pesosT(debeSemana)} por cobrar',
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: CifraT(
          icono: 'sep_apartado', fondoIcono: TPc.moradoFondo, acento: TPc.morado,
          titulo: 'Mercancía apartada', valor: '${_cant(productos)} producto${productos == 1 ? '' : 's'}',
          detalle: 'vale ${pesosT(vale)}',
        ),
      ),
    ]);
  }

  // ── Lista de activos por grupos ─────────────────────────

  (String, Color, Color, Color, String, String) _datosGrupo(_Grupo g) => switch (g) {
        // (ícono, fondo del ícono, franja, tinte de la fila, título, nota)
        _Grupo.vencidos => ('sep_vencido', TPc.rojoSuave, TPc.rojoVivo, const Color(0xFFFFF7F8), 'Vencidos', 'ya pasó la fecha'),
        _Grupo.semana => ('sep_semana', TPc.ambarSuave, TPc.ambarVivo, const Color(0xFFFFFDF5), 'Vencen esta semana', 'recuérdales'),
        _Grupo.entregar => ('sep_entregar', TPc.borde, TPc.verdeVivo, const Color(0xFFF7FDFA), 'Para entregar', 'ya pagaron todo'),
        _Grupo.aldia => ('sep_aldia', const Color(0xFFECFDF5), TPc.verdeClaro, Colors.white, 'Al día', 'van pagando'),
      };

  static const _anchoDebe = 110.0;
  static const _anchoVence = 140.0;

  Widget _listaActivos(List<Separado> activos) {
    final visibles = activos.where(_coincide).where((s) => switch (_filtro) {
          _FiltroSep.todos => true,
          _FiltroSep.vencidos => _grupoDe(s) == _Grupo.vencidos,
          _FiltroSep.semana => _grupoDe(s) == _Grupo.semana,
          _FiltroSep.entregar => _grupoDe(s) == _Grupo.entregar,
        }).toList()
      ..sort((a, b) {
        final la = _limite(a), lb = _limite(b);
        if (la == null || lb == null) return la == null ? (lb == null ? 0 : 1) : -1;
        return la.compareTo(lb);
      });
    final filas = <Object>[];
    for (final g in _Grupo.values) {
      final l = visibles.where((s) => _grupoDe(s) == g).toList();
      if (l.isNotEmpty) filas.addAll([(g, l), ...l]);
    }
    Widget cuerpo;
    if (widget.cargando && widget.separados.isEmpty) {
      cuerpo = const Center(child: CircularProgressIndicator(color: TPc.verde));
    } else if (filas.isEmpty) {
      cuerpo = _vacio(
        _q.isNotEmpty
            ? 'Nadie con «${_q.trim()}».'
            : activos.isEmpty
                ? 'No hay separados activos.\nSe crean desde Vender → Separar.'
                : 'Nada en este filtro.',
        accion: _filtro != _FiltroSep.todos ? ('Ver todos', () => setState(() => _filtro = _FiltroSep.todos)) : null,
      );
    } else {
      cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _encabezado([
          ('CLIENTE Y LO QUE SEPARÓ', 7, null, false),
          ('CUÁNTO LLEVA', 5, null, false),
          ('DEBE', 0, _anchoDebe, true),
          ('VENCE', 0, _anchoVence, true),
        ]),
        Expanded(
          child: RefreshIndicator(
            color: TPc.verde,
            onRefresh: widget.onRefrescar,
            child: ListView.builder(
              key: const Key('sep_lista'),
              padding: const EdgeInsets.only(bottom: 10),
              itemCount: filas.length,
              itemBuilder: (_, i) {
                final f = filas[i];
                if (f is Separado) return _filaActivo(f);
                final (g, l) = f as (_Grupo, List<Separado>);
                final d = _datosGrupo(g);
                final sub = l.fold(0.0, (t, s) => t + s.saldoPendiente);
                return GrupoT(
                  key: Key('sep_grupo_${g.name}'),
                  icono: d.$1,
                  fondo: d.$2,
                  titulo: d.$5,
                  cantidad: l.length,
                  nota: d.$6,
                  derecha: Text(sub > 0 ? pesosT(sub) : '—', style: fT(12, FontWeight.w800, TPc.tintaSuave)),
                );
              },
            ),
          ),
        ),
      ]);
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CabezaT(
          icono: 'sep_lista',
          fondo: const Color(0xFFECFDF5),
          titulo: 'Separados',
          extra: Text('lo más urgente primero', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
        ),
        Expanded(child: cuerpo),
      ]),
    );
  }

  /// Encabezado de tabla: (texto, flex, ancho fijo, a la derecha).
  Widget _encabezado(List<(String, int, double?, bool)> cols) {
    final s = fEtiqueta();
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 8, 16, 8),
      decoration: const BoxDecoration(color: TPc.suave, border: Border(bottom: BorderSide(color: TPc.fondo))),
      child: Row(children: [
        for (var i = 0; i < cols.length; i++) ...[
          if (i > 0) const SizedBox(width: 14),
          if (cols[i].$3 != null)
            SizedBox(
              width: cols[i].$3,
              child: Text(cols[i].$1, textAlign: cols[i].$4 ? TextAlign.right : TextAlign.left, style: s),
            )
          else
            Expanded(flex: cols[i].$2, child: Text(cols[i].$1, style: s)),
        ],
      ]),
    );
  }

  Widget _quien(Separado s, String abajo) => Row(children: [
        AvatarCliente(iniciales: inicialesDe(s.clienteNombre), color: colorDeNombre(s.clienteNombre), tam: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.clienteNombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w800, TPc.tinta)),
            Text(abajo, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
          ]),
        ),
      ]);

  Widget _filaActivo(Separado s) {
    final g = _grupoDe(s);
    final d = _datosGrupo(g);
    final on = s.id == _abierto;
    final pct = (s.progreso * 100).round();
    final listo = g == _Grupo.entregar;
    final Widget vence;
    if (listo) {
      vence = Material(
        color: TPc.verde,
        shape: const StadiumBorder(),
        child: InkWell(
          key: Key('sep_entregar_${s.id}'),
          customBorder: const StadiumBorder(),
          onTap: () => widget.onDetalle(s),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text('Entregar →', style: fT(11.5, FontWeight.w800, Colors.white)),
          ),
        ),
      );
    } else {
      final dias = _dias(s);
      final l = _limite(s);
      final t = g == _Grupo.aldia ? (l == null ? 'sin fecha' : _fechaCorta(l, _hoy)) : _vence(dias);
      vence = PastillaT(
        t,
        fondo: g == _Grupo.aldia ? TPc.suave : d.$2,
        color: switch (g) {
          _Grupo.vencidos => TPc.rojo,
          _Grupo.semana => TPc.ambar,
          _ => TPc.tintaSuave,
        },
      );
    }
    return Material(
      color: on ? const Color(0xFFECFDF5) : d.$4,
      child: InkWell(
        key: Key('sep_fila_${s.id}'),
        onTap: () => setState(() => _abierto = on ? null : s.id),
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            border: on
                ? Border.all(color: TPc.verdeVivo, width: 2)
                : const Border(top: BorderSide(color: TPc.filaSuave)),
          ),
          child: Stack(children: [
            FranjaFila(d.$3),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 16, 0),
              child: Row(children: [
                Expanded(flex: 7, child: _quien(s, '#${s.id} · ${_producto(s)}')),
                const SizedBox(width: 14),
                Expanded(
                  flex: 5,
                  child: Row(children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: s.progreso,
                          minHeight: 8,
                          backgroundColor: const Color(0xFFEEF5F1),
                          color: g == _Grupo.aldia ? TPc.verdeVivo : d.$3,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      child: Text('$pct%', textAlign: TextAlign.right, style: fT(11.5, FontWeight.w800, TPc.tintaSuave)),
                    ),
                  ]),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: _anchoDebe,
                  child: Text(listo ? '—' : pesosT(s.saldoPendiente),
                      textAlign: TextAlign.right, style: fT(14, FontWeight.w800, TPc.tinta)),
                ),
                const SizedBox(width: 14),
                SizedBox(width: _anchoVence, child: Align(alignment: Alignment.centerRight, child: vence)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  // ── Lado: abonos de la semana y lo que se vence ─────────

  Widget _ladoTablero(List<Separado> activos) {
    final dias = [for (var i = 6; i >= 0; i--) _hoy.subtract(Duration(days: i))];
    final montos = [for (final d in dias) _abonosDel(d).fold(0.0, (t, a) => t + a.monto)];
    final semana = montos.fold(0.0, (t, v) => t + v);
    final datos = [
      for (var i = 0; i < dias.length; i++) (i == dias.length - 1 ? 'hoy' : _diasCortos[dias[i].weekday - 1], montos[i] / 1000),
    ];
    final proximos = activos.where((s) => s.esActivo && s.saldoPendiente > 0 && _limite(s) != null).toList()
      ..sort((a, b) => _limite(a)!.compareTo(_limite(b)!));
    final cuatro = proximos.where((s) => (_dias(s) ?? -1) >= 0).take(4).toList();
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          key: const Key('sep_semana'),
          clipBehavior: Clip.antiAlias,
          decoration: tarjetaT(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const CabezaT(icono: 'sep_grafica', fondo: Color(0xFFECFDF5), titulo: 'Abonos de la semana'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                BarrasMes(datos: datos, alto: 46, etiqueta: (v) => v == 0 ? '0' : '${v.round()} mil'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: TPc.suave, borderRadius: BorderRadius.circular(10)),
                  child: Row(children: [
                    Expanded(child: Text('Entró esta semana', style: fT(12, FontWeight.w500, TPc.tintaSuave))),
                    Text(pesosT(semana), style: fT(12.5, FontWeight.w800, TPc.tinta)),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Container(
          key: const Key('sep_proximos'),
          clipBehavior: Clip.antiAlias,
          decoration: tarjetaT(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const CabezaT(icono: 'sep_calendario', fondo: Color(0xFFECFDF5), titulo: 'Lo que se vence'),
            if (cuatro.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Nada se vence pronto.', style: fT(12.5, FontWeight.w500, TPc.tintaTenue)),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                child: Column(children: [
                  for (var i = 0; i < cuatro.length; i++) _proximo(cuatro[i], i == 0),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _proximo(Separado s, bool primero) {
    final l = _limite(s)!;
    final d = _dias(s)!;
    final (fondo, tinta) = d <= 1
        ? (TPc.rojoBorde, TPc.rojo)
        : d <= 7
            ? (TPc.ambarBorde, TPc.ambarOscuro)
            : (TPc.bordeFuerte, const Color(0xFF065F46));
    final cuando = d == 0 ? 'hoy' : d == 1 ? 'mañana' : d <= 7 ? 'en $d días' : 'en ${(d / 7).round()} semana${d < 11 ? '' : 's'}';
    return InkWell(
      key: Key('sep_proximo_${s.id}'),
      onTap: () => setState(() => _abierto = s.id),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(border: primero ? null : const Border(top: BorderSide(color: TPc.filaSuave))),
        child: Row(children: [
          Container(
            width: 42,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: fondo),
            ),
            child: Column(children: [
              Container(
                width: double.infinity,
                color: fondo,
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: Text(_diasCortos[l.weekday - 1].toUpperCase(),
                    textAlign: TextAlign.center, style: fT(9.5, FontWeight.w800, tinta)),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('${l.day}', style: fT(15, FontWeight.w800, TPc.tinta)),
              ),
            ]),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.clienteNombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12.5, FontWeight.w800, TPc.tinta)),
              Text('$cuando · debe', style: fT(11, FontWeight.w500, TPc.tintaTenue)),
            ]),
          ),
          Text(pesosT(s.saldoPendiente), style: fT(13, FontWeight.w800, TPc.tinta)),
        ]),
      ),
    );
  }

  // ── Panel del separado abierto ──────────────────────────

  Widget _panel(Separado s) {
    final g = _grupoDe(s);
    // Del historial: ya se entregó o se canceló. Solo se mira y se reimprime.
    final fin = _terminado(s);
    final cancelado = fin && s.esCancelado;
    final (color, fondo, suave) = cancelado
        ? (TPc.rojoVivo, TPc.rojoFondo, TPc.rojoSuave)
        : fin
            ? (TPc.verdeVivo, const Color(0xFFECFDF5), TPc.borde)
            : switch (g) {
                _Grupo.vencidos => (TPc.rojoVivo, TPc.rojoFondo, TPc.rojoSuave),
                _Grupo.semana => (TPc.ambarVivo, TPc.ambarFondo, TPc.ambarSuave),
                _ => (TPc.verdeVivo, const Color(0xFFECFDF5), TPc.borde),
              };
    final l = fin ? null : _limite(s);
    final dias = _dias(s);
    final estado = cancelado
        ? 'CANCELADO'
        : fin
            ? 'ENTREGADO ${_fechaCorta(_fin(s), _hoy).toUpperCase()}'
            : g == _Grupo.entregar ? 'LISTO PARA ENTREGAR' : _vence(dias).toUpperCase();
    final colorFalta = cancelado
        ? TPc.rojo
        : fin ? TPc.verde : g == _Grupo.vencidos ? TPc.rojo : (g == _Grupo.semana ? TPc.ambar : TPc.verde);
    Widget titulo(String t) => Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: Text(t, style: fEtiqueta()),
        );
    Widget cuadro(String llave, IconData i, String t, VoidCallback? onTap) => Tooltip(
          message: t,
          child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
              side: const BorderSide(color: TPc.bordeFuerte, width: 1.5),
            ),
            child: InkWell(
              key: Key(llave),
              borderRadius: BorderRadius.circular(13),
              onTap: onTap,
              child: SizedBox(width: 46, height: 46, child: Icon(i, size: 19, color: onTap == null ? TPc.tintaTenue : TPc.verde)),
            ),
          ),
        );
    final abonos = [...s.abonos]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return Container(
      key: const Key('sep_panel'),
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [fondo, Colors.white], stops: const [0, .7]),
            border: Border(bottom: BorderSide(color: suave)),
          ),
          child: Stack(children: [
            Positioned(right: 0, top: 0, bottom: 0, width: 140, child: Rayas(color.withValues(alpha: .08))),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
              child: Row(children: [
                AvatarCliente(iniciales: inicialesDe(s.clienteNombre), color: colorDeNombre(s.clienteNombre), tam: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.rich(
                      TextSpan(text: s.clienteNombre, children: [
                        TextSpan(text: ' · separado #${s.id}', style: fT(12, FontWeight.w600, TPc.tintaTenue)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fT(16, FontWeight.w800, TPc.tinta),
                    ),
                    const SizedBox(height: 3),
                    Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      if ((s.clienteTelefono ?? '').isNotEmpty)
                        Text(telefonoBonito(s.clienteTelefono!), style: fT(12, FontWeight.w500, TPc.tintaSuave)),
                      if (estado.isNotEmpty) PastillaT(estado, fondo: suave, color: colorFalta),
                    ]),
                  ]),
                ),
                IconButton(
                  key: const Key('sep_panel_cerrar'),
                  tooltip: 'Cerrar',
                  onPressed: () => setState(() => _abierto = null),
                  icon: const Icon(Icons.close_rounded, size: 18, color: TPc.tintaTenue),
                ),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 10), children: [
            Row(children: [
              SizedBox(
                width: 80,
                height: 80,
                child: CustomPaint(
                  painter: _Anillo(s.progreso, color, suave),
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('${(s.progreso * 100).round()}%', style: fT(17, FontWeight.w800, TPc.tinta)),
                      Text('pagado', style: fT(9.5, FontWeight.w500, TPc.tintaTenue)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(cancelado ? 'HABÍA PAGADO' : fin || g == _Grupo.entregar ? 'YA PAGÓ TODO' : 'LE FALTA', style: fEtiqueta()),
                  Text(cancelado ? pesosT(s.abonoAcumulado) : fin || g == _Grupo.entregar ? pesosT(s.total) : pesosT(s.saldoPendiente),
                      key: const Key('sep_panel_falta'), style: fT(26, FontWeight.w800, colorFalta, espacio: -.5)),
                  Text(
                    'pagó ${pesosT(s.abonoAcumulado)} de ${pesosT(s.total)}'
                    '${l == null ? '' : ' · límite ${_fechaCorta(l, _hoy)}'}',
                    style: fT(12, FontWeight.w500, TPc.tintaSuave),
                  ),
                ]),
              ),
            ]),
            titulo('LO QUE SEPARÓ'),
            for (final d in s.detalles)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: TPc.filaSuave))),
                child: Row(children: [
                  const IconoPropio('sep_producto', tam: 26, fondo: TPc.moradoFondo, radio: 8, sombra: false),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${_cant(d.cantidad)} × ${d.productoNombre}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w500, TPc.tinta)),
                  ),
                  Text(pesosT(d.subtotal), style: fT(13, FontWeight.w800, TPc.tinta)),
                ]),
              ),
            titulo('LO QUE HA PAGADO'),
            if (abonos.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('Todavía no ha abonado.', style: fT(12.5, FontWeight.w500, TPc.tintaTenue)),
              ),
            for (var i = 0; i < abonos.length; i++)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: TPc.filaSuave))),
                child: Row(children: [
                  IconoPropio(i == 0 && _dia(abonos[i].createdAt.toLocal()) == _dia(s.createdAt.toLocal()) ? 'sep_apartado' : 'sep_abono',
                      tam: 26,
                      fondo: i == 0 ? TPc.moradoFondo : const Color(0xFFECFDF5),
                      radio: 8,
                      sombra: false),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text.rich(
                        TextSpan(
                          text: i == 0 && _dia(abonos[i].createdAt.toLocal()) == _dia(s.createdAt.toLocal()) ? 'Separó con' : 'Abono',
                          children: [
                            TextSpan(
                              text: ' · ${_fechaCorta(abonos[i].createdAt.toLocal(), _hoy)}',
                              style: fT(12.5, FontWeight.w500, TPc.tintaTenue),
                            ),
                          ],
                        ),
                        style: fT(12.5, FontWeight.w700, TPc.tinta),
                      ),
                      if (abonos[i].corregido == null)
                        Text(
                          [nombreMetodo(abonos[i].metodoPago).toLowerCase(), if ((abonos[i].empleadoNombre ?? '').isNotEmpty) abonos[i].empleadoNombre!.split(' ').first]
                              .join(' · '),
                          style: fT(11, FontWeight.w500, TPc.tintaTenue),
                        )
                      else
                        _corregido(abonos[i]),
                    ]),
                  ),
                  Text('+ ${pesosT(abonos[i].monto)}', style: fT(13, FontWeight.w800, TPc.verde)),
                  if (widget.onReimprimirAbono != null) _reimprimirAbono(s, abonos[i]),
                ]),
              ),
          ]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: const BoxDecoration(color: TPc.suave, border: Border(top: BorderSide(color: TPc.fondo))),
          // Si el panel es angosto, el botón grande va solo arriba y los
          // demás abajo, para que «Abonar» no quede apretado.
          child: LayoutBuilder(builder: (_, c) {
            final principal = fin
                ? BotonVerdePc(
                    key: const Key('sep_panel_imprimir'),
                    texto: 'Imprimir recibo del separado',
                    icono: Icons.print_outlined,
                    alto: 46,
                    onTap: widget.onImprimir == null ? null : () => widget.onImprimir!(s),
                  )
                : g == _Grupo.entregar
                    ? BotonVerdePc(
                        key: const Key('sep_panel_entregar'),
                        texto: 'Entregar',
                        icono: Icons.check_rounded,
                        alto: 46,
                        onTap: () => widget.onDetalle(s),
                      )
                    : _BotonAbonar(key: const Key('sep_panel_abonar'), onTap: () => widget.onAbonar(s));
            final cuadros = <Widget>[
              if (!fin) ...[
                cuadro('sep_panel_recordar', Icons.chat_outlined, 'Recordarle por WhatsApp',
                    (s.clienteTelefono ?? '').isEmpty ? null : () => widget.onRecordar(s)),
                const SizedBox(width: 8),
                cuadro('sep_panel_recibo', Icons.print_outlined, 'Imprimir recibo',
                    widget.onImprimir == null ? null : () => widget.onImprimir!(s)),
                const SizedBox(width: 8),
              ],
              cuadro('sep_panel_mas', Icons.more_horiz_rounded,
                  fin ? 'Ver la ficha completa' : 'Más: ver la ficha o cancelar', () => widget.onDetalle(s)),
            ];
            final cambiar = widget.onCambiar == null ? null : _BotonCambiar(onTap: () => widget.onCambiar!(s));
            // Una fila si caben: botón grande ≥ 190, «Cambiar» ~130 y los cuadros.
            final anchoCuadros = fin ? 54.0 : 54.0 * 3 + 16;
            final unaFila = cambiar == null || c.maxWidth - anchoCuadros - 138 - 8 >= (fin ? 250 : 190);
            if (unaFila) {
              return Row(children: [
                Expanded(child: principal),
                if (cambiar != null) ...[const SizedBox(width: 8), cambiar],
                const SizedBox(width: 8),
                ...cuadros,
              ]);
            }
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              principal,
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: _BotonCambiar(lleno: true, onTap: () => widget.onCambiar!(s))),
                const SizedBox(width: 8),
                ...cuadros,
              ]),
            ]);
          }),
        ),
      ]),
    );
  }

  /// Un abono que el admin corrigió: «~~efectivo~~ → Nequi · Carlos lo corrigió».
  Widget _corregido(AbonoSeparado a) {
    final c = a.corregido!;
    final quien = c.por.split(' ').first;
    return Tooltip(
      message: [
        '${c.por} lo corrigió el ${_fechaCorta(c.fecha, _hoy)}',
        if (c.motivo.isNotEmpty) '«${c.motivo}»',
      ].join('\n'),
      child: Wrap(spacing: 5, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(c.antes, style: fT(11, FontWeight.w600, TPc.tintaTenue, deco: TextDecoration.lineThrough)),
        Text('→', style: fT(11, FontWeight.w800, const Color(0xFF14B8A6))),
        Text(c.despues, style: fT(11, FontWeight.w700, const Color(0xFF115E59))),
        Container(
          key: Key('sep_corregido_${a.id}'),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(color: TPc.tealFondo, borderRadius: BorderRadius.circular(99)),
          child: Text(quien.isEmpty ? 'CORREGIDO' : 'CORREGIDO · $quien', style: fT(9, FontWeight.w800, const Color(0xFF115E59), espacio: .4)),
        ),
      ]),
    );
  }

  /// Botón de impresora al lado de cada abono: copia del cliente, del
  /// comercio (con firma) o las dos.
  Widget _reimprimirAbono(Separado s, AbonoSeparado a) => Padding(
        padding: const EdgeInsets.only(left: 4),
        child: PopupMenuButton<List<String>>(
          key: Key('sep_reimprimir_${a.id}'),
          tooltip: 'Volver a imprimir este abono',
          position: PopupMenuPosition.under,
          color: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: TPc.borde)),
          elevation: 6,
          onSelected: (c) => widget.onReimprimirAbono!(s, a, c),
          itemBuilder: (_) => [
            for (final (k, c, t, sub) in const [
              ('cliente', ['cliente'], 'Copia del cliente', 'La que se lleva el cliente'),
              ('comercio', ['comercio'], 'Copia del comercio', 'Con espacio para la firma del cliente'),
              ('ambas', ['cliente', 'comercio'], 'Las dos copias', 'Cliente y comercio'),
            ])
              PopupMenuItem(
                key: Key('sep_reimp_${k}_${a.id}'),
                value: c,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(t, style: fT(13, FontWeight.w700, TPc.tinta)),
                  Text(sub, style: fT(11, FontWeight.w500, TPc.tintaTenue)),
                ]),
              ),
          ],
          child: Container(
            width: 30, height: 30,
            decoration: BoxDecoration(color: TPc.suave, borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.print_outlined, size: 16, color: TPc.tintaSuave),
          ),
        ),
      );

  Widget _vacio(String t, {(String, VoidCallback)? accion}) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.bookmark_border_rounded, size: 40, color: TPc.bordeFuerte),
          const SizedBox(height: 10),
          Text(t, textAlign: TextAlign.center, style: fT(14, FontWeight.w600, TPc.tintaSuave)),
          if (accion != null) ...[
            const SizedBox(height: 6),
            TextButton(onPressed: accion.$2, child: Text(accion.$1)),
          ],
        ]),
      );

  // ════════════ Historial ════════════

  bool _terminado(Separado s) => s.esCancelado || (s.esPagado && s.entregado) || s.estado == 'entregado';

  bool _fueEntregado(Separado s) => !s.esCancelado;

  /// Cuándo terminó: al entregarlo; si lo cancelaron, el último abono o el día
  /// que separó (el servidor no guarda la fecha de cancelación).
  DateTime _fin(Separado s) {
    if (s.entregadoAt != null) return s.entregadoAt!.toLocal();
    if (s.abonos.isNotEmpty) {
      return s.abonos.map((a) => a.createdAt.toLocal()).reduce((a, b) => a.isAfter(b) ? a : b);
    }
    return s.createdAt.toLocal();
  }

  int _tardo(Separado s) => _dia(_fin(s)).difference(_dia(s.createdAt.toLocal())).inDays;

  Widget _pantallaHistorial() {
    final todos = widget.separados.where(_terminado).where((s) => _histTodo || _fin(s).year == _hoy.year).toList();
    final ent = todos.where(_fueEntregado).toList();
    final can = todos.where((s) => s.esCancelado).toList();
    final visibles = todos.where(_coincide).where((s) => switch (_filtroHist) {
          _FiltroHist.todos => true,
          _FiltroHist.entregados => _fueEntregado(s),
          _FiltroHist.cancelados => s.esCancelado,
        }).toList()
      ..sort((a, b) => _fin(b).compareTo(_fin(a)));
    final abierto = todos.where((s) => s.id == _abierto).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        BotonBlancoT(
          key: const Key('hist_volver'),
          texto: 'Separados',
          color: TPc.verde,
          icono: const Icon(Icons.arrow_back_rounded, size: 16, color: TPc.verde),
          onTap: () => setState(() {
            _historial = false;
            _abierto = null;
          }),
        ),
        const SizedBox(width: 12),
        const IconoPropio('sep_historial', tam: 34, fondo: Color(0xFFECFDF5), radio: 10),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Historial', style: fT(16, FontWeight.w800, TPc.tinta)),
          Text('los que ya terminaron', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
        ]),
        const SizedBox(width: 14),
        _buscador('Cliente, producto o número'),
        _chip('hist_filtro_todos', 'Todos', todos.length, _filtroHist == _FiltroHist.todos,
            () => setState(() => _filtroHist = _FiltroHist.todos)),
        _chip('hist_filtro_entregados', 'Entregados', ent.length, _filtroHist == _FiltroHist.entregados,
            () => setState(() => _filtroHist = _FiltroHist.entregados),
            fondo: const Color(0xFFECFDF5), borde: TPc.bordeFuerte, tinta: TPc.verde),
        _chip('hist_filtro_cancelados', 'Cancelados', can.length, _filtroHist == _FiltroHist.cancelados,
            () => setState(() => _filtroHist = _FiltroHist.cancelados),
            fondo: TPc.rojoFondo, borde: TPc.rojoBorde, tinta: TPc.rojo),
        const Spacer(),
        PopupMenuButton<bool>(
          key: const Key('hist_periodo'),
          tooltip: 'De cuándo',
          initialValue: _histTodo,
          onSelected: (v) => setState(() => _histTodo = v),
          itemBuilder: (_) => const [
            PopupMenuItem(value: false, child: Text('Este año')),
            PopupMenuItem(value: true, child: Text('Todo')),
          ],
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: TPc.borde, width: 1.2),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.calendar_month_outlined, size: 16, color: TPc.tintaSuave),
              const SizedBox(width: 8),
              Text(_histTodo ? 'Todo' : 'Este año', style: fT(13, FontWeight.w700, TPc.tintaSuave)),
              const Icon(Icons.arrow_drop_down_rounded, size: 18, color: TPc.tintaSuave),
            ]),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      _cifrasHistorial(ent, can),
      const SizedBox(height: 12),
      _cuerpoConLado(_listaHistorial(visibles), abierto != null ? _panel(abierto) : _ladoHistorial(), abierto != null ? 400 : 340),
    ]);
  }

  Widget _cifrasHistorial(List<Separado> ent, List<Separado> can) {
    final vendido = ent.fold(0.0, (t, s) => t + s.total);
    final bonos = can.fold(0.0, (t, s) => t + s.abonoAcumulado);
    final tardan = ent.isEmpty ? 0 : (ent.fold(0, (t, s) => t + _tardo(s)) / ent.length).round();
    final conFecha = ent.where((s) => _limite(s) != null).toList();
    final aTiempo = conFecha.where((s) => !_dia(_fin(s)).isAfter(_dia(_limite(s)!))).length;
    final periodo = _histTodo ? 'en total' : 'este año';
    return Row(key: const Key('hist_cifras'), children: [
      Expanded(
        child: CifraT(
          icono: 'sep_entregar', fondoIcono: const Color(0xFFECFDF5), acento: TPc.verdeVivo,
          titulo: 'Entregados', valor: '${ent.length}',
          detalle: 'vendieron ${pesosT(vendido)} $periodo',
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: CifraT(
          icono: 'sep_cancelado', fondoIcono: TPc.rojoFondo, acento: TPc.rojoVivo,
          titulo: 'Cancelados', valor: '${can.length}',
          detalle: bonos > 0 ? '${pesosT(bonos)} quedó en bonos' : 'ninguno con plata abonada',
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: CifraT(
          icono: 'sep_tiempo', fondoIcono: TPc.azulFondo, acento: TPc.azul,
          titulo: 'Tardan en pagar', valor: ent.isEmpty ? '—' : '$tardan día${tardan == 1 ? '' : 's'}',
          detalle: 'en promedio, de separar a entregar',
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: CifraT(
          icono: 'sep_medalla', fondoIcono: TPc.ambarFondo, acento: TPc.ambarVivo,
          titulo: 'Pagaron a tiempo',
          valor: conFecha.isEmpty ? '—' : '${(aTiempo * 100 / conFecha.length).round()} %',
          detalle: conFecha.isEmpty ? 'sin datos todavía' : '$aTiempo de ${conFecha.length} antes de la fecha',
        ),
      ),
    ]);
  }

  static const _anchoDesde = 150.0;
  static const _anchoTardo = 80.0;
  static const _anchoValor = 110.0;

  Widget _listaHistorial(List<Separado> lista) {
    final filas = <Object>[];
    String? mes;
    for (final s in lista) {
      final f = _fin(s);
      final m = '${f.year}_${f.month}';
      if (m != mes) {
        mes = m;
        filas.add((f, lista.where((x) => _fin(x).year == f.year && _fin(x).month == f.month).toList()));
      }
      filas.add(s);
    }
    final cuerpo = filas.isEmpty
        ? _vacio(_q.isNotEmpty ? 'Nadie con «${_q.trim()}».' : 'Todavía no ha terminado ningún separado en este tiempo.',
            accion: _histTodo ? null : ('Ver todo', () => setState(() => _histTodo = true)))
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _encabezado([
              ('CLIENTE Y LO QUE SEPARÓ', 8, null, false),
              ('DE CUÁNDO A CUÁNDO', 0, _anchoDesde, false),
              ('TARDÓ', 0, _anchoTardo, true),
              ('CÓMO TERMINÓ', 6, null, false),
              ('VALOR', 0, _anchoValor, true),
            ]),
            Expanded(
              child: ListView.builder(
                key: const Key('hist_lista'),
                padding: const EdgeInsets.only(bottom: 10),
                itemCount: filas.length,
                itemBuilder: (_, i) {
                  final f = filas[i];
                  if (f is Separado) return _filaHistorial(f);
                  final (fecha, l) = f as (DateTime, List<Separado>);
                  return _mesHistorial(fecha, l);
                },
              ),
            ),
          ]);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CabezaT(
          icono: 'sep_lista',
          fondo: const Color(0xFFECFDF5),
          titulo: 'Separados que terminaron',
          extra: Text('los más recientes primero', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
        ),
        Expanded(child: cuerpo),
      ]),
    );
  }

  Widget _mesHistorial(DateTime f, List<Separado> l) {
    final ent = l.where(_fueEntregado).length;
    final can = l.length - ent;
    final vendido = l.where(_fueEntregado).fold(0.0, (t, s) => t + s.total);
    Widget pill(String t, Color fondo, Color tinta) => Container(
          margin: const EdgeInsets.only(left: 8),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99)),
          child: Text(t, style: fT(11, FontWeight.w800, tinta)),
        );
    return Padding(
      key: Key('hist_mes_${f.year}_${f.month}'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(children: [
        Text('${_mesesLargos[f.month - 1].toUpperCase()}${f.year == _hoy.year ? '' : ' ${f.year}'}',
            style: fT(12, FontWeight.w800, TPc.tintaSuave, espacio: .5)),
        if (ent > 0) pill('$ent entregado${ent == 1 ? '' : 's'}', TPc.borde, TPc.verde),
        if (can > 0) pill('$can cancelado${can == 1 ? '' : 's'}', TPc.rojoSuave, TPc.rojo),
        const SizedBox(width: 10),
        const Expanded(child: LineaPunteada()),
        const SizedBox(width: 10),
        Text(pesosT(vendido), style: fT(12, FontWeight.w800, TPc.tintaSuave)),
      ]),
    );
  }

  Widget _filaHistorial(Separado s) {
    final ok = _fueEntregado(s);
    final acento = ok ? TPc.verdeVivo : TPc.rojoVivo;
    final tardo = _tardo(s);
    final quien = (s.entregadoPorNombre ?? s.empleadoNombre ?? '').split(' ').first;
    final detalle = ok
        ? (quien.isEmpty ? 'se lo llevó' : 'lo entregó $quien')
        : (s.abonoAcumulado > 0
            ? 'pagó ${pesosT(s.abonoAcumulado)}${s.bonoCodigo == null ? '' : ' → bono ${s.bonoCodigo}'}'
            : (s.motivoCancelacion.isNotEmpty ? s.motivoCancelacion : 'no había abonado'));
    return Material(
      color: ok ? Colors.white : const Color(0xFFFFF7F8),
      child: InkWell(
        key: Key('hist_fila_${s.id}'),
        onTap: () => setState(() => _abierto = _abierto == s.id ? null : s.id),
        child: Container(
          height: 54,
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: TPc.filaSuave))),
          child: Stack(children: [
            FranjaFila(acento),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 16, 0),
              child: Row(children: [
                Expanded(flex: 8, child: _quien(s, '#${s.id} · ${_producto(s)}')),
                const SizedBox(width: 14),
                SizedBox(
                  width: _anchoDesde,
                  child: Row(children: [
                    Text(_fechaCorta(s.createdAt.toLocal(), _hoy), style: fT(12, FontWeight.w500, TPc.tintaSuave)),
                    Expanded(
                      child: Container(
                        height: 2,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        constraints: const BoxConstraints(maxWidth: 34),
                        decoration: BoxDecoration(color: acento.withValues(alpha: .35), borderRadius: BorderRadius.circular(99)),
                      ),
                    ),
                    Text(ok ? _fechaCorta(_fin(s), _hoy) : '—', style: fT(12, FontWeight.w500, TPc.tintaSuave)),
                  ]),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: _anchoTardo,
                  child: Text(ok ? '$tardo día${tardo == 1 ? '' : 's'}' : '—',
                      textAlign: TextAlign.right,
                      style: fT(12.5, FontWeight.w800, ok && tardo > 30 ? TPc.ambar : TPc.tintaSuave)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: 6,
                  child: Row(children: [
                    IconoPropio(ok ? 'sep_entregar' : 'sep_cancelado',
                        tam: 26, fondo: ok ? const Color(0xFFECFDF5) : TPc.rojoFondo, radio: 8, sombra: false),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(ok ? 'Entregado' : 'Cancelado', style: fT(12.5, FontWeight.w800, ok ? TPc.verde : TPc.rojo)),
                        Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w500, TPc.tintaTenue)),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: _anchoValor,
                  child: Text(pesosT(s.total),
                      textAlign: TextAlign.right,
                      style: fT(13.5, FontWeight.w800, ok ? TPc.tinta : const Color(0xFF9CA3AF),
                          deco: ok ? null : TextDecoration.lineThrough)),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _ladoHistorial() {
    final entregados = widget.separados.where((s) => _terminado(s) && _fueEntregado(s)).toList();
    final meses = [for (var i = 5; i >= 0; i--) DateTime(_hoy.year, _hoy.month - i)];
    final datos = [
      for (final m in meses)
        (_mesesCortos[m.month - 1], entregados.where((s) => _fin(s).year == m.year && _fin(s).month == m.month).length),
    ];
    final este = datos.last.$2, antes = datos[datos.length - 2].$2;
    final dif = este - antes;
    final mesEste = _mesesLargos[_hoy.month - 1];
    final mesAntes = _mesesLargos[meses[meses.length - 2].month - 1];
    String capital(String t) => t[0].toUpperCase() + t.substring(1);

    // Lo que más separan: la primera palabra del producto, de este año.
    final cuenta = <String, int>{};
    for (final s in widget.separados.where((s) => s.createdAt.year == _hoy.year)) {
      for (final d in s.detalles) {
        final p = d.productoNombre.trim().split(' ').first.toLowerCase();
        if (p.isEmpty) continue;
        cuenta[p] = (cuenta[p] ?? 0) + 1;
      }
    }
    final top = cuenta.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final tres = top.take(4).toList();
    final maximo = tres.isEmpty ? 1 : tres.first.value;
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          key: const Key('hist_por_mes'),
          clipBehavior: Clip.antiAlias,
          decoration: tarjetaT(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CabezaT(
              icono: 'sep_grafica',
              fondo: const Color(0xFFECFDF5),
              titulo: 'Entregados por mes',
              extra: Text('6 meses', style: fT(11.5, FontWeight.w700, TPc.tintaTenue)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                BarrasMes(datos: datos, alto: 56),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: TPc.suave, borderRadius: BorderRadius.circular(10)),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        dif == 0
                            ? '${capital(mesEste)} va igual que $mesAntes'
                            : dif > 0
                                ? '${capital(mesEste)} va mejor que $mesAntes'
                                : '${capital(mesEste)} va por debajo de $mesAntes',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fT(12, FontWeight.w500, TPc.tintaSuave),
                      ),
                    ),
                    Text(dif == 0 ? '=' : dif > 0 ? '▲ $dif más' : '▼ ${-dif}',
                        style: fT(12, FontWeight.w800, dif < 0 ? TPc.rojo : TPc.verde)),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Container(
          key: const Key('hist_mas_separan'),
          clipBehavior: Clip.antiAlias,
          decoration: tarjetaT(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CabezaT(
              icono: 'sep_producto',
              fondo: TPc.moradoFondo,
              titulo: 'Lo que más separan',
              extra: Text('este año', style: fT(11.5, FontWeight.w700, TPc.tintaTenue)),
            ),
            if (tres.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Todavía nada este año.', style: fT(12.5, FontWeight.w500, TPc.tintaTenue)),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(children: [
                  for (var i = 0; i < tres.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: TPc.filaSuave))),
                      child: Row(children: [
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: i == 0 ? TPc.verde : const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text('${i + 1}', style: fT(11.5, FontWeight.w800, i == 0 ? Colors.white : TPc.verde)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Row(children: [
                              Expanded(child: Text(capital(tres[i].key), style: fT(12.5, FontWeight.w800, TPc.tinta))),
                              Text('${tres[i].value} ${tres[i].value == 1 ? 'vez' : 'veces'}',
                                  style: fT(12.5, FontWeight.w700, TPc.tintaSuave)),
                            ]),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: SizedBox(
                                height: 5,
                                child: Stack(children: [
                                  const Positioned.fill(child: ColoredBox(color: Color(0xFFECFDF5))),
                                  FractionallySizedBox(
                                    widthFactor: math.max(.04, tres[i].value / maximo),
                                    child: const ColoredBox(color: TPc.verdeVivo),
                                  ),
                                ]),
                              ),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// «Cambiar»: abre la ventana por pasos (cómo pagó, producto o más días).
class _BotonCambiar extends StatelessWidget {
  final VoidCallback onTap;
  /// Ocupa todo el ancho que le den (panel angosto, segunda fila).
  final bool lleno;
  const _BotonCambiar({required this.onTap, this.lleno = false});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Cambiar: cómo pagó, el producto o más días',
        child: Material(
          color: const Color(0xFFF0FDFA),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: const BorderSide(color: Color(0xFF14B8A6), width: 1.5),
          ),
          child: InkWell(
            key: const Key('sep_panel_cambiar'),
            borderRadius: BorderRadius.circular(13),
            onTap: onTap,
            child: SizedBox(
              height: 46,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(mainAxisSize: lleno ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  const IconoPropio('sep_cambio', tam: 24, radio: 7, sombra: false, fondo: Colors.transparent),
                  const SizedBox(width: 6),
                  Text('Cambiar', style: fT(14, FontWeight.w800, const Color(0xFF115E59))),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Botón ámbar de «Abonar» del panel.
class _BotonAbonar extends StatelessWidget {
  final VoidCallback onTap;
  const _BotonAbonar({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: Ink(
          height: 46,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFD97706), TPc.ambarVivo]),
            borderRadius: BorderRadius.circular(13),
            boxShadow: const [BoxShadow(color: Color(0x47D97706), blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: onTap,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.add_rounded, color: Colors.white, size: 19),
              const SizedBox(width: 8),
              Text('Abonar', style: fT(14.5, FontWeight.w800, Colors.white)),
            ]),
          ),
        ),
      );
}

/// Anillo de lo pagado.
class _Anillo extends CustomPainter {
  final double avance;
  final Color color;
  final Color fondo;
  _Anillo(this.avance, this.color, this.fondo);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(5, 5, size.width - 10, size.height - 10);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = fondo);
    if (avance > 0) canvas.drawArc(r, -math.pi / 2, math.pi * 2 * avance.clamp(0, 1), false, p..color = color);
  }

  @override
  bool shouldRepaint(_Anillo o) => o.avance != avance || o.color != color || o.fondo != fondo;
}
