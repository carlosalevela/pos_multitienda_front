import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../models/venta_model.dart';
import '../../../models/producto.dart';
import '../../../models/cliente.dart';
import '../../../models/devolucion_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/config_provider.dart';
import '../../../providers/devoluciones_provider.dart';
import '../../../services/venta_service.dart';
import '../../../services/inventario_service.dart';
import '../../../services/cliente_service.dart';
import '../../../services/thermal_printer_service.dart';
import '../../../services/windows_printer_service.dart';
import '../../../services/devoluciones_service.dart';
import '../movil/devoluciones_reglas.dart'
    show CuentasOp, Destino, Reparto, TipoOp, motivosPlata, problemaDestino, repartir;

const _kGreen     = Color(0xFF006C49);
const _kMintLight = Color(0xFFE8FFF4);
const _kSurface   = Color(0xFFF7F9FB);
const _kText      = Color(0xFF191C1E);
const _kTextMuted = Color(0xFF76777D);
const _kBorder    = Color(0xFFE0E3E5);
const _kOrange    = Color(0xFFF59E0B);

// ─────────────────────────────────────────────────────────────────────────────
//  DevolucionFormSheet
// ─────────────────────────────────────────────────────────────────────────────

class DevolucionFormSheet extends StatefulWidget {
  final void Function(DevolucionModel?) onCreada;
  final String? initialNumeroOrden;

  const DevolucionFormSheet({
    super.key,
    required this.onCreada,
    this.initialNumeroOrden,
  });

  static void show(
    BuildContext context, {
    required void Function(DevolucionModel?) onCreada,
    String? initialNumeroOrden,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DevolucionFormSheet(
        onCreada: onCreada,
        initialNumeroOrden: initialNumeroOrden,
      ),
    );
  }

  @override
  State<DevolucionFormSheet> createState() => _DevolucionFormSheetState();
}

class _DevolucionFormSheetState extends State<DevolucionFormSheet> {
  // ── Servicios ─────────────────────────────────────────
  final _ventaService   = VentaService();
  final _inventarioSvc  = InventarioService();
  final _clienteService = ClienteService();

  // ── Controladores ─────────────────────────────────────
  final _formKey            = GlobalKey<FormState>();
  final _obsCtrl            = TextEditingController();
  final _busquedaCtrl       = TextEditingController();
  final _clienteCtrl        = TextEditingController();
  final _montoRecibidoCtrl  = TextEditingController();

  // ── Opciones de método ────────────────────────────────
  static const _metodos = [
    ('efectivo',      'Efectivo',       Icons.payments_rounded),
    ('transferencia', 'Transferencia',  Icons.swap_horiz_rounded),
    ('tarjeta',       'Tarjeta',        Icons.credit_card_rounded),
    ('nota_credito',  'Nota Crédito',   Icons.article_rounded),
  ];

  // ── Estado ────────────────────────────────────────────
  String _metodoPago            = 'efectivo';
  String _tipoOperacion         = 'devolucion';
  String _metodoPagoDiferencia  = 'efectivo';
  String _motivoCambio          = 'gusto'; // 'gusto' | 'averia'
  int?   _cuentaSeleccionadaId;

  // ── Regla de la tienda (plata, saldo a favor, autorización) ──
  ReglasDevolucion _reglas = const ReglasDevolucion();
  Destino? _destino;
  final _motivoPlataCtrl = TextEditingController();
  final _claveCtrl       = TextEditingController();
  int? _autorizaId;

  // ── Cuenta destino ────────────────────────────────────

  /// Cuentas que aplican a un método. Mismo criterio que el selector.
  List<dynamic> _cuentasDe(String metodo) {
    if (metodo != 'transferencia' && metodo != 'tarjeta') return const [];
    return context
        .read<ConfigProvider>()
        .cuentas
        .where((c) =>
            metodo == 'tarjeta' ? c.tipo == 'tarjeta' : c.tipo != 'tarjeta')
        .toList();
  }

  /// Si hay UNA sola cuenta para ese método, se elige sola. Con dos del
  /// mismo tipo no dispara y la validación obliga a elegir.
  int? _cuentaPorDefecto(String metodo) {
    final cs = _cuentasDe(metodo);
    return cs.length == 1 ? cs.first.id : null;
  }

  /// Método que realmente mueve la plata (null si no se mueve plata).
  String? get _metodoQueMueve {
    if (_tipoOperacion == 'cambio') {
      return (_saldoPendiente > 0 || _reparto.plata > 0) ? _metodoPagoDiferencia : null;
    }
    return _reparto.plata > 0 ? _metodoPago : null;
  }

  /// Falta decir a qué cuenta entró o salió el dinero.
  bool get _faltaCuenta {
    final m = _metodoQueMueve;
    return m != null && _cuentaSeleccionadaId == null && _cuentasDe(m).isNotEmpty;
  }
  bool   _guardando             = false;
  bool   _cargandoVenta         = false;

  // ── Venta seleccionada ────────────────────────────────
  VentaResumenModel?    _ventaSel;
  VentaDisponibleModel? _ventaDisp;
  final List<_ItemCtrl> _items = [];

  // ── Producto nuevo (cambio) ───────────────────────────
  List<Producto>    _resultadosProducto = [];
  bool              _buscandoProducto   = false;
  final List<_ItemNuevo> _productosNuevos = [];

  // ── Cliente (cambio, opcional) ────────────────────────
  List<Cliente> _resultadosCliente = [];
  bool          _buscandoCliente   = false;
  Cliente?      _clienteSel;

  // ─────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final r = await DevolucionesService().reglas(context.read<AuthProvider>().tiendaId);
      if (mounted) setState(() => _reglas = r);
    });
    if (widget.initialNumeroOrden != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _buscarPorNumeroOrden(widget.initialNumeroOrden!);
      });
    }
  }

  Future<void> _buscarPorNumeroOrden(String numero) async {
    setState(() => _cargandoVenta = true);
    final auth     = context.read<AuthProvider>();
    final tiendaId = auth.tiendaId != 0 ? auth.tiendaId : null;
    final raw = await _ventaService.buscarPorNumeroOrden(
      numero, tiendaId: tiendaId,
    );
    if (!mounted) return;
    if (raw.isEmpty) {
      setState(() => _cargandoVenta = false);
      _showSnack('No se encontró la factura "$numero"', error: true);
      return;
    }
    final venta = VentaResumenModel.fromJson(raw.first);
    await _cargarDisponible(venta);
  }

  @override
  void dispose() {
    _obsCtrl.dispose();
    _busquedaCtrl.dispose();
    _clienteCtrl.dispose();
    _montoRecibidoCtrl.dispose();
    _motivoPlataCtrl.dispose();
    _claveCtrl.dispose();
    for (final i in _items) i.dispose();
    super.dispose();
  }

  // ── Buscar y cargar venta ─────────────────────────────

  Future<void> _abrirBuscador() async {
    final auth     = context.read<AuthProvider>();
    final tiendaId = auth.tiendaId != 0 ? auth.tiendaId : null;
    if (!mounted) return;
    final sel = await _BuscadorVentasSheet.show(
      context, tiendaId: tiendaId, ventaService: _ventaService,
    );
    if (sel == null) return;
    await _cargarDisponible(sel);
  }

  Future<void> _cargarDisponible(VentaResumenModel venta) async {
    setState(() {
      _cargandoVenta      = true;
      _ventaSel           = venta;
      _ventaDisp          = null;
      _productosNuevos.clear();
      _resultadosProducto = [];
      _busquedaCtrl.clear();
      _montoRecibidoCtrl.clear();
      for (final i in _items) i.dispose();
      _items.clear();
    });

    final raw = await _ventaService.ventaDisponibleDevolucion(venta.id);
    if (!mounted) return;

    if (raw == null) {
      _showSnack('Error al cargar la venta', error: true);
      setState(() { _cargandoVenta = false; _ventaSel = null; });
      return;
    }

    final disp = VentaDisponibleModel.fromJson(raw);
    if (disp.todosDevueltos) {
      _showSnack('Esta venta ya fue devuelta completamente', error: true);
      setState(() { _cargandoVenta = false; _ventaSel = null; });
      return;
    }

    setState(() {
      _cargandoVenta = false;
      _ventaDisp     = disp;
      _items.addAll(disp.productos.map(_ItemCtrl.fromProducto));
    });
  }

  void _limpiarVenta() => setState(() {
    _ventaSel           = null;
    _ventaDisp          = null;
    _productosNuevos.clear();
    _resultadosProducto = [];
    _busquedaCtrl.clear();
    _montoRecibidoCtrl.clear();
    for (final i in _items) i.dispose();
    _items.clear();
  });

  // ── Búsqueda de producto nuevo ────────────────────────

  Future<void> _buscarProductos(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _resultadosProducto = []);
      return;
    }
    setState(() => _buscandoProducto = true);
    final auth     = context.read<AuthProvider>();
    final tiendaId = auth.tiendaId != 0 ? auth.tiendaId : null;
    final result   = await _inventarioSvc.getProductos(q: query, tiendaId: tiendaId);
    if (!mounted) return;
    if (result['success'] == true) {
      setState(() {
        _resultadosProducto = result['data'] as List<Producto>;
        _buscandoProducto   = false;
      });
    } else {
      setState(() { _resultadosProducto = []; _buscandoProducto = false; });
      _showSnack(result['error']?.toString() ?? 'Error al buscar productos', error: true);
    }
  }

  Future<void> _abrirBuscadorDialog() async {
    final dlgCtrl = TextEditingController();
    final fmt     = NumberFormat('#,##0.##', 'es_CO');

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        List<Producto> resultados  = [];
        bool           buscando    = false;

        return StatefulBuilder(
          builder: (ctx, setDlg) {
            Future<void> buscar(String q) async {
              if (q.trim().isEmpty) { setDlg(() => resultados = []); return; }
              setDlg(() => buscando = true);
              final auth     = context.read<AuthProvider>();
              final tiendaId = auth.tiendaId != 0 ? auth.tiendaId : null;
              final result   = await _inventarioSvc.getProductos(q: q, tiendaId: tiendaId);
              if (!ctx.mounted) return;
              if (result['success'] == true) {
                setDlg(() { resultados = result['data'] as List<Producto>; buscando = false; });
              } else {
                setDlg(() { resultados = []; buscando = false; });
              }
            }

            return Dialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Cabecera
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 8, 0),
                    child: Row(children: [
                      Expanded(
                        child: Text('Seleccionar producto',
                            style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 15, color: _kText)),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, size: 20, color: _kTextMuted),
                        visualDensity: VisualDensity.compact,
                      ),
                    ]),
                  ),
                  // Buscador
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                    child: TextField(
                      controller: dlgCtrl,
                      autofocus: true,
                      onChanged: buscar,
                      decoration: InputDecoration(
                        hintText: 'Nombre o código de barras...',
                        hintStyle: GoogleFonts.inter(fontSize: 13, color: _kTextMuted),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _kTextMuted),
                        suffixIcon: buscando
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(width: 16, height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: _kGreen)))
                            : dlgCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded, size: 18, color: _kTextMuted),
                                    onPressed: () { dlgCtrl.clear(); setDlg(() => resultados = []); })
                                : null,
                        filled: true,
                        fillColor: _kSurface,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _kBorder)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _kBorder)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _kGreen, width: 1.5)),
                      ),
                      style: GoogleFonts.inter(fontSize: 14),
                    ),
                  ),
                  // Resultados
                  if (!buscando && dlgCtrl.text.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      child: Text('Escribe para buscar un producto',
                          style: GoogleFonts.inter(fontSize: 13, color: _kTextMuted),
                          textAlign: TextAlign.center),
                    )
                  else if (!buscando && resultados.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      child: Text('Sin resultados',
                          style: GoogleFonts.inter(fontSize: 13, color: _kTextMuted)),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: resultados.length,
                        separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade100),
                        itemBuilder: (_, i) {
                          final p       = resultados[i];
                          final agotado = p.stockActual <= 0;
                          return ListTile(
                            dense: true,
                            onTap: agotado ? null : () {
                              Navigator.pop(ctx);
                              _seleccionarProductoNuevo(p);
                            },
                            leading: Container(
                              width: 36, height: 36,
                              decoration: BoxDecoration(
                                color: agotado ? Colors.grey.shade100 : Colors.green.shade50,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(Icons.inventory_2_outlined, size: 18,
                                  color: agotado ? _kTextMuted : Colors.green.shade600),
                            ),
                            title: Text(p.nombre,
                                style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600,
                                    color: agotado ? _kTextMuted : _kText)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.categoria,
                                    style: GoogleFonts.inter(fontSize: 11,
                                        color: _kGreen, fontWeight: FontWeight.w500)),
                                Text('\$${fmt.format(p.precio)}  •  Stock: ${fmt.format(p.stockActual)}',
                                    style: GoogleFonts.inter(fontSize: 11,
                                        color: agotado ? Colors.red.shade400 : _kTextMuted)),
                              ],
                            ),
                            trailing: agotado
                                ? Text('Sin stock', style: GoogleFonts.inter(fontSize: 11,
                                      fontWeight: FontWeight.w600, color: Colors.red.shade400))
                                : Icon(Icons.add_circle_rounded, color: _kGreen, size: 22),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
    );
    dlgCtrl.dispose();
  }

  void _seleccionarProductoNuevo(Producto p) {
    setState(() {
      // Si ya está en la lista, incrementar cantidad
      final idx = _productosNuevos.indexWhere((i) => i.producto.id == p.id);
      if (idx >= 0) {
        final item = _productosNuevos[idx];
        if (item.cantidad < item.producto.stockActual) {
          item.cantidad++;
        } else {
          _showSnack('Stock máximo: ${item.producto.stockActual.toStringAsFixed(0)}', error: true);
        }
      } else {
        _productosNuevos.add(_ItemNuevo(p));
      }
      _busquedaCtrl.clear();
      _resultadosProducto = [];
    });
  }

  void _incrementarNuevo(_ItemNuevo item) {
    if (item.cantidad >= item.producto.stockActual) {
      _showSnack('Stock máximo: ${item.producto.stockActual.toStringAsFixed(0)}', error: true);
      return;
    }
    setState(() => item.cantidad++);
  }

  void _decrementarNuevo(_ItemNuevo item) {
    setState(() {
      if (item.cantidad > 1) {
        item.cantidad--;
      } else {
        _productosNuevos.remove(item);
      }
    });
  }

  // ── Búsqueda de cliente ───────────────────────────────

  Future<void> _buscarClientes(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _resultadosCliente = []);
      return;
    }
    setState(() => _buscandoCliente = true);
    final lista = await _clienteService.getClientesSimple(q: query);
    if (!mounted) return;
    setState(() { _resultadosCliente = lista; _buscandoCliente = false; });
  }

  void _seleccionarCliente(Cliente c) {
    _clienteCtrl.text = c.nombreCompleto;
    setState(() { _clienteSel = c; _resultadosCliente = []; });
  }

  void _limpiarCliente() {
    _clienteCtrl.clear();
    setState(() { _clienteSel = null; _resultadosCliente = []; });
  }

  // ── Totales ───────────────────────────────────────────

  double get _totalDevuelto => _items
      .where((i) => i.seleccionado)
      .fold(0.0, (s, i) {
        final cant = double.tryParse(i.cantidadCtrl.text.trim()) ?? 0;
        return s + i.producto.precioUnitario * cant;
      });

  double get _totalNuevo      => _productosNuevos.fold(0.0, (s, i) => s + i.subtotal);
  double get _diferenciaNeta  => _totalNuevo - _totalDevuelto;
  double get _saldoPendiente  => _diferenciaNeta > 0 ? _diferenciaNeta : 0.0;
  double get _saldoADevolver  => _diferenciaNeta < 0 ? _diferenciaNeta.abs() : 0.0;

  // ── Reparto (mismo orden que el servidor) ─────────────
  //   1) venta a crédito: abona a la deuda;
  //   2) lo que se pagó con bono vuelve como saldo a favor;
  //   3) el resto: en plata o en un bono, según la regla de la tienda.

  TipoOp get _tipoOp => _tipoOperacion == 'cambio' ? TipoOp.cambio : TipoOp.devolucion;

  List<Destino> get _destinosPermitidos => [
        if (_tipoOp == TipoOp.cambio ? _reglas.diferenciaEnPlata : _reglas.plataPermitida) Destino.plata,
        if (_reglas.favorEnBono) Destino.bono,
      ];

  /// Si la tienda permite una sola salida, queda elegida sola.
  Destino? get _destinoElegido =>
      _destino ?? (_destinosPermitidos.length == 1 ? _destinosPermitidos.first : null);

  Reparto get _reparto {
    final v = _ventaDisp;
    if (v == null) return const Reparto();
    final c = _tipoOp == TipoOp.cambio
        ? CuentasOp(trae: _totalDevuelto, lleva: _totalNuevo)
        : CuentasOp(trae: _totalDevuelto);
    return repartir(_tipoOp, v, c, _destinoElegido);
  }

  bool get _pideAutorizacion => _reparto.plata > 0 && _reglas.pideAutorizacion;

  String? _problemaReglas() {
    if (_tipoOp == TipoOp.cambio && _productosNuevos.isEmpty) return null;
    final p = problemaDestino(_tipoOp, _reparto, _destinoElegido,
        plataPermitida: _tipoOp == TipoOp.cambio ? _reglas.diferenciaEnPlata : _reglas.plataPermitida,
        bonoPermitido: _reglas.favorEnBono,
        trae: _totalDevuelto);
    if (p != null) return p;
    if (_pideAutorizacion) {
      if (_motivoPlataCtrl.text.trim().length < 3) return 'Escribe por qué se devuelve la plata.';
      if (_reglas.pideClave) {
        if (_autorizaId == null) return 'Elige quién autoriza.';
        if (_claveCtrl.text.isEmpty) return 'Falta la contraseña de quien autoriza.';
      }
    }
    return null;
  }

  Autorizacion? get _autorizacion => _pideAutorizacion
      ? Autorizacion(
          motivo: _motivoPlataCtrl.text.trim(),
          autorizaId: _reglas.pideClave ? _autorizaId : null,
          password: _reglas.pideClave ? _claveCtrl.text : '',
        )
      : null;

  // ── Guardar ───────────────────────────────────────────

  Future<void> _guardar() async {
    if (_ventaDisp == null) {
      _showSnack('Selecciona una venta primero.', error: true);
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    final itemsSel = _items.where((i) => i.seleccionado).toList();
    if (itemsSel.isEmpty) {
      _showSnack('Selecciona al menos un producto a devolver.', error: true);
      return;
    }
    for (final item in itemsSel) {
      final cant = double.tryParse(item.cantidadCtrl.text.trim()) ?? 0;
      if (cant > item.producto.disponible) {
        _showSnack('${item.producto.productoNombre}: máximo ${item.producto.disponible}.', error: true);
        return;
      }
    }
    if (_tipoOperacion == 'cambio' && _productosNuevos.isEmpty) {
      _showSnack('Selecciona al menos un producto de reemplazo.', error: true);
      return;
    }
    final problema = _problemaReglas();
    if (problema != null) {
      _showSnack(problema, error: true);
      return;
    }
    final r = _reparto;
    final metodoQueMueve = _metodoQueMueve;

    double? montoRecibido;
    if (_tipoOperacion == 'cambio' && _saldoPendiente > 0) {
      if (_metodoPagoDiferencia == 'efectivo') {
        montoRecibido = double.tryParse(_montoRecibidoCtrl.text.trim());
        if (montoRecibido == null || montoRecibido <= 0) {
          _showSnack('Ingresa el monto recibido del cliente.', error: true);
          return;
        }
        if (montoRecibido < _saldoPendiente) {
          _showSnack('El monto recibido no cubre la diferencia.', error: true);
          return;
        }
      } else {
        // Tarjeta / transferencia: el monto recibido es exactamente la diferencia
        montoRecibido = _saldoPendiente;
      }
    }

    setState(() => _guardando = true);

    final detallesDevueltos = itemsSel.map((i) => {
      'producto':        i.producto.productoId,
      'cantidad':        double.parse(i.cantidadCtrl.text.trim()),
      'precio_unitario': i.producto.precioUnitario,
      if (i.motivoCtrl.text.trim().isNotEmpty) 'motivo': i.motivoCtrl.text.trim(),
      if (_tipoOperacion != 'cambio') 'estado': i.danado ? 'danado' : 'bueno',
    }).toList();

    Map<String, dynamic> resp;
    if (_tipoOperacion == 'cambio') {
      resp = await context.read<DevolucionesProvider>().crearCambio(
        ventaId:              _ventaDisp!.ventaId,
        metodoPago:           _metodoPago,
        detalles:             detallesDevueltos,
        productosReemplazo:   _productosNuevos.map((i) => {
          'producto': i.producto.id,
          'cantidad': i.cantidad,
        }).toList(),
        motivoCambio:         _motivoCambio,
        observaciones:        _obsCtrl.text.trim().isNotEmpty
            ? _obsCtrl.text.trim()
            : null,
        metodoPagoDiferencia: metodoQueMueve,
        montoRecibido:        _saldoPendiente > 0 ? montoRecibido : null,
        cuentaDestinoId:      metodoQueMueve != null ? _cuentaSeleccionadaId : null,
        destinoDiferencia:    r.libre > 0
            ? (_destinoElegido == Destino.bono ? 'bono' : 'plata')
            : null,
        autorizacion:         _autorizacion,
      );
    } else {
      resp = await context.read<DevolucionesProvider>().crearDevolucion(
        ventaId:         _ventaDisp!.ventaId,
        // Sin plata: saldo a favor (bono) o todo a la deuda (nota crédito).
        metodoPago:      r.plata > 0
            ? _metodoPago
            : (r.aBono > 0 ? 'saldo_favor' : 'nota_credito'),
        detalles:        detallesDevueltos,
        observaciones:   _obsCtrl.text.trim(),
        cuentaDestinoId: metodoQueMueve != null ? _cuentaSeleccionadaId : null,
        autorizacion:    _autorizacion,
      );
    }

    setState(() => _guardando = false);
    if (!mounted) return;

    if (resp['success'] == true) {
      DevolucionModel? devCreada;
      try {
        final rawData = resp['data'];
        if (rawData is Map<String, dynamic>) {
          // Preferir el sub-campo 'data' (DevolucionSerializer completo) si existe
          final src = rawData['data'] is Map<String, dynamic>
              ? rawData['data'] as Map<String, dynamic>
              : rawData;
          devCreada = DevolucionModel.fromJson(src);
        }
      } catch (_) {}
      // La respuesta es un resumen: se trae la devolución completa (bono,
      // quién autorizó…) para el comprobante.
      final id = resp['data'] is Map ? (resp['data'] as Map)['devolucion_id'] : null;
      if (id is int) {
        devCreada = await DevolucionesService().getDevolucion(id) ?? devCreada;
        if (!mounted) return;
      }

      // Abrir cajón si hay movimiento de efectivo
      if (metodoQueMueve == 'efectivo') unawaited(_kickCajonDevolucion());

      final bono = devCreada;
      if (bono != null && bono.aBono > 0 && bono.bonoCodigo != null) {
        final f = NumberFormat('#,##0', 'es_CO');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Saldo a favor de \$${f.format(bono.aBono)} en el bono ${bono.bonoCodigo}.'),
          backgroundColor: _kGreen,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
        ));
      }

      // Venta a crédito: lo devuelto abonó a la deuda (y solo sobra plata
      // si ya había pagado más de lo que debía).
      final raw = resp['data'];
      final abonado = raw is Map ? (raw['abonado_credito'] as num?)?.toDouble() ?? 0 : 0.0;
      if (abonado > 0) {
        final reemb = raw is Map ? (raw['reembolsado'] as num?)?.toDouble() ?? 0 : 0.0;
        final f = NumberFormat('#,##0', 'es_CO');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(reemb > 0
              ? 'Se abonaron \$${f.format(abonado)} a la deuda del cliente y se le devuelven \$${f.format(reemb)}.'
              : 'Era a crédito: los \$${f.format(abonado)} se abonaron a su deuda. No se le entrega plata.'),
          backgroundColor: _kGreen,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
        ));
      }

      Navigator.pop(context);
      widget.onCreada(devCreada);
    } else {
      _showSnack(resp['error']?.toString() ?? 'Error al registrar operación', error: true);
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: GoogleFonts.inter(fontSize: 13)),
      backgroundColor: error ? Colors.red.shade600 : _kGreen,
      behavior: SnackBarBehavior.floating,
    ));
  }

  // ── Build ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.only(bottom: bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _handle(),
            _headerBar(),
            const Divider(height: 1, color: _kBorder),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Tipo de operación
                    _selectorTipo(),
                    const SizedBox(height: 20),

                    // 2. Selector de venta
                    _FormLabel(label: 'Venta a devolver', child: _selectorVenta()),
                    const SizedBox(height: 4),

                    // 3. Tarjeta de transacción (una vez cargada)
                    if (_ventaSel != null) ...[
                      const SizedBox(height: 12),
                      _transaccionCard(),
                    ],

                    // 4. Productos a devolver
                    if (_ventaDisp != null) ...[
                      const SizedBox(height: 24),
                      _seccionProductosDevueltos(),
                    ],

                    // 5. Cliente y producto nuevo (cambio)
                    if (_tipoOperacion == 'cambio') ...[
                      const SizedBox(height: 20),
                      _seccionClienteCambio(),
                      const SizedBox(height: 20),
                      _seccionProductoNuevo(),
                      const SizedBox(height: 20),
                      _seccionMotivoCambio(),
                    ],

                    // 6. Resumen de saldo (cambio con diferencia)
                    if (_tipoOperacion == 'cambio' &&
                        _items.any((i) => i.seleccionado) &&
                        _productosNuevos.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _resumenSaldo(),
                    ],

                    // 7. Qué se hace con lo que se le debe (regla de la tienda)
                    if (_ventaDisp != null && _items.any((i) => i.seleccionado))
                      ..._seccionDestino(),

                    // 8. Cómo se mueve la plata (solo si se mueve)
                    if (_metodoQueMueve != null) ...[
                      const SizedBox(height: 24),
                      _seccionMetodoPago(),
                      if (_pideAutorizacion) ...[
                        const SizedBox(height: 16),
                        _seccionAutorizacion(),
                      ],
                    ],

                    // 8. Observaciones (solo devolución; en cambio el motivo lo cubre)
                    if (_tipoOperacion != 'cambio') ...[
                      const SizedBox(height: 20),
                      _FormLabel(
                        label: 'Observaciones (opcional)',
                        child: TextFormField(
                          controller: _obsCtrl,
                          maxLines: 2,
                          decoration: _inputDeco('Motivo general de la devolución...'),
                          style: GoogleFonts.inter(fontSize: 14),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),

            // Bottom panel sticky
            _bottomPanel(),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────
  //  Widgets del header
  // ─────────────────────────────────────────────────────

  Widget _handle() => Center(
    child: Container(
      width: 40, height: 4,
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      decoration: BoxDecoration(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );

  Widget _headerBar() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 8, 12),
    child: Row(children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: _kGreen.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.assignment_return_rounded, color: _kGreen, size: 18),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          _tipoOperacion == 'cambio' ? 'Nuevo cambio' : 'Nueva devolución',
          style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
      IconButton(
        icon: Icon(Icons.close_rounded, size: 20, color: _kTextMuted),
        onPressed: () => Navigator.pop(context),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
      ),
    ]),
  );

  // ─────────────────────────────────────────────────────
  //  Tarjeta de transacción
  // ─────────────────────────────────────────────────────

  Widget _transaccionCard() {
    final fmt  = NumberFormat.currency(locale: 'es_CO', symbol: '\$');
    final date = DateFormat('dd/MM/yyyy HH:mm').format(_ventaSel!.createdAt);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Column(children: [
        Row(children: [
          Container(
            width: 42, height: 42,
            decoration: BoxDecoration(
              color: _kGreen.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.receipt_long_rounded, color: _kGreen, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _ventaSel!.numeroFactura,
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 15, color: _kText),
                ),
                Text(date, style: GoogleFonts.inter(fontSize: 11, color: _kTextMuted)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _kMintLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _kGreen.withValues(alpha: 0.3)),
            ),
            child: Text(
              'Verificada',
              style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: _kGreen),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _limpiarVenta,
            child: Icon(Icons.close_rounded, size: 16, color: _kTextMuted),
          ),
        ]),
        const SizedBox(height: 12),
        const Divider(color: _kBorder, height: 1),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _infoCell('CLIENTE', _ventaSel!.clienteNombre)),
          const SizedBox(width: 12),
          Expanded(child: _infoCell('TOTAL VENTA', fmt.format(_ventaSel!.total))),
        ]),
      ]),
    );
  }

  Widget _infoCell(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label,
          style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w600,
              color: _kTextMuted, letterSpacing: 0.5)),
      const SizedBox(height: 2),
      Text(value,
          style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: _kText),
          overflow: TextOverflow.ellipsis),
    ],
  );

  // ─────────────────────────────────────────────────────
  //  Selector de venta (botón)
  // ─────────────────────────────────────────────────────

  Widget _selectorVenta() => GestureDetector(
    onTap: _cargandoVenta ? null : _abrirBuscador,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _ventaSel != null ? Colors.white : _kSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _ventaSel != null ? _kGreen : _kBorder,
          width: _ventaSel != null ? 1.5 : 1,
        ),
      ),
      child: Row(children: [
        Icon(
          Icons.search_rounded,
          size: 18,
          color: _ventaSel != null ? _kGreen : _kTextMuted,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _cargandoVenta
              ? Row(children: [
                  SizedBox(
                    width: 14, height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: _kGreen),
                  ),
                  const SizedBox(width: 8),
                  Text('Cargando venta...',
                      style: GoogleFonts.inter(fontSize: 13, color: _kTextMuted)),
                ])
              : Text(
                  _ventaSel == null ? 'Buscar venta por fecha o factura...' : 'Cambiar venta',
                  style: GoogleFonts.inter(
                      fontSize: 13,
                      color: _ventaSel != null ? _kGreen : _kTextMuted),
                ),
        ),
        Icon(Icons.chevron_right_rounded, size: 18, color: _kTextMuted),
      ]),
    ),
  );

  // ─────────────────────────────────────────────────────
  //  Tipo de operación
  // ─────────────────────────────────────────────────────

  Widget _selectorTipo() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Tipo de operación',
          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600,
              color: Colors.grey.shade600)),
      const SizedBox(height: 8),
      Row(children: [
        _TipoBtn(
          label: 'Devolución',
          icon: Icons.arrow_circle_up_rounded,
          selected: _tipoOperacion == 'devolucion',
          color: _kOrange,
          onTap: () => setState(() {
            _tipoOperacion        = 'devolucion';
            _destino              = null;
            _productosNuevos.clear();
            _resultadosProducto   = [];
            _cuentaSeleccionadaId = null;
            _busquedaCtrl.clear();
            _montoRecibidoCtrl.clear();
            _limpiarCliente();
          }),
        ),
        const SizedBox(width: 10),
        _TipoBtn(
          label: 'Cambio',
          icon: Icons.swap_horiz_rounded,
          selected: _tipoOperacion == 'cambio',
          color: _kGreen,
          onTap: () => setState(() {
            _tipoOperacion = 'cambio';
            _destino       = null;
          }),
        ),
      ]),
    ],
  );

  // ─────────────────────────────────────────────────────
  //  Método de reembolso — card buttons
  // ─────────────────────────────────────────────────────

  Widget _seccionMetodoPago() {
    final esCambioConDiferencia = _tipoOperacion == 'cambio' && _saldoPendiente > 0;
    final esCambioConSobrante   = _tipoOperacion == 'cambio' && _saldoADevolver > 0;
    final fmt = NumberFormat.currency(locale: 'es_CO', symbol: '\$', decimalDigits: 0);

    // ── Cambio con diferencia a cobrar: mini-POS ─────────
    if (esCambioConDiferencia) {
      final montoRaw   = double.tryParse(_montoRecibidoCtrl.text.trim()) ?? 0;
      final cambioCaja = montoRaw - _saldoPendiente;
      final metodosValidos = _metodos.where((m) => m.$1 != 'nota_credito').toList();

      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFED7AA), width: 1.5),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Encabezado
            Row(children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEA580C).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.payments_outlined, size: 16,
                    color: Color(0xFFEA580C)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Cobrar diferencia',
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700,
                        color: const Color(0xFFEA580C))),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEA580C),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(fmt.format(_saldoPendiente),
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
            ]),

            const SizedBox(height: 14),
            const Divider(height: 1, color: Color(0xFFFED7AA)),
            const SizedBox(height: 14),

            // Métodos de pago — chips compactos
            Text('Método de pago',
                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600,
                    color: Colors.grey.shade500)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: metodosValidos.map((m) {
                final sel = _metodoPagoDiferencia == m.$1;
                return GestureDetector(
                  onTap: () => setState(() {
                    _metodoPagoDiferencia = m.$1;
                    _cuentaSeleccionadaId = _cuentaPorDefecto(m.$1);
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: sel ? const Color(0xFFEA580C) : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: sel ? const Color(0xFFEA580C) : _kBorder,
                      ),
                      boxShadow: sel ? [
                        BoxShadow(color: const Color(0xFFEA580C).withValues(alpha: 0.25),
                            blurRadius: 6, offset: const Offset(0, 2)),
                      ] : null,
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(m.$3, size: 14,
                          color: sel ? Colors.white : _kTextMuted),
                      const SizedBox(width: 5),
                      Text(m.$2, style: GoogleFonts.inter(
                        fontSize: 12, fontWeight: FontWeight.w600,
                        color: sel ? Colors.white : _kTextMuted,
                      )),
                    ]),
                  ),
                );
              }).toList(),
            ),

            // Cuenta destino — mini-POS
            Builder(builder: (ctx) {
              if (_metodoPagoDiferencia != 'transferencia' &&
                  _metodoPagoDiferencia != 'tarjeta') return const SizedBox.shrink();
              final cuentas = ctx.watch<ConfigProvider>().cuentas.where((c) {
                if (_metodoPagoDiferencia == 'tarjeta') return c.tipo == 'tarjeta';
                return c.tipo != 'tarjeta';
              }).toList();
              if (cuentas.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Cuenta destino',
                        style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600,
                            color: Colors.grey.shade500)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: cuentas.map((c) {
                        final sel = _cuentaSeleccionadaId == c.id;
                        return GestureDetector(
                          onTap: () => setState(() => _cuentaSeleccionadaId = c.id),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: sel ? const Color(0xFFEA580C) : Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: sel ? const Color(0xFFEA580C) : _kBorder),
                              boxShadow: sel ? [
                                BoxShadow(color: const Color(0xFFEA580C).withValues(alpha: 0.25),
                                    blurRadius: 6, offset: const Offset(0, 2)),
                              ] : null,
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.account_balance_rounded, size: 14,
                                  color: sel ? Colors.white : _kTextMuted),
                              const SizedBox(width: 5),
                              Text(c.nombre, style: GoogleFonts.inter(
                                fontSize: 12, fontWeight: FontWeight.w600,
                                color: sel ? Colors.white : _kTextMuted,
                              )),
                            ]),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              );
            }),

            const SizedBox(height: 14),

            // Campo monto recibido — solo para efectivo
            if (_metodoPagoDiferencia == 'efectivo') ...[
            Text('Monto recibido del cliente',
                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600,
                    color: Colors.grey.shade500)),
            const SizedBox(height: 6),
            TextFormField(
              controller: _montoRecibidoCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w700,
                  color: _kText),
              decoration: InputDecoration(
                hintText: fmt.format(_saldoPendiente),
                hintStyle: GoogleFonts.inter(fontSize: 18, color: Colors.grey.shade300,
                    fontWeight: FontWeight.w700),
                prefixText: '\$ ',
                prefixStyle: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w700,
                    color: Colors.grey.shade400),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFFED7AA))),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFFED7AA))),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFEA580C), width: 1.5)),
                errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFDC2626))),
                focusedErrorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.5)),
              ),
              validator: (_) {
                final v = double.tryParse(_montoRecibidoCtrl.text.trim());
                if (v == null || v <= 0) return 'Ingresa un monto válido';
                if (v < _saldoPendiente) return 'Debe cubrir la diferencia';
                return null;
              },
            ),
            ], // fin if efectivo — monto recibido

            // Cambio a devolver
            if (_metodoPagoDiferencia == 'efectivo' && montoRaw >= _saldoPendiente && montoRaw > 0) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF86EFAC)),
                ),
                child: Row(children: [
                  const Icon(Icons.currency_exchange, size: 16, color: Color(0xFF16A34A)),
                  const SizedBox(width: 8),
                  Text('Cambio al cliente',
                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF16A34A))),
                  const Spacer(),
                  Text(fmt.format(cambioCaja),
                      style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w800,
                          color: const Color(0xFF16A34A))),
                ]),
              ),
            ] else if (montoRaw > 0 && montoRaw < _saldoPendiente) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFCA5A5)),
                ),
                child: Row(children: [
                  const Icon(Icons.warning_amber_rounded, size: 16,
                      color: Color(0xFFDC2626)),
                  const SizedBox(width: 8),
                  Text('Falta ${fmt.format(_saldoPendiente - montoRaw)}',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600,
                          color: const Color(0xFFDC2626))),
                ]),
              ),
            ],
          ],
        ),
      );
    }

    // ── Devolución normal o cambio con sobrante ───────────
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          esCambioConSobrante ? 'Cómo devolver el sobrante' : 'Método de reembolso',
          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600,
              color: Colors.grey.shade600),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _metodos.where((m) => m.$1 != 'nota_credito').map((m) {
            final sel = esCambioConSobrante
                ? _metodoPagoDiferencia == m.$1
                : _metodoPago == m.$1;
            return GestureDetector(
              onTap: () => setState(() {
                if (esCambioConSobrante) {
                  _metodoPagoDiferencia = m.$1;
                } else {
                  _metodoPago = m.$1;
                }
                _cuentaSeleccionadaId = _cuentaPorDefecto(m.$1);
              }),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: sel ? _kGreen.withValues(alpha: 0.08) : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: sel ? _kGreen : _kBorder,
                    width: sel ? 1.5 : 1,
                  ),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(m.$3, size: 16, color: sel ? _kGreen : _kTextMuted),
                  const SizedBox(width: 6),
                  Text(m.$2, style: GoogleFonts.inter(
                    fontSize: 13, fontWeight: FontWeight.w500,
                    color: sel ? _kGreen : _kTextMuted,
                  )),
                ]),
              ),
            );
          }).toList(),
        ),

        // Cuenta destino — sección normal
        Builder(builder: (ctx) {
          final metodoActivo = esCambioConSobrante ? _metodoPagoDiferencia : _metodoPago;
          if (metodoActivo != 'transferencia' && metodoActivo != 'tarjeta')
            return const SizedBox.shrink();
          final cuentas = ctx.watch<ConfigProvider>().cuentas.where((c) {
            if (metodoActivo == 'tarjeta') return c.tipo == 'tarjeta';
            return c.tipo != 'tarjeta';
          }).toList();
          if (cuentas.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cuenta destino',
                    style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600,
                        color: Colors.grey.shade600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: cuentas.map((c) {
                    final sel = _cuentaSeleccionadaId == c.id;
                    return GestureDetector(
                      onTap: () => setState(() => _cuentaSeleccionadaId = c.id),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: sel ? _kGreen.withValues(alpha: 0.08) : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: sel ? _kGreen : _kBorder,
                            width: sel ? 1.5 : 1,
                          ),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.account_balance_rounded, size: 14,
                              color: sel ? _kGreen : _kTextMuted),
                          const SizedBox(width: 5),
                          Text(c.nombre, style: GoogleFonts.inter(
                            fontSize: 12, fontWeight: FontWeight.w600,
                            color: sel ? _kGreen : _kTextMuted,
                          )),
                        ]),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ─────────────────────────────────────────────────────
  //  Qué se hace con lo que se le debe (regla de la tienda)
  // ─────────────────────────────────────────────────────

  List<Widget> _seccionDestino() {
    final esCambio = _tipoOperacion == 'cambio';
    if (esCambio && (_productosNuevos.isEmpty || _saldoADevolver <= 0)) return const [];
    final r = _reparto;
    if (r.aDeuda <= 0 && r.bonoObligado <= 0 && r.libre <= 0) return const [];
    final fmt = NumberFormat.currency(locale: 'es_CO', symbol: '\$', decimalDigits: 0);
    final opciones = _destinosPermitidos;
    final elegido = _destinoElegido;
    return [
      const SizedBox(height: 24),
      if (r.aDeuda > 0)
        _notaDestino(Icons.account_balance_wallet_outlined,
            'Era a crédito: ${fmt.format(r.aDeuda)} abonan a su deuda.', const Color(0xFF6D28D9)),
      if (r.bonoObligado > 0)
        _notaDestino(Icons.card_giftcard_rounded,
            '${fmt.format(r.bonoObligado)} se pagaron con bono: vuelven como saldo a favor.', _kGreen),
      if (r.libre > 0) ...[
        if (opciones.isEmpty)
          _notaDestino(Icons.info_outline_rounded,
              esCambio
                  ? 'En esta tienda el cambio tiene que ser por ${fmt.format(_totalDevuelto)} o más: '
                      'faltan ${fmt.format(r.libre)}.'
                  : 'En esta tienda no se devuelve plata ni se deja saldo a favor: haz un cambio.',
              const Color(0xFFB45309))
        else ...[
          Text('¿Qué se hace con los ${fmt.format(r.libre)}${esCambio ? ' a su favor' : ''}?',
              style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600,
                  color: Colors.grey.shade600)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in opciones) _destinoChip(d, elegido == d),
          ]),
          if (elegido == Destino.bono) ...[
            const SizedBox(height: 8),
            Text('Se crea un bono a nombre de ${_ventaDisp!.clienteNombre}, '
                'vence en ${_reglas.diasSaldoFavor} días. No sale plata de la caja.',
                style: GoogleFonts.inter(fontSize: 12, color: _kTextMuted)),
          ],
        ],
      ],
    ];
  }

  Widget _notaDestino(IconData icono, String texto, Color color) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icono, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(texto,
                style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w500, color: color))),
          ]),
        ),
      );

  Widget _destinoChip(Destino d, bool sel) {
    final plata = d == Destino.plata;
    return GestureDetector(
      onTap: () => setState(() {
        _destino = d;
        if (plata) {
          _cuentaSeleccionadaId = _cuentaPorDefecto(
              _tipoOperacion == 'cambio' ? _metodoPagoDiferencia : _metodoPago);
        }
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: sel ? _kGreen.withValues(alpha: 0.08) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: sel ? _kGreen : _kBorder, width: sel ? 1.5 : 1),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(plata ? Icons.payments_rounded : Icons.card_giftcard_rounded,
              size: 16, color: sel ? _kGreen : _kTextMuted),
          const SizedBox(width: 6),
          Text(plata ? 'Devolver en plata' : 'Saldo a favor (bono)', style: GoogleFonts.inter(
            fontSize: 13, fontWeight: FontWeight.w500, color: sel ? _kGreen : _kTextMuted)),
          if (plata && _reglas.pideAutorizacion) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
              child: Text('AUTORIZACIÓN', style: GoogleFonts.inter(
                  fontSize: 9.5, fontWeight: FontWeight.w800, color: const Color(0xFFB45309))),
            ),
          ],
        ]),
      ),
    );
  }

  // ─────────────────────────────────────────────────────
  //  Autorización para devolver plata
  // ─────────────────────────────────────────────────────

  Widget _seccionAutorizacion() {
    const ambar = Color(0xFFB45309);
    final motivo = _motivoPlataCtrl.text.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.verified_user_outlined, size: 16, color: ambar),
          const SizedBox(width: 8),
          Expanded(child: Text('Esta tienda pide autorización para devolver plata',
              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: ambar))),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in motivosPlata)
            _chipSimple(m, motivo == m, () => setState(() => _motivoPlataCtrl.text = m)),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: _motivoPlataCtrl,
          maxLength: 200,
          onChanged: (_) => setState(() {}),
          style: GoogleFonts.inter(fontSize: 14),
          decoration: _inputDeco('¿Por qué se devuelve la plata?').copyWith(counterText: ''),
        ),
        if (!_reglas.pideClave)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Tú puedes autorizarla: queda a tu nombre.',
                style: GoogleFonts.inter(fontSize: 12, color: _kTextMuted)),
          )
        else ...[
          const SizedBox(height: 12),
          Text('¿Quién autoriza?', style: GoogleFonts.inter(fontSize: 12,
              fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
          const SizedBox(height: 8),
          if (_reglas.autorizadores.isEmpty)
            Text('No hay supervisor ni admin para esta tienda. Pídele al admin que asigne uno.',
                style: GoogleFonts.inter(fontSize: 12, color: Colors.red.shade600))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in _reglas.autorizadores)
                _chipSimple('${a.nombre} · ${a.rolTexto}', _autorizaId == a.id,
                    () => setState(() => _autorizaId = a.id)),
            ]),
          const SizedBox(height: 8),
          TextField(
            controller: _claveCtrl,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.inter(fontSize: 14),
            decoration: _inputDeco('Contraseña de quien autoriza'),
          ),
        ],
      ]),
    );
  }

  Widget _chipSimple(String texto, bool sel, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: sel ? _kGreen : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: sel ? _kGreen : _kBorder),
          ),
          child: Text(texto, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600,
              color: sel ? Colors.white : _kText)),
        ),
      );

  // ─────────────────────────────────────────────────────
  //  Motivo del cambio — solo visible en tipoOperacion == cambio
  // ─────────────────────────────────────────────────────

  Widget _seccionMotivoCambio() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Motivo del cambio',
          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600,
              color: Colors.grey.shade600),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _motivoChip('gusto', 'Por gusto',
              Icons.thumb_up_outlined)),
          const SizedBox(width: 8),
          Expanded(child: _motivoChip('averia', 'Por avería/daño',
              Icons.build_outlined)),
        ]),
      ],
    );
  }

  Widget _motivoChip(String valor, String label, IconData icono) {
    final selected = _motivoCambio == valor;
    return GestureDetector(
      onTap: () => setState(() => _motivoCambio = valor),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? _kGreen.withValues(alpha: 0.08) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? _kGreen : _kBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(children: [
          Icon(icono, size: 16, color: selected ? _kGreen : _kTextMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label, style: GoogleFonts.inter(
              fontSize: 13, fontWeight: FontWeight.w500,
              color: selected ? _kGreen : _kTextMuted,
            )),
          ),
          if (selected) Icon(Icons.check_circle, size: 14, color: _kGreen),
        ]),
      ),
    );
  }

  // ─────────────────────────────────────────────────────
  //  Bottom panel sticky
  // ─────────────────────────────────────────────────────

  Widget _bottomPanel() {
    final fmt = NumberFormat.currency(locale: 'es_CO', symbol: '\$');

    double totalDisplay;
    String labelTotal;
    Color  colorTotal;

    final r = _reparto;
    if (_tipoOperacion == 'cambio' && _saldoPendiente > 0) {
      totalDisplay = _saldoPendiente;
      labelTotal   = 'Diferencia a cobrar';
      colorTotal   = Colors.orange.shade700;
    } else if (r.plata > 0) {
      totalDisplay = r.plata;
      labelTotal   = 'A devolver en plata';
      colorTotal   = _tipoOperacion == 'cambio' ? Colors.blueGrey.shade700 : _kOrange;
    } else if (r.aBono > 0) {
      totalDisplay = r.aBono;
      labelTotal   = 'Saldo a favor (bono)';
      colorTotal   = _kGreen;
    } else if (r.aDeuda > 0) {
      totalDisplay = r.aDeuda;
      labelTotal   = 'Abona a su deuda';
      colorTotal   = const Color(0xFF6D28D9);
    } else if (_tipoOperacion == 'devolucion') {
      totalDisplay = _totalDevuelto;
      labelTotal   = 'Total a devolver';
      colorTotal   = _kOrange;
    } else if (_saldoADevolver > 0) {
      totalDisplay = _saldoADevolver;
      labelTotal   = 'A su favor';
      colorTotal   = Colors.blueGrey.shade700;
    } else {
      totalDisplay = _totalDevuelto;
      labelTotal   = 'Valor del cambio';
      colorTotal   = _kGreen;
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _kBorder)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(labelTotal,
                  style: GoogleFonts.inter(fontSize: 11, color: _kTextMuted,
                      fontWeight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text(
                fmt.format(totalDisplay),
                style: GoogleFonts.inter(fontSize: 22, fontWeight: FontWeight.bold,
                    color: colorTotal),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            onPressed: (_guardando || _faltaCuenta) ? null : _guardar,
            icon: _guardando
                ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_rounded, size: 18),
            label: Text(
              _tipoOperacion == 'cambio' ? 'Registrar cambio' : 'Registrar devolución',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kGreen,
              foregroundColor: Colors.white,
              disabledBackgroundColor: _kBorder,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
          ),
        ),
      ]),
    );
  }

  // ─────────────────────────────────────────────────────
  //  Secciones de contenido
  // ─────────────────────────────────────────────────────

  Widget _seccionClienteCambio() => _FormLabel(
    label: 'Cliente (opcional)',
    child: Column(children: [
      TextField(
        controller: _clienteCtrl,
        onChanged: _clienteSel == null ? _buscarClientes : null,
        readOnly: _clienteSel != null,
        decoration: InputDecoration(
          hintText: 'Buscar cliente por nombre o cédula...',
          hintStyle: GoogleFonts.inter(fontSize: 13, color: _kTextMuted),
          prefixIcon: _clienteSel != null
              ? Padding(
                  padding: const EdgeInsets.all(10),
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: _kGreen.withValues(alpha: 0.1),
                    child: Text(
                      _clienteSel!.nombre[0].toUpperCase(),
                      style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: _kGreen),
                    ),
                  ),
                )
              : const Icon(Icons.person_search_rounded, size: 18, color: _kTextMuted),
          suffixIcon: _buscandoCliente
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: _kGreen)),
                )
              : _clienteSel != null
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: _kTextMuted),
                      onPressed: _limpiarCliente)
                  : _clienteCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18, color: _kTextMuted),
                          onPressed: () {
                            _clienteCtrl.clear();
                            setState(() => _resultadosCliente = []);
                          })
                      : null,
          filled: true,
          fillColor: _clienteSel != null ? _kGreen.withValues(alpha: 0.04) : _kSurface,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: _clienteSel != null ? _kGreen : _kBorder)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(
                  color: _clienteSel != null ? _kGreen : _kBorder,
                  width: _clienteSel != null ? 1.5 : 1)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kGreen, width: 1.5)),
        ),
        style: GoogleFonts.inter(fontSize: 14),
      ),
      if (_resultadosCliente.isNotEmpty) ...[
        const SizedBox(height: 6),
        _dropdownResultados(
          itemCount: _resultadosCliente.length,
          itemBuilder: (_, i) {
            final c = _resultadosCliente[i];
            return ListTile(
              dense: true,
              onTap: () => _seleccionarCliente(c),
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: _kGreen.withValues(alpha: 0.1),
                child: Text(c.nombre[0].toUpperCase(),
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: _kGreen)),
              ),
              title: Text(c.nombreCompleto,
                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: Text(
                [
                  if (c.cedulaNit != null && c.cedulaNit!.isNotEmpty) c.cedulaNit!,
                  if (c.telefono.isNotEmpty) c.telefono,
                ].join('  •  '),
                style: GoogleFonts.inter(fontSize: 11, color: _kTextMuted),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 18, color: _kTextMuted),
            );
          },
        ),
      ],
    ]),
  );

  Widget _seccionProductosDevueltos() {
    final selCount = _items.where((i) => i.seleccionado).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Text(
            _tipoOperacion == 'cambio' ? 'Productos que trae el cliente' : 'Productos a devolver',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13, color: _kText),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _kGreen.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text('$selCount/${_items.length}',
                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: _kGreen)),
          ),
        ]),
        const SizedBox(height: 10),
        ..._items.map((item) => _ItemProductoCard(
              key: ValueKey(item.producto.productoId),
              item: item,
              esCambio: _tipoOperacion == 'cambio',
              onToggle: () => setState(() => item.seleccionado = !item.seleccionado),
              onChanged: () => setState(() {}),
            )),
      ],
    );
  }

  Widget _seccionProductoNuevo() {
    final fmt = NumberFormat('#,##0.##', 'es_CO');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.shopping_bag_outlined, size: 16, color: Colors.green.shade700),
          ),
          const SizedBox(width: 8),
          Text('Productos de reemplazo',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13, color: _kText)),
          if (_productosNuevos.isNotEmpty) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _kGreen.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text('${_productosNuevos.length}',
                  style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: _kGreen)),
            ),
          ],
        ]),
        const SizedBox(height: 10),

        // Lista de productos ya agregados
        ..._productosNuevos.map((item) => Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green.shade200),
          ),
          child: Row(children: [
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(color: Colors.green.shade100,
                  borderRadius: BorderRadius.circular(8)),
              child: Icon(Icons.check_rounded, size: 16, color: Colors.green.shade700),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item.producto.nombre,
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
                Text(
                  '\$${fmt.format(item.producto.precio)}  •  Subtotal: \$${fmt.format(item.subtotal)}',
                  style: GoogleFonts.inter(fontSize: 11, color: Colors.green.shade700),
                ),
              ]),
            ),
            Row(mainAxisSize: MainAxisSize.min, children: [
              _QtyBtn(icon: Icons.remove_rounded, onTap: () => _decrementarNuevo(item)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  item.cantidad % 1 == 0
                      ? item.cantidad.toStringAsFixed(0)
                      : item.cantidad.toStringAsFixed(1),
                  style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
              _QtyBtn(icon: Icons.add_rounded, onTap: () => _incrementarNuevo(item)),
            ]),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => setState(() {
                _productosNuevos.remove(item);
                _montoRecibidoCtrl.clear();
              }),
              child: const Icon(Icons.close_rounded, size: 18, color: _kTextMuted),
            ),
          ]),
        )),

        // Botón que abre el buscador de productos en un dialog
        GestureDetector(
          onTap: _abrirBuscadorDialog,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _kSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kBorder),
            ),
            child: Row(children: [
              const Icon(Icons.search_rounded, size: 18, color: _kTextMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _productosNuevos.isEmpty
                      ? 'Buscar producto por nombre o código...'
                      : 'Agregar otro producto...',
                  style: GoogleFonts.inter(fontSize: 13, color: _kTextMuted),
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 13, color: _kTextMuted),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _resumenSaldo() {
    final fmt = NumberFormat.currency(locale: 'es_CO', symbol: '\$');
    final hayPendiente = _saldoPendiente > 0;
    final hayDevolver  = _saldoADevolver > 0;
    final color       = hayPendiente ? Colors.orange.shade700 : Colors.green.shade700;
    final bgColor     = hayPendiente ? Colors.orange.shade50  : Colors.green.shade50;
    final borderColor = hayPendiente ? Colors.orange.shade200 : Colors.green.shade200;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(children: [
        _SaldoRow(label: 'Valor devuelto',           valor: _totalDevuelto, fmt: fmt),
        _SaldoRow(label: 'Total productos nuevos',  valor: _totalNuevo,    fmt: fmt),
        const Divider(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              hayPendiente ? '⚠ Diferencia a cobrar'
                  : hayDevolver ? '↩ A su favor'
                  : '✅ Sin diferencia',
              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.bold, color: color),
            ),
            Text(
              fmt.format(hayPendiente ? _saldoPendiente : hayDevolver ? _saldoADevolver : 0),
              style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold, color: color),
            ),
          ],
        ),
      ]),
    );
  }

  // ─────────────────────────────────────────────────────
  //  Helpers
  // ─────────────────────────────────────────────────────

  Widget _dropdownResultados({
    required int itemCount,
    required Widget Function(BuildContext, int) itemBuilder,
  }) {
    // Altura máxima: ~5 filas de 56px + separadores; con más resultados aparece scroll
    const double rowHeight = 58.0;
    final double maxH      = rowHeight * 5 + 1;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kBorder),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ListView.separated(
            shrinkWrap: itemCount <= 5,
            physics: itemCount > 5
                ? const ClampingScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            itemCount: itemCount,
            separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade100),
            itemBuilder: itemBuilder,
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDeco(String? hint) => InputDecoration(
    hintText: hint,
    hintStyle: GoogleFonts.inter(fontSize: 13, color: _kTextMuted),
    filled: true,
    fillColor: _kSurface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _kBorder)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _kBorder)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _kGreen, width: 1.5)),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Tipo-selector button
// ─────────────────────────────────────────────────────────────────────────────

class _TipoBtn extends StatelessWidget {
  final String   label;
  final IconData icon;
  final bool     selected;
  final Color    color;
  final VoidCallback onTap;

  const _TipoBtn({
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Expanded(
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.08) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color : _kBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: selected ? color : _kTextMuted),
            const SizedBox(width: 6),
            Text(label, style: GoogleFonts.inter(
              fontSize: 13, fontWeight: FontWeight.w600,
              color: selected ? color : _kTextMuted,
            )),
          ],
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Modelos internos
// ─────────────────────────────────────────────────────────────────────────────

class _ItemCtrl {
  final ProductoDisponibleModel producto;
  final TextEditingController cantidadCtrl;
  final TextEditingController motivoCtrl;
  bool seleccionado;
  /// true: va a averías (como siempre). false: vino bien y vuelve al stock.
  bool danado = true;

  _ItemCtrl.fromProducto(this.producto)
      : cantidadCtrl = TextEditingController(
            text: producto.disponible >= 1
                ? producto.disponible.toStringAsFixed(0)
                : producto.disponible.toStringAsFixed(2)),
        motivoCtrl   = TextEditingController(),
        seleccionado = true;

  void dispose() {
    cantidadCtrl.dispose();
    motivoCtrl.dispose();
  }
}

class _ItemNuevo {
  final Producto producto;
  double cantidad;
  _ItemNuevo(this.producto) : cantidad = 1;
  double get subtotal => producto.precio * cantidad;

  Map<String, dynamic> toPayload() => {
    'producto':        producto.id,
    'cantidad':        cantidad.toString(),
    'precio_unitario': producto.precio.toString(),
    'descuento':       0,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
//  Widgets auxiliares
// ─────────────────────────────────────────────────────────────────────────────

class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _QtyBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 28, height: 28,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.green.shade300),
      ),
      child: Icon(icon, size: 16, color: Colors.green.shade700),
    ),
  );
}

class _SaldoRow extends StatelessWidget {
  final String label;
  final double valor;
  final NumberFormat fmt;
  const _SaldoRow({required this.label, required this.valor, required this.fmt});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: GoogleFonts.inter(fontSize: 12, color: Colors.grey.shade600)),
        Text(fmt.format(valor), style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

class _FormLabel extends StatelessWidget {
  final String label;
  final Widget child;
  const _FormLabel({required this.label, required this.child});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600,
          color: Colors.grey.shade600)),
      const SizedBox(height: 6),
      child,
    ],
  );
}

class _ItemProductoCard extends StatelessWidget {
  final _ItemCtrl    item;
  final VoidCallback onToggle;
  final VoidCallback onChanged;
  final bool         esCambio;
  const _ItemProductoCard({
    super.key,
    required this.item,
    required this.onToggle,
    required this.onChanged,
    this.esCambio = false,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.##', 'es_CO');
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: item.seleccionado ? 1.0 : 0.45,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: item.seleccionado
              ? _kGreen.withValues(alpha: 0.03)
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: item.seleccionado
                ? _kGreen.withValues(alpha: 0.3)
                : _kBorder,
          ),
        ),
        child: Column(children: [
          // Header row: checkbox + nombre + precio
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(children: [
                Transform.scale(
                  scale: 0.9,
                  child: Checkbox(
                    value: item.seleccionado,
                    onChanged: (_) => onToggle(),
                    activeColor: _kGreen,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(item.producto.productoNombre,
                        style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: _kText)),
                    const SizedBox(height: 2),
                    Row(children: [
                      _Chip(label: '\$${fmt.format(item.producto.precioUnitario)}',
                          color: Colors.blueGrey.shade400),
                      const SizedBox(width: 5),
                      _Chip(label: 'Disponible ${fmt.format(item.producto.disponible)}',
                          color: _kGreen),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
          // Campos de cantidad y motivo
          if (item.seleccionado) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(children: [
                SizedBox(
                  width: 110,
                  child: TextFormField(
                    controller: item.cantidadCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => onChanged(),
                    decoration: _deco('Cantidad',
                        helper: 'Máx: ${fmt.format(item.producto.disponible)}'),
                    style: GoogleFonts.inter(fontSize: 13),
                    validator: (_) {
                      if (!item.seleccionado) return null;
                      final v = double.tryParse(item.cantidadCtrl.text.trim()) ?? 0;
                      if (v <= 0) return 'Ingresa cantidad';
                      if (v > item.producto.disponible)
                        return 'Máx ${fmt.format(item.producto.disponible)}';
                      return null;
                    },
                  ),
                ),
                if (!esCambio) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: item.motivoCtrl,
                      decoration: _deco('Motivo (opcional)'),
                      style: GoogleFonts.inter(fontSize: 13),
                    ),
                  ),
                ],
              ]),
            ),
            if (!esCambio)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Row(children: [
                  Expanded(child: _estadoBtn('Está bien · vuelve al stock', Icons.check_circle_outline_rounded,
                      !item.danado, _kGreen, () {
                    item.danado = false;
                    onChanged();
                  })),
                  const SizedBox(width: 8),
                  Expanded(child: _estadoBtn('Dañado · va a averías', Icons.broken_image_outlined,
                      item.danado, const Color(0xFFB45309), () {
                    item.danado = true;
                    onChanged();
                  })),
                ]),
              ),
          ],
        ]),
      ),
    );
  }

  Widget _estadoBtn(String t, IconData i, bool on, Color c, VoidCallback f) => Material(
    color: on ? c.withValues(alpha: 0.10) : Colors.white,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: f,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(10),
            border: Border.all(color: on ? c : _kBorder, width: on ? 1.5 : 1)),
        child: Row(children: [
          Icon(i, size: 16, color: on ? c : Colors.grey.shade500),
          const SizedBox(width: 6),
          Expanded(child: Text(t, maxLines: 2,
              style: GoogleFonts.inter(fontSize: 11.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  color: on ? c : _kText))),
        ]),
      ),
    ),
  );

  InputDecoration _deco(String label, {String? helper}) => InputDecoration(
    labelText: label,
    helperText: helper,
    labelStyle: GoogleFonts.inter(fontSize: 11),
    helperStyle: GoogleFonts.inter(fontSize: 10),
    isDense: true,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: _kBorder)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: _kBorder)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _kGreen, width: 1.5)),
  );
}

class _Chip extends StatelessWidget {
  final String label;
  final Color  color;
  const _Chip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(label, style: GoogleFonts.inter(
        fontSize: 10, fontWeight: FontWeight.w600, color: color)),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Buscador de ventas (sin cambios)
// ─────────────────────────────────────────────────────────────────────────────

class _BuscadorVentasSheet extends StatefulWidget {
  final int?         tiendaId;
  final VentaService ventaService;

  const _BuscadorVentasSheet({
    required this.tiendaId,
    required this.ventaService,
  });

  static Future<VentaResumenModel?> show(
    BuildContext context, {
    required int?         tiendaId,
    required VentaService ventaService,
  }) =>
      showModalBottomSheet<VentaResumenModel>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _BuscadorVentasSheet(tiendaId: tiendaId, ventaService: ventaService),
      );

  @override
  State<_BuscadorVentasSheet> createState() => _BuscadorVentasSheetState();
}

class _BuscadorVentasSheetState extends State<_BuscadorVentasSheet> {
  final _ctrl                     = TextEditingController();
  DateTime                _fechaSel  = DateTime.now();
  List<VentaResumenModel> _ventas    = [];
  List<VentaResumenModel> _filtradas = [];
  bool                    _cargando  = true;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_filtrar);
    _cargarVentas();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _cargarVentas() async {
    setState(() => _cargando = true);
    final fecha = DateFormat('yyyy-MM-dd').format(_fechaSel);
    final raw   = await widget.ventaService.listarVentas(
      tiendaId: widget.tiendaId, fecha: fecha,
    );
    if (!mounted) return;
    final ventas = raw
        .map((e) => VentaResumenModel.fromJson(e))
        .where((v) => v.estado != 'anulada')
        .toList();
    setState(() { _ventas = ventas; _cargando = false; });
    _filtrar();
  }

  void _filtrar() {
    final q = _ctrl.text.toLowerCase();
    setState(() {
      _filtradas = q.isEmpty
          ? _ventas
          : _ventas.where((v) =>
              v.numeroFactura.toLowerCase().contains(q) ||
              v.clienteNombre.toLowerCase().contains(q)).toList();
    });
  }

  Future<void> _seleccionarFecha() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fechaSel,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
      locale: const Locale('es', 'CO'),
    );
    if (picked == null || !mounted) return;
    setState(() { _fechaSel = picked; _ctrl.clear(); });
    _cargarVentas();
  }

  String _labelFecha() {
    final hoy  = DateTime.now();
    final ayer = hoy.subtract(const Duration(days: 1));
    if (_fechaSel.year == hoy.year && _fechaSel.month == hoy.month &&
        _fechaSel.day == hoy.day) return 'Hoy';
    if (_fechaSel.year == ayer.year && _fechaSel.month == ayer.month &&
        _fechaSel.day == ayer.day) return 'Ayer';
    return DateFormat('dd/MM/yyyy').format(_fechaSel);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(locale: 'es_CO', symbol: '\$');
    return Container(
      height: MediaQuery.of(context).size.height * 0.80,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(children: [
        Center(
          child: Container(
            width: 40, height: 4,
            margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: _kBorder, borderRadius: BorderRadius.circular(2)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(children: [
            Text('Buscar venta',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 16, color: _kText)),
            const Spacer(),
            GestureDetector(
              onTap: _seleccionarFecha,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _kMintLight,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _kGreen.withValues(alpha: 0.3)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.calendar_today_rounded, size: 13, color: _kGreen),
                  const SizedBox(width: 5),
                  Text(_labelFecha(), style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w600, color: _kGreen)),
                  const SizedBox(width: 3),
                  const Icon(Icons.expand_more_rounded, size: 14, color: _kGreen),
                ]),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: TextField(
            controller: _ctrl,
            autofocus: true,
            decoration: InputDecoration(
              hintText: 'Buscar por factura o cliente...',
              hintStyle: GoogleFonts.inter(fontSize: 13, color: _kTextMuted),
              prefixIcon: const Icon(Icons.search_rounded, color: _kTextMuted, size: 18),
              suffixIcon: _ctrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: _kTextMuted),
                      onPressed: _ctrl.clear)
                  : null,
              filled: true, fillColor: _kSurface,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _kBorder)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _kBorder)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _kGreen, width: 1.5)),
            ),
            style: GoogleFonts.inter(fontSize: 14, color: _kText),
          ),
        ),
        const Divider(height: 1, color: _kBorder),
        Expanded(
          child: _cargando
              ? const Center(child: CircularProgressIndicator(color: _kGreen))
              : _ventas.isEmpty
                  ? _buildEmpty()
                  : _filtradas.isEmpty
                      ? Center(child: Text('Sin resultados',
                            style: GoogleFonts.inter(color: _kTextMuted)))
                      : ListView.separated(
                          itemCount: _filtradas.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: _kBorder),
                          itemBuilder: (_, i) {
                            final v = _filtradas[i];
                            return ListTile(
                              onTap: () => Navigator.pop(context, v),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 6),
                              leading: Container(
                                width: 40, height: 40,
                                decoration: BoxDecoration(
                                  color: _kMintLight,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.receipt_long_rounded,
                                    size: 20, color: _kGreen),
                              ),
                              title: Text(v.numeroFactura,
                                  style: GoogleFonts.inter(fontWeight: FontWeight.w600,
                                      fontSize: 14, color: _kText)),
                              subtitle: Text(v.clienteNombre,
                                  style: GoogleFonts.inter(fontSize: 12, color: _kTextMuted)),
                              trailing: Text(fmt.format(v.total),
                                  style: GoogleFonts.inter(fontWeight: FontWeight.bold,
                                      fontSize: 14, color: _kGreen)),
                            );
                          },
                        ),
        ),
      ]),
    );
  }

  Widget _buildEmpty() => Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      const Icon(Icons.receipt_long_rounded, size: 48, color: _kBorder),
      const SizedBox(height: 12),
      Text(
        'Sin ventas ${_labelFecha().toLowerCase() == 'hoy' ? 'hoy' : 'el ${_labelFecha().toLowerCase()}'}',
        style: GoogleFonts.inter(color: _kTextMuted, fontSize: 14),
      ),
      const SizedBox(height: 8),
      TextButton.icon(
        onPressed: _seleccionarFecha,
        icon: const Icon(Icons.calendar_today_rounded, size: 15),
        label: Text('Cambiar fecha', style: GoogleFonts.inter(fontSize: 13)),
        style: TextButton.styleFrom(foregroundColor: _kGreen),
      ),
    ]),
  );
}

Future<void> _kickCajonDevolucion() async {
  try {
    if (ThermalPrinterService.isWebUsbSupported) {
      if (!await ThermalPrinterService.hasCashDrawer()) return;
      final dev = await ThermalPrinterService.getAutoDevice();
      if (dev != null) await ThermalPrinterService.kickDrawer(dev);
    } else if (!kIsWeb && await ThermalPrinterService.hasCashDrawer()) {
      final bytes = await ThermalPrinterService.buildDrawerBytes();
      await WindowsPrinterService.printRaw(bytes);
    }
  } catch (_) {}
}
