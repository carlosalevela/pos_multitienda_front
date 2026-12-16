// lib/screens/devoluciones/pc/v2/cambio_dev_pc.dart
//
// Mesa de trabajo de un cambio o devolución en el computador:
//   izquierda → el recibo de la venta: se marca lo que trae y por qué;
//   centro    → «Vuelve a la tienda» (cuántas, bien o dañado) y «Se lleva»
//               (buscar, escanear, sugerencias a su precio o todo el inventario);
//   derecha   → la balanza: quién le paga a quién, cómo, y el botón final.
// Si no se lleva nada es una devolución; si se lleva algo, un cambio.
// Las cuentas son las de siempre (devoluciones_reglas.dart y problemaDevPc).
// No habla con el servidor: usa las funciones que le pasan.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../models/cuenta_bancaria.dart';
import '../../../../models/producto.dart';
import '../../../../models/venta_model.dart';
import '../../../../services/devoluciones_service.dart' show Autorizacion, ReglasDevolucion;
import '../../../../widgets/tablero_pc.dart';
import '../../../separados/movil/hojas_separado_movil.dart' show MilesFormatterSep, leerPesosSep, milesSep;
import '../../movil/devoluciones_reglas.dart';
import '../../movil/nueva_devolucion_movil.dart' show PedidoDev;
import '../nueva_devolucion_pc.dart' show problemaDevPc;
import 'dev_v2_comun.dart';
import 'inventario_dev_pc.dart';

/// Productos que se parecen en precio a lo que trae (misma categoría primero).
List<Producto> sugeridosAsuPrecio(List<Producto> catalogo, List<LineaTrae> trae, List<LineaLleva> lleva, {int n = 4}) {
  final marcadas = trae.where((x) => x.cantidad > 0).toList();
  if (marcadas.isEmpty || catalogo.isEmpty) return const [];
  final precio = marcadas.first.producto.precioUnitario;
  final ids = {for (final x in marcadas) x.producto.productoId};
  final cats = {
    for (final p in catalogo)
      if (ids.contains(p.id)) p.categoriaId ?? -1,
  };
  final yaLleva = {for (final x in lleva) x.producto.id};
  final l = catalogo.where((p) =>
      p.activo && p.stockActual > 0 && !yaLleva.contains(p.id) &&
      (p.precio - precio).abs() <= math.max(precio * .2, 1000)).toList();
  l.sort((a, b) {
    final ca = cats.contains(a.categoriaId ?? -1) ? 0 : 1;
    final cb = cats.contains(b.categoriaId ?? -1) ? 0 : 1;
    if (ca != cb) return ca - cb;
    return (a.precio - precio).abs().compareTo((b.precio - precio).abs());
  });
  return l.take(n).toList();
}

class CambioDevPc extends StatefulWidget {
  final VentaResumenModel venta;
  final VentaDisponibleModel disp;
  final ReglasDevolucion reglas;
  final List<CuentaBancaria> cuentas;
  final bool? cajaAbierta;
  final DateTime ahora;
  final String tienda;
  /// Todo el inventario de la tienda (lo pide una vez y lo guarda).
  final Future<List<Producto>> Function() catalogo;
  final Future<List<Producto>> Function(String q) buscarProductos;
  final Future<List<Producto>> Function(String codigo)? porCodigo;
  /// null si quedó registrada; si no, el error para mostrar.
  final Future<String?> Function(PedidoDev p) registrar;
  final VoidCallback onVolver;
  final Stream<String>? escaneos;

  const CambioDevPc({
    super.key,
    required this.venta,
    required this.disp,
    required this.catalogo,
    required this.buscarProductos,
    required this.registrar,
    required this.onVolver,
    required this.ahora,
    this.reglas = const ReglasDevolucion(),
    this.cuentas = const [],
    this.cajaAbierta,
    this.tienda = '',
    this.porCodigo,
    this.escaneos,
  });

  @override
  State<CambioDevPc> createState() => _CambioDevPcState();
}

class _CambioDevPcState extends State<CambioDevPc> {
  late final List<LineaTrae> _trae;
  final List<LineaLleva> _lleva = [];
  String? _motivo;
  final _nota = TextEditingController();

  final _buscaProd = TextEditingController();
  Timer? _espera;
  int _pedido = 0;
  List<Producto> _resProd = [];
  bool _buscando = false;
  String? _avisoProd;
  List<Producto>? _catalogo;
  bool _cargandoCatalogo = false;

  Destino? _destino;
  late String _metodo;
  int? _cuentaId;
  final _recibido = TextEditingController();
  /// El cajero escribió cuánto le entregaron (si no, sigue la diferencia).
  bool _recibidoTocado = false;
  final _motivoPlata = TextEditingController();
  final _clave = TextEditingController();
  int? _autorizaId;
  bool _imprimir = true;
  bool _ocupado = false;
  String? _error;
  StreamSubscription<String>? _scan;

  VentaDisponibleModel get _disp => widget.disp;
  ReglasDevolucion get _reglas => widget.reglas;
  String get _cliente => nombreCliente(_disp.clienteNombre.isNotEmpty ? _disp.clienteNombre : widget.venta.clienteNombre);

  @override
  void initState() {
    super.initState();
    _trae = [
      for (final p in _disp.productos)
        LineaTrae(p, cantidad: _disp.productos.length == 1 && p.disponible <= 1 ? p.disponible : 0),
    ];
    _metodo = widget.cajaAbierta == false ? 'transferencia' : 'efectivo';
    _cuentaId = _cuentaUnica(_metodo);
    _scan = widget.escaneos?.listen(_escaneado);
    _cargarCatalogo();
  }

  @override
  void dispose() {
    _scan?.cancel();
    _espera?.cancel();
    for (final c in [_nota, _buscaProd, _recibido, _motivoPlata, _clave]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<List<Producto>> _cargarCatalogo() async {
    if (_catalogo != null) return _catalogo!;
    setState(() => _cargandoCatalogo = true);
    List<Producto> l;
    try {
      l = await widget.catalogo();
    } catch (_) {
      l = [];
    }
    if (!mounted) return l;
    setState(() {
      _catalogo = l;
      _cargandoCatalogo = false;
    });
    return l;
  }

  // ── Cuentas ───────────────────────────────────────────────

  TipoOp get _tipo => _lleva.any((x) => x.cantidad > 0) ? TipoOp.cambio : TipoOp.devolucion;
  CuentasOp get _cuentas => cuentasOp(_tipo, _disp, _trae, _lleva);
  List<Destino> get _destinosPermitidos => [
        if (_tipo == TipoOp.cambio ? _reglas.diferenciaEnPlata : _reglas.plataPermitida) Destino.plata,
        if (_reglas.favorEnBono) Destino.bono,
      ];
  Destino? get _destinoEf => _destino ?? (_destinosPermitidos.length == 1 ? _destinosPermitidos.first : null);
  Reparto get _reparto => repartir(_tipo, _disp, _cuentas, _destinoEf);
  bool get _cobra => _tipo == TipoOp.cambio && _cuentas.diferencia > 0;
  double get _montoPlata => _cobra ? _cuentas.diferencia : _reparto.plata;
  bool get _sacaPlata => !_cobra && _reparto.plata > 0;
  double get _recibidoValor => leerPesosSep(_recibido.text);
  bool get _hayTrae => _trae.any((x) => x.cantidad > 0);

  List<CuentaBancaria> _cuentasDe(String m) {
    if (m != 'transferencia' && m != 'tarjeta') return const [];
    return widget.cuentas.where((c) => c.activo && (m == 'tarjeta' ? c.tipo == 'tarjeta' : c.tipo != 'tarjeta')).toList();
  }

  int? _cuentaUnica(String m) {
    final l = _cuentasDe(m);
    return l.length == 1 ? l.first.id : null;
  }

  /// La cuenta elegida; si hay una sola, esa (aunque las cuentas hayan
  /// llegado después de abrir el cambio).
  int? get _cuentaSel {
    final l = _cuentasDe(_metodo);
    if (l.any((c) => c.id == _cuentaId)) return _cuentaId;
    return l.length == 1 ? l.first.id : null;
  }

  String? get _problema {
    if (!_hayTrae) return 'Marca en el recibo lo que trae el cliente';
    if (_motivo == null) return '¿Por qué lo trae? Elige un motivo';
    return problemaDevPc(
      disp: _disp, trae: _trae, tipo: _tipo, lleva: _lleva, destino: _destinoEf, reglas: _reglas,
      metodo: _metodo, cuentaId: _cuentaSel, cuentasDelMetodo: _cuentasDe(_metodo).length,
      recibido: _recibidoValor, cajaAbierta: widget.cajaAbierta, motivo: _motivoPlata.text,
      autorizaId: _autorizaId, clave: _clave.text,
    );
  }

  void _cambio(VoidCallback f) => setState(() {
        f();
        _error = null;
        if (!_cobra) {
          _recibido.clear();
          _recibidoTocado = false;
        } else if (!_recibidoTocado) {
          _recibido.text = milesSep(_cuentas.diferencia);
        }
      });

  // ── Lo que trae ───────────────────────────────────────────

  void _marcar(LineaTrae x) => _cambio(() {
        if (x.cantidad > 0) {
          x.cantidad = 0;
        } else {
          x.cantidad = x.producto.disponible >= 1 ? 1 : x.producto.disponible;
          if (_motivo != null) x.danado = esAveria(_motivo!);
        }
      });

  void _elegirMotivo(String m) => _cambio(() {
        _motivo = m;
        for (final x in _trae) {
          x.danado = esAveria(m);
        }
      });

  // ── Lo que se lleva ───────────────────────────────────────

  void _agregar(Producto p) => _cambio(() {
        _avisoProd = null;
        final i = _lleva.indexWhere((x) => x.producto.id == p.id);
        if (p.stockActual <= 0) {
          _avisoProd = '${p.nombre} no tiene unidades en esta tienda.';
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
      });

  void _buscar(String t) {
    _espera?.cancel();
    final q = t.trim();
    if (q.isEmpty) {
      setState(() => _resProd = []);
      return;
    }
    setState(() {});
    _espera = Timer(const Duration(milliseconds: 250), () async {
      final n = ++_pedido;
      setState(() => _buscando = true);
      List<Producto> l;
      try {
        l = await widget.buscarProductos(q);
      } catch (_) {
        l = [];
      }
      if (!mounted || n != _pedido) return;
      setState(() {
        _resProd = l.take(6).toList();
        _buscando = false;
        _avisoProd = l.isEmpty ? 'Nada con «$q». Prueba con otra palabra o abre todo el inventario.' : null;
      });
    });
  }

  Future<void> _escaneado(String codigo) async {
    if (!mounted || _ocupado) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final c = codigo.trim();
    if (c.isEmpty) return;
    final l = await widget.porCodigo?.call(c) ?? await widget.buscarProductos(c);
    if (!mounted) return;
    if (l.isEmpty) {
      setState(() => _avisoProd = 'Ningún producto con el código «$c».');
    } else if (l.length == 1) {
      _agregar(l.first);
    } else {
      setState(() {
        _buscaProd.text = c;
        _resProd = l.take(6).toList();
        _avisoProd = 'Varios productos tienen ese código: elige cuál.';
      });
    }
  }

  Future<void> _abrirInventario() async {
    final cat = await _cargarCatalogo();
    if (!mounted) return;
    final r = await abrirInventarioDevPc(context,
        catalogo: cat, lleva: _lleva, trae: _cuentas.trae, cliente: _cliente, tienda: widget.tienda);
    if (r == null || !mounted) return;
    _cambio(() {
      _lleva
        ..clear()
        ..addAll(r);
    });
  }

  // ── Registrar ─────────────────────────────────────────────

  Future<void> _registrar() async {
    if (_problema != null || _ocupado) return;
    final c = _cuentas;
    final r = _reparto;
    final cambio = _tipo == TipoOp.cambio;
    final mueve = _montoPlata > 0;
    for (final x in _trae) {
      x.nota = _motivo ?? '';
    }
    final String? metodo = mueve
        ? _metodo
        : cambio
            ? null
            : (r.aBono > 0 ? 'saldo_favor' : 'nota_credito');
    final pedido = PedidoDev(
      tipo: _tipo,
      ventaId: _disp.ventaId,
      separado: _disp.separado,
      cambio: _disp.cambio,
      detalles: detallesPedido(_trae),
      reemplazos: [
        for (final x in _lleva.where((x) => x.cantidad > 0)) {'producto': x.producto.id, 'cantidad': x.cantidad},
      ],
      metodo: metodo,
      cuentaId: mueve && _metodo != 'efectivo' ? _cuentaSel : null,
      montoRecibido: _cobra ? (_metodo == 'efectivo' ? _recibidoValor : c.diferencia) : null,
      motivoCambio: _trae.any((x) => x.cantidad > 0 && x.danado) ? 'averia' : 'gusto',
      observaciones: _nota.text.trim(),
      imprimir: _imprimir,
      destinoDiferencia: cambio && r.libre > 0 ? (_destinoEf == Destino.bono ? 'bono' : 'plata') : null,
      autorizacion: _sacaPlata && _reglas.pideAutorizacion
          ? Autorizacion(
              motivo: _motivoPlata.text.trim(),
              autorizaId: _reglas.pideClave ? _autorizaId : null,
              password: _reglas.pideClave ? _clave.text : '',
            )
          : null,
    );
    setState(() {
      _ocupado = true;
      _error = null;
    });
    final error = await widget.registrar(pedido);
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _error = error;
    });
  }

  // ══════════════════════════════════════════════════════════
  // Pantalla
  // ══════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) => FondoPuntos(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _barra(),
            const SizedBox(height: 12),
            Expanded(
              child: LayoutBuilder(builder: (_, c) {
                final ancho = c.maxWidth;
                final izq = ancho >= 1350 ? 300.0 : 270.0;
                final der = ancho >= 1350 ? 350.0 : 320.0;
                return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: izq, child: _izquierda()),
                  const SizedBox(width: 14),
                  Expanded(child: _centro()),
                  const SizedBox(width: 14),
                  SizedBox(width: der, child: _derecha()),
                ]);
              }),
            ),
          ]),
        ),
      );

  Widget _barra() {
    final v = widget.venta;
    return Row(children: [
      OutlinedButton.icon(
        key: const Key('dvc_volver'),
        onPressed: _ocupado ? null : widget.onVolver,
        icon: const Icon(Icons.arrow_back_rounded, size: 17, color: TPc.verde),
        label: Text('Mostrador', style: fT(13, FontWeight.w800, TPc.verde)),
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          side: const BorderSide(color: TPc.borde),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      const SizedBox(width: 14),
      AvatarDev(_cliente, tam: 36),
      const SizedBox(width: 10),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(_cliente, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(17, FontWeight.w800, TPc.tinta)),
          Text('${_disp.numeroFactura.isEmpty ? v.numeroFactura : _disp.numeroFactura} · '
              '${_disp.separado ? 'pagado' : _disp.cambio ? 'se lo llevó' : 'compró'} ${hace(v.createdAt, widget.ahora)}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, TPc.tintaSuave)),
        ]),
      ),
      const SizedBox(width: 12),
      if (_disp.separado) _pildora('Separado pagado', TPc.tealFondo, TPc.teal, Icons.inventory_2_outlined),
      if (_disp.cambio)
        _pildora(_disp.origen.isEmpty ? 'Se lo llevó en un cambio' : 'Cambio de ${_disp.origen}',
            DV.llevaFondo, DV.lleva, Icons.swap_horiz_rounded),
      if (_disp.aCredito && _disp.saldoPendiente > 0)
        _pildora('A crédito · debe ${pesosT(_disp.saldoPendiente)}', TPc.ambarFondo, TPc.ambar, Icons.account_balance_wallet_outlined),
      if (_disp.pagadoConBono > 0)
        _pildora('Pagó ${pesosT(_disp.pagadoConBono)} con bono', TPc.fondo, TPc.verde, Icons.card_giftcard_rounded),
      const Spacer(),
      TextButton(
        key: const Key('dvc_cancelar'),
        onPressed: _ocupado ? null : widget.onVolver,
        child: Text('Cancelar', style: fT(13, FontWeight.w800, TPc.tintaSuave)),
      ),
    ]);
  }

  Widget _pildora(String t, Color fondo, Color tinta, IconData i) => Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99), border: Border.all(color: tinta.withValues(alpha: .25))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 14, color: tinta),
          const SizedBox(width: 6),
          Text(t, style: fT(12, FontWeight.w800, tinta)),
        ]),
      );

  // ── Izquierda: el recibo y el motivo ──────────────────────

  Widget _izquierda() => ListView(padding: EdgeInsets.zero, children: [
        _recibo(),
        const SizedBox(height: 12),
        _porQue(),
        if (_notaVenta() != null) ...[const SizedBox(height: 12), _notaVenta()!],
      ]);

  Widget _recibo() {
    final total = _disp.productos.fold<double>(0, (s, p) => s + p.precioUnitario * p.cantidadVendida);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        decoration: const BoxDecoration(
          color: DV.papel,
          borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
          border: Border(top: BorderSide(color: DV.papelBorde), left: BorderSide(color: DV.papelBorde), right: BorderSide(color: DV.papelBorde)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.tienda.isNotEmpty)
            Text(widget.tienda.toUpperCase(), textAlign: TextAlign.center, style: fT(13, FontWeight.w800, DV.tintaPapel, espacio: .8)),
          Text('${_disp.numeroFactura.isEmpty ? widget.venta.numeroFactura : _disp.numeroFactura} · ${fechaRecibo(widget.venta.createdAt)}',
              textAlign: TextAlign.center, style: fT(11.5, FontWeight.w600, TPc.tintaSuave, espacio: .3)),
          const SizedBox(height: 10),
          const LineaPunteada(color: DV.papelBorde),
          const SizedBox(height: 8),
          Text('Marca lo que trae el cliente', style: fT(12, FontWeight.w700, TPc.tintaSuave)),
          const SizedBox(height: 6),
          for (final x in _trae) _lineaRecibo(x),
          const SizedBox(height: 4),
          const LineaPunteada(color: DV.papelBorde),
          const SizedBox(height: 7),
          Row(children: [
            Text('TOTAL', style: fT(11.5, FontWeight.w800, DV.tintaPapel, espacio: .5)),
            const Spacer(),
            Text(pesosT(total > 0 ? total : _disp.total), style: fT(13.5, FontWeight.w800, DV.tintaPapel)),
          ]),
        ]),
      ),
      const BordeRecibo(),
    ]);
  }

  Widget _lineaRecibo(LineaTrae x) {
    final p = x.producto;
    final sel = x.cantidad > 0;
    final agotado = p.disponible <= 0;
    return InkWell(
      key: Key('dvc_marcar_${p.productoId}'),
      onTap: agotado ? null : () => _marcar(x),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.fromLTRB(6, 7, 6, 7),
        decoration: BoxDecoration(color: sel ? DV.traeFondo : null, borderRadius: BorderRadius.circular(8),
            border: Border.all(color: sel ? DV.traeBorde : Colors.transparent)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 20,
            height: 20,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: sel ? DV.trae : Colors.white,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: sel ? DV.trae : const Color(0xFFCBD5E1), width: 1.5),
            ),
            child: sel ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.productoNombre, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: fT(13, FontWeight.w800, agotado ? TPc.tintaTenue : TPc.tinta)),
              Text('${cantidadTexto(p.cantidadVendida)} × ${pesosT(p.precioUnitario)}', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
              if (agotado)
                Text('ya lo devolvió', style: fT(11, FontWeight.w700, TPc.tintaTenue))
              else if (sel)
                Text('devuelve ${cantidadTexto(x.cantidad)} de ${cantidadTexto(p.disponible)}', style: fT(11, FontWeight.w800, DV.trae))
              else if (p.yaDevuelta > 0)
                Text('ya devolvió ${cantidadTexto(p.yaDevuelta)}', style: fT(11, FontWeight.w600, TPc.tintaTenue)),
            ]),
          ),
          Text(pesosT(p.precioUnitario * p.cantidadVendida), style: fT(12.5, FontWeight.w700, DV.tintaPapel)),
        ]),
      ),
    );
  }

  Widget _porQue() => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: tarjetaT(radio: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const IconoPropio('cierre_mensaje', tam: 28, fondo: TPc.ambarSuave, radio: 8, sombra: false),
            const SizedBox(width: 9),
            Text('¿Por qué lo trae?', style: fT(14, FontWeight.w800, TPc.tinta)),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in motivosDev)
              InkWell(
                key: Key('dvc_motivo_$m'),
                onTap: () => _elegirMotivo(m),
                borderRadius: BorderRadius.circular(99),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _motivo == m ? DV.trae : Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: _motivo == m ? DV.trae : TPc.ambarBorde, width: 1.4),
                  ),
                  child: Text(m, style: fT(12.5, FontWeight.w700, _motivo == m ? Colors.white : TPc.tinta)),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          Text('NOTA · OPCIONAL', style: fEtiqueta()),
          const SizedBox(height: 5),
          TextField(
            key: const Key('dvc_nota'),
            controller: _nota,
            maxLines: 2,
            minLines: 1,
            style: fT(13, FontWeight.w500, TPc.tinta),
            decoration: _deco('Ej.: se le soltó la piedra, trae la bolsa…'),
          ),
        ]),
      );

  /// Lo que hay que saber de esta venta antes de devolver plata.
  Widget? _notaVenta() {
    final l = <(IconData, String)>[
      if (_disp.separado) (Icons.inventory_2_outlined, 'Es un separado pagado: lo que trae vale lo que pagó por él.'),
      if (_disp.cambio)
        (Icons.swap_horiz_rounded, 'Se lo llevó en un cambio: lo que trae vale lo que costó en ese cambio.'),
      if (_disp.aCredito && _disp.saldoPendiente > 0)
        (Icons.account_balance_wallet_outlined, 'Se vendió a crédito y debe ${pesosT(_disp.saldoPendiente)}: lo que trae abona primero a la deuda.'),
      if (_disp.pagadoConBono > 0)
        (Icons.card_giftcard_rounded, 'Pagó ${pesosT(_disp.pagadoConBono)} con bono: esa parte vuelve a un bono, no en plata.'),
      if (esConsumidorFinal(_disp.clienteNombre) && _reglas.favorEnBono)
        (Icons.person_outline_rounded, 'Se vendió a consumidor final: el bono queda con un código para el que lo traiga.'),
    ];
    if (l.isEmpty) return null;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: TPc.suave, borderRadius: BorderRadius.circular(14), border: Border.all(color: TPc.borde)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('TEN EN CUENTA', style: fEtiqueta()),
        for (final (i, t) in l)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(i, size: 16, color: TPc.verde),
              const SizedBox(width: 8),
              Expanded(child: Text(t, style: fT(12, FontWeight.w500, TPc.tintaSuave))),
            ]),
          ),
      ]),
    );
  }

  // ── Centro: vuelve a la tienda y se lleva ─────────────────

  Widget _centro() => ListView(padding: EdgeInsets.zero, children: [
        _vuelve(),
        const SizedBox(height: 12),
        _seLleva(),
      ]);

  Widget _cabeza(String icono, Color fondoIcono, String titulo, String sub, Color tinta, double total) => Row(children: [
        IconoPropio(icono, tam: 34, fondo: fondoIcono, radio: 10, sombra: false),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: fT(15.5, FontWeight.w800, tinta)),
            Text(sub, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
          ]),
        ),
        Text(pesosT(total), style: fT(17, FontWeight.w800, TPc.tinta)),
      ]);

  Widget _vuelve() {
    final marcadas = _trae.where((x) => x.cantidad > 0).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      decoration: BoxDecoration(color: DV.traeFondo, borderRadius: BorderRadius.circular(16), border: Border.all(color: DV.traeBorde, width: 1.4)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _cabeza('devoluciones', Colors.white, 'Vuelve a la tienda', 'lo que trae el cliente', DV.trae, _cuentas.trae),
        const SizedBox(height: 10),
        if (marcadas.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .7), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Icon(Icons.arrow_back_rounded, size: 18, color: DV.trae),
              const SizedBox(width: 8),
              Expanded(child: Text('Marca en el recibo de la izquierda lo que trae el cliente.', style: fT(12.5, FontWeight.w600, TPc.tintaSuave))),
            ]),
          ),
        for (final x in marcadas) _lineaVuelve(x),
      ]),
    );
  }

  Widget _lineaVuelve(LineaTrae x) {
    final p = x.producto;
    final id = p.productoId;
    Widget estado(bool danado, String t, String sub) {
      final sel = x.danado == danado;
      final col = danado ? TPc.rojo : TPc.verde;
      return Expanded(
        child: InkWell(
          key: Key('dvc_${danado ? 'danado' : 'bien'}_$id'),
          onTap: () => _cambio(() => x.danado = danado),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: sel ? (danado ? TPc.rojoFondo : TPc.fondo) : TPc.suave,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: sel ? col : Colors.transparent, width: 1.5),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: fT(12.5, FontWeight.w800, sel ? col : TPc.tintaSuave)),
              Text(sub, style: fT(11, FontWeight.w500, TPc.tintaTenue)),
            ]),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.productoNombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13.5, FontWeight.w800, TPc.tinta)),
              Text('${pesosT(p.precioUnitario)} c/u', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
            ]),
          ),
          _stepper('dvc_trae_$id', x.cantidad,
              menos: x.cantidad > 1 ? () => _cambio(() => x.cantidad--) : () => _cambio(() => x.cantidad = 0),
              mas: x.cantidad < p.disponible ? () => _cambio(() => x.cantidad++) : null),
          SizedBox(width: 90, child: Text(pesosT(x.subtotal), textAlign: TextAlign.right, style: fT(14, FontWeight.w800, TPc.tinta))),
        ]),
        const SizedBox(height: 9),
        Row(children: [
          estado(false, 'Está bien', 'vuelve a la vitrina'),
          const SizedBox(width: 8),
          estado(true, 'Está dañado', 'va a averías'),
        ]),
      ]),
    );
  }

  Widget _stepper(String k, double n, {VoidCallback? menos, VoidCallback? mas}) {
    Widget b(IconData i, VoidCallback? f, String kk) => InkWell(
          key: Key(kk),
          onTap: f,
          borderRadius: BorderRadius.circular(7),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), border: Border.all(color: TPc.borde)),
            child: Icon(i, size: 15, color: f == null ? TPc.borde : TPc.verde),
          ),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      b(Icons.remove_rounded, menos, '${k}_menos'),
      SizedBox(width: 34, child: Text(cantidadTexto(n), textAlign: TextAlign.center, style: fT(14, FontWeight.w800, TPc.tinta))),
      b(Icons.add_rounded, mas, '${k}_mas'),
    ]);
  }

  Widget _seLleva() {
    final sug = sugeridosAsuPrecio(_catalogo ?? const [], _trae, _lleva);
    final vacio = !_lleva.any((x) => x.cantidad > 0);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      decoration: BoxDecoration(color: DV.llevaFondo, borderRadius: BorderRadius.circular(16), border: Border.all(color: DV.llevaBorde, width: 1.4)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _cabeza('vender', Colors.white, 'Se lleva', 'lo nuevo que escoge', DV.lleva, _tipo == TipoOp.cambio ? _cuentas.lleva : 0),
        const SizedBox(height: 10),
        Container(
          height: 44,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: DV.llevaBorde)),
          child: Row(children: [
            const SizedBox(width: 12),
            const Icon(Icons.search_rounded, size: 19, color: DV.lleva),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const Key('dvc_buscar_prod'),
                controller: _buscaProd,
                onChanged: _buscar,
                onSubmitted: (_) {
                  if (_resProd.length == 1) _agregar(_resProd.first);
                },
                style: fT(13.5, FontWeight.w600, TPc.tinta),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: 'Busca o escanea lo que se va a llevar…',
                  hintStyle: fT(13.5, FontWeight.w500, TPc.tintaTenue),
                ),
              ),
            ),
            if (_buscando)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: DV.lleva)),
              ),
            TextButton(
              key: const Key('dvc_inventario'),
              onPressed: _cargandoCatalogo && _catalogo == null ? null : _abrirInventario,
              child: Text('abre todo el inventario', style: fT(12, FontWeight.w800, DV.lleva)),
            ),
          ]),
        ),
        if (_avisoProd != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_avisoProd!, style: fT(12, FontWeight.w600, TPc.ambar)),
          ),
        if (_resProd.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: DV.llevaBorde)),
            child: Column(children: [
              for (final p in _resProd)
                InkWell(
                  key: Key('dvc_res_${p.id}'),
                  onTap: () => _agregar(p),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(children: [
                      Expanded(child: Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w700, TPc.tinta))),
                      Text(p.stockActual > 0 ? 'quedan ${cantidadTexto(p.stockActual)}' : 'sin unidades',
                          style: fT(11.5, FontWeight.w600, p.stockActual > 0 ? TPc.tintaTenue : TPc.rojo)),
                      const SizedBox(width: 12),
                      Text(pesosT(p.precio), style: fT(13, FontWeight.w800, TPc.tinta)),
                      const SizedBox(width: 8),
                      const Icon(Icons.add_circle_rounded, size: 20, color: DV.llevaVivo),
                    ]),
                  ),
                ),
            ]),
          ),
        const SizedBox(height: 10),
        if (vacio)
          Container(
            key: const Key('dvc_no_lleva'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: DV.llevaBorde),
            ),
            child: Row(children: [
              const IconoPropio('vender', tam: 34, fondo: TPc.fondo, radio: 10, sombra: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('No se lleva nada', style: fT(13.5, FontWeight.w800, TPc.tinta)),
                  Text.rich(TextSpan(style: fT(12, FontWeight.w500, TPc.tintaSuave), children: [
                    const TextSpan(text: 'Por eso es una '),
                    TextSpan(text: 'devolución', style: fT(12, FontWeight.w800, TPc.tinta)),
                    const TextSpan(text: '. Si escoge algo, se vuelve un cambio.'),
                  ])),
                ]),
              ),
            ]),
          ),
        for (final x in _lleva.where((x) => x.cantidad > 0))
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(x.producto.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13.5, FontWeight.w800, TPc.tinta)),
                  Text('${pesosT(x.producto.precio)} · quedan ${cantidadTexto(x.producto.stockActual)}',
                      style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
                ]),
              ),
              _stepper('dvc_lleva_${x.producto.id}', x.cantidad,
                  menos: () => _cambio(() {
                        if (x.cantidad > 1) {
                          x.cantidad--;
                        } else {
                          _lleva.remove(x);
                        }
                      }),
                  mas: x.cantidad < x.producto.stockActual ? () => _cambio(() => x.cantidad++) : null),
              SizedBox(width: 90, child: Text(pesosT(x.subtotal), textAlign: TextAlign.right, style: fT(14, FontWeight.w800, TPc.tinta))),
            ]),
          ),
        if (sug.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(children: [
            Text(vacio ? '¿Y SI SE LLEVA OTRA COSA? · A SU PRECIO' : 'A SU PRECIO', style: fEtiqueta()),
            const SizedBox(width: 8),
            const Expanded(child: LineaPunteada(color: DV.llevaBorde)),
            const SizedBox(width: 8),
            InkWell(
              onTap: _abrirInventario,
              child: Text('Ver todo el inventario →', style: fT(12, FontWeight.w800, DV.lleva)),
            ),
          ]),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (_, c) {
            final cols = c.maxWidth >= 520 ? 2 : 1;
            final w = (c.maxWidth - (cols - 1) * 8) / cols;
            return Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in sug) SizedBox(width: w, child: _sugerido(p)),
            ]);
          }),
        ],
      ]),
    );
  }

  Widget _sugerido(Producto p) => InkWell(
        key: Key('dvc_sug_${p.id}'),
        onTap: () => _agregar(p),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: DV.llevaBorde)),
          child: Row(children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: DV.llevaFondo, borderRadius: BorderRadius.circular(9)),
              child: Text(p.nombre.isEmpty ? '?' : p.nombre[0].toUpperCase(), style: fT(15, FontWeight.w800, DV.lleva)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13, FontWeight.w800, TPc.tinta)),
                Text('${pesosT(p.precio)} · quedan ${cantidadTexto(p.stockActual)}', style: fT(11.5, FontWeight.w500, TPc.tintaTenue)),
              ]),
            ),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: DV.lleva, borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.add_rounded, size: 18, color: Colors.white),
            ),
          ]),
        ),
      );

  // ── Derecha: la balanza ───────────────────────────────────

  Widget _derecha() {
    final c = _cuentas;
    final r = _reparto;
    final prob = _problema;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: tarjetaT(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 10), children: [
            Row(children: [
              Text('LA BALANZA', style: fEtiqueta()),
              const Spacer(),
              Text('baja el lado que pesa más', style: fT(11, FontWeight.w500, TPc.tintaTenue)),
            ]),
            const SizedBox(height: 4),
            Balanza(trae: c.trae, lleva: _tipo == TipoOp.cambio ? c.lleva : 0,
                etiquetaTrae: _tipo == TipoOp.cambio ? 'TRAE' : 'DEVUELVE'),
            const SizedBox(height: 30),
            _resultado(c, r),
            ..._como(r),
          ]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: TPc.fondo))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_error != null)
              Container(
                key: const Key('dvc_error'),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: TPc.rojoFondo, borderRadius: BorderRadius.circular(10), border: Border.all(color: TPc.rojoBorde)),
                child: Text(_error!, style: fT(12, FontWeight.w600, TPc.rojo)),
              ),
            Row(children: [
              const Icon(Icons.print_outlined, size: 17, color: TPc.tintaSuave),
              const SizedBox(width: 8),
              Expanded(child: Text('Imprimir comprobante', style: fT(13, FontWeight.w600, TPc.tintaSuave))),
              Switch(
                key: const Key('dvc_imprimir'),
                value: _imprimir,
                activeThumbColor: Colors.white,
                activeTrackColor: TPc.verdeVivo,
                onChanged: (v) => setState(() => _imprimir = v),
              ),
            ]),
            const SizedBox(height: 4),
            _boton(prob, c, r),
          ]),
        ),
      ]),
    );
  }

  Widget _resultado(CuentasOp c, Reparto r) {
    final nombre = primerNombre(_cliente);
    if (!_hayTrae) {
      return _caja(TPc.suave, TPc.borde, TPc.tintaSuave, 'Todavía no hay nada en la balanza', null,
          'Marca en el recibo lo que trae.');
    }
    if (_cobra) {
      return _caja(TPc.fondo, TPc.bordeFuerte, TPc.verde, '$nombre te paga', c.diferencia, 'la diferencia · entra a la caja',
          key: 'dvc_paga');
    }
    final debe = _tipo == TipoOp.cambio ? math.max(0.0, -c.diferencia) : c.trae;
    if (debe <= 0) {
      return _caja(TPc.fondo, TPc.bordeFuerte, TPc.verde, 'Cambio exacto', null, 'No se mueve plata.', key: 'dvc_exacto');
    }
    final lineas = <String>[
      if (r.aDeuda > 0) '${pesosT(r.aDeuda)} abonan a su deuda',
      if (r.bonoObligado > 0) '${pesosT(r.bonoObligado)} vuelven al bono (pagó con bono)',
    ];
    return _caja(TPc.rojoFondo, TPc.rojoBorde, TPc.rojo, 'Le devuelves', debe,
        [
          _tipo == TipoOp.cambio ? 'lo nuevo vale menos' : 'porque no se lleva nada',
          ...lineas,
        ].join(' · '),
        key: 'dvc_devuelve');
  }

  Widget _caja(Color fondo, Color borde, Color tinta, String titulo, double? monto, String sub, {String? key}) => Container(
        key: key == null ? null : Key(key),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: borde)),
        child: Stack(children: [
          Positioned(right: -10, top: -10, width: 70, height: 70, child: Rayas(tinta.withValues(alpha: .12))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: fT(13.5, FontWeight.w800, tinta)),
              if (monto != null)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(pesosT(monto), style: fT(30, FontWeight.w800, tinta, espacio: -.5)),
                ),
              Text(sub, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
            ]),
          ),
        ]),
      );

  List<Widget> _como(Reparto r) {
    if (!_hayTrae) return const [];
    final out = <Widget>[];
    // Lo que se le debe: plata o bono.
    if (!_cobra && r.libre > 0) {
      final permitidos = _destinosPermitidos;
      out
        ..add(const SizedBox(height: 14))
        ..add(Text('¿CÓMO SE LA DEVUELVES?', style: fEtiqueta()))
        ..add(const SizedBox(height: 6));
      if (permitidos.isEmpty) {
        out.add(_nota2(Icons.block_rounded, TPc.rojo,
            _tipo == TipoOp.cambio
                ? 'En esta tienda el cambio tiene que ser por ${pesosT(_cuentas.trae)} o más: agrega ${pesosT(r.libre)} más.'
                : 'En esta tienda no se devuelve plata. Escoge algo para que se lleve.'));
      } else {
        out.add(_segmentos([
          for (final d in [Destino.plata, Destino.bono])
            if (permitidos.contains(d))
              (d == Destino.plata ? 'En plata' : 'En un bono', _destinoEf == d, () => _cambio(() => _destino = d), 'dvc_destino_${d.name}'),
        ]));
        if (_destinoEf == Destino.plata) {
          out
            ..add(const SizedBox(height: 8))
            ..add(_metodos(['efectivo', 'transferencia']));
        }
        out
          ..add(const SizedBox(height: 8))
          ..add(_reglasTexto());
        if (_sacaPlata && _reglas.pideAutorizacion) out.add(_autorizacion());
      }
    }
    // Lo que paga el cliente.
    if (_cobra) {
      out
        ..add(const SizedBox(height: 14))
        ..add(Text('¿CÓMO PAGA?', style: fEtiqueta()))
        ..add(const SizedBox(height: 6))
        ..add(_metodos(['efectivo', 'transferencia', 'tarjeta']));
      if (_metodo == 'efectivo') out.add(_efectivo());
    }
    return out;
  }

  Widget _segmentos(List<(String, bool, VoidCallback, String)> l) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: TPc.fondo, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          for (final (t, sel, f, k) in l)
            Expanded(
              child: InkWell(
                key: Key(k),
                onTap: f,
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: sel ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: sel ? const [BoxShadow(color: Color(0x14064E3B), blurRadius: 6, offset: Offset(0, 2))] : null,
                  ),
                  child: Text(t, textAlign: TextAlign.center, style: fT(12.5, FontWeight.w800, sel ? TPc.verde : TPc.tintaSuave)),
                ),
              ),
            ),
        ]),
      );

  Widget _metodos(List<String> ms) {
    final cuentas = _cuentasDe(_metodo);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _segmentos([
        for (final m in ms)
          (nombreMetodo(m), _metodo == m, () => _cambio(() {
                _metodo = m;
                _cuentaId = _cuentaUnica(m);
              }), 'dvc_metodo_$m'),
      ]),
      if (_metodo == 'efectivo' && widget.cajaAbierta == false)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _nota2(Icons.lock_outline_rounded, TPc.ambar, 'La caja está cerrada: abre la caja o usa otro medio.'),
        ),
      if (_metodo != 'efectivo') ..._listaCuentas(cuentas),
    ]);
  }

  /// Las cuentas (o datáfonos) del método, siempre a la vista: así se ve
  /// a cuál entra o de cuál sale la plata, aunque haya una sola.
  List<Widget> _listaCuentas(List<CuentaBancaria> cuentas) {
    final tarjeta = _metodo == 'tarjeta';
    final titulo = tarjeta
        ? '¿EN QUÉ DATÁFONO?'
        : _cobra
            ? '¿A QUÉ CUENTA ENTRA?'
            : '¿DE QUÉ CUENTA SALE?';
    if (cuentas.isEmpty) {
      return [
        const SizedBox(height: 8),
        _nota2(Icons.info_outline_rounded, TPc.ambar,
            'No hay ${tarjeta ? 'datáfonos' : 'cuentas'} en Configuración › Cuentas. Igual puedes seguir.'),
      ];
    }
    final sel = _cuentaSel;
    return [
      const SizedBox(height: 10),
      Text(titulo, style: fEtiqueta()),
      const SizedBox(height: 6),
      for (final c in cuentas)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: InkWell(
            key: Key('dvc_cuenta_${c.id}'),
            onTap: () => _cambio(() => _cuentaId = c.id),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              decoration: BoxDecoration(
                color: sel == c.id ? TPc.fondo : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: sel == c.id ? TPc.verde : TPc.borde, width: sel == c.id ? 1.8 : 1.2),
              ),
              child: Row(children: [
                Icon(tarjeta ? Icons.credit_card_rounded : Icons.account_balance_outlined,
                    size: 18, color: sel == c.id ? TPc.verde : TPc.tintaSuave),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: fT(13, FontWeight.w800, sel == c.id ? TPc.verde : TPc.tinta)),
                    Text([c.tipoDisplay, c.numero].where((x) => x.trim().isNotEmpty).join(' · '),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w500, TPc.tintaTenue)),
                  ]),
                ),
                Icon(sel == c.id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    size: 18, color: sel == c.id ? TPc.verde : TPc.borde),
              ]),
            ),
          ),
        ),
    ];
  }

  Widget _efectivo() {
    final monto = _cuentas.diferencia;
    final rec = _recibidoValor;
    final vueltas = rec - monto;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: TPc.bordeFuerte, width: 1.4)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('RECIBES', style: fT(10, FontWeight.w800, TPc.tintaTenue, espacio: .4)),
                TextField(
                  key: const Key('dvc_recibido'),
                  controller: _recibido,
                  inputFormatters: [MilesFormatterSep()],
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {
                    _error = null;
                    _recibidoTocado = true;
                  }),
                  style: fT(16, FontWeight.w800, TPc.tinta),
                  decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, prefixText: r'$',
                      prefixStyle: fT(16, FontWeight.w800, TPc.tinta), hintText: milesSep(monto),
                      hintStyle: fT(16, FontWeight.w600, TPc.tintaTenue)),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
              decoration: BoxDecoration(color: TPc.suave, borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rec > 0 && vueltas < 0 ? 'FALTA' : 'VUELTAS', style: fT(10, FontWeight.w800, TPc.tintaTenue, espacio: .4)),
                Text(rec <= 0 ? '—' : pesosT(vueltas.abs()),
                    key: const Key('dvc_vueltas'),
                    style: fT(16, FontWeight.w800, rec > 0 && vueltas < 0 ? TPc.rojo : TPc.verde)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          for (final (i, v) in [monto, ...billetesSugeridos(monto)].indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: InkWell(
                key: Key('dvc_billete_$i'),
                onTap: () => setState(() {
                  _recibido.text = milesSep(v);
                  _recibidoTocado = true;
                }),
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: rec == v ? TPc.fondo : Colors.white,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: rec == v ? TPc.verde : TPc.borde, width: 1.3),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(i == 0 ? 'Justo' : pesosT(v), style: fT(12, FontWeight.w800, rec == v ? TPc.verde : TPc.tinta)),
                  ),
                ),
              ),
            ),
          ],
        ]),
      ]),
    );
  }

  Widget _reglasTexto() {
    final l = <(IconData, Color, String)>[
      if (_reglas.plataPermitida && !_reglas.pideAutorizacion)
        (Icons.check_rounded, TPc.verde, 'Esta tienda sí devuelve plata.'),
      if (_reglas.pideAutorizacion) (Icons.verified_user_outlined, TPc.ambar, 'Devolver plata necesita autorización.'),
      if (!_reglas.plataPermitida) (Icons.block_rounded, TPc.rojo, 'Esta tienda no devuelve plata.'),
      if (_destinoEf == Destino.bono) (Icons.card_giftcard_rounded, TPc.verde, 'El bono vence en ${_reglas.diasSaldoFavor} días.'),
      if (_destinoEf == Destino.plata && _metodo == 'efectivo') (Icons.payments_outlined, TPc.verde, 'Sale del cajón y queda anotado en la caja.'),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: TPc.bordeFuerte)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, c, t) in l)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(i, size: 15, color: c),
              const SizedBox(width: 7),
              Expanded(child: Text(t, style: fT(12, FontWeight.w500, TPc.tintaSuave))),
            ]),
          ),
      ]),
    );
  }

  Widget _autorizacion() => Padding(
        key: const Key('dvc_autorizacion'),
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('¿POR QUÉ SE DEVUELVE LA PLATA?', style: fEtiqueta()),
          const SizedBox(height: 5),
          TextField(
            key: const Key('dvc_motivo_plata'),
            controller: _motivoPlata,
            onChanged: (_) => setState(() {}),
            style: fT(13, FontWeight.w500, TPc.tinta),
            decoration: _deco('Ej.: producto defectuoso'),
          ),
          if (_reglas.pideClave) ...[
            const SizedBox(height: 8),
            if (_reglas.autorizadores.isEmpty)
              _nota2(Icons.info_outline_rounded, TPc.ambar, 'No hay quién autorice en esta tienda.')
            else
              DropdownButtonFormField<int>(
                key: const Key('dvc_autoriza'),
                initialValue: _autorizaId,
                isExpanded: true,
                decoration: _deco('¿Quién autoriza?'),
                items: [
                  for (final a in _reglas.autorizadores)
                    DropdownMenuItem(value: a.id, child: Text(a.nombre, style: fT(13, FontWeight.w600, TPc.tinta))),
                ],
                onChanged: (v) => setState(() => _autorizaId = v),
              ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('dvc_clave'),
              controller: _clave,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              style: fT(13, FontWeight.w500, TPc.tinta),
              decoration: _deco('Contraseña de quien autoriza'),
            ),
          ],
        ]),
      );

  Widget _nota2(IconData i, Color c, String t) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(i, size: 15, color: c),
        const SizedBox(width: 7),
        Expanded(child: Text(t, style: fT(12, FontWeight.w600, c))),
      ]);

  Widget _boton(String? prob, CuentasOp c, Reparto r) {
    final listo = prob == null && !_ocupado;
    final devuelvePlata = _sacaPlata;
    final String texto;
    if (prob != null) {
      texto = prob;
    } else if (_cobra) {
      texto = 'Cobrar ${pesosT(c.diferencia)} y cambiar';
    } else if (devuelvePlata) {
      texto = _tipo == TipoOp.cambio ? 'Cambiar y devolver ${pesosT(r.plata)}' : 'Devolver ${pesosT(r.plata)}';
    } else if (r.aBono > 0) {
      texto = _tipo == TipoOp.cambio ? 'Cambiar y dejar ${pesosT(r.aBono)} en bono' : 'Dejar ${pesosT(r.aBono)} en un bono';
    } else if (r.aDeuda > 0) {
      texto = 'Abonar ${pesosT(r.aDeuda)} a su deuda';
    } else {
      texto = 'Hacer el cambio';
    }
    final colores = devuelvePlata
        ? const [Color(0xFFBE123C), Color(0xFFE11D48)]
        : const [Color(0xFF047857), Color(0xFF10B981)];
    return Opacity(
      opacity: listo ? 1 : .55,
      child: InkWell(
        key: const Key('dvc_registrar'),
        onTap: listo ? _registrar : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: listo ? LinearGradient(colors: colores) : null,
            color: listo ? null : const Color(0xFFE2E8F0),
            borderRadius: BorderRadius.circular(14),
          ),
          child: _ocupado
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (listo) ...[const Icon(Icons.check_rounded, size: 19, color: Colors.white), const SizedBox(width: 8)],
                  Flexible(
                    child: Text(texto, textAlign: TextAlign.center,
                        style: fT(listo ? 15 : 13, FontWeight.w800, listo ? Colors.white : TPc.tintaSuave)),
                  ),
                ]),
        ),
      ),
    );
  }

  InputDecoration _deco(String hint) => InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: fT(12.5, FontWeight.w500, TPc.tintaTenue),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: TPc.borde)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: TPc.borde)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: TPc.verdeVivo, width: 1.5)),
      );
}
