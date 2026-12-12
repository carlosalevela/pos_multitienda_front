// lib/screens/separados/pc/nuevo_separado_pc.dart
//
// Nuevo separado en el computador, en una sola ventana ancha:
//   izquierda → lo que se separa (llega del carrito; se busca o escanea más)
//   derecha   → el cliente, hasta cuándo se guarda y el abono, con el resumen
// Mientras falte algo, el botón de abajo dice qué falta. El precio no se
// edita: es el del carrito (normal, por mayor o el que puso el cajero).
// No habla con el servidor: usa los servicios que le pasan (así se prueba).

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/cliente.dart';
import '../../../models/cuenta_bancaria.dart';
import '../../../models/item_carrito.dart';
import '../../../models/producto.dart';
import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show cf;
import '../../compras/pc/estilo_pc.dart' show EP;
import '../../pos/pc/cliente_pos_reglas.dart' show datosCliente, inicialDe;
import '../calendario_sep.dart';
import '../movil/hojas_separado_movil.dart' show MilesFormatterSep, cuentasDeMetodo, leerPesosSep, milesSep;
import '../movil/separados_reglas.dart';
import '../recibo_separado.dart' show CopiasSep, CopiasSepX;

class PedidoSepPc {
  final Cliente cliente;
  final List<ItemCarrito> lineas;
  final DateTime fecha;
  final double abono;
  final String metodo;
  final int? cuentaId;
  final CopiasSep copias;
  const PedidoSepPc({required this.cliente, required this.lineas, required this.fecha, required this.abono,
      required this.metodo, this.cuentaId, this.copias = CopiasSep.cliente});

  double get total => lineas.fold(0, (s, l) => s + l.subtotal);

  Map<String, dynamic> datos(int tiendaId) => {
        'tienda': tiendaId,
        'cliente': cliente.id,
        'fecha_limite': fechaApi(fecha),
        'detalles': [
          for (final l in lineas)
            {
              'producto': l.producto.id,
              'nombre_libre': l.producto.nombre,
              'cantidad': l.cantidad,
              'precio_unitario': l.precioUnitario,
            },
        ],
        'abono_inicial': abono,
        'metodo_pago': metodo,
        if (metodo != 'efectivo' && cuentaId != null) 'cuenta_destino': cuentaId,
      };
}

class ServiciosSepPc {
  final Future<List<Producto>> Function(String q) buscarProductos;
  /// Lo escaneado: solo el código exacto.
  final Future<List<Producto>> Function(String codigo) porCodigo;
  /// Abre «¿A nombre de quién?»; devuelve el elegido o null.
  final Future<Cliente?> Function(BuildContext context) cambiarCliente;
  /// null si quedó creado; si no, el error para mostrar.
  final Future<String?> Function(PedidoSepPc p) crear;
  const ServiciosSepPc({required this.buscarProductos, required this.porCodigo,
      required this.cambiarCliente, required this.crear});
}

/// Copia de lo del carrito: lo que se cambie aquí no toca el carrito.
ItemCarrito copiaLinea(ItemCarrito i) => ItemCarrito(
    producto: i.producto, cantidad: i.cantidad, descuento: i.descuento, mayoreoManual: i.mayoreoManual)
  ..precioPersonalizado = i.precioPersonalizado;

/// Qué falta para separar (sin punto final, va en el botón). null = listo.
String? problemaSepPc({required List<ItemCarrito> lineas, required DateTime? fecha, required DateTime hoy,
    required double abono, required String metodo, bool? cajaAbierta, bool faltaCuenta = false}) {
  if (lineas.isEmpty) return 'Agrega al menos un producto';
  for (final l in lineas) {
    if (l.producto.stockActual <= 0) return '${l.producto.nombre} no tiene stock';
    if (l.cantidad > l.producto.stockActual) {
      return 'De ${l.producto.nombre} solo quedan ${cantidadTexto(l.producto.stockActual)}';
    }
  }
  if (abono <= 0 && fecha != null) return 'Falta el abono inicial';
  final total = lineas.fold<double>(0, (s, l) => s + l.subtotal);
  final p = problemaNuevo(3, fecha: fecha, abono: abono, total: total, hoy: hoy, metodo: metodo,
      cajaAbierta: cajaAbierta, faltaCuenta: faltaCuenta);
  return p?.replaceAll(RegExp(r'\.$'), '');
}

Future<bool> abrirNuevoSeparadoPc(BuildContext context, {required Cliente cliente,
    required List<ItemCarrito> carrito, required ServiciosSepPc servicios, List<CuentaBancaria> cuentas = const [],
    bool? cajaAbierta, DateTime? fechaInicial, Stream<String>? escaneos, DateTime? hoy,
    CopiasSep copias = CopiasSep.cliente}) async {
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x6B061E14),
    builder: (_) => NuevoSeparadoPc(cliente: cliente, lineas: [for (final i in carrito) copiaLinea(i)],
        servicios: servicios, cuentas: cuentas, cajaAbierta: cajaAbierta, fechaInicial: fechaInicial,
        escaneos: escaneos, hoy: hoy, copias: copias),
  );
  return r == true;
}

class NuevoSeparadoPc extends StatefulWidget {
  final Cliente cliente;
  final List<ItemCarrito> lineas;
  final ServiciosSepPc servicios;
  final List<CuentaBancaria> cuentas;
  final bool? cajaAbierta;
  final DateTime? fechaInicial;
  final Stream<String>? escaneos;
  final DateTime? hoy;
  final CopiasSep copias;
  const NuevoSeparadoPc({super.key, required this.cliente, required this.lineas, required this.servicios,
      this.cuentas = const [], this.cajaAbierta, this.fechaInicial, this.escaneos, this.hoy,
      this.copias = CopiasSep.cliente});

  @override
  State<NuevoSeparadoPc> createState() => _NuevoSeparadoPcState();
}

class _NuevoSeparadoPcState extends State<NuevoSeparadoPc> {
  late Cliente _cliente = widget.cliente;
  late final List<ItemCarrito> _lineas = widget.lineas;

  // Buscar producto
  final _q = TextEditingController();
  final _qFoco = FocusNode();
  List<Producto> _resultados = [];
  bool _buscando = false;
  int _pedido = 0;
  Timer? _espera;
  String? _avisoProducto;
  StreamSubscription<String>? _scan;

  // Fecha
  late int? _plazo = widget.fechaInicial == null ? 30 : null;
  late DateTime _fecha = widget.fechaInicial ?? fechaPlazo(_hoy, 30);
  final _otraKey = GlobalKey();

  // Abono
  final _abono = TextEditingController();
  late String _metodo = widget.cajaAbierta == false ? 'transferencia' : 'efectivo';
  int? _cuenta;
  late CopiasSep _copias = widget.copias;
  bool _ocupado = false;
  String? _errorServidor;

  DateTime get _hoy => widget.hoy ?? DateTime.now();
  double get _total => _lineas.fold(0, (s, l) => s + l.subtotal);
  double get _abonoValor => leerPesosSep(_abono.text);
  int get _unidades => _lineas.fold(0, (s, l) => s + l.cantidad);
  bool get _faltaCuenta =>
      _metodo != 'efectivo' && _cuenta == null && cuentasDeMetodo(widget.cuentas, _metodo).isNotEmpty;

  String? get _problema => problemaSepPc(lineas: _lineas, fecha: _fecha, hoy: _hoy, abono: _abonoValor,
      metodo: _metodo, cajaAbierta: widget.cajaAbierta, faltaCuenta: _faltaCuenta);

  @override
  void initState() {
    super.initState();
    _ponerCuenta();
    _scan = widget.escaneos?.listen(_escaneado);
  }

  @override
  void dispose() {
    _scan?.cancel();
    _espera?.cancel();
    _q.dispose();
    _qFoco.dispose();
    _abono.dispose();
    super.dispose();
  }

  void _ponerCuenta() {
    final l = cuentasDeMetodo(widget.cuentas, _metodo);
    _cuenta = l.length == 1 ? l.first.id : null;
  }

  // ── Productos ──

  void _agregar(Producto p) {
    final i = _lineas.indexWhere((l) => l.producto.id == p.id);
    setState(() {
      _avisoProducto = null;
      if (p.stockActual <= 0) {
        _avisoProducto = '${p.nombre} no tiene stock en esta tienda.';
      } else if (i >= 0) {
        if (_lineas[i].cantidad < _lineas[i].producto.stockActual) {
          _lineas[i].cantidad++;
        } else {
          _avisoProducto = 'De ${p.nombre} quedan ${cantidadTexto(p.stockActual)}.';
        }
      } else {
        _lineas.add(ItemCarrito(producto: p));
      }
      _q.clear();
      _resultados = [];
    });
  }

  void _cantidad(ItemCarrito l, int d) => setState(() {
        _avisoProducto = null;
        final n = l.cantidad + d;
        if (n < 1) return;
        if (d > 0 && n > l.producto.stockActual) {
          _avisoProducto = 'De ${l.producto.nombre} quedan ${cantidadTexto(l.producto.stockActual)}.';
          return;
        }
        l.cantidad = n;
      });

  void _quitar(ItemCarrito l) => setState(() {
        _lineas.remove(l);
        _avisoProducto = null;
      });

  void _escribio(String t) {
    _espera?.cancel();
    final q = t.trim();
    if (q.isEmpty) {
      setState(() => _resultados = []);
      return;
    }
    _espera = Timer(const Duration(milliseconds: 250), () => _buscar(q));
    setState(() {});
  }

  Future<void> _buscar(String q) async {
    final n = ++_pedido;
    setState(() => _buscando = true);
    List<Producto> l;
    try {
      l = await widget.servicios.buscarProductos(q);
    } catch (_) {
      l = [];
    }
    if (!mounted || n != _pedido) return;
    setState(() {
      _resultados = l.take(6).toList();
      _buscando = false;
    });
  }

  Future<void> _escaneado(String codigo) async {
    if (!mounted || _ocupado) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final l = await widget.servicios.porCodigo(codigo.trim());
    if (!mounted) return;
    if (l.isEmpty) {
      setState(() => _avisoProducto = 'Ningún producto con el código «$codigo».');
    } else if (l.length == 1) {
      _agregar(l.first);
    } else {
      setState(() {
        _q.text = codigo;
        _resultados = l;
        _avisoProducto = 'Varios productos tienen ese código: elige cuál.';
      });
    }
  }

  // ── Cliente y fecha ──

  Future<void> _cambiarCliente() async {
    final c = await widget.servicios.cambiarCliente(context);
    if (c != null && mounted) setState(() => _cliente = c);
  }

  Future<void> _otraFecha() async {
    final box = _otraKey.currentContext?.findRenderObject() as RenderBox?;
    final ancla = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    final f = await elegirFechaSep(context, hoy: _hoy, inicial: _fecha, ancla: ancla);
    if (f != null && mounted) {
      setState(() {
        _fecha = f;
        _plazo = plazosDias.firstWhere((d) => fechaPlazo(_hoy, d) == soloDia(f), orElse: () => -1);
        if (_plazo == -1) _plazo = null;
      });
    }
  }

  // ── Guardar ──

  Future<void> _separar() async {
    if (_problema != null || _ocupado) return;
    setState(() {
      _ocupado = true;
      _errorServidor = null;
    });
    final error = await widget.servicios.crear(PedidoSepPc(
      cliente: _cliente, lineas: _lineas, fecha: _fecha, abono: _abonoValor, metodo: _metodo,
      cuentaId: _metodo == 'efectivo' ? null : _cuenta, copias: _copias,
    ));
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

  // ── Pantalla ──

  @override
  Widget build(BuildContext context) {
    final pantalla = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: EP.blanco,
      surfaceTintColor: EP.blanco,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 1080, maxHeight: pantalla.height * .92),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _encabezado(),
          Flexible(
            child: LayoutBuilder(builder: (_, c) {
              if (c.maxWidth < 820) {
                return SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _izquierda(scroll: false),
                    Container(color: EP.grisFondo, child: _derecha()),
                  ]),
                );
              }
              return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(flex: 125, child: _izquierda(scroll: true)),
                const VerticalDivider(width: 1, color: EP.borde),
                Expanded(flex: 100, child: Container(color: EP.grisFondo,
                    child: SingleChildScrollView(child: _derecha()))),
              ]);
            }),
          ),
          _pie(),
        ]),
      ),
    );
  }

  Widget _encabezado() => Container(
        padding: const EdgeInsets.fromLTRB(22, 16, 18, 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: EP.borde))),
        child: Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(color: EP.verdeFondo, borderRadius: BorderRadius.circular(11)),
            child: const Icon(Icons.bookmark_add_rounded, size: 20, color: EP.verde),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Nuevo separado', style: cf(size: 17, w: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('Los productos salen del stock y quedan apartados para ${nombreCorto(_cliente.nombreCompleto)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12, color: EP.gris)),
          ])),
          IconButton(
            key: const Key('sp_cerrar'),
            tooltip: 'Cerrar',
            onPressed: _ocupado ? null : () => Navigator.of(context).pop(false),
            style: IconButton.styleFrom(backgroundColor: EP.grisFondo),
            icon: const Icon(Icons.close_rounded, size: 18, color: EP.gris),
          ),
        ]),
      );

  // Izquierda: productos
  Widget _izquierda({required bool scroll}) {
    final tabla = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _buscador(),
      if (_avisoProducto != null) ...[
        const SizedBox(height: 8),
        _aviso(_avisoProducto!, key: 'sp_aviso_producto'),
      ],
      const SizedBox(height: 12),
      _filaTitulos(),
      if (_lineas.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 30),
          child: Text('Busca o escanea lo que va a separar.', textAlign: TextAlign.center,
              style: cf(size: 13, color: EP.gris)),
        ),
      for (final l in _lineas) _filaLinea(l),
    ]);
    final total = Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: EP.tinta, width: 2))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text(
            '${plural(_lineas.length, 'producto', 'productos')} · ${plural(_unidades, 'unidad', 'unidades')}',
            style: cf(size: 13, w: FontWeight.w600, color: EP.gris))),
        Text(pesosCO(_total), key: const Key('sp_total'), style: cf(size: 22, w: FontWeight.w800)),
      ]),
    );
    final cuerpo = Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
      child: scroll
          ? Column(children: [Expanded(child: SingleChildScrollView(child: tabla)), total])
          : Column(children: [tabla, total]),
    );
    return cuerpo;
  }

  Widget _buscador() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          key: const Key('sp_buscar'),
          controller: _q,
          focusNode: _qFoco,
          onChanged: _escribio,
          onSubmitted: (_) {
            if (_resultados.isNotEmpty) _agregar(_resultados.first);
            _qFoco.requestFocus();
          },
          style: cf(size: 14, w: FontWeight.w600),
          decoration: _deco('Buscar o escanear otro producto…', icono: Icons.search_rounded,
              sufijo: _buscando
                  ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 14, height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: EP.verde)))
                  : _q.text.isEmpty
                      ? null
                      : IconButton(onPressed: () => setState(() { _q.clear(); _resultados = []; }),
                          icon: const Icon(Icons.close_rounded, size: 17, color: EP.gris3))),
        ),
        if (_q.text.trim().isNotEmpty && !_buscando)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(12),
                border: Border.all(color: EP.borde),
                boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4))]),
            child: _resultados.isEmpty
                ? Padding(padding: const EdgeInsets.all(14),
                    child: Text('Sin resultados para «${_q.text.trim()}».', style: cf(size: 13, color: EP.gris)))
                : Column(children: [
                    for (final p in _resultados) _resultado(p),
                  ]),
          ),
      ]);

  Widget _resultado(Producto p) {
    final sin = p.stockActual <= 0;
    return InkWell(
      key: Key('sp_res_${p.id}'),
      onTap: sin ? null : () => _agregar(p),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: cf(size: 13.5, w: FontWeight.w700, color: sin ? EP.gris3 : EP.tinta)),
            Text(sin ? 'Sin stock' : '${p.categoria} · quedan ${cantidadTexto(p.stockActual)}',
                style: cf(size: 11.5, color: sin ? EP.rojo : EP.gris)),
          ])),
          Text(pesosCO(p.precio), style: cf(size: 13.5, w: FontWeight.w800, color: sin ? EP.gris3 : EP.tinta)),
          const SizedBox(width: 10),
          Icon(Icons.add_circle_outline_rounded, size: 18, color: sin ? EP.borde : EP.verde),
        ]),
      ),
    );
  }

  Widget _filaTitulos() {
    Widget t(String s, {TextAlign a = TextAlign.left}) =>
        Text(s.toUpperCase(), textAlign: a, style: cf(size: 10.5, w: FontWeight.w800, color: EP.gris3, ls: .5));
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Row(children: [
        Expanded(flex: 5, child: t('Producto')),
        SizedBox(width: 112, child: t('Cantidad')),
        Expanded(flex: 2, child: t('Precio', a: TextAlign.right)),
        Expanded(flex: 2, child: t('Subtotal', a: TextAlign.right)),
        const SizedBox(width: 36),
      ]),
    );
  }

  Widget _filaLinea(ItemCarrito l) {
    final p = l.producto;
    final pocas = p.stockActual > 0 && p.stockMinimo > 0 && p.stockActual <= p.stockMinimo;
    final pasa = l.cantidad > p.stockActual;
    final quedan = p.stockActual <= 0 ? 'sin stock' : 'quedan ${cantidadTexto(p.stockActual)}';
    return Container(
      key: Key('sp_linea_${p.id}'),
      padding: const EdgeInsets.fromLTRB(8, 10, 0, 10),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: EP.linea))),
      child: Row(children: [
        Expanded(flex: 5, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: cf(size: 13.5, w: FontWeight.w700)),
          const SizedBox(height: 2),
          Text.rich(TextSpan(style: cf(size: 11.5, color: EP.gris), children: [
            if (p.categoria.trim().isNotEmpty) TextSpan(text: '${p.categoria} · '),
            TextSpan(text: quedan, style: cf(size: 11.5, w: (pocas || pasa) ? FontWeight.w700 : FontWeight.w500,
                color: pasa || p.stockActual <= 0 ? EP.rojo : pocas ? EP.ambar : EP.gris)),
            if (l.aplicaMayoreo && l.precioPersonalizado == null)
              TextSpan(text: ' · por mayor', style: cf(size: 11.5, w: FontWeight.w700, color: EP.verde)),
          ])),
        ])),
        SizedBox(width: 112, child: Row(children: [
          _botonCant(Icons.remove_rounded, 'sp_menos_${p.id}', l.cantidad > 1 ? () => _cantidad(l, -1) : null),
          SizedBox(width: 34, child: Text('${l.cantidad}', key: Key('sp_cant_${p.id}'), textAlign: TextAlign.center,
              style: cf(size: 14, w: FontWeight.w800))),
          _botonCant(Icons.add_rounded, 'sp_mas_${p.id}', l.cantidad < p.stockActual ? () => _cantidad(l, 1) : null),
        ])),
        Expanded(flex: 2, child: Text(pesosCO(l.precioUnitario), textAlign: TextAlign.right, style: cf(size: 13.5))),
        Expanded(flex: 2, child: Text(pesosCO(l.subtotal), textAlign: TextAlign.right,
            style: cf(size: 13.5, w: FontWeight.w800))),
        SizedBox(width: 36, child: IconButton(
          key: Key('sp_quitar_${p.id}'),
          tooltip: 'Quitar',
          onPressed: () => _quitar(l),
          icon: const Icon(Icons.close_rounded, size: 17, color: EP.gris3),
        )),
      ]),
    );
  }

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

  // Derecha: cliente, fecha, abono
  Widget _derecha() {
    final s = _cliente.saldos;
    final extra = s != null && s.separadosActivos > 0
        ? ' · ${plural(s.separadosActivos, 'separado abierto', 'separados abiertos')}'
        : '';
    final cuentas = cuentasDeMetodo(widget.cuentas, _metodo);
    final queda = _total - _abonoValor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _rotulo('Cliente'),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(12), border: Border.all(color: EP.borde)),
          child: Row(children: [
            CircleAvatar(radius: 19, backgroundColor: EP.verdeFondo,
                child: Text(inicialDe(_cliente), style: cf(size: 14, w: FontWeight.w800, color: EP.verde))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_cliente.nombreCompleto, key: const Key('sp_cliente'), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: cf(size: 14, w: FontWeight.w700)),
              Text('${datosCliente(_cliente)}$extra', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: cf(size: 11.5, color: EP.gris)),
            ])),
            TextButton(
              key: const Key('sp_cambiar_cliente'),
              onPressed: _ocupado ? null : _cambiarCliente,
              child: Text('Cambiar', style: cf(size: 12.5, w: FontWeight.w700, color: EP.verde)),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        _rotulo('¿Hasta cuándo lo guardamos?'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final d in plazosDias)
            _chip('$d días', _plazo == d, key: 'sp_plazo_$d', () => setState(() {
              _plazo = d;
              _fecha = fechaPlazo(_hoy, d);
            })),
          KeyedSubtree(key: _otraKey,
              child: _chip('Otra fecha', _plazo == null, key: 'sp_otra_fecha', _otraFecha, icono: Icons.event_rounded)),
        ]),
        const SizedBox(height: 8),
        Text.rich(key: const Key('sp_vence'), TextSpan(style: cf(size: 13), children: [
          const TextSpan(text: 'Vence el '),
          TextSpan(text: fechaLarga(_fecha), style: cf(size: 13, w: FontWeight.w800)),
          TextSpan(text: ' · ${enCuantosDias(_fecha, _hoy)}', style: cf(size: 13, color: EP.gris)),
        ])),
        const SizedBox(height: 18),
        _rotulo('Abono inicial'),
        TextField(
          key: const Key('sp_abono'),
          controller: _abono,
          keyboardType: TextInputType.number,
          inputFormatters: [MilesFormatterSep()],
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _separar(),
          style: cf(size: 20, w: FontWeight.w800),
          decoration: _deco('0', prefijo: '\$ '),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (t, v) in abonosIniciales(_total))
            _chip(t, _abonoValor == v, key: 'sp_abono_${v.round()}', () => setState(() => _abono.text = milesSep(v))),
        ]),
        const SizedBox(height: 12),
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
          Text('No hay caja abierta: el efectivo no se puede recibir.', style: cf(size: 11.5, color: EP.ambar)),
        ],
        if (cuentas.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('¿A qué cuenta?', style: cf(size: 12, w: FontWeight.w600, color: EP.gris)),
            for (final c in cuentas)
              _chip(c.nombre, _cuenta == c.id, key: 'sp_cuenta_${c.id}', () => setState(() => _cuenta = c.id)),
          ]),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(12), border: Border.all(color: EP.borde)),
          child: Column(children: [
            _kv('Total', pesosCO(_total)),
            _kv('Abona hoy', pesosCO(_abonoValor)),
            const Divider(height: 14, color: EP.borde),
            _kv(queda >= 0 ? 'Le queda por pagar' : 'Es más que el total', pesosCO(queda.abs()),
                fuerte: true, key: 'sp_queda'),
          ]),
        ),
        if (_errorServidor != null) ...[
          const SizedBox(height: 12),
          _aviso(_errorServidor!, rojo: true, key: 'sp_error'),
        ],
      ]),
    );
  }

  Widget _metodoBtn(String m, String t, IconData i) {
    final on = _metodo == m;
    final bloqueado = m == 'efectivo' && widget.cajaAbierta == false;
    return InkWell(
      key: Key('sp_metodo_$m'),
      borderRadius: BorderRadius.circular(10),
      onTap: bloqueado ? null : () => setState(() {
        _metodo = m;
        _ponerCuenta();
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: on ? EP.verdeFondo : EP.blanco,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: on ? EP.verde : EP.borde, width: 1.5),
        ),
        child: Column(children: [
          Icon(i, size: 18, color: bloqueado ? EP.borde : on ? EP.verde : EP.gris),
          const SizedBox(height: 3),
          Text(t, style: cf(size: 12, w: FontWeight.w700, color: bloqueado ? EP.gris3 : on ? EP.verde : EP.gris)),
        ]),
      ),
    );
  }

  Widget _pie() {
    final problema = _problema;
    final listo = problema == null && !_ocupado;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 22, 10),
      decoration: const BoxDecoration(color: EP.grisFondo, border: Border(top: BorderSide(color: EP.borde))),
      child: Row(children: [
        Text('Recibo', style: cf(size: 12.5, w: FontWeight.w700, color: EP.gris)),
        const SizedBox(width: 8),
        Flexible(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: EP.borde, width: 1.5)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final c in CopiasSep.values)
                  InkWell(
                    key: Key('sp_copias_${c.name}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _copias = c),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(color: _copias == c ? EP.verde : Colors.transparent,
                          borderRadius: BorderRadius.circular(8)),
                      child: Text(c.texto, style: cf(size: 12.5, w: FontWeight.w700,
                          color: _copias == c ? Colors.white : EP.gris)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Spacer(),
        TextButton(onPressed: _ocupado ? null : () => Navigator.of(context).pop(false),
            child: Text('Cancelar', style: cf(size: 13.5, w: FontWeight.w600, color: EP.gris))),
        const SizedBox(width: 6),
        FilledButton.icon(
          key: const Key('sp_separar'),
          onPressed: listo ? _separar : null,
          style: FilledButton.styleFrom(
            backgroundColor: EP.verde,
            disabledBackgroundColor: EP.borde,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          icon: _ocupado
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Icon(problema == null ? Icons.bookmark_added_rounded : Icons.info_outline_rounded, size: 18,
                  color: listo ? Colors.white : EP.gris),
          label: Text(problema ?? 'Separar · abona ${pesosCO(_abonoValor)}',
              style: cf(size: 13.5, w: FontWeight.w700, color: listo ? Colors.white : EP.gris)),
        ),
      ]),
    );
  }

  // ── Piezas ──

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

  Widget _kv(String k, String v, {bool fuerte = false, String? key}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k, style: cf(size: 13, w: fuerte ? FontWeight.w700 : FontWeight.w500,
              color: fuerte ? EP.tinta : EP.gris))),
          Text(v, key: key == null ? null : Key(key),
              style: cf(size: fuerte ? 17 : 13.5, w: FontWeight.w800, color: fuerte ? EP.rojo : EP.tinta)),
        ]),
      );

  Widget _aviso(String t, {bool rojo = false, required String key}) => Container(
        key: Key(key),
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        decoration: BoxDecoration(color: rojo ? EP.rojoFondo : EP.ambarFondo, borderRadius: BorderRadius.circular(10)),
        child: Text(t, style: cf(size: 12.5, color: rojo ? EP.rojo : EP.ambar, h: 1.4)),
      );

  InputDecoration _deco(String hint, {IconData? icono, Widget? sufijo, String? prefijo}) => InputDecoration(
        hintText: hint,
        hintStyle: cf(size: 13.5, color: EP.gris3),
        isDense: true,
        filled: true,
        fillColor: EP.blanco,
        prefixText: prefijo,
        prefixStyle: cf(size: 18, w: FontWeight.w800, color: EP.gris),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        prefixIcon: icono == null ? null : Icon(icono, size: 18, color: EP.verde),
        suffixIcon: sufijo,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: EP.borde, width: 1.5)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: EP.borde, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: EP.verde, width: 2)),
      );
}
