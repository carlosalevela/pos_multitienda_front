import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/cliente.dart';
import '../../../widgets/tablero_pc.dart';
import '../widgets/cliente_contacto.dart' show telefonoBonito, escribirWhatsApp;
import 'cliente_nuevo_pc.dart';
import 'comun_clientes_pc.dart';
import 'ficha_cliente_pc.dart';
import 'historial_cliente.dart';

enum FiltroPc { todos, deben, separado, nuevos, inactivos }

enum OrdenPc { nombre, debe, recientes }

/// Clientes en el computador, como tablero: buscador con filtros, cuatro
/// cifras (activos, nuevos, compraron, te deben), la lista por grupos (te
/// deben, compraron este mes, hace rato no vienen) y a la derecha los que más
/// compran y los nuevos por mes. Al tocar uno se abre su ficha.
class ClientesEscritorio extends StatefulWidget {
  final List<Cliente> clientes;
  final bool cargando;
  final String? error;
  final TextEditingController buscador;
  final ValueChanged<String> onBuscar;
  final String tiendaNombre;
  final int? tiendaId;

  /// Admin: para cambiar de sucursal (va al lado de la franja de cobro).
  final Widget? selectorTienda;
  final bool esAdmin;
  final Future<void> Function() onRefrescar;
  final ValueChanged<Cliente>? onVenderle;
  final Future<bool> Function(Cliente c)? onDesactivar;
  final Future<void> Function(Cliente c)? onReactivar;
  final Future<HistorialCliente> Function(int clienteId) cargarHistorial;
  final DateTime? ahora; // para pruebas

  const ClientesEscritorio({
    super.key,
    required this.clientes,
    required this.cargando,
    required this.buscador,
    required this.onBuscar,
    required this.tiendaNombre,
    required this.tiendaId,
    required this.onRefrescar,
    this.error,
    this.selectorTienda,
    this.esAdmin = false,
    this.onVenderle,
    this.onDesactivar,
    this.onReactivar,
    this.cargarHistorial = cargarHistorialCliente,
    this.ahora,
  });

  @override
  State<ClientesEscritorio> createState() => _ClientesEscritorioState();
}

class _ClientesEscritorioState extends State<ClientesEscritorio> {
  FiltroPc _filtro = FiltroPc.todos;
  OrdenPc _orden = OrdenPc.nombre;
  Cliente? _ficha;
  final _foco = FocusNode();

  DateTime get _hoy => widget.ahora ?? DateTime.now();

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  bool _esNuevo(Cliente c) => _hoy.difference(c.createdAt).inDays < 30;

  bool _pasa(Cliente c, FiltroPc f) => switch (f) {
        FiltroPc.todos => c.activo,
        FiltroPc.deben => c.activo && c.debe > 0,
        FiltroPc.separado => c.activo && (c.saldos?.separadosActivos ?? 0) > 0,
        FiltroPc.nuevos => c.activo && _esNuevo(c),
        FiltroPc.inactivos => !c.activo,
      };

  List<Cliente> get _visibles {
    final l = widget.clientes.where((c) => _pasa(c, _filtro)).toList();
    switch (_orden) {
      case OrdenPc.nombre:
        l.sort((a, b) => a.nombreCompleto.toLowerCase().compareTo(b.nombreCompleto.toLowerCase()));
      case OrdenPc.debe:
        l.sort((a, b) => b.debe.compareTo(a.debe));
      case OrdenPc.recientes:
        l.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return l;
  }

  /// La ficha con los datos más nuevos del cliente (si lo editaron).
  Cliente? get _fichaActual {
    final f = _ficha;
    if (f == null) return null;
    return widget.clientes.where((c) => c.id == f.id).firstOrNull ?? f;
  }

  Future<void> _nuevo() async {
    final r = await ClienteNuevoPc.mostrar(
      context,
      tiendaId: widget.tiendaId,
      existentes: widget.buscador.text.trim().isEmpty ? widget.clientes : null,
    );
    if (r == null || !mounted) return;
    _aviso('${r.cliente.nombreCompleto} quedó guardado');
    if (r.venderle && widget.onVenderle != null) {
      widget.onVenderle!(r.cliente);
    } else {
      setState(() => _ficha = r.cliente);
    }
  }

  Future<void> _editar(Cliente c) async {
    final r = await ClienteNuevoPc.mostrar(
      context,
      cliente: c,
      tiendaId: widget.tiendaId,
      existentes: widget.buscador.text.trim().isEmpty ? widget.clientes : null,
    );
    if (r == null || !mounted) return;
    _aviso('Cambios guardados');
    setState(() => _ficha = r.cliente);
  }

  Future<void> _desactivar(Cliente c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Desactivar cliente?'),
        content: Text('${c.nombreCompleto} ya no saldrá al buscar. Lo puedes volver a activar cuando quieras.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Desactivar', style: TextStyle(color: CPc.rojo)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final hecho = await widget.onDesactivar!(c);
    if (hecho && mounted) setState(() => _ficha = null);
  }

  void _aviso(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t),
        backgroundColor: CPc.verde,
        behavior: SnackBarBehavior.floating,
        width: 420,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));

  // ── Arriba: buscador, filtros, orden y «Nuevo cliente» ──

  Widget _arriba() {
    int n(FiltroPc f) => widget.clientes.where((c) => _pasa(c, f)).length;
    final inactivos = n(FiltroPc.inactivos);
    return LayoutBuilder(builder: (_, c) => Row(children: [
      // Lo que sobra después de filtros y botón (unos 900), entre 260 y 460.
      SizedBox(width: (c.maxWidth - 900).clamp(260.0, 460.0), child: _buscador()),
      const SizedBox(width: 10),
      _chip('cli_filtro_todos', 'Todos', n(FiltroPc.todos), FiltroPc.todos),
      _chip('cli_filtro_deben', 'Te deben', n(FiltroPc.deben), FiltroPc.deben, ambar: true),
      _chip('cli_filtro_separado', 'Con separado', n(FiltroPc.separado), FiltroPc.separado),
      _chip('cli_filtro_nuevos', 'Nuevos', n(FiltroPc.nuevos), FiltroPc.nuevos),
      if (inactivos > 0 || _filtro == FiltroPc.inactivos)
        _chip('cli_filtro_inactivos', 'Inactivos', inactivos, FiltroPc.inactivos),
      const Spacer(),
      PopupMenuButton<OrdenPc>(
        key: const Key('cli_orden'),
        tooltip: 'Ordenar',
        initialValue: _orden,
        onSelected: (o) => setState(() => _orden = o),
        itemBuilder: (_) => const [
          PopupMenuItem(value: OrdenPc.nombre, child: Text('A a la Z')),
          PopupMenuItem(value: OrdenPc.debe, child: Text('Los que más deben')),
          PopupMenuItem(value: OrdenPc.recientes, child: Text('Los más nuevos')),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Ordenar: ${switch (_orden) {
              OrdenPc.nombre => 'A a la Z',
              OrdenPc.debe => 'más deben',
              OrdenPc.recientes => 'más nuevos',
            }}', style: fPc(12.5, FontWeight.w700, CPc.tintaSuave)),
            const Icon(Icons.arrow_drop_down_rounded, size: 18, color: CPc.tintaSuave),
          ]),
        ),
      ),
      const SizedBox(width: 10),
      BotonVerdePc(
        key: const Key('cli_nuevo'),
        texto: 'Nuevo cliente',
        icono: Icons.add_rounded,
        onTap: widget.tiendaId == null ? null : _nuevo,
      ),
    ]));
  }

  Widget _buscador() => ValueListenableBuilder<TextEditingValue>(
        valueListenable: widget.buscador,
        builder: (_, v, _) => TextField(
          key: const Key('cli_buscar'),
          controller: widget.buscador,
          focusNode: _foco,
          onChanged: widget.onBuscar,
          style: fPc(14.5, FontWeight.w600, CPc.tinta),
          decoration: InputDecoration(
            hintText: '¿A quién buscas? Nombre, teléfono o cédula',
            hintStyle: fPc(14.5, FontWeight.w500, CPc.tintaTenue),
            prefixIcon: const Icon(Icons.search_rounded, color: CPc.verde, size: 20),
            suffixIcon: v.text.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Center(
                      widthFactor: 1,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: CPc.borde),
                        ),
                        child: Text('F2', style: fPc(11, FontWeight.w600, CPc.tintaTenue)),
                      ),
                    ),
                  )
                : IconButton(
                    tooltip: 'Borrar',
                    icon: const Icon(Icons.close_rounded, size: 18, color: CPc.tintaTenue),
                    onPressed: () {
                      widget.buscador.clear();
                      widget.onBuscar('');
                    },
                  ),
            filled: true,
            fillColor: Colors.white,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: CPc.bordeFuerte, width: 1.5),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFF34D399), width: 2),
            ),
          ),
        ),
      );

  Widget _chip(String llave, String t, int n, FiltroPc f, {bool ambar = false}) {
    final on = _filtro == f;
    final fondo = on ? CPc.verde : (ambar ? CPc.ambarFondo : Colors.white);
    final borde = on ? CPc.verde : (ambar ? CPc.ambarBorde : CPc.borde);
    final tinta = on ? Colors.white : (ambar ? CPc.ambarOscuro : CPc.tintaSuave);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        key: Key(llave),
        borderRadius: BorderRadius.circular(99),
        onTap: () => setState(() {
          _filtro = f;
          if (f == FiltroPc.deben) _orden = OrdenPc.debe;
        }),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 7, 8, 7),
          decoration: BoxDecoration(
            color: fondo,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: borde),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(t, style: fPc(12.5, FontWeight.w700, tinta)),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: on ? Colors.white.withValues(alpha: .22) : Colors.white,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text('$n', style: fPc(12.5, FontWeight.w800, tinta)),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ficha = _fichaActual;
    if (ficha != null) {
      return FichaClientePc(
        key: ValueKey('ficha_${ficha.id}'),
        cliente: ficha,
        tiendaNombre: widget.tiendaNombre,
        esAdmin: widget.esAdmin,
        cargar: widget.cargarHistorial,
        ahora: widget.ahora,
        onVolver: () => setState(() => _ficha = null),
        onVenderle: widget.onVenderle,
        onEditar: _editar,
        onDesactivar: widget.onDesactivar == null ? null : _desactivar,
        onReactivar: widget.onReactivar,
        onCambio: widget.onRefrescar,
      );
    }
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.f2): _foco.requestFocus},
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(40, 14, 40, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _arriba(),
            const SizedBox(height: 12),
            _cifras(),
            if (widget.error != null) ...[
              const SizedBox(height: 10),
              _errorCaja(widget.error!),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: _lista()),
                  const SizedBox(width: 12),
                  SizedBox(width: 360, child: _lado()),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // ── Cifras de arriba ────────────────────────────────────

  bool _esteMes(DateTime? f) => f != null && f.year == _hoy.year && f.month == _hoy.month;

  int _nuevosEn(int anio, int mes) =>
      widget.clientes.where((c) => c.createdAt.year == anio && c.createdAt.month == mes).length;

  Widget _cifras() {
    final activos = widget.clientes.where((c) => c.activo).length;
    final nuevos = _nuevosEn(_hoy.year, _hoy.month);
    final antes = DateTime(_hoy.year, _hoy.month - 1);
    final nuevosAntes = _nuevosEn(antes.year, antes.month);
    final dif = nuevos - nuevosAntes;
    final compraron = widget.clientes.where((c) => c.activo && _esteMes(c.compras?.ultima)).length;
    final deben = widget.clientes.where((c) => c.activo && c.debe > 0).toList();
    final total = deben.fold(0.0, (s, c) => s + c.debe);
    final mesAntes = mesesPc[antes.month - 1];
    return Row(key: const Key('cli_cifras'), children: [
      Expanded(
        child: CifraT(
          icono: 'sep_personas', fondoIcono: const Color(0xFFECFDF5), acento: TPc.verdeVivo,
          titulo: 'Clientes activos', valor: '$activos',
          detalle: 'de ${widget.clientes.length} registrados',
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: CifraT(
          icono: 'sep_nuevo', fondoIcono: TPc.azulFondo, acento: TPc.azul,
          titulo: 'Nuevos este mes', valor: '$nuevos',
          detalle: dif == 0
              ? 'igual que en $mesAntes'
              : dif > 0
                  ? '▲ $dif más que en $mesAntes'
                  : '▼ ${-dif} menos que en $mesAntes',
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: CifraT(
          icono: 'sep_compraron', fondoIcono: const Color(0xFFECFDF5), acento: const Color(0xFF34D399),
          titulo: 'Compraron este mes', valor: '$compraron',
          detalle: activos == 0 ? 'todavía nadie' : '${(compraron * 100 / activos).round()} % de tus clientes',
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: CifraT(
          key: const Key('cli_franja'),
          icono: 'sep_cobrar', fondoIcono: TPc.ambarSuave, acento: TPc.ambarVivo,
          titulo: 'Te deben', valor: pesosT(total),
          detalle: deben.isEmpty ? 'nadie te debe' : 'entre ${deben.length} cliente${deben.length == 1 ? '' : 's'}',
          colorValor: deben.isEmpty ? TPc.tinta : TPc.ambar,
          tinte: deben.isEmpty ? Colors.white : TPc.ambarFondo,
          borde: deben.isEmpty ? TPc.borde : TPc.ambarBorde,
        ),
      ),
    ]);
  }

  Widget _errorCaja(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: const Color(0xFFFFEDED), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          const Icon(Icons.error_outline, color: CPc.rojo, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: fPc(13, FontWeight.w600, CPc.rojo))),
          TextButton(onPressed: widget.onRefrescar, child: const Text('Intentar otra vez')),
        ]),
      );

  // ── La lista por grupos ─────────────────────────────────

  int _diasDesde(DateTime f) => soloDia(_hoy).difference(soloDia(f)).inDays;

  _Grupo _grupoDe(Cliente c) {
    if (!c.activo) return _Grupo.inactivos;
    if (c.debe > 0) return _Grupo.deben;
    final u = c.compras?.ultima;
    if (_esteMes(u)) return _Grupo.compraron;
    if (_diasDesde(u ?? c.createdAt) > 45) return _Grupo.dormidos;
    return _Grupo.demas;
  }

  /// Encabezados y filas en el orden en que se ven. Con «Todos» van por
  /// grupos (te deben, compraron, hace rato no vienen, los demás); con otro
  /// filtro, en un solo grupo con el nombre del filtro.
  List<Object> _filas(List<Cliente> lista) {
    if (_filtro != FiltroPc.todos) {
      final g = switch (_filtro) {
        FiltroPc.deben => _Grupo.deben,
        FiltroPc.separado => _Grupo.separado,
        FiltroPc.nuevos => _Grupo.nuevos,
        FiltroPc.inactivos => _Grupo.inactivos,
        FiltroPc.todos => _Grupo.demas,
      };
      return [(g, lista), ...lista];
    }
    final por = <_Grupo, List<Cliente>>{};
    for (final c in lista) {
      por.putIfAbsent(_grupoDe(c), () => []).add(c);
    }
    return [
      for (final g in [_Grupo.deben, _Grupo.compraron, _Grupo.dormidos, _Grupo.demas])
        if (por[g] != null) ...[(g, por[g]!), ...por[g]!],
    ];
  }

  Widget _lista() {
    Widget cuerpo;
    if (widget.tiendaId == null) {
      cuerpo = _vacio(Icons.store_outlined, 'Elige una sucursal para ver sus clientes.');
    } else if (widget.cargando && widget.clientes.isEmpty) {
      cuerpo = const Center(child: CircularProgressIndicator(color: CPc.verde));
    } else {
      final lista = _visibles;
      if (lista.isEmpty) {
        final buscando = widget.buscador.text.trim().isNotEmpty;
        cuerpo = _vacio(
          Icons.people_outline_rounded,
          buscando
              ? 'Nadie con «${widget.buscador.text.trim()}».'
              : (widget.clientes.isEmpty ? 'Todavía no hay clientes. Crea el primero.' : 'Nadie en este filtro.'),
          accion: buscando
              ? ('Crear cliente nuevo', _nuevo)
              : (_filtro != FiltroPc.todos ? ('Ver todos', () => setState(() => _filtro = FiltroPc.todos)) : null),
        );
      } else {
        final filas = _filas(lista);
        cuerpo = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _encabezadoTabla(),
          Expanded(
            child: RefreshIndicator(
              color: CPc.verde,
              onRefresh: widget.onRefrescar,
              child: ListView.builder(
                key: const Key('cli_rejilla'),
                padding: const EdgeInsets.only(bottom: 10),
                itemCount: filas.length,
                itemBuilder: (_, i) {
                  final f = filas[i];
                  if (f is Cliente) return _fila(f);
                  final (g, l) = f as (_Grupo, List<Cliente>);
                  return _grupo(g, l);
                },
              ),
            ),
          ),
        ]);
      }
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CabezaT(
          icono: 'sep_agenda',
          fondo: const Color(0xFFECFDF5),
          titulo: 'Tus clientes',
          extra: Text('toca uno para ver todo su historial', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
        ),
        Expanded(child: cuerpo),
      ]),
    );
  }

  static const _anchoCompro = 130.0;
  static const _anchoEstado = 160.0;

  Widget _encabezadoTabla() {
    final s = fEtiqueta();
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 8, 16, 8),
      decoration: const BoxDecoration(color: TPc.suave, border: Border(bottom: BorderSide(color: TPc.fondo))),
      child: Row(children: [
        Expanded(flex: 3, child: Text('CLIENTE Y CELULAR', style: s)),
        const SizedBox(width: 14),
        Expanded(flex: 2, child: Text('ÚLTIMA COMPRA', style: s)),
        const SizedBox(width: 14),
        SizedBox(width: _anchoCompro, child: Text('HA COMPRADO', textAlign: TextAlign.right, style: s)),
        const SizedBox(width: 14),
        SizedBox(width: _anchoEstado, child: Text('ESTADO', textAlign: TextAlign.right, style: s)),
      ]),
    );
  }

  (String, Color, Color, Color, String, String) _datosGrupo(_Grupo g) => switch (g) {
        // (ícono, fondo del ícono, franja, tinte de la fila, título, nota)
        _Grupo.deben => ('sep_cobrar', TPc.ambarSuave, TPc.ambarVivo, const Color(0xFFFFFDF5), 'Te deben', 'fiado o separado'),
        _Grupo.compraron => ('sep_compraron', TPc.borde, TPc.verdeVivo, Colors.white, 'Compraron este mes', 'tus clientes de siempre'),
        _Grupo.dormidos => ('sep_dormido', const Color(0xFFE0E7FF), const Color(0xFF818CF8), const Color(0xFFFAFAFF), 'Hace rato no vienen', 'más de 45 días'),
        _Grupo.demas => ('sep_aldia', TPc.borde, TPc.verdeClaro, Colors.white, 'Los demás', 'al día'),
        _Grupo.separado => ('sep_apartado', TPc.moradoFondo, TPc.morado, Colors.white, 'Con separado', 'tienen algo apartado'),
        _Grupo.nuevos => ('sep_nuevo', TPc.azulFondo, TPc.azul, Colors.white, 'Nuevos', 'llegaron en los últimos 30 días'),
        _Grupo.inactivos => ('sep_cancelado', const Color(0xFFF1F5F9), const Color(0xFF94A3B8), Colors.white, 'Inactivos', 'no salen al buscar'),
      };

  Widget _grupo(_Grupo g, List<Cliente> l) {
    final d = _datosGrupo(g);
    Widget? derecha;
    if (g == _Grupo.deben) {
      final total = l.fold(0.0, (s, c) => s + c.debe);
      derecha = Row(mainAxisSize: MainAxisSize.min, children: [
        Text(pesosT(total), style: fT(12, FontWeight.w800, TPc.tintaSuave)),
        if (_filtro == FiltroPc.todos) ...[
          const SizedBox(width: 10),
          InkWell(
            key: const Key('cli_ver_deben'),
            borderRadius: BorderRadius.circular(6),
            onTap: () => setState(() {
              _filtro = FiltroPc.deben;
              _orden = OrdenPc.debe;
            }),
            child: Text('ver solo esos →', style: fT(12, FontWeight.w800, TPc.verde)),
          ),
        ],
      ]);
    } else if (g == _Grupo.dormidos) {
      derecha = Text('escríbeles para que vuelvan', style: fT(11.5, FontWeight.w600, const Color(0xFF4338CA)));
    } else if (_filtro != FiltroPc.todos) {
      derecha = InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => setState(() {
          _filtro = FiltroPc.todos;
          _orden = OrdenPc.nombre;
        }),
        child: Text('ver todos', style: fT(12, FontWeight.w800, TPc.verde)),
      );
    }
    return GrupoT(key: Key('cli_grupo_${g.name}'), icono: d.$1, fondo: d.$2, titulo: d.$5, cantidad: l.length, nota: d.$6, derecha: derecha);
  }

  Widget _fila(Cliente c) {
    final g = _grupoDe(c);
    final d = _datosGrupo(_filtro == FiltroPc.todos ? g : switch (_filtro) {
      FiltroPc.separado => _Grupo.separado,
      FiltroPc.nuevos => _Grupo.nuevos,
      _ => g,
    });
    final u = c.compras?.ultima;
    final numero = c.compras?.numero ?? 0;
    final String fecha;
    final String cuando;
    if (u != null) {
      final dias = _diasDesde(u);
      fecha = '${u.day} ${mesesCortosPc[u.month - 1]}${u.year == _hoy.year ? '' : ' ${u.year}'}';
      cuando = (dias == 0 ? 'hoy' : dias == 1 ? 'ayer' : 'hace $dias días') + (numero == 1 ? ' · primera vez' : '');
    } else {
      final dias = _diasDesde(c.createdAt);
      fecha = 'Todavía no';
      cuando = dias == 0 ? 'se registró hoy' : dias == 1 ? 'se registró ayer' : 'se registró hace $dias días';
    }
    return Material(
      color: d.$4,
      child: InkWell(
        key: Key('cli_${c.id}'),
        onTap: () => setState(() => _ficha = c),
        child: Container(
          height: 56,
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: TPc.filaSuave))),
          child: Stack(children: [
            FranjaFila(d.$3),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 16, 0),
              child: Row(children: [
                Expanded(
                  flex: 3,
                  child: Row(children: [
                    AvatarCliente(
                      iniciales: inicialesDe(c.nombre, c.apellido),
                      color: c.activo ? colorCliente(c) : const Color(0xFF94A3B8),
                      tam: 32,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.nombreCompleto, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w800, TPc.tinta)),
                        Text(c.telefono.isEmpty ? 'sin celular' : telefonoBonito(c.telefono),
                            maxLines: 1, style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: 2,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(fecha, maxLines: 1, style: fT(12.5, FontWeight.w700, u == null ? TPc.tintaTenue : TPc.tinta)),
                    Text(cuando, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: fT(11, FontWeight.w500, g == _Grupo.dormidos ? const Color(0xFF4338CA) : TPc.tintaTenue)),
                  ]),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: _anchoCompro,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(pesosT(c.totalAcumulado), style: fT(13.5, FontWeight.w800, c.totalAcumulado > 0 ? TPc.tinta : TPc.tintaTenue)),
                    Text(numero == 0 ? 'sin compras' : '$numero ${numero == 1 ? 'compra' : 'compras'}',
                        style: fT(11, FontWeight.w500, TPc.tintaTenue)),
                  ]),
                ),
                const SizedBox(width: 14),
                SizedBox(width: _anchoEstado, child: Align(alignment: Alignment.centerRight, child: _estado(c, g))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  /// Nota corta debajo de la pastilla de lo que debe.
  String _notaDeuda(Cliente c) {
    final s = c.saldos;
    if (s != null && s.separadosActivos > 0) {
      final v = s.proximoVencimiento;
      if (v == null) return 'tiene separado';
      final dias = soloDia(v).difference(soloDia(_hoy)).inDays;
      if (dias < 0) return 'separado · venció hace ${-dias} día${dias == -1 ? '' : 's'}';
      if (dias == 0) return 'separado · vence hoy';
      return 'separado · vence en $dias día${dias == 1 ? '' : 's'}';
    }
    return 'fiado sin pagar';
  }

  Widget _estado(Cliente c, _Grupo g) {
    Widget conNota(Widget p, String nota, [Color color = TPc.tintaTenue]) =>
        Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          p,
          const SizedBox(height: 2),
          Text(nota, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(10.5, FontWeight.w600, color)),
        ]);
    if (!c.activo) {
      return PastillaT('inactivo', fondo: const Color(0xFFF1F5F9), color: const Color(0xFF64748B));
    }
    if (c.debe > 0) {
      final vencido = (c.saldos?.proximoVencimiento?.isBefore(soloDia(_hoy)) ?? false) && (c.saldos?.separadosActivos ?? 0) > 0;
      return conNota(
        PastillaT('debe ${pesosT(c.debe)}', fondo: TPc.ambarFondo, color: TPc.ambar, borde: TPc.ambarBorde),
        _notaDeuda(c),
        vencido ? TPc.rojo : TPc.ambarOscuro,
      );
    }
    if (g == _Grupo.dormidos) {
      return Material(
        color: Colors.white,
        shape: const StadiumBorder(side: BorderSide(color: TPc.bordeFuerte, width: 1.5)),
        child: InkWell(
          key: Key('cli_escribir_${c.id}'),
          customBorder: const StadiumBorder(),
          onTap: c.telefono.isEmpty ? null : () => escribirWhatsApp(context, c, widget.tiendaNombre),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.chat_outlined, size: 14, color: c.telefono.isEmpty ? TPc.tintaTenue : TPc.verde),
              const SizedBox(width: 6),
              Text('Escribirle', style: fT(11.5, FontWeight.w800, c.telefono.isEmpty ? TPc.tintaTenue : TPc.verde)),
            ]),
          ),
        ),
      );
    }
    final dias = _diasDesde(c.createdAt);
    if (dias < 30) {
      return conNota(
        PastillaT('nuevo', fondo: TPc.azulFondo, color: const Color(0xFF0369A1)),
        dias == 0 ? 'se registró hoy' : dias == 1 ? 'se registró ayer' : 'se registró hace $dias días',
      );
    }
    final t = c.tierInfo;
    if (t != null) return PastillaT('★ ${t.nombre}', fondo: TPc.ambarSuave, color: TPc.ambarOscuro);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.check_rounded, size: 14, color: TPc.verdeVivo),
      const SizedBox(width: 4),
      Text('al día', style: fT(11.5, FontWeight.w800, const Color(0xFF059669))),
    ]);
  }

  // ── Lado derecho: los que más compran y nuevos por mes ──

  Widget _lado() {
    final selector = widget.selectorTienda;
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (selector != null) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: tarjetaT(radio: 16),
            child: selector,
          ),
          const SizedBox(height: 12),
        ],
        _losQueMasCompran(),
        const SizedBox(height: 12),
        _nuevosPorMes(),
      ]),
    );
  }

  Widget _losQueMasCompran() {
    final top = widget.clientes.where((c) => c.activo && (c.compras?.totalAnio ?? 0) > 0).toList()
      ..sort((a, b) => b.compras!.totalAnio.compareTo(a.compras!.totalAnio));
    final cinco = top.take(4).toList();
    final maximo = cinco.isEmpty ? 1.0 : cinco.first.compras!.totalAnio;
    return Container(
      key: const Key('cli_top'),
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CabezaT(icono: 'sep_corona', fondo: TPc.ambarFondo, titulo: 'Los que más compran', extra: Text('este año', style: fT(11.5, FontWeight.w700, TPc.tintaTenue))),
        if (cinco.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Todavía nadie ha comprado este año.', style: fT(12.5, FontWeight.w500, TPc.tintaTenue)),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Column(children: [
              for (var i = 0; i < cinco.length; i++)
                InkWell(
                  key: Key('cli_top_${cinco[i].id}'),
                  onTap: () => setState(() => _ficha = cinco[i]),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: TPc.filaSuave))),
                    child: Row(children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: i == 0 ? TPc.ambarVivo : const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text('${i + 1}', style: fT(11.5, FontWeight.w800, i == 0 ? Colors.white : TPc.verde)),
                      ),
                      const SizedBox(width: 10),
                      AvatarCliente(iniciales: inicialesDe(cinco[i].nombre, cinco[i].apellido), color: colorCliente(cinco[i]), tam: 28),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            Expanded(
                              child: Text(cinco[i].nombreCompleto,
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12.5, FontWeight.w800, TPc.tinta)),
                            ),
                            Text(pesosT(cinco[i].compras!.totalAnio), style: fT(12.5, FontWeight.w700, TPc.tintaSuave)),
                          ]),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: SizedBox(
                              height: 5,
                              child: Stack(children: [
                                const Positioned.fill(child: ColoredBox(color: Color(0xFFECFDF5))),
                                FractionallySizedBox(
                                  widthFactor: (cinco[i].compras!.totalAnio / maximo).clamp(.02, 1.0),
                                  child: const ColoredBox(color: TPc.verdeVivo),
                                ),
                              ]),
                            ),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }

  Widget _nuevosPorMes() {
    final meses = [for (var i = 5; i >= 0; i--) DateTime(_hoy.year, _hoy.month - i)];
    final datos = [for (final m in meses) (mesesCortosPc[m.month - 1], _nuevosEn(m.year, m.month))];
    final este = datos.last.$2;
    final previos = datos.take(5).map((d) => d.$2).toList();
    final promedio = (previos.fold(0, (s, v) => s + v) / 5).round();
    final dif = este - promedio;
    return Container(
      key: const Key('cli_nuevos_mes'),
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CabezaT(icono: 'sep_nuevo', fondo: TPc.azulFondo, titulo: 'Clientes nuevos por mes', extra: Text('6 meses', style: fT(11.5, FontWeight.w700, TPc.tintaTenue))),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            BarrasMes(datos: datos, alto: 44),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: TPc.suave, borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Expanded(
                  child: Text('Este mes llegaron $este · el promedio es $promedio',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, TPc.tintaSuave)),
                ),
                Text(dif == 0 ? '=' : dif > 0 ? '▲ $dif' : '▼ ${-dif}',
                    style: fT(12, FontWeight.w800, dif < 0 ? TPc.rojo : TPc.verde)),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _vacio(IconData i, String t, {(String, VoidCallback)? accion}) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 40, color: CPc.bordeFuerte),
          const SizedBox(height: 10),
          Text(t, textAlign: TextAlign.center, style: fPc(14, FontWeight.w600, CPc.tintaSuave)),
          if (accion != null) ...[
            const SizedBox(height: 6),
            TextButton(onPressed: accion.$2, child: Text(accion.$1)),
          ],
        ]),
      );
}

enum _Grupo { deben, compraron, dormidos, demas, separado, nuevos, inactivos }
