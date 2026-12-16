// lib/screens/devoluciones/pc/nueva_devolucion_pc.dart
//
// Devolución o cambio en el computador, en una ventana:
//   primero la venta (escanear el ticket, escribir la factura o elegirla de
//   la lista del día); después, en dos columnas:
//   izquierda → qué trae el cliente (cuántas y si viene bien o dañado)
//   derecha   → devolución o cambio, qué se hace con lo que se le debe, la
//               plata (método, cuenta, entregó y vueltas) y la autorización.
// Las cuentas son las mismas del celular (devoluciones_reglas.dart). El botón
// de abajo dice qué falta. No habla con el servidor: usa los servicios que le
// pasan (los mismos del celular, así se prueba).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/cuenta_bancaria.dart';
import '../../../models/producto.dart';
import '../../../models/venta_model.dart';
import '../../../services/devoluciones_service.dart' show Autorizacion, ReglasDevolucion;
import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show cf;
import '../../compras/pc/estilo_pc.dart' show EP;
import '../../separados/calendario_sep.dart';
import '../../separados/movil/hojas_separado_movil.dart' show MilesFormatterSep, leerPesosSep, milesSep;
import '../movil/devoluciones_reglas.dart';
import '../movil/nueva_devolucion_movil.dart' show PedidoDev, ServiciosNuevaDev;

/// Abre la ventana. Devuelve true si quedó registrada.
Future<bool> abrirNuevaDevolucionPc(BuildContext context, {required ServiciosNuevaDev servicios,
    List<CuentaBancaria> cuentas = const [], bool? cajaAbierta, String? facturaInicial,
    ReglasDevolucion reglas = const ReglasDevolucion(), Stream<String>? escaneos, DateTime? hoy}) async {
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x6B061E14),
    builder: (_) => NuevaDevolucionPc(servicios: servicios, cuentas: cuentas, cajaAbierta: cajaAbierta,
        facturaInicial: facturaInicial, reglas: reglas, escaneos: escaneos, hoy: hoy),
  );
  return r == true;
}

DateTime soloDia(DateTime d) => DateTime(d.year, d.month, d.day);
String plural(int n, String uno, String varios) => '$n ${n == 1 ? uno : varios}';

/// Qué falta para registrar (sin punto final, va en el botón). null = listo.
String? problemaDevPc({
  required VentaDisponibleModel disp,
  required List<LineaTrae> trae,
  required TipoOp tipo,
  required List<LineaLleva> lleva,
  required Destino? destino,
  required ReglasDevolucion reglas,
  required String metodo,
  required int? cuentaId,
  required int cuentasDelMetodo,
  required double recibido,
  bool? cajaAbierta,
  String motivo = '',
  int? autorizaId,
  String clave = '',
}) {
  String? sinPunto(String? t) => t?.replaceAll(RegExp(r'\.$'), '');
  final p2 = problemaPasoDev(2, trae: trae);
  if (p2 != null) return sinPunto(p2);
  final p3 = problemaPasoDev(3, tipo: tipo, lleva: lleva);
  if (p3 != null) return sinPunto(p3);
  final c = cuentasOp(tipo, disp, trae, lleva);
  final r = repartir(tipo, disp, c, destino);
  final pd = problemaDestino(tipo, r, destino,
      plataPermitida: tipo == TipoOp.cambio ? reglas.diferenciaEnPlata : reglas.plataPermitida,
      bonoPermitido: reglas.favorEnBono, trae: c.trae);
  if (pd != null) return sinPunto(pd);
  final cobra = tipo == TipoOp.cambio && c.diferencia > 0;
  final monto = cobra ? c.diferencia : r.plata;
  if (monto <= 0) return null;
  if (metodo == 'efectivo' && cajaAbierta == false) return 'No hay caja abierta: elige transferencia o tarjeta';
  if (metodo != 'efectivo' && cuentaId == null && cuentasDelMetodo > 0) return '¿A qué cuenta? Elige una';
  if (cobra && metodo == 'efectivo' && recibido < monto) {
    return recibido <= 0 ? 'Escribe cuánto te entregó' : 'Falta ${pesosCO(monto - recibido)}';
  }
  if (!cobra && reglas.pideAutorizacion) {
    if (motivo.trim().length < 3) return 'Escribe por qué se devuelve la plata';
    if (reglas.pideClave) {
      if (autorizaId == null) return 'Elige quién autoriza';
      if (clave.isEmpty) return 'Falta la contraseña de quien autoriza';
    }
  }
  return null;
}

class NuevaDevolucionPc extends StatefulWidget {
  final ServiciosNuevaDev servicios;
  final List<CuentaBancaria> cuentas;
  final bool? cajaAbierta;
  final String? facturaInicial;
  final ReglasDevolucion reglas;
  final Stream<String>? escaneos;
  final DateTime? hoy;
  const NuevaDevolucionPc({super.key, required this.servicios, this.cuentas = const [], this.cajaAbierta,
      this.facturaInicial, this.reglas = const ReglasDevolucion(), this.escaneos, this.hoy});

  @override
  State<NuevaDevolucionPc> createState() => _NuevaDevolucionPcState();
}

class _NuevaDevolucionPcState extends State<NuevaDevolucionPc> {
  bool _ocupado = false;
  String? _avisoVenta;
  StreamSubscription<String>? _scan;

  // La venta
  final _buscaVenta = TextEditingController();
  final _buscaFoco = FocusNode();
  late DateTime _dia = soloDia(_hoy);
  List<VentaResumenModel> _ventas = [];
  bool _cargandoVentas = false;
  int _selVenta = 0;
  final Set<String> _yaDevueltas = {};
  final _otroDiaKey = GlobalKey();
  VentaResumenModel? _venta;
  VentaDisponibleModel? _disp;

  // Qué trae
  final List<LineaTrae> _trae = [];
  final Map<int, TextEditingController> _notas = {};

  // Qué quiere
  late TipoOp _tipo = _tipoInicial;
  Destino? _destino;
  final List<LineaLleva> _lleva = [];
  final _buscaProd = TextEditingController();
  List<Producto> _resProd = [];
  bool _buscandoProd = false;
  int _pedidoProd = 0;
  Timer? _esperaProd;
  String? _avisoProd;

  // Plata
  late String _metodo = widget.cajaAbierta == false ? 'transferencia' : 'efectivo';
  int? _cuentaId;
  final _recibido = TextEditingController();
  final _motivo = TextEditingController();
  final _clave = TextEditingController();
  int? _autorizaId;
  bool _imprimir = true;
  String? _errorServidor;

  DateTime get _hoy => widget.hoy ?? DateTime.now();
  ReglasDevolucion get _reglas => widget.reglas;
  TipoOp get _tipoInicial =>
      !_reglas.plataPermitida && !_reglas.favorEnBono ? TipoOp.cambio : TipoOp.devolucion;

  @override
  void initState() {
    super.initState();
    _cuentaId = _cuentaUnica(_metodo);
    _scan = widget.escaneos?.listen(_escaneado);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cargarVentas();
      final f = widget.facturaInicial;
      if (f != null && f.trim().isNotEmpty) _buscarFactura(f.trim());
    });
  }

  @override
  void dispose() {
    _scan?.cancel();
    _esperaProd?.cancel();
    for (final c in [_buscaVenta, _buscaProd, _recibido, _motivo, _clave, ..._notas.values]) {
      c.dispose();
    }
    _buscaFoco.dispose();
    super.dispose();
  }

  // ── La venta ──────────────────────────────────────────────

  List<VentaResumenModel> get _ventasVisibles {
    final q = _buscaVenta.text.trim().toLowerCase();
    if (q.isEmpty) return _ventas;
    return _ventas.where((v) =>
        v.numeroFactura.toLowerCase().contains(q) || v.clienteNombre.toLowerCase().contains(q)).toList();
  }

  Future<void> _cargarVentas() async {
    setState(() => _cargandoVentas = true);
    List<VentaResumenModel> l;
    try {
      l = await widget.servicios.ventasDelDia(_dia);
    } catch (_) {
      l = [];
    }
    if (!mounted) return;
    setState(() {
      _ventas = l.where((v) => v.estado != 'anulada').toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _cargandoVentas = false;
      _selVenta = 0;
    });
  }

  Future<void> _cambiarDia(DateTime d) async {
    setState(() {
      _dia = soloDia(d);
      _buscaVenta.clear();
    });
    await _cargarVentas();
  }

  Future<void> _otroDia() async {
    final box = _otroDiaKey.currentContext?.findRenderObject() as RenderBox?;
    final ancla = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    final f = await elegirFechaSep(context, hoy: _hoy, inicial: _dia, ancla: ancla, modo: ModoCal.pasado);
    if (f != null && mounted) await _cambiarDia(f);
  }

  Future<void> _buscarFactura(String numero) async {
    setState(() {
      _ocupado = true;
      _avisoVenta = null;
    });
    List<VentaResumenModel> l;
    try {
      l = await widget.servicios.buscarFactura(numero);
    } catch (_) {
      l = [];
    }
    if (!mounted) return;
    setState(() => _ocupado = false);
    final validas = l.where((v) => v.estado != 'anulada').toList();
    if (validas.isEmpty) {
      setState(() => _avisoVenta = 'No se encontró «$numero» en facturas ni en separados pagados.');
      return;
    }
    await _elegirVenta(validas.first);
  }

  void _enterVenta() {
    final vis = _ventasVisibles;
    final q = _buscaVenta.text.trim();
    if (vis.isNotEmpty) {
      _elegirVenta(vis[_selVenta.clamp(0, vis.length - 1)]);
    } else if (q.isNotEmpty) {
      _buscarFactura(q);
    }
  }

  Future<void> _elegirVenta(VentaResumenModel v) async {
    setState(() {
      _ocupado = true;
      _avisoVenta = null;
    });
    final (disp, error) = await widget.servicios.disponible(v);
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (disp == null) {
      setState(() => _avisoVenta = error ?? 'No se pudo cargar la venta.');
      return;
    }
    if (disp.todosDevueltos || disp.productos.isEmpty) {
      setState(() {
        _yaDevueltas.add(v.clave);
        _avisoVenta = 'La factura ${v.numeroFactura} ya se devolvió completa.';
      });
      return;
    }
    for (final c in _notas.values) {
      c.dispose();
    }
    _notas.clear();
    setState(() {
      _venta = v;
      _disp = disp;
      _trae
        ..clear()
        ..addAll(disp.productos.map((p) => LineaTrae(p,
            cantidad: disp.productos.length == 1 && p.disponible <= 1 ? p.disponible : 0)));
      for (final x in _trae) {
        _notas[x.producto.productoId] = TextEditingController();
      }
      _tipo = _tipoInicial;
      _destino = null;
      _lleva.clear();
      _recibido.clear();
      _errorServidor = null;
    });
  }

  void _otraVenta() => setState(() {
        _venta = null;
        _disp = null;
        _errorServidor = null;
        _avisoVenta = null;
      });

  Future<void> _escaneado(String codigo) async {
    if (!mounted || _ocupado) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final c = codigo.trim();
    if (c.isEmpty) return;
    if (_disp == null) {
      await _buscarFactura(c);
    } else if (_tipo == TipoOp.cambio) {
      final l = await widget.servicios.porCodigo?.call(c) ?? await widget.servicios.buscarProductos(c);
      if (!mounted) return;
      if (l.isEmpty) {
        setState(() => _avisoProd = 'Ningún producto con el código «$c».');
      } else if (l.length == 1) {
        _agregarLleva(l.first);
      } else {
        setState(() {
          _buscaProd.text = c;
          _resProd = l;
          _avisoProd = 'Varios productos tienen ese código: elige cuál.';
        });
      }
    }
  }

  // ── Lo que se lleva ───────────────────────────────────────

  void _agregarLleva(Producto p) {
    final i = _lleva.indexWhere((x) => x.producto.id == p.id);
    setState(() {
      _avisoProd = null;
      if (p.stockActual <= 0) {
        _avisoProd = '${p.nombre} no tiene stock en esta tienda.';
      } else if (i >= 0) {
        if (_lleva[i].cantidad < p.stockActual) {
          _lleva[i].cantidad++;
        } else {
          _avisoProd = 'De ${p.nombre} quedan ${cantidadTexto(p.stockActual)}.';
        }
      } else {
        _lleva.add(LineaLleva(p));
      }
      _buscaProd.clear();
      _resProd = [];
      _prepararRecibido();
    });
  }

  void _buscarProd(String t) {
    _esperaProd?.cancel();
    final q = t.trim();
    if (q.isEmpty) {
      setState(() => _resProd = []);
      return;
    }
    setState(() {});
    _esperaProd = Timer(const Duration(milliseconds: 250), () async {
      final n = ++_pedidoProd;
      setState(() => _buscandoProd = true);
      List<Producto> l;
      try {
        l = await widget.servicios.buscarProductos(q);
      } catch (_) {
        l = [];
      }
      if (!mounted || n != _pedidoProd) return;
      setState(() {
        _resProd = l.take(6).toList();
        _buscandoProd = false;
      });
    });
  }

  // ── Cuentas ───────────────────────────────────────────────

  CuentasOp get _cuentas => cuentasOp(_tipo, _disp!, _trae, _lleva);

  List<Destino> get _destinosPermitidos => [
        if (_tipo == TipoOp.cambio ? _reglas.diferenciaEnPlata : _reglas.plataPermitida) Destino.plata,
        if (_reglas.favorEnBono) Destino.bono,
      ];

  /// Si la tienda permite una sola salida, queda elegida sola.
  Destino? get _destinoEf => _destino ?? (_destinosPermitidos.length == 1 ? _destinosPermitidos.first : null);

  Reparto get _reparto => repartir(_tipo, _disp!, _cuentas, _destinoEf);
  bool get _cobra => _tipo == TipoOp.cambio && _cuentas.diferencia > 0;
  double get _montoPlata => _cobra ? _cuentas.diferencia : _reparto.plata;
  bool get _sacaPlata => !_cobra && _reparto.plata > 0;
  double get _recibidoValor => leerPesosSep(_recibido.text);

  List<CuentaBancaria> _cuentasDe(String m) {
    if (m != 'transferencia' && m != 'tarjeta') return const [];
    return widget.cuentas
        .where((c) => c.activo && (m == 'tarjeta' ? c.tipo == 'tarjeta' : c.tipo != 'tarjeta'))
        .toList();
  }

  int? _cuentaUnica(String m) {
    final l = _cuentasDe(m);
    return l.length == 1 ? l.first.id : null;
  }

  /// Cambio por algo más caro: arranca con «entregó» = lo justo.
  void _prepararRecibido() {
    if (_disp == null) return;
    if (_cobra && _recibido.text.isEmpty) _recibido.text = milesSep(_cuentas.diferencia);
    if (!_cobra) _recibido.clear();
  }

  String? get _problema => _disp == null
      ? null
      : problemaDevPc(
          disp: _disp!, trae: _trae, tipo: _tipo, lleva: _lleva, destino: _destinoEf, reglas: _reglas,
          metodo: _metodo, cuentaId: _cuentaId, cuentasDelMetodo: _cuentasDe(_metodo).length,
          recibido: _recibidoValor, cajaAbierta: widget.cajaAbierta, motivo: _motivo.text,
          autorizaId: _autorizaId, clave: _clave.text);

  // ── Registrar ─────────────────────────────────────────────

  Future<void> _registrar() async {
    if (_problema != null || _ocupado || _disp == null) return;
    final c = _cuentas;
    final r = _reparto;
    final cambio = _tipo == TipoOp.cambio;
    final mueve = _montoPlata > 0;
    for (final x in _trae) {
      x.nota = _notas[x.producto.productoId]?.text.trim() ?? '';
    }
    final String? metodo = mueve
        ? _metodo
        : cambio
            ? null
            : (r.aBono > 0 ? 'saldo_favor' : 'nota_credito');
    final pedido = PedidoDev(
      tipo: _tipo,
      ventaId: _disp!.ventaId,
      separado: _disp!.separado,
      cambio: _disp!.cambio,
      detalles: detallesPedido(_trae),
      reemplazos: [
        for (final x in _lleva.where((x) => x.cantidad > 0)) {'producto': x.producto.id, 'cantidad': x.cantidad},
      ],
      metodo: metodo,
      cuentaId: mueve && _metodo != 'efectivo' ? _cuentaId : null,
      montoRecibido: _cobra ? (_metodo == 'efectivo' ? _recibidoValor : c.diferencia) : null,
      motivoCambio: _trae.any((x) => x.cantidad > 0 && x.danado) ? 'averia' : 'gusto',
      imprimir: _imprimir,
      destinoDiferencia: cambio && r.libre > 0 ? (_destinoEf == Destino.bono ? 'bono' : 'plata') : null,
      autorizacion: _sacaPlata && _reglas.pideAutorizacion
          ? Autorizacion(
              motivo: _motivo.text.trim(),
              autorizaId: _reglas.pideClave ? _autorizaId : null,
              password: _reglas.pideClave ? _clave.text : '',
            )
          : null,
    );
    setState(() {
      _ocupado = true;
      _errorServidor = null;
    });
    final error = await widget.servicios.registrar(pedido);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _ocupado = false;
      _errorServidor = error;
    });
  }

  // ══════════════════════════════════════════════════════════
  // Pantalla
  // ══════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final alto = MediaQuery.sizeOf(context).height * .92;
    return Dialog(
      backgroundColor: EP.blanco,
      surfaceTintColor: EP.blanco,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop(false)},
        child: AnimatedSize(
          duration: const Duration(milliseconds: 180),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: _disp == null ? 640 : 1100, maxHeight: alto),
            child: _disp == null ? _pantallaVenta() : _pantallaDetalle(),
          ),
        ),
      ),
    );
  }

  Widget _encabezado(IconData icono, String titulo, String sub, {Widget? extra}) => Container(
        padding: const EdgeInsets.fromLTRB(22, 16, 18, 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: EP.borde))),
        child: Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(color: EP.verdeFondo, borderRadius: BorderRadius.circular(11)),
            child: Icon(icono, size: 20, color: EP.verde),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 17, w: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12, color: EP.gris)),
          ])),
          ?extra,
          const SizedBox(width: 8),
          IconButton(
            key: const Key('dv_cerrar'),
            tooltip: 'Cerrar',
            onPressed: _ocupado ? null : () => Navigator.of(context).pop(false),
            style: IconButton.styleFrom(backgroundColor: EP.grisFondo),
            icon: const Icon(Icons.close_rounded, size: 18, color: EP.gris),
          ),
        ]),
      );

  // ── ① ¿Cuál venta? ─────────────────────────────────────────

  Widget _pantallaVenta() {
    final vis = _ventasVisibles;
    final q = _buscaVenta.text.trim();
    final esHoy = _dia == soloDia(_hoy);
    final esAyer = _dia == soloDia(_hoy).subtract(const Duration(days: 1));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _encabezado(Icons.assignment_return_rounded, 'Devolución o cambio', 'Primero, la venta'),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                  setState(() => _selVenta = (_selVenta + 1).clamp(0, (vis.length - 1).clamp(0, 999))),
              const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                  setState(() => _selVenta = (_selVenta - 1).clamp(0, (vis.length - 1).clamp(0, 999))),
            },
            child: TextField(
              key: const Key('dv_buscar_venta'),
              controller: _buscaVenta,
              focusNode: _buscaFoco,
              autofocus: true,
              onChanged: (_) => setState(() {
                _selVenta = 0;
                _avisoVenta = null;
              }),
              onSubmitted: (_) {
                _enterVenta();
                _buscaFoco.requestFocus();
              },
              style: cf(size: 14.5, w: FontWeight.w600),
              decoration: _deco('Escanea el ticket, o escribe la factura, el separado (SEP-58) o el cliente',
                  icono: Icons.qr_code_scanner_rounded,
                  sufijo: _ocupado
                      ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 14, height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: EP.verde)))
                      : null),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            _chip('Hoy', esHoy, key: 'dv_hoy', () => _cambiarDia(_hoy)),
            const SizedBox(width: 6),
            _chip('Ayer', esAyer, key: 'dv_ayer', () => _cambiarDia(_hoy.subtract(const Duration(days: 1)))),
            const SizedBox(width: 6),
            KeyedSubtree(key: _otroDiaKey, child: _chip(esHoy || esAyer ? 'Otro día' : diaCorto(_dia, _hoy),
                !esHoy && !esAyer, key: 'dv_otro_dia', _otroDia, icono: Icons.event_rounded)),
            const Spacer(),
            Text(_cargandoVentas ? 'Cargando…' : _conteo(),
                style: cf(size: 12, color: EP.gris3)),
          ]),
          if (_avisoVenta != null) ...[
            const SizedBox(height: 10),
            _aviso(_avisoVenta!, key: 'dv_aviso_venta'),
          ],
        ]),
      ),
      Flexible(
        child: vis.isEmpty
            ? Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_cargandoVentas
                      ? 'Cargando ventas…'
                      : q.isEmpty ? 'No hay ventas este día.' : 'Ninguna venta de este día con «$q».',
                      style: cf(size: 13, color: EP.gris)),
                  if (q.isNotEmpty && !_cargandoVentas) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: const Key('dv_buscar_todas'),
                      onPressed: _ocupado ? null : () => _buscarFactura(q),
                      icon: const Icon(Icons.search_rounded, size: 17),
                      style: _bordeado(),
                      label: Text('Buscar «$q» en facturas y separados de todas las fechas',
                          style: cf(size: 13, w: FontWeight.w700, color: EP.verde)),
                    ),
                  ],
                ]),
              )
            : ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                itemCount: vis.length,
                itemExtent: 60,
                itemBuilder: (_, i) => _filaVenta(vis[i], i == _selVenta),
              ),
      ),
    ]);
  }

  String _conteo() {
    final seps = _ventas.where((v) => v.separado).length;
    final v = plural(_ventas.length - seps, 'venta', 'ventas');
    return seps == 0 ? v : '$v · ${plural(seps, 'separado pagado', 'separados pagados')}';
  }

  Widget _filaVenta(VentaResumenModel v, bool on) {
    final devuelta = _yaDevueltas.contains(v.clave);
    return Opacity(
      opacity: devuelta ? .5 : 1,
      child: Material(
        color: on && !devuelta ? EP.verdeFondo : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: Key(v.separado ? 'dv_sep_${v.id}' : 'dv_venta_${v.id}'),
          borderRadius: BorderRadius.circular(12),
          onTap: _ocupado ? null : () => _elegirVenta(v),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              SizedBox(width: 108, child: Text(v.numeroFactura, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: cf(size: 13.5, w: FontWeight.w800))),
              Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(v.clienteNombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 13.5, w: FontWeight.w700)),
                Row(children: [
                  if (v.separado) ...[
                    _etiqueta('Separado pagado', EP.ambarFondo, EP.ambar),
                    const SizedBox(width: 6),
                  ],
                  Flexible(child: Text(v.separado ? 'pagado ${cuandoLargo(v.createdAt, _hoy)}' : cuandoLargo(v.createdAt, _hoy),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11.5, color: EP.gris))),
                ]),
              ])),
              Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(pesosCO(v.total), style: cf(size: 14, w: FontWeight.w800)),
                if (devuelta)
                  _etiqueta('Ya se devolvió todo', EP.rojoFondo, EP.rojo)
                else if (on)
                  Text('Enter para abrir', style: cf(size: 10.5, color: EP.gris3)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  // ── ② Detalle ─────────────────────────────────────────────

  Widget _pantallaDetalle() {
    final d = _disp!;
    final v = _venta!;
    final credito = d.aCredito && d.saldoPendiente > 0;
    final sub = '${d.clienteNombre} · ${cuandoLargo(v.createdAt, _hoy)} · '
        '${credito ? 'a crédito, debe ${pesosCO(d.saldoPendiente)}' : d.separado ? 'separado pagado de ${pesosCO(v.total)}' : pesosCO(v.total)}';
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _encabezado(_tipo == TipoOp.cambio ? Icons.swap_horiz_rounded : Icons.assignment_return_rounded,
          'Devolución o cambio · ${v.numeroFactura}', sub,
          extra: TextButton(
            key: const Key('dv_otra_venta'),
            onPressed: _ocupado ? null : _otraVenta,
            child: Text('Otra venta', style: cf(size: 13, w: FontWeight.w700, color: EP.verde)),
          )),
      Flexible(
        child: LayoutBuilder(builder: (_, c) {
          if (c.maxWidth < 860) {
            return SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _izquierda(scroll: false),
              Container(color: EP.grisFondo, child: _derecha()),
            ]));
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(flex: 110, child: _izquierda(scroll: true)),
            const VerticalDivider(width: 1, color: EP.borde),
            Expanded(flex: 100, child: Container(color: EP.grisFondo, child: SingleChildScrollView(child: _derecha()))),
          ]);
        }),
      ),
      _pie(),
    ]);
  }

  Widget _izquierda({required bool scroll}) {
    final unidades = _trae.fold<double>(0, (s, x) => s + x.cantidad);
    final lista = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _rotulo('¿Qué trae el cliente?'),
      for (final x in _trae) _filaTrae(x),
      const SizedBox(height: 10),
      _aviso('Lo que está bien vuelve a venderse. Lo dañado queda en averías para revisarlo.', verde: true,
          key: 'dv_nota_estado'),
    ]);
    final total = Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: EP.tinta, width: 2))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text(unidades <= 0 ? 'Marca qué trae' : 'Trae ${plural(unidades.round(), 'unidad', 'unidades')}',
            style: cf(size: 13, w: FontWeight.w600, color: EP.gris))),
        Text(pesosCO(_cuentas.trae), key: const Key('dv_trae'), style: cf(size: 22, w: FontWeight.w800)),
      ]),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
      child: scroll
          ? Column(children: [Expanded(child: SingleChildScrollView(child: lista)), total])
          : Column(children: [lista, total]),
    );
  }

  Widget _filaTrae(LineaTrae x) {
    final p = x.producto;
    final id = p.productoId;
    final activo = x.cantidad > 0;
    return Container(
      key: Key('dv_trae_$id'),
      padding: const EdgeInsets.fromLTRB(4, 10, 0, 10),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: EP.linea))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Opacity(
            opacity: activo ? 1 : .6,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.productoNombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: cf(size: 13.5, w: FontWeight.w700)),
              Text('${pesosCO(p.precioUnitario)} c/u · puede devolver ${cantidadTexto(p.disponible)}',
                  style: cf(size: 11.5, color: EP.gris)),
            ]),
          )),
          _botonCant(Icons.remove_rounded, 'dv_menos_$id', x.cantidad > 0 ? () => setState(() {
            x.cantidad--;
            _prepararRecibido();
          }) : null),
          SizedBox(width: 34, child: Text(cantidadTexto(x.cantidad), key: Key('dv_cant_$id'), textAlign: TextAlign.center,
              style: cf(size: 14, w: FontWeight.w800))),
          _botonCant(Icons.add_rounded, 'dv_mas_$id', x.cantidad + 1 <= p.disponible ? () => setState(() {
            x.cantidad++;
            _prepararRecibido();
          }) : null),
          const SizedBox(width: 12),
          Opacity(opacity: activo ? 1 : .45, child: _bienDanado(x)),
        ]),
        if (activo && x.danado)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              key: Key('dv_nota_$id'),
              controller: _notas[id],
              style: cf(size: 13),
              decoration: _deco('¿Qué tiene? (opcional)', icono: Icons.edit_note_rounded),
            ),
          ),
      ]),
    );
  }

  Widget _bienDanado(LineaTrae x) {
    final id = x.producto.productoId;
    Widget lado(String t, bool on, Color fondo, Color tinta, IconData i, VoidCallback f, String key) => InkWell(
          key: Key(key),
          onTap: f,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: on ? fondo : EP.blanco,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (on) ...[Icon(i, size: 14, color: tinta), const SizedBox(width: 4)],
              Text(t, style: cf(size: 12, w: FontWeight.w700, color: on ? tinta : EP.gris)),
            ]),
          ),
        );
    return Container(
      decoration: BoxDecoration(border: Border.all(color: EP.borde, width: 1.5), borderRadius: BorderRadius.circular(9)),
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        lado('Bien', !x.danado, EP.verdeFondo, EP.verde, Icons.check_rounded,
            () => setState(() => x.danado = false), 'dv_bien_$id'),
        Container(width: 1.5, height: 28, color: EP.borde),
        lado('Dañado', x.danado, EP.rojoFondo, EP.rojo, Icons.close_rounded,
            () => setState(() => x.danado = true), 'dv_danado_$id'),
      ]),
    );
  }

  Widget _derecha() {
    final c = _cuentas;
    final r = _reparto;
    final credito = _disp!.aCredito && _disp!.saldoPendiente > 0;
    final hayTrae = c.trae > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _rotulo('¿Qué quiere el cliente?'),
        Row(children: [
          Expanded(child: _opcionTipo(TipoOp.devolucion, Icons.assignment_return_rounded, 'Devolución',
              'Se le devuelve lo que pagó', habilitado: _reglas.plataPermitida || _reglas.favorEnBono)),
          const SizedBox(width: 8),
          Expanded(child: _opcionTipo(TipoOp.cambio, Icons.swap_horiz_rounded, 'Cambio', 'Se lleva otro producto')),
        ]),
        if (!_reglas.plataPermitida && !_reglas.favorEnBono) ...[
          const SizedBox(height: 6),
          Text('En esta tienda no se devuelve plata ni se deja saldo a favor: solo cambios.',
              style: cf(size: 12, color: EP.ambar)),
        ],
        if (_tipo == TipoOp.cambio) ...[
          const SizedBox(height: 18),
          ..._seccionLleva(),
        ],
        if (hayTrae && (_tipo == TipoOp.devolucion || _lleva.isNotEmpty)) ...[
          if (_tipo == TipoOp.cambio) ...[const SizedBox(height: 14), _balance(c)],
          if (credito && r.aDeuda > 0) ...[
            const SizedBox(height: 12),
            _aviso('Era a crédito: ${pesosCO(r.aDeuda)} se abonan a lo que debe. Si cancelas, la deuda vuelve.',
                key: 'dv_aviso_deuda', morado: true),
          ],
          if (r.bonoObligado > 0) ...[
            const SizedBox(height: 8),
            _aviso('${pesosCO(r.bonoObligado)} se pagaron con bono: vuelven como saldo a favor.', verde: true,
                key: 'dv_aviso_bono'),
          ],
          if (r.libre > 0) ...[
            const SizedBox(height: 18),
            ..._seccionDestino(r),
          ],
          if (_montoPlata > 0) ...[
            const SizedBox(height: 18),
            ..._seccionPlata(),
          ],
          if (_sacaPlata && _reglas.pideAutorizacion) ...[
            const SizedBox(height: 16),
            _seccionAutorizacion(),
          ],
          const SizedBox(height: 16),
          _resumen(),
        ],
        if (_errorServidor != null) ...[
          const SizedBox(height: 12),
          _aviso(_errorServidor!, rojo: true, key: 'dv_error'),
        ],
      ]),
    );
  }

  Widget _opcionTipo(TipoOp t, IconData i, String titulo, String sub, {bool habilitado = true}) {
    final on = _tipo == t;
    return Opacity(
      opacity: habilitado ? 1 : .45,
      child: InkWell(
        key: Key('dv_tipo_${t.name}'),
        borderRadius: BorderRadius.circular(12),
        onTap: !habilitado || _ocupado ? null : () => setState(() {
          _tipo = t;
          _destino = null;
          _recibido.clear();
          _prepararRecibido();
        }),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          decoration: BoxDecoration(
            color: on ? EP.verdeFondo : EP.blanco,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? EP.verde : EP.borde, width: on ? 1.8 : 1.5),
          ),
          child: Row(children: [
            Icon(i, size: 20, color: on ? EP.verde : EP.gris),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: cf(size: 14, w: FontWeight.w800, color: on ? EP.verde : EP.tinta)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11.5, color: EP.gris)),
            ])),
          ]),
        ),
      ),
    );
  }

  List<Widget> _seccionLleva() => [
        _rotulo('Lo que se lleva'),
        TextField(
          key: const Key('dv_buscar_prod'),
          controller: _buscaProd,
          onChanged: _buscarProd,
          onSubmitted: (_) {
            if (_resProd.isNotEmpty) _agregarLleva(_resProd.first);
          },
          style: cf(size: 14, w: FontWeight.w600),
          decoration: _deco('Buscar o escanear…', icono: Icons.search_rounded,
              sufijo: _buscandoProd
                  ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 14, height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: EP.verde)))
                  : null),
        ),
        if (_buscaProd.text.trim().isNotEmpty && !_buscandoProd)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(12),
                border: Border.all(color: EP.borde),
                boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4))]),
            child: _resProd.isEmpty
                ? Padding(padding: const EdgeInsets.all(12),
                    child: Text('Sin resultados para «${_buscaProd.text.trim()}».', style: cf(size: 13, color: EP.gris)))
                : Column(children: [for (final p in _resProd) _resultadoProd(p)]),
          ),
        if (_avisoProd != null) ...[
          const SizedBox(height: 8),
          _aviso(_avisoProd!, key: 'dv_aviso_prod'),
        ],
        for (final x in _lleva) _filaLleva(x),
        if (_lleva.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Busca o escanea lo que se va a llevar.', style: cf(size: 12.5, color: EP.gris)),
          ),
      ];

  Widget _resultadoProd(Producto p) {
    final sin = p.stockActual <= 0;
    return InkWell(
      key: Key('dv_res_${p.id}'),
      onTap: sin ? null : () => _agregarLleva(p),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: cf(size: 13, w: FontWeight.w700, color: sin ? EP.gris3 : EP.tinta)),
            Text(sin ? 'Sin stock' : 'quedan ${cantidadTexto(p.stockActual)}',
                style: cf(size: 11.5, color: sin ? EP.rojo : EP.gris)),
          ])),
          Text(pesosCO(p.precio), style: cf(size: 13, w: FontWeight.w800, color: sin ? EP.gris3 : EP.tinta)),
        ]),
      ),
    );
  }

  Widget _filaLleva(LineaLleva x) {
    final p = x.producto;
    return Container(
      key: Key('dv_lleva_${p.id}'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(10), border: Border.all(color: EP.borde)),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 13, w: FontWeight.w700)),
          Text('${pesosCO(p.precio)} · quedan ${cantidadTexto(p.stockActual)}', style: cf(size: 11.5, color: EP.gris)),
        ])),
        _botonCant(Icons.remove_rounded, 'dv_lleva_menos_${p.id}', () => setState(() {
          if (x.cantidad <= 1) {
            _lleva.remove(x);
          } else {
            x.cantidad--;
          }
          _recibido.clear();
          _prepararRecibido();
        })),
        SizedBox(width: 30, child: Text(cantidadTexto(x.cantidad), textAlign: TextAlign.center,
            style: cf(size: 13.5, w: FontWeight.w800))),
        _botonCant(Icons.add_rounded, 'dv_lleva_mas_${p.id}', x.cantidad + 1 <= p.stockActual ? () => setState(() {
          x.cantidad++;
          _recibido.clear();
          _prepararRecibido();
        }) : null),
        SizedBox(width: 86, child: Text(pesosCO(x.subtotal), textAlign: TextAlign.right, style: cf(size: 13.5, w: FontWeight.w800))),
        const SizedBox(width: 6),
      ]),
    );
  }

  Widget _balance(CuentasOp c) {
    final dif = c.diferencia;
    final (rot, val, color) = dif > 0
        ? ('Paga', dif, EP.verde)
        : dif < 0 ? ('Le sobra', -dif, EP.ambar) : ('Queda igual', 0.0, EP.tinta);
    Widget celda(String t, double v, {Color color = EP.tinta, String? key}) => Expanded(
          child: Column(children: [
            Text(t, style: cf(size: 11.5, w: FontWeight.w600, color: EP.gris)),
            Text(pesosCO(v), key: key == null ? null : Key(key), style: cf(size: 17, w: FontWeight.w800, color: color)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(12), border: Border.all(color: EP.borde)),
      child: Row(children: [
        celda('Trae', c.trae),
        Text('−', style: cf(size: 16, color: EP.gris3)),
        celda('Se lleva', c.lleva),
        Text('=', style: cf(size: 16, color: EP.gris3)),
        celda(rot, val, color: color, key: 'dv_diferencia'),
      ]),
    );
  }

  List<Widget> _seccionDestino(Reparto r) {
    if (_tipo == TipoOp.cambio && _reglas.exigeIgualOMas) {
      return [
        _aviso('En esta tienda el cambio tiene que ser por ${pesosCO(_cuentas.trae)} o más. '
            'Agrega otro producto: faltan ${pesosCO(r.libre)}.', key: 'dv_aviso_igual'),
      ];
    }
    final permitidos = _destinosPermitidos;
    if (permitidos.isEmpty) return const [];
    return [
      _rotulo(_tipo == TipoOp.cambio
          ? 'Le sobran ${pesosCO(r.libre)}: ¿qué hacemos?'
          : '¿Qué hacemos con los ${pesosCO(r.libre)}?'),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (permitidos.contains(Destino.plata))
          Expanded(child: _opcionDestino(Destino.plata, 'Devolver la plata',
              'Sale de la caja o de una cuenta', sello: _reglas.pideAutorizacion ? 'PIDE AUTORIZACIÓN' : null)),
        if (permitidos.length == 2) const SizedBox(width: 8),
        if (permitidos.contains(Destino.bono))
          Expanded(child: _opcionDestino(Destino.bono, 'Bono a su nombre',
              'Lo usa en otra compra · vence en ${_reglas.diasSaldoFavor} días')),
      ]),
      if (_tipo == TipoOp.cambio) ...[
        const SizedBox(height: 6),
        Text('O agrega otro producto para completar.', style: cf(size: 12, color: EP.gris)),
      ],
    ];
  }

  Widget _opcionDestino(Destino d, String titulo, String sub, {String? sello}) {
    final on = _destinoEf == d;
    return InkWell(
      key: Key('dv_destino_${d.name}'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _destino = d),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: on ? EP.verdeFondo : EP.blanco,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? EP.verde : EP.borde, width: on ? 1.8 : 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: cf(size: 13.5, w: FontWeight.w800, color: on ? EP.verde : EP.tinta)),
          const SizedBox(height: 2),
          Text(sub, style: cf(size: 11.5, color: EP.gris)),
          if (sello != null) ...[
            const SizedBox(height: 5),
            _etiqueta(sello, EP.ambarFondo, EP.ambar),
          ],
        ]),
      ),
    );
  }

  List<Widget> _seccionPlata() {
    final monto = _montoPlata;
    final cuentas = _cuentasDe(_metodo);
    final vueltas = _recibidoValor - monto;
    return [
      _rotulo(_cobra ? '¿Cómo paga los ${pesosCO(monto)}?' : '¿Cómo se le entregan los ${pesosCO(monto)}?'),
      Row(children: [
        for (final (m, t, i) in const [
          ('efectivo', 'Efectivo', Icons.payments_rounded),
          ('transferencia', 'Transferencia', Icons.swap_horiz_rounded),
          ('tarjeta', 'Tarjeta', Icons.credit_card_rounded),
        ]) ...[
          if (m != 'efectivo') const SizedBox(width: 8),
          Expanded(child: _metodoBtn(m, t, i)),
        ],
      ]),
      if (widget.cajaAbierta == false) ...[
        const SizedBox(height: 6),
        Text('No hay caja abierta: el efectivo no se puede usar.', style: cf(size: 11.5, color: EP.ambar)),
      ],
      if (cuentas.length > 1) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('¿A qué cuenta?', style: cf(size: 12, w: FontWeight.w600, color: EP.gris)),
          for (final c in cuentas)
            _chip(c.nombre, _cuentaId == c.id, key: 'dv_cuenta_${c.id}', () => setState(() => _cuentaId = c.id)),
        ]),
      ],
      if (_cobra && _metodo == 'efectivo') ...[
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Entregó', style: cf(size: 12, color: EP.gris)),
            const SizedBox(height: 4),
            TextField(
              key: const Key('dv_recibido'),
              controller: _recibido,
              keyboardType: TextInputType.number,
              inputFormatters: [MilesFormatterSep()],
              onChanged: (_) => setState(() {}),
              style: cf(size: 18, w: FontWeight.w800),
              decoration: _deco('0', prefijo: '\$ '),
            ),
          ])),
          const SizedBox(width: 10),
          Expanded(child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(color: vueltas >= 0 ? EP.verdeFondo : EP.rojoFondo, borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(vueltas >= 0 ? 'Vueltas' : 'Falta', style: cf(size: 12, color: vueltas >= 0 ? EP.verde : EP.rojo)),
              Text(pesosCO(vueltas.abs()), key: const Key('dv_vueltas'),
                  style: cf(size: 20, w: FontWeight.w800, color: vueltas >= 0 ? EP.verde : EP.rojo)),
            ]),
          )),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          _chip('Exacto', _recibidoValor == monto, key: 'dv_exacto', () => setState(() => _recibido.text = milesSep(monto))),
          for (final b in billetesSugeridos(monto))
            _chip(pesosCO(b), _recibidoValor == b, key: 'dv_billete_${b.round()}',
                () => setState(() => _recibido.text = milesSep(b))),
        ]),
      ],
    ];
  }

  Widget _metodoBtn(String m, String t, IconData i) {
    final on = _metodo == m;
    final bloqueado = m == 'efectivo' && widget.cajaAbierta == false;
    return InkWell(
      key: Key('dv_metodo_$m'),
      borderRadius: BorderRadius.circular(10),
      onTap: bloqueado ? null : () => setState(() {
        _metodo = m;
        _cuentaId = _cuentaUnica(m);
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: on && !bloqueado ? EP.verdeFondo : EP.blanco,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: on && !bloqueado ? EP.verde : EP.borde, width: 1.5),
        ),
        child: Column(children: [
          Icon(i, size: 18, color: bloqueado ? EP.borde : on ? EP.verde : EP.gris),
          const SizedBox(height: 3),
          Text(t, style: cf(size: 12, w: FontWeight.w700, color: bloqueado ? EP.gris3 : on ? EP.verde : EP.gris)),
        ]),
      ),
    );
  }

  Widget _seccionAutorizacion() {
    final motivo = _motivo.text.trim();
    return Container(
      key: const Key('dv_autorizacion'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(color: EP.ambarSuave, borderRadius: BorderRadius.circular(12),
          border: Border.all(color: EP.ambarBorde, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('AUTORIZACIÓN', style: cf(size: 10.5, w: FontWeight.w800, color: EP.ambar, ls: .6)),
        const SizedBox(height: 4),
        Text('Esta tienda pide autorización para devolver plata.', style: cf(size: 12.5, color: EP.gris)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in motivosPlata)
            _chip(m, motivo == m, key: 'dv_motivo_${motivosPlata.indexOf(m)}', () => setState(() => _motivo.text = m)),
        ]),
        const SizedBox(height: 8),
        TextField(
          key: const Key('dv_motivo'),
          controller: _motivo,
          maxLength: 200,
          onChanged: (_) => setState(() {}),
          style: cf(size: 13),
          decoration: _deco('¿Por qué se devuelve la plata?').copyWith(counterText: ''),
        ),
        if (!_reglas.pideClave)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Tú puedes autorizarla: queda a tu nombre.', style: cf(size: 12, color: EP.gris)),
          )
        else ...[
          const SizedBox(height: 10),
          Text('¿Quién autoriza?', style: cf(size: 12, w: FontWeight.w700, color: EP.gris)),
          const SizedBox(height: 6),
          if (_reglas.autorizadores.isEmpty)
            Text('No hay supervisor ni admin para esta tienda. Pídele al admin que asigne uno.',
                style: cf(size: 12, color: EP.rojo))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in _reglas.autorizadores)
                _chip('${a.nombre} · ${a.rolTexto}', _autorizaId == a.id, key: 'dv_autoriza_${a.id}',
                    () => setState(() => _autorizaId = a.id), icono: Icons.person_outline_rounded),
            ]),
          const SizedBox(height: 8),
          TextField(
            key: const Key('dv_clave'),
            controller: _clave,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _registrar(),
            style: cf(size: 13),
            decoration: _deco('Contraseña de quien autoriza', icono: Icons.lock_outline_rounded),
          ),
        ],
      ]),
    );
  }

  Widget _resumen() {
    final c = _cuentas;
    final r = _reparto;
    final cambio = _tipo == TipoOp.cambio;
    final filas = <Widget>[
      _kv('Trae', pesosCO(c.trae)),
      if (cambio) _kv('Se lleva', pesosCO(c.lleva)),
      if (r.aDeuda > 0) _kv('Abona a su deuda', '− ${pesosCO(r.aDeuda)}', color: EP.morado),
      if (r.aBono > 0) _kv('Bono a su nombre', pesosCO(r.aBono), color: EP.verde),
    ];
    final metodo = nombreMetodo(_metodo).toLowerCase();
    final (titulo, valor, color) = _cobra
        ? ('Te paga en $metodo', c.diferencia, EP.verde)
        : r.plata > 0
            ? ('Se le entrega en $metodo', r.plata, EP.rojo)
            : r.aBono > 0
                ? ('No sale plata: queda en el bono', 0.0, EP.tinta)
                : r.aDeuda > 0
                    ? ('No se le entrega plata', 0.0, EP.tinta)
                    : ('Sin plata que mover', 0.0, EP.tinta);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(12), border: Border.all(color: EP.borde)),
      child: Column(children: [
        ...filas,
        const Divider(height: 14, color: EP.borde),
        Row(children: [
          Expanded(child: Text(titulo, key: const Key('dv_resumen_titulo'), style: cf(size: 13, w: FontWeight.w700))),
          Text(pesosCO(valor), key: const Key('dv_resumen_valor'), style: cf(size: 17, w: FontWeight.w800, color: color)),
        ]),
      ]),
    );
  }

  Widget _pie() {
    final problema = _problema;
    final listo = problema == null && !_ocupado;
    final cambio = _tipo == TipoOp.cambio;
    final texto = problema ??
        (cambio
            ? (_cobra ? 'Hacer el cambio · cobra ${pesosCO(_cuentas.diferencia)}' : 'Hacer el cambio')
            : (_reparto.plata > 0 ? 'Registrar devolución · entrega ${pesosCO(_reparto.plata)}' : 'Registrar devolución'));
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 10),
      decoration: const BoxDecoration(color: EP.grisFondo, border: Border(top: BorderSide(color: EP.borde))),
      child: Row(children: [
        if (MediaQuery.sizeOf(context).width >= 900) ...[
          Text('Comprobante', style: cf(size: 12.5, w: FontWeight.w700, color: EP.gris)),
          const SizedBox(width: 8),
        ],
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(10),
              border: Border.all(color: EP.borde, width: 1.5)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final (v, t) in const [(false, 'No imprimir'), (true, 'Imprimir')])
              InkWell(
                key: Key('dv_imprimir_$v'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _imprimir = v),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(color: _imprimir == v ? EP.verde : Colors.transparent,
                      borderRadius: BorderRadius.circular(8)),
                  child: Text(t, style: cf(size: 12.5, w: FontWeight.w700, color: _imprimir == v ? Colors.white : EP.gris)),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: _ocupado ? null : () => Navigator.of(context).pop(false),
                child: Text('Cancelar', style: cf(size: 13.5, w: FontWeight.w600, color: EP.gris))),
            const SizedBox(width: 6),
            Flexible(
              child: FilledButton.icon(
                key: const Key('dv_registrar'),
                onPressed: listo ? _registrar : null,
                style: FilledButton.styleFrom(
                  backgroundColor: EP.verde,
                  disabledBackgroundColor: EP.borde,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: _ocupado
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Icon(problema == null ? Icons.check_rounded : Icons.info_outline_rounded, size: 18,
                        color: listo ? Colors.white : EP.gris),
                label: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: cf(size: 13.5, w: FontWeight.w700, color: listo ? Colors.white : EP.gris)),
              ),
            ),
        ])),
      ]),
    );
  }

  // ── Piezas ────────────────────────────────────────────────

  Widget _rotulo(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w800, color: EP.verde, ls: .6)),
      );

  Widget _chip(String t, bool on, VoidCallback onTap, {required String key, IconData? icono}) => InkWell(
        key: Key(key),
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: on ? EP.verde : EP.blanco,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? EP.verde : EP.borde, width: 1.5),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icono != null) ...[Icon(icono, size: 14, color: on ? Colors.white : EP.gris), const SizedBox(width: 5)],
            Text(t, style: cf(size: 12.5, w: FontWeight.w700, color: on ? Colors.white : EP.gris)),
          ]),
        ),
      );

  Widget _etiqueta(String t, Color fondo, Color tinta) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: cf(size: 10.5, w: FontWeight.w800, color: tinta)),
      );

  Widget _botonCant(IconData i, String key, VoidCallback? f) => SizedBox(
        width: 28, height: 28,
        child: OutlinedButton(
          key: Key(key),
          onPressed: f,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            foregroundColor: EP.verde,
            side: BorderSide(color: f == null ? EP.linea : EP.borde, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: Icon(i, size: 16, color: f == null ? EP.borde : EP.verde),
        ),
      );

  Widget _kv(String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k, style: cf(size: 13, color: EP.gris))),
          Text(v, style: cf(size: 13.5, w: FontWeight.w800, color: color ?? EP.tinta)),
        ]),
      );

  Widget _aviso(String t, {required String key, bool rojo = false, bool verde = false, bool morado = false}) {
    final (fondo, tinta) = rojo
        ? (EP.rojoFondo, EP.rojo)
        : verde
            ? (EP.verdeFondo, EP.verde)
            : morado ? (EP.moradoFondo, EP.morado) : (EP.ambarFondo, EP.ambar);
    return Container(
      key: Key(key),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10)),
      child: Text(t, style: cf(size: 12.5, color: tinta, h: 1.4)),
    );
  }

  InputDecoration _deco(String hint, {IconData? icono, Widget? sufijo, String? prefijo}) => InputDecoration(
        hintText: hint,
        hintStyle: cf(size: 13.5, color: EP.gris3),
        isDense: true,
        filled: true,
        fillColor: EP.blanco,
        prefixText: prefijo,
        prefixStyle: cf(size: 16, w: FontWeight.w800, color: EP.gris),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        prefixIcon: icono == null ? null : Icon(icono, size: 18, color: EP.verde),
        suffixIcon: sufijo,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: EP.borde, width: 1.5)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: EP.borde, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: EP.verde, width: 2)),
      );

  ButtonStyle _bordeado() => OutlinedButton.styleFrom(
        foregroundColor: EP.verde,
        side: const BorderSide(color: EP.verdeBorde, width: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      );
}
