import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/cliente.dart';
import '../../../models/separado.dart';
import '../../../services/venta_service.dart';
import '../../../widgets/tablero_pc.dart';
import '../widgets/abonar_sheet.dart';
import '../widgets/cliente_contacto.dart' show telefonoBonito, llamarCliente, escribirWhatsApp;
import '../widgets/cliente_detalle_sheet.dart' show AbonarCreditoSheet;
import 'comun_clientes_pc.dart';
import 'historial_cliente.dart';

/// Ficha del cliente en el computador: su perfil a la izquierda; arriba tres
/// cifras (ha comprado, última vez, debe); todo su historial por mes (se abre
/// cada cosa) y a la derecha lo que debe (con «Abonar») y cómo compra.
class FichaClientePc extends StatefulWidget {
  final Cliente cliente;
  final String tiendaNombre;
  final bool esAdmin;
  final VoidCallback onVolver;
  final ValueChanged<Cliente>? onVenderle;
  final ValueChanged<Cliente> onEditar;
  final ValueChanged<Cliente>? onDesactivar;
  final ValueChanged<Cliente>? onReactivar;

  /// Después de un abono: para refrescar lo que debe en la lista.
  final VoidCallback? onCambio;
  final Future<HistorialCliente> Function(int clienteId) cargar;
  final DateTime? ahora; // para pruebas

  const FichaClientePc({
    super.key,
    required this.cliente,
    required this.tiendaNombre,
    required this.onVolver,
    required this.onEditar,
    this.esAdmin = false,
    this.onVenderle,
    this.onDesactivar,
    this.onReactivar,
    this.onCambio,
    this.cargar = cargarHistorialCliente,
    this.ahora,
  });

  @override
  State<FichaClientePc> createState() => _FichaClientePcState();
}

enum _Periodo { anio, tresMeses, todo }

class _FichaClientePcState extends State<FichaClientePc> {
  HistorialCliente? _h;
  String? _error;
  bool _cargando = true;
  TipoEvento? _filtro;
  _Periodo _periodo = _Periodo.anio;
  final _abiertos = <int>{};
  bool _primeraVez = true;

  DateTime get _hoy => widget.ahora ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(FichaClientePc old) {
    super.didUpdateWidget(old);
    if (old.cliente.id != widget.cliente.id) {
      _h = null;
      _filtro = null;
      _abiertos.clear();
      _primeraVez = true;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final h = await widget.cargar(widget.cliente.id);
      if (!mounted) return;
      setState(() {
        _h = h;
        _cargando = false;
        // Lo más reciente se ve abierto de una vez.
        if (_primeraVez) {
          _primeraVez = false;
          _abiertos.clear();
          if (eventosDe(h, _hoy).isNotEmpty) _abiertos.add(0);
          // Si este año no compró, se ve todo.
          if (_eventos(h).isEmpty && eventosDe(h, _hoy).isNotEmpty) _periodo = _Periodo.todo;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'No se pudo cargar el historial. Revisa el internet.';
      });
    }
  }

  void _trasCambio() {
    widget.onCambio?.call();
    _cargar();
  }

  List<EventoCliente> _eventos(HistorialCliente h) {
    final desde = switch (_periodo) {
      _Periodo.anio => DateTime(_hoy.year),
      _Periodo.tresMeses => DateTime(_hoy.year, _hoy.month - 3, _hoy.day),
      _Periodo.todo => DateTime(1900),
    };
    return eventosDe(h, _hoy).where((e) => !e.fecha.isBefore(desde)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.cliente;
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 14, 40, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BotonBlancoT(
                key: const Key('ficha_volver'),
                texto: 'Clientes',
                color: TPc.verde,
                alto: 42,
                icono: const Icon(Icons.arrow_back_rounded, size: 16, color: TPc.verde),
                onTap: widget.onVolver,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'Clientes / ',
                    children: [TextSpan(text: c.nombreCompleto, style: fT(13, FontWeight.w800, TPc.tinta))],
                  ),
                  overflow: TextOverflow.ellipsis,
                  style: fT(13, FontWeight.w500, TPc.tintaTenue),
                ),
              ),
              if (widget.onVenderle != null && c.activo)
                BotonVerdePc(
                  key: const Key('ficha_venderle'),
                  texto: 'Venderle',
                  icono: Icons.shopping_cart_outlined,
                  alto: 42,
                  onTap: () => widget.onVenderle!(c),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 300, child: _perfil(c)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _cifras(c),
                      const SizedBox(height: 12),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: _centro()),
                            const SizedBox(width: 12),
                            SizedBox(width: 320, child: _derecha(c)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Izquierda: quién es ─────────────────────────────────

  Widget _perfil(Cliente c) {
    final color = colorCliente(c);
    final tier = c.tierInfo;
    final cedula = c.cedulaNit ?? '';
    Widget dato(IconData i, String t, String v) => Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: TPc.filaSuave)),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(9)),
            child: Icon(i, size: 15, color: TPc.verde),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: fEtiqueta()),
                Text(
                  v.isEmpty ? '—' : v,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: fT(13, FontWeight.w700, v.isEmpty ? TPc.tintaTenue : TPc.tinta),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    Widget accion(String llave, IconData i, String t, VoidCallback onTap) => Expanded(
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: TPc.bordeFuerte, width: 1.5),
        ),
        child: InkWell(
          key: Key(llave),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(i, size: 15, color: TPc.verde),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    t,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: fT(12, FontWeight.w800, TPc.verde),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Container(
      key: const Key('ficha_datos'),
      decoration: tarjetaT(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color.lerp(color, Colors.white, .88)!, Colors.white],
                        stops: const [0, .75],
                      ),
                      border: Border(bottom: BorderSide(color: Color.lerp(color, Colors.white, .8)!)),
                    ),
                    child: Stack(
                      children: [
                        Positioned(right: 0, top: 0, bottom: 0, width: 120, child: Rayas(color.withValues(alpha: .08))),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
                          child: Column(
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  AvatarCliente(iniciales: inicialesDe(c.nombre, c.apellido), color: color, tam: 68, aro: true),
                                  if (tier != null)
                                    const Positioned(
                                      right: -6,
                                      bottom: -4,
                                      child: IconoPropio('sep_corona', tam: 26, fondo: TPc.ambarFondo, radio: 99),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(c.nombreCompleto, textAlign: TextAlign.center, style: fT(18, FontWeight.w800, TPc.tinta)),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                alignment: WrapAlignment.center,
                                children: [
                                  if (!c.activo) const PastillaT('INACTIVO', fondo: Color(0xFFF1F5F9), color: Color(0xFF64748B)),
                                  if (tier != null)
                                    PastillaT(
                                      '${tier.nombre.toUpperCase()} · ${_pct(tier.descuentoPct)}%',
                                      fondo: TPc.ambarSuave,
                                      color: TPc.ambarOscuro,
                                    ),
                                  if (c.limiteCredito > 0)
                                    PastillaT(
                                      'Fía hasta ${pesosT(c.limiteCredito)}',
                                      fondo: const Color(0xFFECFDF5),
                                      color: TPc.verde,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  accion(
                                    'ficha_whatsapp',
                                    Icons.chat_outlined,
                                    'WhatsApp',
                                    () => escribirWhatsApp(context, c, widget.tiendaNombre),
                                  ),
                                  const SizedBox(width: 7),
                                  accion('ficha_llamar', Icons.call_outlined, 'Llamar', () => llamarCliente(context, c)),
                                  const SizedBox(width: 7),
                                  accion('ficha_editar', Icons.edit_outlined, 'Editar', () => widget.onEditar(c)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Column(
                      children: [
                        dato(Icons.phone_iphone_rounded, 'CELULAR', c.telefono.isEmpty ? '' : telefonoBonito(c.telefono)),
                        dato(
                          Icons.badge_outlined,
                          'CÉDULA',
                          RegExp(r'^\d+$').hasMatch(cedula) ? pesosT(double.parse(cedula)).substring(1) : cedula,
                        ),
                        dato(Icons.alternate_email_rounded, 'CORREO', c.email),
                        dato(Icons.place_outlined, 'DIRECCIÓN', c.direccion),
                        dato(
                          Icons.calendar_month_outlined,
                          'CLIENTE DESDE',
                          '${mesesPc[c.createdAt.month - 1]} ${c.createdAt.year}',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.esAdmin && (c.activo ? widget.onDesactivar : widget.onReactivar) != null)
            Material(
              color: TPc.suave,
              child: InkWell(
                key: const Key('ficha_activo'),
                onTap: () => (c.activo ? widget.onDesactivar : widget.onReactivar)!(c),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: TPc.fondo)),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    c.activo ? 'Desactivar cliente' : 'Volver a activar',
                    style: fT(12, FontWeight.w700, c.activo ? TPc.tintaTenue : TPc.verde),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _pct(double p) => p == p.roundToDouble() ? p.toInt().toString() : p.toStringAsFixed(1);

  // ── Cifras de arriba ────────────────────────────────────

  List<DateTime> _fechasCompras(HistorialCliente h) => [
    for (final v in h.compras)
      if (DateTime.tryParse('${v['created_at'] ?? ''}') case final f?) f.toLocal(),
  ]..sort();

  /// Cada cuántos días viene, si ha comprado al menos dos veces.
  int? _cadaCuanto(HistorialCliente? h) {
    if (h == null) return null;
    final f = _fechasCompras(h);
    if (f.length < 2) return null;
    return (soloDia(f.last).difference(soloDia(f.first)).inDays / (f.length - 1)).round();
  }

  Widget _cifras(Cliente c) {
    final h = _h;
    final n = h?.compras.length ?? c.compras?.numero ?? 0;
    final total = h?.totalComprado ?? c.totalAcumulado;
    final esteAnio = h == null ? null : _fechasCompras(h).where((f) => f.year == _hoy.year).length;
    final ultima = h == null ? c.compras?.ultima : (_fechasCompras(h).lastOrNull ?? c.compras?.ultima);
    final cada = _cadaCuanto(h);
    final String ultimaTxt;
    if (ultima == null) {
      ultimaTxt = 'Nunca';
    } else {
      final d = soloDia(_hoy).difference(soloDia(ultima)).inDays;
      ultimaTxt = d == 0
          ? 'hoy'
          : d == 1
          ? 'ayer'
          : 'hace $d días';
    }
    final debe = h?.debeTotal ?? c.debe;
    final seps = h?.separadosActivos.length ?? c.saldos?.separadosActivos ?? 0;
    final fiados = h?.fiadosPendientes.length ?? ((c.saldos?.credito ?? 0) > 0 ? 1 : 0);
    final partes = [
      if (seps > 0) seps == 1 ? 'un separado' : '$seps separados',
      if (fiados > 0) fiados == 1 ? 'un fiado' : '$fiados fiados',
    ];
    return Row(
      key: const Key('ficha_cifras'),
      children: [
        Expanded(
          child: CifraT(
            icono: 'sep_compraron',
            fondoIcono: const Color(0xFFECFDF5),
            acento: TPc.verdeVivo,
            titulo: 'Ha comprado',
            valor: pesosT(total),
            detalle: n == 0
                ? 'todavía nada'
                : 'en $n compra${n == 1 ? '' : 's'}${esteAnio == null || esteAnio == n ? '' : ' · $esteAnio este año'}',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: CifraT(
            icono: 'sep_tiempo',
            fondoIcono: TPc.azulFondo,
            acento: TPc.azul,
            titulo: 'Última vez',
            valor: ultimaTxt,
            detalle: cada == null
                ? (ultima == null ? 'no ha comprado' : '${ultima.day} de ${mesesPc[ultima.month - 1]}')
                : 'viene cada $cada día${cada == 1 ? '' : 's'}',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: debe > 0
              ? CifraT(
                  icono: 'sep_cobrar',
                  fondoIcono: TPc.ambarSuave,
                  acento: TPc.ambarVivo,
                  titulo: 'Debe',
                  valor: pesosT(debe),
                  detalle: partes.isEmpty ? 'por pagar' : partes.join(' y '),
                  colorValor: TPc.ambar,
                  tinte: TPc.ambarFondo,
                  borde: TPc.ambarBorde,
                )
              : const CifraT(
                  icono: 'sep_aldia',
                  fondoIcono: Color(0xFFECFDF5),
                  acento: TPc.verdeClaro,
                  titulo: 'Debe',
                  valor: 'Nada',
                  detalle: 'está al día',
                  colorValor: TPc.verde,
                ),
        ),
      ],
    );
  }

  // ── Centro: todo su historial ───────────────────────────

  Widget _centro() {
    final h = _h;
    final todos = h == null ? <EventoCliente>[] : _eventos(h);
    final eventos = _filtro == null ? todos : todos.where((e) => e.tipo == _filtro).toList();
    int cuenta(TipoEvento t) => todos.where((e) => e.tipo == t).length;

    Widget chip(String llave, String t, int n, TipoEvento? tipo) {
      final on = _filtro == tipo;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: InkWell(
          key: Key(llave),
          borderRadius: BorderRadius.circular(99),
          onTap: () => setState(() {
            _filtro = tipo;
            _abiertos.clear();
          }),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(
              color: on ? TPc.verde : Colors.white,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: on ? TPc.verde : TPc.borde),
            ),
            child: Text('$t $n', style: fT(12, FontWeight.w700, on ? Colors.white : TPc.tintaSuave)),
          ),
        ),
      );
    }

    Widget cuerpo;
    if (_cargando && h == null) {
      cuerpo = const Center(child: CircularProgressIndicator(color: TPc.verde));
    } else if (_error != null && h == null) {
      cuerpo = _vacio(Icons.wifi_off_rounded, _error!, accion: ('Intentar otra vez', _cargar));
    } else if (eventos.isEmpty) {
      final hayMas = h != null && _periodo != _Periodo.todo && eventosDe(h, _hoy).isNotEmpty;
      cuerpo = _vacio(
        Icons.history_rounded,
        _filtro != null
            ? 'Nada de esto en este tiempo.'
            : (hayMas ? 'No ha venido en este tiempo.' : 'Todavía no ha comprado nada.'),
        accion: hayMas ? ('Ver todo', () => setState(() => _periodo = _Periodo.todo)) : null,
      );
    } else {
      final filas = <Widget>[];
      String? grupo;
      for (var i = 0; i < eventos.length; i++) {
        final g = _grupo(eventos[i].fecha);
        if (g != grupo) {
          grupo = g;
          filas.add(
            _encabezado(g, [
              for (final e in eventos)
                if (_grupo(e.fecha) == g) e,
            ]),
          );
        }
        filas.add(_evento(i, eventos[i]));
      }
      cuerpo = ListView(key: const Key('ficha_hist'), padding: const EdgeInsets.only(bottom: 8), children: filas);
    }

    return Container(
      decoration: tarjetaT(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CabezaT(
            icono: 'sep_historial',
            fondo: const Color(0xFFECFDF5),
            titulo: 'Todo su historial',
            extra: PopupMenuButton<_Periodo>(
              key: const Key('hist_periodo'),
              tooltip: 'De cuándo',
              initialValue: _periodo,
              onSelected: (p) => setState(() {
                _periodo = p;
                _abiertos.clear();
              }),
              itemBuilder: (_) => const [
                PopupMenuItem(value: _Periodo.anio, child: Text('Este año')),
                PopupMenuItem(value: _Periodo.tresMeses, child: Text('Últimos 3 meses')),
                PopupMenuItem(value: _Periodo.todo, child: Text('Todo')),
              ],
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(switch (_periodo) {
                    _Periodo.anio => 'Este año',
                    _Periodo.tresMeses => 'Últimos 3 meses',
                    _Periodo.todo => 'Todo',
                  }, style: fT(12, FontWeight.w700, TPc.verde)),
                  const Icon(Icons.arrow_drop_down_rounded, size: 18, color: TPc.verde),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  chip('hist_todo', 'Todo', todos.length, null),
                  chip('hist_compras', 'Compras', cuenta(TipoEvento.compra), TipoEvento.compra),
                  chip('hist_abonos', 'Abonos', cuenta(TipoEvento.abono), TipoEvento.abono),
                  chip('hist_separados', 'Separados', cuenta(TipoEvento.separado), TipoEvento.separado),
                  chip('hist_cambios', 'Cambios', cuenta(TipoEvento.cambio), TipoEvento.cambio),
                ],
              ),
            ),
          ),
          Expanded(child: cuerpo),
        ],
      ),
    );
  }

  String _grupo(DateTime f) {
    final d = soloDia(f);
    final hoy = soloDia(_hoy);
    String largo() => '${diasPc[f.weekday - 1]} ${f.day} de ${mesesPc[f.month - 1]}'.toUpperCase();
    if (d == hoy) return 'HOY · ${largo()}';
    if (d == hoy.subtract(const Duration(days: 1))) return 'AYER · ${largo()}';
    return '${mesesPc[f.month - 1].toUpperCase()}${f.year == _hoy.year ? '' : ' ${f.year}'}';
  }

  static double _valor(EventoCliente e) => double.tryParse(e.monto.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Widget _encabezado(String t, List<EventoCliente> eventos) {
    final compro = eventos.where((e) => e.tipo == TipoEvento.compra && !e.anulado).fold(0.0, (s, e) => s + _valor(e));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          Text(t, style: fT(12, FontWeight.w800, TPc.tintaSuave, espacio: .5)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(color: TPc.borde, borderRadius: BorderRadius.circular(99)),
            child: Text(
              '${eventos.length} movimiento${eventos.length == 1 ? '' : 's'}',
              style: fT(11, FontWeight.w800, TPc.verde),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: LineaPunteada()),
          if (compro > 0) ...[
            const SizedBox(width: 10),
            Text('compró ${pesosT(compro)}', style: fT(12, FontWeight.w800, TPc.tintaSuave)),
          ],
        ],
      ),
    );
  }

  Widget _evento(int i, EventoCliente e) {
    final abierto = _abiertos.contains(i);
    final (icono, fondo, franja) = switch (e.tipo) {
      TipoEvento.compra => ('sep_compra', const Color(0xFFECFDF5), TPc.verdeVivo),
      TipoEvento.abono => ('sep_abono', const Color(0xFFECFDF5), TPc.verde),
      TipoEvento.separado => ('sep_apartado', TPc.moradoFondo, TPc.morado),
      TipoEvento.cambio => ('sep_cambio', TPc.azulFondo, TPc.azul),
    };
    final colorMonto = e.anulado
        ? TPc.tintaTenue
        : e.monto.startsWith('+')
        ? TPc.verde
        : (e.tipo == TipoEvento.compra && e.fiado ? TPc.ambar : TPc.tinta);
    return Material(
      color: abierto ? TPc.filaSuave : Colors.white,
      child: InkWell(
        key: Key('evento_$i'),
        onTap: () => setState(() => abierto ? _abiertos.remove(i) : _abiertos.add(i)),
        child: Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: TPc.filaSuave)),
          ),
          child: Stack(
            children: [
              FranjaFila(e.anulado ? TPc.bordeFuerte : franja),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Opacity(
                          opacity: e.anulado ? .5 : 1,
                          child: IconoPropio(icono, tam: 30, fondo: fondo, radio: 9, sombra: false),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.titulo, style: fT(13, FontWeight.w800, e.anulado ? TPc.tintaTenue : TPc.tinta)),
                              Text(
                                e.detalle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: fT(11.5, FontWeight.w500, TPc.tintaTenue),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          e.monto,
                          style: fT(13.5, FontWeight.w800, colorMonto, deco: e.anulado ? TextDecoration.lineThrough : null),
                        ),
                        const SizedBox(width: 4),
                        Icon(abierto ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 16, color: TPc.tintaTenue),
                      ],
                    ),
                    if (abierto) _detalleEvento(e),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detalleEvento(EventoCliente e) => Container(
    margin: const EdgeInsets.only(left: 42, top: 8),
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(11),
      border: Border.all(color: TPc.borde),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (cant, nombre, valor) in e.lineas)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '$cant × $nombre',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: fT(12.5, FontWeight.w500, TPc.tintaSuave),
                  ),
                ),
                Text(valor, style: fT(12.5, FontWeight.w600, TPc.tintaSuave)),
              ],
            ),
          ),
        if (e.pie.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: e.lineas.isEmpty ? 0 : 6),
            child: Text(e.pie.join('  ·  '), style: fT(12, FontWeight.w700, TPc.verde)),
          ),
      ],
    ),
  );

  Widget _vacio(IconData i, String t, {(String, VoidCallback)? accion}) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(i, size: 34, color: TPc.bordeFuerte),
        const SizedBox(height: 8),
        Text(t, textAlign: TextAlign.center, style: fT(13, FontWeight.w600, TPc.tintaSuave)),
        if (accion != null) TextButton(onPressed: accion.$2, child: Text(accion.$1)),
      ],
    ),
  );

  // ── Derecha: lo que debe y cómo compra ──────────────────

  Widget _derecha(Cliente c) {
    final h = _h;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_loQueDebe(c, h), const SizedBox(height: 12), _comoCompra(h)],
      ),
    );
  }

  Widget _loQueDebe(Cliente c, HistorialCliente? h) {
    final total = h?.debeTotal ?? c.debe;
    final seps = h?.separadosActivos ?? const <Separado>[];
    final fiados = h?.fiadosPendientes ?? const <Map<String, dynamic>>[];
    return Container(
      key: const Key('ficha_debe'),
      decoration: tarjetaT(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CabezaT(
            icono: 'sep_cobrar',
            fondo: TPc.ambarSuave,
            titulo: 'Lo que debe',
            extra: total > 0
                ? Text(pesosT(total), style: fT(14, FontWeight.w800, TPc.ambar))
                : Text('Está al día', style: fT(12.5, FontWeight.w800, TPc.verde)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in seps) ...[_tarjetaSeparado(s), const SizedBox(height: 8)],
                for (final f in fiados) ...[_tarjetaFiado(f), const SizedBox(height: 8)],
                if (h != null && fiados.isEmpty)
                  Text(
                    c.limiteCredito > 0 ? 'Fiado: no debe nada.' : 'No tiene cupo de fiado.',
                    style: fT(12, FontWeight.w500, TPc.tintaTenue),
                  ),
                if (h == null)
                  const Center(
                    child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: TPc.verde)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _botonAbonar(String llave, VoidCallback onTap) => Material(
    color: const Color(0xFFD97706),
    shape: const StadiumBorder(),
    child: InkWell(
      key: Key(llave),
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Text('Abonar', style: fT(12, FontWeight.w800, Colors.white)),
      ),
    ),
  );

  Widget _tarjetaSeparado(Separado s) {
    final nombre = s.detalles.isEmpty
        ? 'Separado #${s.id}'
        : s.detalles.length == 1
        ? s.detalles.first.productoNombre
        : '${s.detalles.first.productoNombre} y ${s.detalles.length - 1} más';
    final limite = s.fechaLimite == null ? null : DateTime.tryParse(s.fechaLimite!);
    final dias = limite == null ? null : soloDia(limite).difference(soloDia(_hoy)).inDays;
    final (etiqueta, tintaE) = switch (dias) {
      null => (null, TPc.tinta),
      < 0 => ('VENCIÓ HACE ${-dias} DÍA${dias == -1 ? '' : 'S'}', TPc.rojo),
      0 => ('VENCE HOY', TPc.rojo),
      _ => ('VENCE EN $dias DÍA${dias == 1 ? '' : 'S'}', TPc.ambar),
    };
    final avance = s.total <= 0 ? 0.0 : (s.abonoAcumulado / s.total).clamp(0.0, 1.0);
    return Container(
      key: Key('sep_${s.id}'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF5),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: TPc.ambarBorde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconoPropio('sep_apartado', tam: 28, fondo: TPc.moradoFondo, radio: 8, sombra: false),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '#${s.id} · $nombre',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fT(12.5, FontWeight.w800, TPc.tinta),
                    ),
                    if (etiqueta != null) Text(etiqueta, style: fT(10.5, FontWeight.w800, tintaE, espacio: .3)),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(pesosT(s.saldoPendiente), style: fT(14, FontWeight.w800, TPc.ambar)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: avance,
                    minHeight: 7,
                    backgroundColor: TPc.ambarSuave,
                    color: TPc.ambarVivo,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text('${(avance * 100).round()}%', style: fT(11, FontWeight.w800, TPc.tintaSuave)),
              const SizedBox(width: 8),
              _botonAbonar(
                'abonar_sep_${s.id}',
                () => AbonarSheet.mostrar(
                  context,
                  separado: s,
                  fmt: NumberFormat.currency(locale: 'es_CO', symbol: r'$', decimalDigits: 0),
                  onAbonado: _trasCambio,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('pagó ${pesosT(s.abonoAcumulado)} de ${pesosT(s.total)}', style: fT(11, FontWeight.w500, TPc.tintaTenue)),
        ],
      ),
    );
  }

  Widget _tarjetaFiado(Map<String, dynamic> f) {
    final saldo = double.tryParse('${f['saldo_pendiente']}') ?? 0;
    final total = double.tryParse('${f['total']}') ?? 0;
    final fecha = DateTime.tryParse('${f['fecha'] ?? ''}')?.toLocal();
    final factura = '${f['numero_factura'] ?? 'Venta ${f['id']}'}';
    return Container(
      key: Key('fiado_${f['id']}'),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: TPc.borde),
      ),
      child: Row(
        children: [
          const IconoPropio('sep_cobrar', tam: 28, fondo: TPc.ambarSuave, radio: 8, sombra: false),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fiado${fecha == null ? '' : ' del ${fechaCortaPc(fecha, _hoy)}'}',
                  style: fT(12.5, FontWeight.w800, TPc.tinta),
                ),
                Text(
                  '$factura · de ${pesosT(total)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fT(11, FontWeight.w500, TPc.tintaTenue),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(pesosT(saldo), style: fT(14, FontWeight.w800, TPc.ambar)),
              const SizedBox(height: 2),
              _botonAbonar('abonar_fiado_${f['id']}', () => _abonarFiado(f, saldo, factura)),
            ],
          ),
        ],
      ),
    );
  }

  void _abonarFiado(Map<String, dynamic> f, double saldo, String factura) {
    final messenger = ScaffoldMessenger.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AbonarCreditoSheet(
        ventaId: f['id'] as int,
        numeroFactura: factura,
        saldoPendiente: saldo,
        tiendaId: f['tienda_id'] as int?,
        onAbonar: (monto, metodo, cuenta) async {
          final res = await VentaService().abonarCredito(
            ventaId: f['id'] as int,
            monto: monto,
            metodo: metodo,
            cuentaDestino: cuenta,
          );
          if (!ctx.mounted) return;
          Navigator.pop(ctx);
          final ok = res['success'] == true;
          messenger.showSnackBar(
            SnackBar(
              content: Text(ok ? 'Abono registrado' : '${res['error'] ?? 'No se pudo registrar el abono'}'),
              backgroundColor: ok ? CPc.verde : CPc.rojo,
              behavior: SnackBarBehavior.floating,
            ),
          );
          if (ok) _trasCambio();
        },
      ),
    );
  }

  Widget _comoCompra(HistorialCliente? h) {
    final compras = h?.compras ?? const [];
    final total = h?.totalComprado ?? 0;
    final gustos = h?.gustos ?? const <String>[];
    final metodo = h?.metodoFavorito;
    final atiende = h?.atiendeMas;
    final cada = _cadaCuanto(h);
    final pagos = <String, int>{};
    for (final v in compras) {
      final m = '${v['metodo_pago'] ?? ''}';
      if (m.isNotEmpty) pagos[m] = (pagos[m] ?? 0) + 1;
    }
    final pctMetodo = metodo == null || compras.isEmpty ? null : ((pagos[metodo] ?? 0) * 100 / compras.length).round();
    Widget fila(String a, String b) => Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: TPc.filaSuave)),
      ),
      child: Row(
        children: [
          Text(a, style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              b,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: fT(12.5, FontWeight.w800, TPc.tinta),
            ),
          ),
        ],
      ),
    );
    return Container(
      key: const Key('ficha_como'),
      decoration: tarjetaT(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CabezaT(icono: 'sep_gustos', fondo: TPc.rojoFondo, titulo: 'Cómo compra'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: h == null
                ? const Center(
                    child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: TPc.verde)),
                  )
                : compras.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('Todavía no ha comprado.', style: fT(12, FontWeight.w500, TPc.tintaTenue)),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (gustos.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final g in gustos)
                                PastillaT(
                                  g.isEmpty ? g : g[0].toUpperCase() + g.substring(1),
                                  fondo: TPc.rojoFondo,
                                  color: TPc.rojo,
                                ),
                            ],
                          ),
                        ),
                      if (metodo != null) fila('Paga casi siempre', '${nombreMetodo(metodo).toLowerCase()} · $pctMetodo %'),
                      if (atiende != null) fila('La atiende más', atiende),
                      if (cada != null) fila('Viene', 'cada $cada día${cada == 1 ? '' : 's'}'),
                      fila('Compra en promedio', pesosT(total / compras.length)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
