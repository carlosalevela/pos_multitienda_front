// lib/screens/devoluciones/movil/nueva_devolucion_movil.dart
//
// Nueva devolución o cambio en el celular, en 4 pasos:
//   ① la venta (escanear el ticket o buscarla)
//   ② qué trae el cliente y si viene bien o dañado
//   ③ devolución de plata o cambio por otro producto
//   ④ la plata (método, cuenta, recibido y vueltas)
// No habla con el servidor: usa los servicios que le pasan (así se prueba).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/cuenta_bancaria.dart';
import '../../../models/producto.dart';
import '../../../models/venta_model.dart';
import '../../../services/devoluciones_service.dart' show Autorizacion, ReglasDevolucion;
import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import '../../compras/movil/orden_movil.dart' show botonVerde;
import 'devolucion_detalle_movil.dart' show filaKV, tarjetaDev;
import 'devoluciones_reglas.dart';
import '../../separados/calendario_sep.dart' show ModoCal, elegirFechaSep;

/// Lo que se manda a registrar.
class PedidoDev {
  final TipoOp tipo;
  final int ventaId;
  final List<Map<String, dynamic>> detalles;
  final List<Map<String, dynamic>> reemplazos;
  /// Método de la plata que se mueve (null si no se mueve nada).
  final String? metodo;
  final int? cuentaId;
  final double? montoRecibido;
  final String motivoCambio;
  final String observaciones;
  final bool imprimir;
  /// Cambio en el que lo nuevo vale menos: 'bono' o 'plata'.
  final String? destinoDiferencia;
  /// Motivo y quién autoriza (tiendas que piden autorización para devolver plata).
  final Autorizacion? autorizacion;
  /// [ventaId] es un separado pagado (va a /devoluciones/separado/).
  final bool separado;
  /// [ventaId] es un cambio DEV-… (va a /devoluciones/desde-cambio/).
  final bool cambio;

  const PedidoDev({
    required this.tipo,
    required this.ventaId,
    required this.detalles,
    this.reemplazos = const [],
    this.metodo,
    this.cuentaId,
    this.montoRecibido,
    this.motivoCambio = 'gusto',
    this.observaciones = '',
    this.imprimir = true,
    this.destinoDiferencia,
    this.autorizacion,
    this.separado = false,
    this.cambio = false,
  });
}

class ServiciosNuevaDev {
  final Future<List<VentaResumenModel>> Function(DateTime dia) ventasDelDia;
  final Future<List<VentaResumenModel>> Function(String numero) buscarFactura;
  /// Productos que todavía se pueden devolver. Devuelve (venta, error).
  final Future<(VentaDisponibleModel?, String?)> Function(VentaResumenModel v) disponible;
  final Future<List<Producto>> Function(String q) buscarProductos;
  /// Lo escaneado: solo el código exacto (si falta, usa [buscarProductos]).
  final Future<List<Producto>> Function(String codigo)? porCodigo;
  final Future<String?> Function(BuildContext context) escanear;
  /// null si quedó registrada; si no, el error para mostrar.
  final Future<String?> Function(PedidoDev p) registrar;

  const ServiciosNuevaDev({
    required this.ventasDelDia,
    required this.buscarFactura,
    required this.disponible,
    required this.buscarProductos,
    this.porCodigo,
    required this.escanear,
    required this.registrar,
  });
}

class NuevaDevolucionMovil extends StatefulWidget {
  final ServiciosNuevaDev servicios;
  final List<CuentaBancaria> cuentas;
  /// false: no hay caja abierta (solo transferencia o tarjeta). null: no se sabe.
  final bool? cajaAbierta;
  /// Número de factura leído antes de abrir (lector de barras).
  final String? facturaInicial;
  final DateTime? hoy;
  /// Lo que permite la tienda (devolver plata, saldo a favor, autorización).
  final ReglasDevolucion reglas;

  const NuevaDevolucionMovil({
    super.key,
    required this.servicios,
    this.cuentas = const [],
    this.cajaAbierta,
    this.facturaInicial,
    this.hoy,
    this.reglas = const ReglasDevolucion(),
  });

  @override
  State<NuevaDevolucionMovil> createState() => _NuevaDevolucionMovilState();
}

class _NuevaDevolucionMovilState extends State<NuevaDevolucionMovil> {
  int _paso = 1;
  bool _ocupado = false;

  // ① venta
  final _buscaVenta = TextEditingController();
  late DateTime _dia = _hoy;
  List<VentaResumenModel> _ventas = [];
  bool _cargandoVentas = false;
  VentaResumenModel? _venta;
  VentaDisponibleModel? _disp;

  // ② qué trae
  final List<LineaTrae> _trae = [];
  final Map<int, TextEditingController> _notas = {};

  // ③ tipo
  TipoOp? _tipo;
  /// Qué se hace con lo que se le debe al cliente (plata o bono).
  Destino? _destino;
  final List<LineaLleva> _lleva = [];

  // Autorización para devolver plata
  final _motivo = TextEditingController();
  final _clave = TextEditingController();
  int? _autorizaId;

  // ④ plata
  late String _metodo = widget.cajaAbierta == false ? 'transferencia' : 'efectivo';
  int? _cuentaId;
  final _recibido = TextEditingController();
  final _obs = TextEditingController();
  bool _imprimir = true;

  DateTime get _hoy => widget.hoy ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _cuentaId = _cuentaUnica(_metodo);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cargarVentas();
      final f = widget.facturaInicial;
      if (f != null && f.trim().isNotEmpty) _buscarFactura(f.trim());
    });
  }

  @override
  void dispose() {
    _buscaVenta.dispose();
    _recibido.dispose();
    _obs.dispose();
    _motivo.dispose();
    _clave.dispose();
    for (final c in _notas.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _aviso(String t, {bool error = true}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(t, style: cf(size: 13, color: Colors.white)),
        backgroundColor: error ? CM.rojo : CM.verde,
        behavior: SnackBarBehavior.floating,
      ));
  }

  // ── ① La venta ─────────────────────────────────────────────

  Future<void> _cargarVentas() async {
    setState(() => _cargandoVentas = true);
    final l = await widget.servicios.ventasDelDia(_dia);
    if (!mounted) return;
    setState(() {
      _ventas = l.where((v) => v.estado != 'anulada').toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _cargandoVentas = false;
    });
  }

  Future<void> _buscarFactura(String numero) async {
    setState(() => _ocupado = true);
    final l = await widget.servicios.buscarFactura(numero);
    if (!mounted) return;
    setState(() => _ocupado = false);
    final validas = l.where((v) => v.estado != 'anulada').toList();
    if (validas.isEmpty) {
      _aviso('No se encontró "$numero" en facturas ni en separados pagados.');
      return;
    }
    await _elegirVenta(validas.first);
  }

  Future<void> _escanearTicket() async {
    final c = await widget.servicios.escanear(context);
    if (c == null || c.trim().isEmpty || !mounted) return;
    await _buscarFactura(c.trim());
  }

  Future<void> _elegirVenta(VentaResumenModel v) async {
    setState(() => _ocupado = true);
    final (disp, error) = await widget.servicios.disponible(v);
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (disp == null) {
      _aviso(error ?? 'No se pudo cargar la venta.');
      return;
    }
    if (disp.todosDevueltos || disp.productos.isEmpty) {
      _aviso('Esa venta ya se devolvió completa.');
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
      _tipo = null;
      _destino = null;
      _lleva.clear();
      _recibido.clear();
      _paso = 2;
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
  }

  // ── ③ Productos que se lleva ───────────────────────────────

  void _agregarLleva(Producto p) {
    final i = _lleva.indexWhere((x) => x.producto.id == p.id);
    setState(() {
      if (i >= 0) {
        if (_lleva[i].cantidad < p.stockActual) {
          _lleva[i].cantidad++;
        } else {
          _aviso('De ${p.nombre} quedan ${cantidadTexto(p.stockActual)}.');
        }
      } else if (p.stockActual <= 0) {
        _aviso('${p.nombre} no tiene stock en esta tienda.');
      } else {
        _lleva.add(LineaLleva(p));
      }
    });
  }

  Future<void> _buscarLleva() async {
    final p = await showModalBottomSheet<Producto>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _HojaProductos(buscar: widget.servicios.buscarProductos),
    );
    if (p != null && mounted) _agregarLleva(p);
  }

  Future<void> _escanearLleva() async {
    final c = await widget.servicios.escanear(context);
    if (c == null || c.trim().isEmpty || !mounted) return;
    setState(() => _ocupado = true);
    final l = await (widget.servicios.porCodigo ?? widget.servicios.buscarProductos)(c.trim());
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (l.isEmpty) {
      _aviso('Ningún producto con el código "$c".');
    } else if (l.length == 1) {
      _agregarLleva(l.first);
    } else {
      final p = await showModalBottomSheet<Producto>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => _HojaProductos(buscar: widget.servicios.buscarProductos, inicial: c.trim(), resultados: l),
      );
      if (p != null && mounted) _agregarLleva(p);
    }
  }

  // ── ④ La plata ─────────────────────────────────────────────

  CuentasOp get _cuentas => cuentasOp(_tipo ?? TipoOp.devolucion, _disp!, _trae, _lleva);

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

  double get _recibidoValor => double.tryParse(_recibido.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;

  ReglasDevolucion get _reglas => widget.reglas;

  /// Cómo se reparte lo que se le debe al cliente (deuda, bono, plata).
  Reparto get _reparto => repartir(_tipo ?? TipoOp.devolucion, _disp!, _cuentas, _destino);

  /// El cliente paga (cambio por algo más caro).
  bool get _cobra => _tipo == TipoOp.cambio && _cuentas.diferencia > 0;

  /// Plata que entra o sale en el paso ④.
  double get _montoPlata => _cobra ? _cuentas.diferencia : _reparto.plata;

  /// Sale plata para el cliente: pide motivo si la tienda pide autorización.
  bool get _sacaPlata => !_cobra && _reparto.plata > 0;

  String? _problemaPlata() {
    final monto = _montoPlata;
    if (monto <= 0) return null;
    if (_metodo == 'efectivo' && widget.cajaAbierta == false) {
      return 'No hay caja abierta: elige transferencia o tarjeta.';
    }
    if (_metodo != 'efectivo' && _cuentaId == null && _cuentasDe(_metodo).isNotEmpty) {
      return '¿A qué cuenta? Elige una.';
    }
    if (_cobra && _metodo == 'efectivo' && _recibidoValor < monto) {
      return _recibidoValor <= 0 ? 'Escribe cuánto te entregó.' : 'Falta ${pesosCO(monto - _recibidoValor)}.';
    }
    if (_sacaPlata && _reglas.pideAutorizacion) {
      if (_motivo.text.trim().length < 3) return 'Escribe por qué se devuelve la plata.';
      if (_reglas.pideClave) {
        if (_autorizaId == null) return 'Elige quién autoriza.';
        if (_clave.text.isEmpty) return 'Falta la contraseña de quien autoriza.';
      }
    }
    return null;
  }

  Future<void> _registrar() async {
    final p = _problemaPlata();
    if (p != null) {
      _aviso(p);
      return;
    }
    final c = _cuentas;
    final r = _reparto;
    final cambio = _tipo == TipoOp.cambio;
    final mueve = _montoPlata > 0;
    final detalles = detallesPedido(_trae);
    final String? metodo;
    if (mueve) {
      metodo = _metodo;
    } else if (cambio) {
      metodo = null;
    } else {
      metodo = r.aBono > 0 ? 'saldo_favor' : 'nota_credito';
    }
    final pedido = PedidoDev(
      tipo: _tipo!,
      ventaId: _disp!.ventaId,
      separado: _disp!.separado,
      cambio: _disp!.cambio,
      detalles: detalles,
      reemplazos: [
        for (final x in _lleva.where((x) => x.cantidad > 0)) {'producto': x.producto.id, 'cantidad': x.cantidad},
      ],
      metodo: metodo,
      cuentaId: mueve && _metodo != 'efectivo' ? _cuentaId : null,
      montoRecibido: _cobra ? (_metodo == 'efectivo' ? _recibidoValor : c.diferencia) : null,
      motivoCambio: _trae.any((x) => x.cantidad > 0 && x.danado) ? 'averia' : 'gusto',
      observaciones: _obs.text.trim(),
      imprimir: _imprimir,
      destinoDiferencia: cambio && r.libre > 0 ? (_destino == Destino.bono ? 'bono' : 'plata') : null,
      autorizacion: _sacaPlata && _reglas.pideAutorizacion
          ? Autorizacion(
              motivo: _motivo.text.trim(),
              autorizaId: _reglas.pideClave ? _autorizaId : null,
              password: _reglas.pideClave ? _clave.text : '',
            )
          : null,
    );
    setState(() => _ocupado = true);
    final error = await widget.servicios.registrar(pedido);
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (error != null) _aviso(error);
  }

  // ── Navegación ─────────────────────────────────────────────

  String? _problemaTipo() {
    if (_tipo == null) return null;
    return problemaDestino(_tipo!, _reparto, _destino,
        plataPermitida: _tipo == TipoOp.cambio ? _reglas.diferenciaEnPlata : _reglas.plataPermitida,
        bonoPermitido: _reglas.favorEnBono,
        trae: _cuentas.trae);
  }

  void _siguiente() {
    final p = problemaPasoDev(_paso, venta: _disp, trae: _trae, tipo: _tipo, lleva: _lleva) ??
        (_paso == 3 ? _problemaTipo() : null);
    if (p != null) {
      _aviso(p);
      return;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _paso++;
      if (_paso == 4) {
        _recibido.clear();
        if (_cobra) {
          _recibido.text = _miles(_cuentas.diferencia);
        }
      }
    });
  }

  void _atras() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (_paso <= 1) {
      Navigator.of(context).maybePop();
    } else {
      setState(() => _paso--);
    }
  }

  // ── Vista ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final titulo = _paso == 1 || _venta == null
        ? 'Nueva devolución o cambio'
        : '${_venta!.numeroFactura} · ${_disp?.clienteNombre ?? _venta!.clienteNombre}';
    final sub = _paso == 1 || _venta == null
        ? null
        : _disp!.aCredito && _disp!.saldoPendiente > 0
            ? 'Venta a crédito · debe ${pesosCO(_disp!.saldoPendiente)}'
            : 'Comprada ${cuandoLargo(_venta!.createdAt, _hoy).replaceFirst('Hoy', 'hoy').replaceFirst('Ayer', 'ayer')} · ${pesosCO(_venta!.total)}';
    return PopScope(
      canPop: _paso == 1,
      onPopInvokedWithResult: (hizoPop, _) {
        if (!hizoPop) _atras();
      },
      child: Scaffold(
        backgroundColor: CM.fondo,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          foregroundColor: CM.verdeOs,
          elevation: 0,
          titleSpacing: 0,
          leading: IconButton(
            tooltip: _paso == 1 ? 'Cerrar' : 'Volver',
            icon: Icon(_paso == 1 ? Icons.close_rounded : Icons.arrow_back_rounded),
            onPressed: _atras,
          ),
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: cf(size: 16, w: FontWeight.w800, color: CM.oscuro)),
            if (sub != null)
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11.5, color: CM.gris2)),
          ]),
          bottom: PreferredSize(preferredSize: const Size.fromHeight(38), child: _pasos()),
        ),
        body: Stack(children: [
          switch (_paso) {
            1 => _pasoVenta(),
            2 => _pasoTrae(),
            3 => _pasoTipo(),
            _ => _pasoPlata(),
          },
          if (_ocupado)
            const Positioned(left: 0, right: 0, top: 0,
                child: LinearProgressIndicator(minHeight: 2.5, color: CM.verde, backgroundColor: Colors.transparent)),
        ]),
        bottomNavigationBar: _barra(),
      ),
    );
  }

  Widget _pasos() {
    const nombres = ['Venta', 'Qué trae', 'Tipo', 'Plata'];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      // En pantallas angostas solo el paso actual lleva nombre.
      child: LayoutBuilder(builder: (_, c) => Row(children: [
        for (var i = 1; i <= 4; i++) ...[
          _paso1(i, c.maxWidth < 330 && i != _paso ? '' : nombres[i - 1]),
          if (i < 4) Expanded(child: Container(height: 1.5, color: CM.borde, margin: const EdgeInsets.symmetric(horizontal: 5))),
        ],
      ])),
    );
  }

  Widget _paso1(int i, String t) {
    final on = i == _paso, ok = i < _paso;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 20, height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? CM.verde : ok ? const Color(0xFFD1FAE5) : Colors.white,
          border: Border.all(color: on ? CM.verde : ok ? CM.borde2 : const Color(0xFFCBD5E1), width: 1.5),
        ),
        child: ok
            ? const Icon(Icons.check_rounded, size: 12, color: CM.verdeOs)
            : Text('$i', style: cf(size: 10.5, w: FontWeight.w700, color: on ? Colors.white : CM.gris2)),
      ),
      if (t.isNotEmpty) ...[
        const SizedBox(width: 5),
        Text(t, style: cf(size: 10.5, w: FontWeight.w700, color: on ? CM.verdeOs : CM.gris2)),
      ],
    ]);
  }

  Widget? _barra() {
    if (_paso == 1) return null;
    final hijos = <Widget>[];
    if (_paso == 2) {
      final n = _trae.where((x) => x.cantidad > 0).fold<double>(0, (s, x) => s + x.cantidad);
      final total = _trae.fold<double>(0, (s, x) => s + x.subtotal);
      hijos.add(Row(children: [
        Expanded(child: Text(n == 0 ? 'Nada marcado' : '${cantidadTexto(n)} producto${n == 1 ? '' : 's'}',
            style: cf(size: 13, color: CM.gris))),
        Text(pesosCO(total), style: cf(size: 15, w: FontWeight.w800)),
      ]));
      hijos.add(const SizedBox(height: 8));
      hijos.add(FilledButton(onPressed: _siguiente, style: botonVerde(), child: Text('Siguiente', style: _txtBoton)));
    } else if (_paso == 3) {
      final falta = _tipo == null ? null : _problemaTipo();
      final bloqueado = falta != null && _reparto.libre > 0 &&
          !(_tipo == TipoOp.cambio ? _reglas.diferenciaEnPlata : _reglas.plataPermitida) &&
          !_reglas.favorEnBono;
      hijos.add(FilledButton(
          onPressed: bloqueado ? null : _siguiente,
          style: botonVerde(),
          child: Text(bloqueado && _tipo == TipoOp.cambio
              ? 'Faltan ${pesosCO(_reparto.libre)} para el cambio'
              : 'Siguiente: la plata', style: bloqueado ? _txtBoton.copyWith(color: CM.verdeOs) : _txtBoton)));
    } else {
      final cambio = _tipo == TipoOp.cambio;
      final r = _reparto;
      final soloBono = !_cobra && r.aBono > 0 && r.plata <= 0;
      final base = soloBono
          ? (cambio ? 'Hacer el cambio y crear bono' : 'Registrar y crear bono')
          : (cambio ? 'Registrar cambio' : 'Registrar devolución');
      final t = '$base${_imprimir ? ' e imprimir' : ''}';
      hijos.add(FilledButton.icon(
        onPressed: _ocupado ? null : _registrar,
        style: botonVerde(),
        icon: _ocupado
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.check_rounded, size: 18),
        label: Text(t, style: _txtBoton),
      ));
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: CM.borde))),
      child: SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos)),
    );
  }

  TextStyle get _txtBoton => cf(size: 14.5, w: FontWeight.w700, color: Colors.white);

  // ── ① ──

  Widget _pasoVenta() {
    final q = _buscaVenta.text.trim().toLowerCase();
    final lista = q.isEmpty
        ? _ventas
        : _ventas.where((v) => '${v.numeroFactura} ${v.clienteNombre}'.toLowerCase().contains(q)).toList();
    final esHoy = mismoDia(_dia, _hoy);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        SizedBox(
          height: 64,
          child: FilledButton.icon(
            onPressed: _ocupado ? null : _escanearTicket,
            style: botonVerde(),
            icon: const Icon(Icons.qr_code_scanner_rounded, size: 24),
            label: Text('Escanear el ticket', style: cf(size: 15, w: FontWeight.w700, color: Colors.white)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _buscaVenta,
          onChanged: (_) => setState(() {}),
          textInputAction: TextInputAction.search,
          onSubmitted: (t) {
            if (t.trim().isNotEmpty && lista.isEmpty) _buscarFactura(t.trim());
          },
          style: cf(size: 13.5),
          decoration: _deco('Factura, separado (SEP-58) o cliente', icono: Icons.search_rounded),
        ),
        if (q.isNotEmpty && lista.isEmpty) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _buscarFactura(_buscaVenta.text.trim()),
            icon: const Icon(Icons.search_rounded, size: 17),
            label: Text('Buscar "${_buscaVenta.text.trim()}" en facturas y separados',
                style: cf(size: 12.5, w: FontWeight.w700, color: CM.verdeOs)),
            style: OutlinedButton.styleFrom(foregroundColor: CM.verdeOs, minimumSize: const Size(0, 44),
                side: const BorderSide(color: CM.borde2, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          ),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Text(esHoy ? 'VENTAS DE HOY' : 'VENTAS DEL ${_diaTexto(_dia).toUpperCase()}',
              style: cf(size: 11, w: FontWeight.w800, color: CM.verdeOs, ls: .5))),
          _chipChico(Icons.calendar_today_outlined, esHoy ? 'Hoy' : _diaTexto(_dia), () async {
            final f = await elegirFechaSep(context, hoy: _hoy, inicial: _dia, modo: ModoCal.pasado);
            if (f != null && mounted) {
              setState(() => _dia = f);
              _cargarVentas();
            }
          }),
        ]),
        const SizedBox(height: 8),
        if (_cargandoVentas)
          Padding(padding: const EdgeInsets.all(24),
              child: Center(child: Text('Cargando ventas…', style: cf(size: 13, color: CM.gris))))
        else if (lista.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(q.isEmpty ? 'No hubo ventas ese día.' : 'Ninguna venta de ese día coincide.',
                textAlign: TextAlign.center, style: cf(size: 13, color: CM.gris)),
          )
        else
          for (final v in lista) ...[
            _tarjetaVenta(v),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 6),
        Text('Si la venta ya se devolvió completa, la app te avisa al tocarla.',
            textAlign: TextAlign.center, style: cf(size: 12, color: CM.gris2)),
      ],
    );
  }

  Widget _tarjetaVenta(VentaResumenModel v) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _ocupado ? null : () => _elegirVenta(v),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
                border: Border.all(color: CM.borde, width: 1.5)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Text(v.numeroFactura, style: cf(size: 13.5, w: FontWeight.w800)),
                if (v.separado) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(20)),
                    child: Text('Separado pagado', style: cf(size: 10.5, w: FontWeight.w800, color: CM.ambar)),
                  ),
                ],
                if (v.cambio) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(20)),
                    child: Text('Se llevó en un cambio', style: cf(size: 10.5, w: FontWeight.w800, color: const Color(0xFF0369A1))),
                  ),
                ],
                const Spacer(),
                Text(horaCorta(v.createdAt), style: cf(size: 11, w: FontWeight.w600, color: CM.gris2)),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(child: Text(v.clienteNombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: cf(size: 12.5, color: const Color(0xFF334155)))),
                Text(pesosCO(v.total), style: cf(size: 14, w: FontWeight.w800, color: CM.oscuro)),
              ]),
            ]),
          ),
        ),
      );

  // ── ② ──

  Widget _pasoTrae() => ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        children: [
          Text('¿QUÉ TRAE EL CLIENTE?', style: cf(size: 11, w: FontWeight.w800, color: CM.verdeOs, ls: .5)),
          const SizedBox(height: 8),
          for (final x in _trae) ...[
            _lineaTrae(x),
            const SizedBox(height: 8),
          ],
          Text('Lo que está bien vuelve a venderse; lo dañado queda en averías para revisarlo.',
              style: cf(size: 12, color: CM.gris2)),
        ],
      );

  Widget _lineaTrae(LineaTrae x) {
    final activo = x.cantidad > 0;
    final nota = _notas.putIfAbsent(x.producto.productoId, () => TextEditingController(text: x.nota));
    return Opacity(
      opacity: activo ? 1 : .55,
      child: tarjetaDev(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(x.producto.productoNombre, style: cf(size: 13, w: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('${pesosCO(x.producto.precioUnitario)} c/u · puede devolver ${cantidadTexto(x.producto.disponible)}',
                  style: cf(size: 11.5, color: CM.gris2)),
            ]),
          ),
          _cantidad(
            x.cantidad,
            menos: x.cantidad > 0 ? () => setState(() => x.cantidad = (x.cantidad - 1).clamp(0, x.producto.disponible)) : null,
            mas: x.cantidad < x.producto.disponible
                ? () => setState(() => x.cantidad = (x.cantidad + 1).clamp(0, x.producto.disponible))
                : null,
            nombre: x.producto.productoNombre,
          ),
        ]),
        if (activo) ...[
          const SizedBox(height: 9),
          Row(children: [
            Expanded(child: _duo('Está bien · al stock', Icons.check_circle_outline_rounded, !x.danado,
                CM.verdeOs, const Color(0xFFECFDF5), CM.verde, () => setState(() => x.danado = false))),
            const SizedBox(width: 6),
            Expanded(child: _duo('Dañado · a averías', Icons.broken_image_outlined, x.danado,
                const Color(0xFF92400E), const Color(0xFFFFFBEB), const Color(0xFFD97706),
                () => setState(() => x.danado = true))),
          ]),
          if (x.danado) ...[
            const SizedBox(height: 8),
            TextField(
              controller: nota,
              onChanged: (t) => x.nota = t,
              style: cf(size: 13),
              decoration: _deco('¿Qué tiene? (opcional)'),
            ),
          ],
        ],
      ]), padding: const EdgeInsets.fromLTRB(12, 11, 12, 11)),
    );
  }

  Widget _duo(String t, IconData i, bool on, Color c, Color bg, Color borde, VoidCallback f) => Material(
        color: on ? bg : Colors.white,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: f,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10),
                border: Border.all(color: on ? borde : const Color(0xFFE2E8F0), width: 1.5)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(i, size: 15, color: on ? c : CM.gris2),
              const SizedBox(width: 5),
              Flexible(child: Text(t, maxLines: 2, textAlign: TextAlign.center,
                  style: cf(size: 11.5, w: FontWeight.w700, color: on ? c : const Color(0xFF334155)))),
            ]),
          ),
        ),
      );

  Widget _cantidad(double v, {VoidCallback? menos, VoidCallback? mas, required String nombre}) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        _botonCant('−', menos, 'Menos $nombre'),
        SizedBox(width: 30, child: Text(cantidadTexto(v), textAlign: TextAlign.center,
            style: cf(size: 15, w: FontWeight.w800))),
        _botonCant('+', mas, 'Más $nombre'),
      ]);

  Widget _botonCant(String t, VoidCallback? f, String etiqueta) => Semantics(
        button: true,
        label: etiqueta,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: f,
            child: Container(
              width: 34, height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: f == null ? CM.borde : CM.borde2, width: 1.5)),
              child: Text(t, style: cf(size: 17, w: FontWeight.w800, color: f == null ? CM.borde2 : CM.verdeOs)),
            ),
          ),
        ),
      );

  // ── ③ ──

  Widget _pasoTipo() {
    final c = _cuentas;
    final reglas = _reglas;
    final credito = _disp!.aCredito && _disp!.saldoPendiente > 0;
    final devolucion = _tipo == TipoOp.devolucion;
    // Cómo quedaría una devolución, para las notas de cada opción.
    final rDev = repartir(TipoOp.devolucion, _disp!, cuentasOp(TipoOp.devolucion, _disp!, _trae, _lleva), null);
    final r = _reparto;
    final notas = <String>[
      if (credito && rDev.aDeuda > 0) 'Primero abona ${pesosCO(rDev.aDeuda)} a lo que debe.',
      if (rDev.bonoObligado > 0) '${pesosCO(rDev.bonoObligado)} se pagaron con bono: vuelven como saldo a favor.',
    ];
    final soloCambios = !reglas.plataPermitida && !reglas.favorEnBono && rDev.libre > 0;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        Text('¿QUÉ QUIERE EL CLIENTE?', style: cf(size: 11, w: FontWeight.w800, color: CM.verdeOs, ls: .5)),
        const SizedBox(height: 8),
        _opcion(_tipo == TipoOp.cambio, 'Llevarse otro producto', 'Cambio por algo de la tienda',
            () => setState(() {
                  _tipo = TipoOp.cambio;
                  _destino = null;
                })),
        if (reglas.plataPermitida) ...[
          const SizedBox(height: 8),
          _opcion(devolucion && _destino == Destino.plata, 'Devolver la plata',
              'Devolución de ${pesosCO(c.trae)}',
              () => setState(() {
                    _tipo = TipoOp.devolucion;
                    _destino = Destino.plata;
                  }),
              sello: reglas.pideAutorizacion ? 'AUTORIZACIÓN' : null),
        ],
        if (reglas.favorEnBono) ...[
          const SizedBox(height: 8),
          _opcion(devolucion && _destino == Destino.bono, 'Dejarlo como saldo a favor',
              'Bono a su nombre · vence en ${reglas.diasSaldoFavor} días',
              () => setState(() {
                    _tipo = TipoOp.devolucion;
                    _destino = Destino.bono;
                  })),
        ],
        if (soloCambios && _tipo == null) ...[
          const SizedBox(height: 8),
          Text('En esta tienda no se devuelve plata ni se deja saldo a favor: solo cambios.',
              style: cf(size: 12, color: CM.ambar)),
        ],
        if (notas.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final n in notas)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(n, style: cf(size: 12, color: CM.gris2)),
            ),
        ],
        if (_tipo == TipoOp.cambio) ...[
          const SizedBox(height: 14),
          Text('LO QUE SE LLEVA', style: cf(size: 11, w: FontWeight.w800, color: CM.verdeOs, ls: .5)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _botonContorno(Icons.search_rounded, 'Buscar', _buscarLleva)),
            const SizedBox(width: 6),
            Expanded(child: _botonContorno(Icons.qr_code_scanner_rounded, 'Escanear', _escanearLleva)),
          ]),
          const SizedBox(height: 8),
          for (final x in _lleva) ...[
            tarjetaDev(Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(x.producto.nombre, style: cf(size: 13, w: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('${pesosCO(x.producto.precio)} · quedan ${cantidadTexto(x.producto.stockActual)}',
                      style: cf(size: 11.5, color: CM.gris2)),
                ]),
              ),
              _cantidad(x.cantidad,
                  menos: () => setState(() {
                        if (x.cantidad > 1) {
                          x.cantidad--;
                        } else {
                          _lleva.remove(x);
                        }
                      }),
                  mas: x.cantidad < x.producto.stockActual ? () => setState(() => x.cantidad++) : null,
                  nombre: x.producto.nombre),
            ]), padding: const EdgeInsets.fromLTRB(12, 10, 12, 10)),
            const SizedBox(height: 8),
          ],
          if (_lleva.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Busca o escanea lo que se va a llevar.', textAlign: TextAlign.center,
                  style: cf(size: 12.5, color: CM.gris)),
            ),
          tarjetaDev(Column(children: [
            filaKV('Trae', pesosCO(c.trae)),
            filaKV('Se lleva', pesosCO(c.lleva)),
            if (c.diferencia > 0)
              filaKV('Te paga la diferencia', pesosCO(c.diferencia), color: CM.verdeOs, fuerte: true, raya: true)
            else if (c.diferencia < 0) ...[
              filaKV('A su favor', pesosCO(-c.diferencia), fuerte: true, raya: true),
              if (r.aDeuda > 0) filaKV('Abona a su deuda', pesosCO(r.aDeuda), color: CM.morado),
              if (r.bonoObligado > 0)
                filaKV('Pagó con bono: vuelve en bono', pesosCO(r.bonoObligado), color: CM.verdeOs),
            ] else
              filaKV('Diferencia', 'Sin diferencia', fuerte: true, raya: true),
          ]), padding: const EdgeInsets.fromLTRB(12, 8, 12, 9)),
          if (r.libre > 0) ..._destinoCambio(r),
        ],
      ],
    );
  }

  /// Cambio por algo más barato: qué se hace con lo que sobra.
  List<Widget> _destinoCambio(Reparto r) {
    final reglas = _reglas;
    if (reglas.exigeIgualOMas) {
      return [
        const SizedBox(height: 10),
        tarjetaDev(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: CM.ambar),
          const SizedBox(width: 8),
          Expanded(child: Text(
              'En esta tienda el cambio tiene que ser por ${pesosCO(_cuentas.trae)} o más. '
              'Agrega otro producto: faltan ${pesosCO(r.libre)}.',
              style: cf(size: 12.5, color: const Color(0xFF78350F)))),
        ]), fondo: const Color(0xFFFFFBEB), borde: const Color(0xFFFDE68A)),
      ];
    }
    return [
      const SizedBox(height: 14),
      Text('¿QUÉ HACEMOS CON LOS ${pesosCO(r.libre)}?',
          style: cf(size: 11, w: FontWeight.w800, color: CM.verdeOs, ls: .5)),
      const SizedBox(height: 8),
      if (reglas.favorEnBono)
        _opcion(_destino == Destino.bono, 'Saldo a favor',
            'Bono a su nombre · vence en ${reglas.diasSaldoFavor} días',
            () => setState(() => _destino = Destino.bono)),
      if (reglas.favorEnBono && reglas.diferenciaEnPlata) const SizedBox(height: 8),
      if (reglas.diferenciaEnPlata)
        _opcion(_destino == Destino.plata, 'Devolverlos en plata', 'Sale de la caja o de una cuenta',
            () => setState(() => _destino = Destino.plata),
            sello: reglas.pideAutorizacion ? 'AUTORIZACIÓN' : null),
      const SizedBox(height: 6),
      Text('O agrega otro producto para completar.', style: cf(size: 12, color: CM.gris2)),
    ];
  }

  Widget _opcion(bool on, String titulo, String sub, VoidCallback f, {String? sello}) {
    return Material(
      color: on ? const Color(0xFFECFDF5) : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: f,
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 11, 11, 11),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? CM.verde : CM.borde, width: on ? 1.8 : 1.5)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                size: 18, color: on ? CM.verde : CM.gris2),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(titulo, style: cf(size: 13, w: FontWeight.w800))),
                  if (sello != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
                      child: Text(sello, style: cf(size: 9.5, w: FontWeight.w800, color: CM.ambar, ls: .4)),
                    ),
                  ],
                ]),
                const SizedBox(height: 3),
                Text(sub, style: cf(size: 11.5, color: CM.gris2)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }


  Widget _botonContorno(IconData i, String t, VoidCallback f) => OutlinedButton.icon(
        onPressed: _ocupado ? null : f,
        icon: Icon(i, size: 17),
        label: Text(t, style: cf(size: 13, w: FontWeight.w700, color: CM.verdeOs)),
        style: OutlinedButton.styleFrom(
          foregroundColor: CM.verdeOs, minimumSize: const Size(0, 44),
          side: const BorderSide(color: CM.borde2, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  // ── ④ ──

  Widget _pasoPlata() {
    final monto = _montoPlata;
    final cobra = _cobra;
    final efectivo = _metodo == 'efectivo';
    final vueltas = _recibidoValor - monto;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        ..._resumenPlata(),
        if (monto > 0) ...[
          const SizedBox(height: 14),
          Text(cobra ? '¿CÓMO PAGA?' : '¿CÓMO SE LOS DEVUELVES?',
              style: cf(size: 11, w: FontWeight.w800, color: CM.verdeOs, ls: .5)),
          const SizedBox(height: 8),
          Row(children: [
            for (final (m, t, i) in [('efectivo', 'Efectivo', Icons.payments_outlined),
                                     ('transferencia', 'Transferencia', Icons.account_balance_outlined),
                                     ('tarjeta', 'Tarjeta', Icons.credit_card_rounded)]) ...[
              Expanded(child: _metodoBtn(m, t, i,
                  deshabilitado: m == 'efectivo' && widget.cajaAbierta == false)),
              if (m != 'tarjeta') const SizedBox(width: 6),
            ],
          ]),
          if (!efectivo && _cuentasDe(_metodo).length > 1) ...[
            const SizedBox(height: 12),
            Text(cobra ? '¿A QUÉ CUENTA ENTRA?' : '¿DE QUÉ CUENTA SALE?',
                style: cf(size: 11, w: FontWeight.w800, color: CM.verdeOs, ls: .5)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final cta in _cuentasDe(_metodo))
                _chipChico(null, cta.nombre, () => setState(() => _cuentaId = cta.id), on: _cuentaId == cta.id),
            ]),
          ],
          if (cobra && efectivo) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _recibido,
              keyboardType: TextInputType.number,
              inputFormatters: [_MilesFormatter()],
              onChanged: (_) => setState(() {}),
              style: cf(size: 18, w: FontWeight.w800),
              decoration: _deco('Recibido', prefijo: '\$ '),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _chipChico(null, 'Exacto', () => setState(() => _recibido.text = _miles(monto)),
                  on: _recibidoValor == monto),
              for (final b in billetesSugeridos(monto))
                _chipChico(null, pesosCO(b), () => setState(() => _recibido.text = _miles(b)),
                    on: _recibidoValor == b),
            ]),
            const SizedBox(height: 10),
            tarjetaDev(Row(children: [
              Expanded(child: Text(vueltas >= 0 ? 'Vueltas' : 'Falta',
                  style: cf(size: 13, color: CM.gris))),
              Text(pesosCO(vueltas.abs()), style: cf(size: 17, w: FontWeight.w800,
                  color: vueltas >= 0 ? CM.oscuro : CM.rojo)),
            ]), padding: const EdgeInsets.fromLTRB(12, 10, 12, 10)),
          ],
          const SizedBox(height: 10),
          Text(_notaPlata(cobra), style: cf(size: 12, color: CM.gris2)),
          if (_sacaPlata && _reglas.pideAutorizacion) ..._autorizacion(),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: _obs,
          maxLines: 2,
          minLines: 1,
          style: cf(size: 13),
          decoration: _deco('Observaciones (opcional)'),
        ),
        const SizedBox(height: 8),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: SwitchListTile(
            value: _imprimir,
            onChanged: (v) => setState(() => _imprimir = v),
            activeThumbColor: CM.verde,
            dense: true,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: CM.borde, width: 1.5)),
            title: Text('Imprimir el comprobante', style: cf(size: 13, w: FontWeight.w700)),
          ),
        ),
      ],
    );
  }

  /// La tienda pide motivo (y la clave de un supervisor o admin) para que salga plata.
  List<Widget> _autorizacion() {
    final reglas = _reglas;
    final motivo = _motivo.text.trim();
    return [
      const SizedBox(height: 16),
      Text('AUTORIZACIÓN', style: cf(size: 11, w: FontWeight.w800, color: CM.ambar, ls: .5)),
      const SizedBox(height: 4),
      Text('Esta tienda pide autorización para devolver plata.', style: cf(size: 12, color: CM.gris2)),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final m in motivosPlata)
          _chipChico(null, m, () => setState(() => _motivo.text = m), on: motivo == m),
      ]),
      const SizedBox(height: 8),
      TextField(
        controller: _motivo,
        maxLength: 200,
        onChanged: (_) => setState(() {}),
        style: cf(size: 13),
        decoration: _deco('¿Por qué se devuelve la plata?').copyWith(counterText: ''),
      ),
      if (!reglas.pideClave)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Tú puedes autorizarla: queda a tu nombre.', style: cf(size: 12, color: CM.gris2)),
        )
      else ...[
        const SizedBox(height: 12),
        Text('¿QUIÉN AUTORIZA?', style: cf(size: 11, w: FontWeight.w800, color: CM.verdeOs, ls: .5)),
        const SizedBox(height: 8),
        if (reglas.autorizadores.isEmpty)
          Text('No hay supervisor ni admin para esta tienda. Pídele al admin que asigne uno.',
              style: cf(size: 12, color: CM.rojo))
        else
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final a in reglas.autorizadores)
              _chipChico(Icons.person_outline_rounded, '${a.nombre} · ${a.rolTexto}',
                  () => setState(() => _autorizaId = a.id), on: _autorizaId == a.id),
          ]),
        const SizedBox(height: 8),
        TextField(
          controller: _clave,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          onChanged: (_) => setState(() {}),
          style: cf(size: 13),
          decoration: _deco('Contraseña de quien autoriza', icono: Icons.lock_outline_rounded),
        ),
      ],
    ];
  }

  String _notaPlata(bool cobra) {
    if (widget.cajaAbierta == false) return 'No hay caja abierta: solo transferencia o tarjeta.';
    if (_metodo == 'efectivo') {
      return cobra ? 'Entra a la caja abierta de hoy.' : 'Sale de la caja abierta de hoy.';
    }
    return cobra ? 'Queda registrado en la cuenta que elijas.' : 'Sale de la cuenta que elijas.';
  }

  List<Widget> _resumenPlata() {
    final c = _cuentas;
    final cambio = _tipo == TipoOp.cambio;
    final r = _reparto;
    const rojoF = Color(0xFFFFF1F2), rojoB = Color(0xFFFECDD3);
    const moradoF = Color(0xFFF5F3FF), moradoB = Color(0xFFDDD6FE), moradoT = Color(0xFF5B21B6);
    final (titulo, monto, color, fondo, borde) = _cobra
        ? ('El cliente te paga', c.diferencia, CM.verdeOs, const Color(0xFFECFDF5), CM.borde2)
        : r.plata > 0
            ? ('Le devuelves', r.plata, CM.rojo, rojoF, rojoB)
            : r.aBono > 0
                ? ('Queda como saldo a favor', r.aBono, CM.verdeOs, const Color(0xFFECFDF5), CM.borde2)
                : r.aDeuda > 0
                    ? ('Abona a su deuda', r.aDeuda, moradoT, moradoF, moradoB)
                    : ('Cambio exacto', 0.0, CM.oscuro, Colors.white, CM.borde);
    final sub = cambio
        ? (c.diferencia == 0
            ? 'Trae ${pesosCO(c.trae)} y se lleva lo mismo: no hay plata que mover.'
            : 'Cambio: trae ${pesosCO(c.trae)} · se lleva ${pesosCO(c.lleva)}')
        : r.aDeuda > 0 && r.plata <= 0 && r.aBono <= 0
            ? 'Todo abona a lo que debe. No se le entrega plata.'
            : 'Devolución de ${cantidadTexto(_trae.fold<double>(0, (s, x) => s + x.cantidad))} producto(s)';
    final partes = [r.aDeuda > 0, r.aBono > 0, r.plata > 0].where((x) => x).length;
    return [
      tarjetaDev(Column(children: [
        Text(titulo, style: cf(size: 12, w: FontWeight.w600, color: color)),
        const SizedBox(height: 2),
        Text(pesosCO(monto), style: cf(size: 26, w: FontWeight.w800, color: color)),
        const SizedBox(height: 2),
        Text(sub, textAlign: TextAlign.center, style: cf(size: 12, color: CM.gris2)),
      ]), fondo: fondo, borde: borde, padding: const EdgeInsets.all(14)),
      if (!_cobra && (partes > 1 || (cambio && partes > 0))) ...[
        const SizedBox(height: 10),
        tarjetaDev(Column(children: [
          filaKV(cambio ? 'A su favor' : 'Devuelve', pesosCO(cambio ? -c.diferencia : c.trae)),
          if (r.aDeuda > 0) filaKV('Abona a su deuda', '− ${pesosCO(r.aDeuda)}', color: CM.morado),
          if (r.aBono > 0) filaKV('Saldo a favor (bono)', '− ${pesosCO(r.aBono)}', color: CM.verdeOs),
          filaKV('Le devuelves', pesosCO(r.plata), color: r.plata > 0 ? CM.rojo : null, fuerte: true, raya: true),
        ]), padding: const EdgeInsets.fromLTRB(12, 8, 12, 9)),
      ],
      if (r.aBono > 0) ...[
        const SizedBox(height: 10),
        tarjetaDev(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.card_giftcard_rounded, size: 20, color: CM.verdeOs),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Bono por ${pesosCO(r.aBono)}', style: cf(size: 13.5, w: FontWeight.w800, color: CM.oscuro)),
            const SizedBox(height: 2),
            Text('A nombre de ${_disp!.clienteNombre} · vence en ${_reglas.diasSaldoFavor} días. '
                'El código sale en el comprobante.',
                style: cf(size: 12, color: CM.gris)),
            if (r.bonoObligado > 0) ...[
              const SizedBox(height: 4),
              Text('${pesosCO(r.bonoObligado)} se pagaron con bono: vuelven como bono.',
                  style: cf(size: 12, color: CM.gris2)),
            ],
          ])),
        ]), fondo: const Color(0xFFECFDF5), borde: CM.borde2),
      ],
      if (r.aDeuda > 0 && r.plata <= 0) ...[
        const SizedBox(height: 10),
        Text('Si cancelas, la deuda vuelve.', style: cf(size: 12, color: CM.gris2)),
      ],
    ];
  }


  Widget _metodoBtn(String m, String t, IconData i, {bool deshabilitado = false}) {
    final on = _metodo == m && !deshabilitado;
    return Opacity(
      opacity: deshabilitado ? .45 : 1,
      child: Material(
        color: on ? const Color(0xFFECFDF5) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: deshabilitado
              ? () => _aviso('No hay caja abierta: elige transferencia o tarjeta.')
              : () => setState(() {
                    _metodo = m;
                    _cuentaId = _cuentaUnica(m);
                  }),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
                border: Border.all(color: on ? CM.verde : CM.borde, width: on ? 1.8 : 1.5)),
            child: Column(children: [
              Icon(i, size: 19, color: CM.verdeOs),
              const SizedBox(height: 3),
              FittedBox(fit: BoxFit.scaleDown,
                  child: Text(t, maxLines: 1, style: cf(size: 12, w: FontWeight.w700,
                      color: on ? CM.verdeOs : const Color(0xFF334155)))),
              if (deshabilitado)
                Text('sin caja', style: cf(size: 10, color: CM.gris2)),
            ]),
          ),
        ),
      ),
    );
  }

  // ── Piezas ──

  Widget _chipChico(IconData? i, String t, VoidCallback f, {bool on = false}) => Material(
        color: on ? CM.verde : Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: f,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(20),
                border: Border.all(color: on ? CM.verde : CM.borde2, width: 1.3)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (i != null) ...[Icon(i, size: 13, color: on ? Colors.white : CM.verdeOs), const SizedBox(width: 5)],
              Text(t, style: cf(size: 12, w: FontWeight.w700, color: on ? Colors.white : CM.verdeOs)),
            ]),
          ),
        ),
      );

  InputDecoration _deco(String t, {IconData? icono, String? prefijo}) => InputDecoration(
        labelText: icono == null ? t : null,
        hintText: icono != null ? t : null,
        labelStyle: cf(size: 13, color: CM.gris2),
        hintStyle: cf(size: 13, color: CM.gris2),
        prefixIcon: icono == null ? null : Icon(icono, size: 19, color: CM.gris2),
        prefixText: prefijo,
        prefixStyle: cf(size: 18, w: FontWeight.w800),
        filled: true, fillColor: Colors.white, isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CM.borde, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CM.verde, width: 1.6)),
      );
}

const _mesesLargos = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
String _diaTexto(DateTime d) => '${d.day} ${_mesesLargos[d.month]}';

String _miles(num v) => v.round().toString()
    .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.');

class _MilesFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    final d = nuevo.text.replaceAll(RegExp(r'[^\d]'), '');
    if (d.isEmpty) return const TextEditingValue();
    final t = _miles(int.parse(d));
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

// ── Hoja para buscar lo que se lleva ─────────────────────────

class _HojaProductos extends StatefulWidget {
  final Future<List<Producto>> Function(String q) buscar;
  final String inicial;
  final List<Producto>? resultados;
  const _HojaProductos({required this.buscar, this.inicial = '', this.resultados});

  @override
  State<_HojaProductos> createState() => _HojaProductosState();
}

class _HojaProductosState extends State<_HojaProductos> {
  late final _ctrl = TextEditingController(text: widget.inicial);
  late List<Producto> _l = widget.resultados ?? [];
  bool _cargando = false;
  Timer? _espera;
  int _pedido = 0;

  @override
  void dispose() {
    _espera?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _cambio(String t) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), () => _buscar(t));
  }

  Future<void> _buscar(String t) async {
    final q = t.trim();
    if (q.isEmpty) {
      setState(() => _l = []);
      return;
    }
    final n = ++_pedido;
    setState(() => _cargando = true);
    final l = await widget.buscar(q);
    if (!mounted || n != _pedido) return;
    setState(() {
      _l = l;
      _cargando = false;
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .75,
          child: Column(children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: CM.borde2, borderRadius: BorderRadius.circular(4))),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _ctrl,
                autofocus: widget.resultados == null,
                onChanged: _cambio,
                style: cf(size: 14),
                decoration: InputDecoration(
                  hintText: 'Nombre, referencia o código',
                  hintStyle: cf(size: 13, color: CM.gris2),
                  prefixIcon: const Icon(Icons.search_rounded, size: 19, color: CM.gris2),
                  filled: true, fillColor: CM.fondo, isDense: true,
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: CM.borde, width: 1.5)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: CM.verde, width: 1.6)),
                ),
              ),
            ),
            if (_cargando) const LinearProgressIndicator(minHeight: 2, color: CM.verde, backgroundColor: Colors.transparent),
            Expanded(
              child: _l.isEmpty
                  ? Center(child: Text(_ctrl.text.trim().isEmpty ? 'Escribe para buscar.' : 'Sin resultados.',
                      style: cf(size: 13, color: CM.gris)))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: _l.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: CM.borde),
                      itemBuilder: (_, i) {
                        final p = _l[i];
                        final sin = p.stockActual <= 0;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          enabled: !sin,
                          onTap: () => Navigator.pop(context, p),
                          title: Text(p.nombre, style: cf(size: 13.5, w: FontWeight.w700)),
                          subtitle: Text(sin ? 'Sin stock' : 'Quedan ${cantidadTexto(p.stockActual)}',
                              style: cf(size: 11.5, color: sin ? CM.rojo : CM.gris2)),
                          trailing: Text(pesosCO(p.precio), style: cf(size: 14, w: FontWeight.w800, color: CM.oscuro)),
                        );
                      },
                    ),
            ),
          ]),
        ),
      );
}
