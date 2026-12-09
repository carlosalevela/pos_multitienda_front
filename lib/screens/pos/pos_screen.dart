// lib/screens/pos/pos_screen.dart
//
// POS del cajero en tres pasos: ① Vender → ② Cobrar → ③ Venta lista.
// En el celular, «Ver lista» abre lo que lleva el cliente antes de cobrar.

import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../providers/pos_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cliente_provider.dart';
import '../../models/producto.dart';
import '../../models/item_carrito.dart';
import '../../models/cliente.dart';
import '../../models/cuenta_bancaria.dart';
import '../../services/inventario_service.dart';
import '../../services/cliente_service.dart';
import '../clientes/widgets/separado_form.dart';
import '../../providers/notificaciones_provider.dart';
import '../../services/recibo_pdf_service.dart';
import '../../services/cotizacion_pdf_service.dart';
import '../../services/thermal_printer_service.dart';
import '../../services/windows_printer_service.dart';
import '../../providers/config_provider.dart';
import '../../services/barcode_service.dart';
import '../../services/bono_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import '../devoluciones/widgets/devolucion_form_sheet.dart';
import '../../widgets/common/escaneo_productos.dart';
import '../clientes/widgets/cliente_contacto.dart' show pesosCO, abrirWhatsAppNumero;
import 'pos_estilo.dart';
import 'pos_carrito_widgets.dart';
import 'pos_venta_lista.dart';

// ── Design system (Material You / Enterprise POS) ─────────
const _kGreen          = PosC.verde;
const _kGreenDark      = PosC.verdeOscuro;
const _kGreenLight     = PosC.verdeSuave;
const _kSurface        = PosC.fondo;
const _kCard           = PosC.tarjeta;
const _kSurfaceLow     = PosC.sup1;
const _kSurfaceMid     = PosC.sup2;
const _kSurfaceHigh    = PosC.sup3;
const _kBorder         = PosC.borde;
const _kText           = PosC.texto;
const _kTextSub        = PosC.textoSub;
const _kTextMuted      = PosC.textoSuave;
const _kError          = PosC.error;
const _kErrorBg        = PosC.errorFondo;
const _kAmber          = PosC.ambar;

enum _ViewMode { gridLarge, gridMedium, gridSmall, list }

/// Pasos de la venta. «carrito» solo existe en el celular.
enum _Paso { vender, carrito, cobrar, lista }

class PosScreen extends StatefulWidget {
  final void Function(String screen)? onNavigate;
  const PosScreen({super.key, this.onNavigate});

  /// Al confirmar: abre el cajón y guarda el recibo (equipo + servidor).
  /// Las pruebas lo apagan porque no hay impresora ni carpeta de documentos.
  @visibleForTesting
  static bool efectosDeCaja = true;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _searchCtrl           = TextEditingController();
  final _montoCtrl            = TextEditingController();
  final _descuentoCtrl        = TextEditingController();
  final _mixtoEfectivoCtrl    = TextEditingController();
  final _bonoCtrl             = TextEditingController();
  final _bonoEfectivoCtrl     = TextEditingController();
  final _refCtrl              = TextEditingController();
  final _focoRecibe           = FocusNode();
  final _focoBuscar           = FocusNode();
  bool  _validandoBono        = false;

  // Paso de la venta y lo que quedó de la última (para «Venta lista»).
  _Paso       _paso = _Paso.vender;
  VentaHecha? _ventaHecha;
  // Para distinguir a la pistola (escribe muy rápido) del cajero.
  final List<DateTime> _teclasRecibe = [];

  // Categories
  List<Map<String, dynamic>> _categorias   = [];
  int?                       _catId;
  bool                       _cargandoCats = false;

  // Client
  Cliente?  _clienteSeleccionado;
  int       _separadosCliente  = 0;
  DateTime? _fechaLimite;

  // Alerts
  int _countStockBajo = 0;
  NotificacionesProvider? _notifProv;

  // View mode
  _ViewMode _viewMode = _ViewMode.gridMedium;

  // Notification dropdown
  final _notifLink = LayerLink();
  OverlayEntry? _notifOverlay;

  Timer? _debounceSearch;
  StreamSubscription<String>? _barcodeSub;

  // Barcode scanner pulse indicator
  bool   _scanActivo      = false;
  Timer? _scanPulseTimer;

  @override
  void initState() {
    super.initState();
    _barcodeSub = BarcodeService.instance.onBarcode.listen(_onBarcode);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notifProv = context.read<NotificacionesProvider>()..iniciarPolling();
      _cargarAlertas();
      _cargarCategorias();
      context.read<PosProvider>().cargarTicketsGuardados();
      _cargarConfig();
    });
  }

  @override
  void dispose() {
    _barcodeSub?.cancel();
    _scanPulseTimer?.cancel();
    _notifProv?.detenerPolling();
    _searchCtrl.dispose();
    _montoCtrl.dispose();
    _descuentoCtrl.dispose();
    _mixtoEfectivoCtrl.dispose();
    _bonoCtrl.dispose();
    _bonoEfectivoCtrl.dispose();
    _refCtrl.dispose();
    _focoRecibe.dispose();
    _focoBuscar.dispose();
    _debounceSearch?.cancel();
    _notifOverlay?.remove();
    super.dispose();
  }

  // ── Carga inicial ────────────────────────────────────────

  Future<void> _cargarConfig() async {
    final auth = context.read<AuthProvider>();
    final tiendaId = auth.tiendaId;
    if (tiendaId <= 0) return;
    final empresaId = int.tryParse(auth.empresaId);
    final config = context.read<ConfigProvider>();
    // Siempre recargar para reflejar cambios del admin (tipoPapel, cuentas, etc.)
    await config.cargar(tiendaId, empresaId: empresaId);
  }

  Future<void> _cargarAlertas() async {
    final tid = context.read<AuthProvider>().tiendaId;
    final tidOpt = tid > 0 ? tid : null;
    try {
      final r = await InventarioService().getInventario(tiendaId: tidOpt, alerta: 'bajo');
      if (mounted && r['success'] == true) {
        setState(() => _countStockBajo = (r['data'] as List).length);
      }
    } catch (_) {}
  }

  Future<void> _cargarCategorias() async {
    setState(() => _cargandoCats = true);
    final tid = context.read<AuthProvider>().tiendaId;
    final r = await InventarioService().getCategorias(
      tiendaId: tid > 0 ? tid : null,
    );
    if (mounted) {
      final cats = (r['success'] == true
              ? r['data'] as List<Map<String, dynamic>>
              : <Map<String, dynamic>>[])
          .map((c) => {'id': c['id'] as int?, 'nombre': c['nombre'] as String})
          .toList();
      cats.sort((a, b) =>
          (a['nombre'] as String).compareTo(b['nombre'] as String));
      setState(() {
        _cargandoCats = false;
        _categorias = cats;
      });
    }
  }

  Future<void> _cargarTodos() async {
    final tid = context.read<AuthProvider>().tiendaId;
    context.read<PosProvider>().cargarProductos(
      tiendaId:    tid > 0 ? tid : null,
      categoriaId: _catId,
    );
  }

  Future<void> _seleccionarCategoria(int? catId) async {
    setState(() => _catId = catId);
    _searchCtrl.clear();
    final tid = context.read<AuthProvider>().tiendaId;
    context.read<PosProvider>().cargarProductos(
      tiendaId:    tid > 0 ? tid : null,
      categoriaId: catId,
    );
  }

  void _limpiarBusqueda() {
    _searchCtrl.clear();
    final tid = context.read<AuthProvider>().tiendaId;
    context.read<PosProvider>().buscarProductos('', tid > 0 ? tid : 0);
  }

  Future<void> _cargarClienteResumen(int clienteId) async {
    final resumen = await ClienteService().getClienteResumen(clienteId);
    if (!mounted) return;
    setState(() => _separadosCliente = (resumen['separados_activos'] as int?) ?? 0);

    // Aplicar descuento del tier si el cliente lo tiene y el carrito ya tiene items
    final pct = _clienteSeleccionado?.tierInfo?.descuentoPct ?? 0;
    if (pct > 0) {
      final pos = context.read<PosProvider>();
      if (pos.total > 0) {
        pos.setDescuentoPorcentaje(pct.round());
        _descuentoCtrl.text = pos.descuento.toStringAsFixed(0);
      }
      // Si el carrito está vacío, el descuento se aplicará en _aplicarDescuentoTierSiNecesario
      // cuando se agregue el primer producto.
    }
  }

  // Aplica el descuento del tier del cliente seleccionado al agregar un producto,
  // sólo si aún no hay descuento manual activo.
  void _aplicarDescuentoTierSiNecesario() {
    final pct = _clienteSeleccionado?.tierInfo?.descuentoPct ?? 0;
    if (pct <= 0) return;
    final pos = context.read<PosProvider>();
    if (pos.descuento == 0 && pos.total > 0) {
      pos.setDescuentoPorcentaje(pct.round());
      _descuentoCtrl.text = pos.descuento.toStringAsFixed(0);
    }
  }

  // ── Lector de código de barras ───────────────────────────

  void _pulsarEscaner() {
    setState(() => _scanActivo = true);
    _scanPulseTimer?.cancel();
    _scanPulseTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _scanActivo = false);
    });
  }

  Future<void> _onBarcode(String codigo) async {
    if (!mounted) return;
    // Ignorar si hay un modal/diálogo encima (ej: buscador, separado form)
    if (ModalRoute.of(context)?.isCurrent == false) return;
    _pulsarEscaner();

    // Escanear en «Venta lista» empieza la siguiente venta; en «Cobrar»
    // vuelve a la lista (y se quita el código si cayó en un campo de cobro).
    if (_paso == _Paso.lista) {
      _nuevaVenta();
    } else if (_paso == _Paso.cobrar) {
      _quitarCodigoDeCampos(codigo);
      setState(() => _paso = _Paso.vender);
    }

    // La pistola también "escribe" el código en la búsqueda: se limpia.
    _limpiarBusqueda();
    // Solo el código exacto; si lo tienen varios productos, se escoge.
    final p = await resolverEscaneo(context, codigo, tiendaId: _tiendaEscaneo);
    if (p == null || !mounted) return;
    final r = _agregarEscaneado(p);
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(r.texto),
        backgroundColor: _kAmber,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ));
    }
  }

  int? get _tiendaEscaneo {
    final t = context.read<AuthProvider>().tiendaId;
    return t > 0 ? t : null;
  }

  /// Agrega lo escaneado al carrito (si hay stock).
  LecturaCamara _agregarEscaneado(Producto p) {
    if (p.stockActual <= 0) return LecturaCamara('${p.nombre}: sin stock disponible', ok: false);
    context.read<PosProvider>().agregarAlCarrito(p);
    _aplicarDescuentoTierSiNecesario();
    HapticFeedback.lightImpact();
    return LecturaCamara('${p.nombre} · ${pesosCO(p.precio)}');
  }

  /// Cámara del celular: se queda abierta para escanear varios seguidos.
  Future<void> _escanearConCamara() => escanearVarios(context,
      alLeer: (ctx, codigo) => leerConCamara(ctx, codigo, tiendaId: _tiendaEscaneo, agregar: _agregarEscaneado));

  // ══════════════════════════════════════════════════════════
  // BUILD
  // ══════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final pos    = context.watch<PosProvider>();
    final auth   = context.watch<AuthProvider>();
    final notif  = context.watch<NotificacionesProvider>();
    context.watch<ConfigProvider>(); // garantiza rebuild cuando cargan cuentas

    return Container(
      color: _kSurface,
      child: LayoutBuilder(builder: (ctx, constraints) {
        final movil = constraints.maxWidth < 600;
        final paso = _pasoVisible(pos, movil);
        final Widget cuerpo = switch (paso) {
          _Paso.vender  => movil
              ? _venderMovil(pos, auth, notif)
              : _venderPc(pos, auth, notif, constraints.maxWidth),
          _Paso.carrito => _carritoMovil(pos, auth),
          _Paso.cobrar  => movil
              ? _cobrarMovil(pos, auth)
              : _cobrarPc(pos, auth, constraints.maxWidth),
          _Paso.lista   => PosVentaLista(
              key: ValueKey('lista_${_ventaHecha!.numeroFactura}'),
              venta: _ventaHecha!,
              movil: movil,
              onImprimir: () => _imprimirVenta(_ventaHecha!),
              onWhatsApp: (tel) => _enviarWhatsApp(_ventaHecha!, tel),
              onNuevaVenta: _nuevaVenta,
            ),
        };
        return PopScope(
          canPop: paso == _Paso.vender,
          onPopInvokedWithResult: (hecho, _) {
            if (!hecho) _atras();
          },
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.f2): () {
                if (paso == _Paso.vender || paso == _Paso.carrito) {
                  _irACobrar(pos);
                } else if (paso == _Paso.cobrar) {
                  _confirmar(pos, auth);
                }
              },
              const SingleActivator(LogicalKeyboardKey.escape): () {
                if (paso == _Paso.cobrar || paso == _Paso.carrito) _atras();
              },
            },
            child: cuerpo,
          ),
        );
      }),
    );
  }

  /// El paso que se puede mostrar (sin productos no se cobra).
  _Paso _pasoVisible(PosProvider pos, bool movil) {
    var paso = _paso;
    if (paso == _Paso.cobrar && pos.carrito.isEmpty && !pos.procesando) paso = _Paso.vender;
    if (paso == _Paso.lista && _ventaHecha == null) paso = _Paso.vender;
    if (paso == _Paso.carrito && !movil) paso = _Paso.vender;
    return paso;
  }

  // ── Navegación entre pasos ───────────────────────────────

  void _irACobrar(PosProvider pos) {
    if (pos.carrito.isEmpty) {
      _showSnack('Agrega al menos un producto', _kAmber);
      return;
    }
    pos.limpiarMensajes();
    if (pos.metodoPago == 'efectivo') pos.setMontoRecibido(_leerPesos(_montoCtrl.text));
    setState(() => _paso = _Paso.cobrar);
    if (pos.metodoPago == 'efectivo') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focoRecibe.requestFocus();
      });
    }
  }

  void _atras() {
    final movil = MediaQuery.sizeOf(context).width < 600;
    setState(() {
      switch (_paso) {
        case _Paso.cobrar:
          _paso = movil ? _Paso.carrito : _Paso.vender;
        case _Paso.carrito:
          _paso = _Paso.vender;
        case _Paso.lista:
          _ventaHecha = null;
          _paso = _Paso.vender;
        case _Paso.vender:
          break;
      }
    });
  }

  void _nuevaVenta() {
    context.read<PosProvider>().limpiarMensajes();
    setState(() {
      _ventaHecha = null;
      _paso = _Paso.vender;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && MediaQuery.sizeOf(context).width >= 600) _focoBuscar.requestFocus();
    });
  }

  static double _leerPesos(String s) =>
      double.tryParse(s.replaceAll(RegExp(r'\D'), '')) ?? 0;

  static String _miles(double v) => v <= 0 ? '' : pesosCO(v).substring(1);

  static String _nProductos(int n) => n == 1 ? '1 producto' : '$n productos';

  /// Tras tocar un producto: si venía de una búsqueda, se limpia; si estaba
  /// mirando una categoría, la lista se queda para seguir agregando.
  void _trasAgregar() {
    if (_searchCtrl.text.isEmpty) return;
    _searchCtrl.clear();
    if (_catId != null) {
      _cargarTodos();
    } else {
      _limpiarBusqueda();
    }
    setState(() {});
  }

  /// La pistola escribe el código donde esté el cursor: se lo quitamos al
  /// campo de cobro para que no quede un descuento o un efectivo de más.
  void _quitarCodigoDeCampos(String codigo) {
    final pos = context.read<PosProvider>();
    bool quitar(TextEditingController c) {
      final t = c.text;
      final limpio = t.replaceAll(RegExp(r'\D'), '');
      final cod = codigo.replaceAll(RegExp(r'\D'), '');
      if (t.endsWith(codigo)) {
        c.text = t.substring(0, t.length - codigo.length);
        return true;
      }
      if (cod.isNotEmpty && limpio.endsWith(cod)) {
        final resto = limpio.substring(0, limpio.length - cod.length);
        c.text = _miles(double.tryParse(resto) ?? 0);
        return true;
      }
      return false;
    }
    if (quitar(_montoCtrl)) pos.setMontoRecibido(_leerPesos(_montoCtrl.text));
    if (quitar(_mixtoEfectivoCtrl)) pos.setMixtoEfectivo(_leerPesos(_mixtoEfectivoCtrl.text));
    if (quitar(_descuentoCtrl)) pos.setDescuento(double.tryParse(_descuentoCtrl.text) ?? 0);
    if (quitar(_refCtrl)) pos.setReferenciaPago(_refCtrl.text);
  }

  // ══════════════════════════════════════════════════════════
  // ① VENDER — computador
  // ══════════════════════════════════════════════════════════

  Widget _venderPc(PosProvider pos, AuthProvider auth, NotificacionesProvider notif, double ancho) {
    final panel = ancho >= 1300 ? 540.0 : (ancho * 0.42).clamp(400.0, 540.0);
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Column(children: [
          _buildSearchBar(pos, auth, notif),
          _buildCategoryTabs(),
          Expanded(child: _buildProductGrid(pos, auth)),
        ]),
      ),
      SizedBox(width: panel, child: _panelLleva(pos, auth)),
    ]);
  }

  bool _esNuevo(PosProvider pos, int i) =>
      i == pos.carrito.length - 1 && pos.carrito[i].producto.id == pos.ultimoProductoId;

  Widget _panelLleva(PosProvider pos, AuthProvider auth) {
    final carrito = pos.carrito;
    final columnaMayor = carrito.any((i) => i.puedeMayoreo);
    return Container(
      decoration: const BoxDecoration(
        color: _kCard,
        border: Border(left: BorderSide(color: _kSurfaceHigh)),
      ),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Lo que lleva el cliente', style: posT(18, w: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  carrito.isEmpty
                      ? 'Toca un producto o escanea el código'
                      : '${pos.unidades} unidades · ${_nProductos(carrito.length)}',
                  style: posT(13, c: _kTextMuted),
                ),
              ]),
            ),
            _botonCliente(),
          ]),
        ),
        if (pos.hayTicketsParkados)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
            child: _tabsTickets(pos),
          ),
        if (_clienteSeleccionado != null) _buildClienteCard(),
        if (_separadosCliente > 0) _buildSeparadosBadge(),
        const SizedBox(height: 8),
        Expanded(
          child: carrito.isEmpty
              ? _carritoVacio()
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: LayoutBuilder(builder: (_, c) {
                    const alto = FilaCarritoPc.alto + 4;
                    final orden = ordenVisible(carrito);
                    final caben = max(1, (c.maxHeight / alto).floor());
                    final hayMas = orden.length > caben;
                    final mostrar = hayMas
                        ? max(1, ((c.maxHeight - 56) / alto).floor())
                        : orden.length;
                    return SingleChildScrollView(
                      child: Column(children: [
                        for (final i in orden.take(mostrar))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: FilaCarritoPc(
                              key: ValueKey('fila_${carrito[i].producto.id}'),
                              item: carrito[i],
                              nuevo: _esNuevo(pos, i),
                              columnaMayor: columnaMayor,
                              onMenos: () => pos.decrementar(i),
                              onMas: () => pos.incrementar(i),
                              onMayor: () => pos.alternarMayoreo(i),
                            ),
                          ),
                        if (hayMas) _botonVerTodos(pos, orden.length - mostrar),
                      ]),
                    );
                  }),
                ),
        ),
        if (pos.errorMsg.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: _msgBanner(pos.errorMsg, isError: true),
          ),
        if (carrito.isNotEmpty) _pieVender(pos, auth),
      ]),
    );
  }

  Widget _carritoVacio() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 68, height: 68,
              decoration: const BoxDecoration(color: _kSurfaceLow, shape: BoxShape.circle),
              child: const Icon(Icons.shopping_bag_outlined, size: 30, color: _kBorder),
            ),
            const SizedBox(height: 12),
            Text('Todavía no hay productos', style: posT(15, w: FontWeight.w700, c: _kTextSub)),
            const SizedBox(height: 4),
            Text('Busca el producto o pasa el lector de código de barras',
                textAlign: TextAlign.center, style: posT(13, c: _kTextMuted)),
          ]),
        ),
      );

  Widget _botonVerTodos(PosProvider pos, int ocultos) => PosToque(
        key: const Key('pos_ver_todos'),
        etiqueta: 'Ver todos los productos',
        onTap: () => mostrarVentanaCarrito(context),
        child: Container(
          height: 48,
          margin: const EdgeInsets.only(top: 4),
          decoration: BoxDecoration(
            color: _kSurfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kSurfaceHigh),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.list_alt_rounded, size: 18, color: _kGreenDark),
            const SizedBox(width: 8),
            Text('Ver los ${pos.carrito.length} productos',
                style: posT(14, w: FontWeight.w800, c: _kGreenDark)),
            Text('  ·  $ocultos más', style: posT(13, c: _kTextMuted)),
          ]),
        ),
      );

  Widget _accionPanel(IconData icono, String texto, VoidCallback onTap,
          {Color color = _kTextSub, Key? key}) =>
      Expanded(
        child: PosToque(
          key: key,
          etiqueta: texto,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              Icon(icono, size: 19, color: color),
              const SizedBox(height: 3),
              Text(texto, style: posT(11.5, w: FontWeight.w600, c: color)),
            ]),
          ),
        ),
      );

  Widget _lineasTotal(PosProvider pos, {double tam = 32}) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('Total', style: posT(15, w: FontWeight.w600, c: _kTextSub)),
              const Spacer(),
              Text(pesos(pos.totalConDescuento),
                  style: posT(tam, w: FontWeight.w800, espaciado: -.5)),
            ],
          ),
          if (pos.descuento > 0)
            Row(children: [
              Text('Descuento', style: posT(12.5, w: FontWeight.w600, c: _kTextMuted)),
              const Spacer(),
              Text('− ${pesos(pos.descuento)}', style: posT(12.5, w: FontWeight.w600, c: _kTextMuted)),
            ]),
          if (pos.ahorroMayoreo > 0)
            Row(children: [
              Text('Ahorro por mayor (${_nProductos(pos.lineasMayoreo)})',
                  style: posT(12.5, w: FontWeight.w700, c: _kGreenDark)),
              const Spacer(),
              Text('− ${pesos(pos.ahorroMayoreo)}',
                  style: posT(12.5, w: FontWeight.w700, c: _kGreenDark)),
            ]),
        ],
      );

  Widget _pieVender(PosProvider pos, AuthProvider auth) => Container(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
        decoration: const BoxDecoration(
          color: _kCard,
          border: Border(top: BorderSide(color: _kSurfaceHigh)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            _accionPanel(Icons.bookmark_add_outlined, 'Apartar', () => _abrirSeparado(pos, auth)),
            _accionPanel(Icons.request_quote_outlined, 'Cotización', () => _generarCotizacion(pos, auth)),
            _accionPanel(Icons.replay_rounded, 'Devolución',
                () => DevolucionFormSheet.show(context, onCreada: (_) {})),
            _accionPanel(Icons.delete_sweep_outlined, 'Vaciar', () => _confirmarLimpiar(pos),
                color: _kError),
          ]),
          const SizedBox(height: 8),
          _lineasTotal(pos),
          const SizedBox(height: 12),
          SizedBox(
            height: 60,
            width: double.infinity,
            child: FilledButton(
              key: const Key('pos_cobrar'),
              onPressed: () => _irACobrar(pos),
              style: FilledButton.styleFrom(
                backgroundColor: _kGreenDark,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Cobrar ${pesos(pos.totalConDescuento)}',
                        style: posT(18, w: FontWeight.w800, c: Colors.white)),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('F2', style: posT(12, w: FontWeight.w800, c: Colors.white)),
                ),
              ]),
            ),
          ),
        ]),
      );

  Widget _botonCliente() {
    final c = _clienteSeleccionado;
    return PosToque(
      key: const Key('pos_cliente'),
      etiqueta: 'Cliente',
      onTap: _mostrarAsociarCliente,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kBorder),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(c == null ? Icons.person_add_alt_1_rounded : Icons.manage_accounts_rounded,
              size: 16, color: c == null ? _kTextSub : _kGreenDark),
          const SizedBox(width: 6),
          Text(c == null ? 'Cliente' : 'Cambiar', style: posT(13, w: FontWeight.w700, c: _kTextSub)),
        ]),
      ),
    );
  }

  Widget _tabsTickets(PosProvider pos) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          _ticketTab(
            label: pos.numeroActual != null ? '#${pos.numeroActual}' : 'Nuevo',
            total: pos.total,
            items: pos.unidades,
            isActive: true,
          ),
          ...pos.ticketsParkados.asMap().entries.map((e) => Padding(
                padding: const EdgeInsets.only(left: 6),
                child: _ticketTab(
                  label: '#${e.value.numero}',
                  total: e.value.total,
                  items: e.value.items,
                  isActive: false,
                  onTap: () {
                    final snap = pos.restaurarTicket(
                      e.key,
                      clienteSnapActual: _clienteSnap(_clienteSeleccionado),
                      separadosActual:   _separadosCliente,
                    );
                    setState(() {
                      _clienteSeleccionado = snap?.clienteSnap != null
                          ? Cliente.fromJson(snap!.clienteSnap!)
                          : null;
                      _separadosCliente = snap?.separadosCliente ?? 0;
                    });
                    _descuentoCtrl.clear();
                    _montoCtrl.clear();
                    _mixtoEfectivoCtrl.clear();
                    _refCtrl.clear();
                  },
                  onClose: () => _confirmarDescartarTicket(pos, e.key),
                ),
              )),
        ]),
      );

  // ══════════════════════════════════════════════════════════
  // ① VENDER — celular
  // ══════════════════════════════════════════════════════════

  Widget _venderMovil(PosProvider pos, AuthProvider auth, NotificacionesProvider notif) {
    final ultimo = pos.carrito.where((i) => i.producto.id == pos.ultimoProductoId).firstOrNull;
    return Column(children: [
      _buildSearchBar(pos, auth, notif, isMobile: true),
      _buildCategoryTabs(conVista: false),
      Expanded(child: _listaProductosMovil(pos, auth)),
      Container(
        decoration: BoxDecoration(
          color: _kCard,
          border: const Border(top: BorderSide(color: _kSurfaceHigh)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .06), blurRadius: 18, offset: const Offset(0, -6))],
        ),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (ultimo != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: _kGreen, borderRadius: BorderRadius.circular(6)),
                    child: Text('Nuevo', style: posT(11, w: FontWeight.w700, c: Colors.white)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('${ultimo.producto.nombre} · ${pesos(ultimo.precioUnitario)}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: posT(12.5, c: _kTextSub)),
                  ),
                ]),
              ),
            if (pos.errorMsg.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _msgBanner(pos.errorMsg, isError: true),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Row(children: [
                PosToque(
                  key: const Key('pos_ver_lista'),
                  etiqueta: 'Ver lista',
                  onTap: () => setState(() => _paso = _Paso.carrito),
                  child: Container(
                    height: 58,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _kBorder, width: 1.5),
                    ),
                    child: Row(children: [
                      Stack(clipBehavior: Clip.none, children: [
                        const Icon(Icons.shopping_bag_outlined, size: 24, color: _kText),
                        if (pos.unidades > 0)
                          Positioned(
                            top: -8, right: -10,
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 20),
                              height: 20,
                              padding: const EdgeInsets.symmetric(horizontal: 5),
                              decoration: BoxDecoration(
                                  color: _kGreenDark, borderRadius: BorderRadius.circular(10)),
                              alignment: Alignment.center,
                              child: Text('${pos.unidades}',
                                  style: posT(11, w: FontWeight.w800, c: Colors.white)),
                            ),
                          ),
                      ]),
                      const SizedBox(width: 12),
                      Text('Ver lista', style: posT(13.5, w: FontWeight.w800)),
                    ]),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 58,
                    child: FilledButton(
                      key: const Key('pos_cobrar'),
                      onPressed: pos.carrito.isEmpty ? null : () => _irACobrar(pos),
                      style: FilledButton.styleFrom(
                        backgroundColor: _kGreenDark,
                        disabledBackgroundColor: _kSurfaceMid,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          pos.carrito.isEmpty ? 'Cobrar' : 'Cobrar ${pesos(pos.totalConDescuento)}',
                          style: posT(18, w: FontWeight.w800,
                              c: pos.carrito.isEmpty ? _kTextMuted : Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    ]);
  }

  Widget _listaProductosMovil(PosProvider pos, AuthProvider auth) {
    if (pos.buscando || pos.resultados.isEmpty) {
      return _buildProductGrid(pos, auth, isMobile: true);
    }
    final enCarrito = {for (final i in pos.carrito) i.producto.id: i.cantidad};
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      itemCount: pos.resultados.length,
      itemBuilder: (_, k) {
        final p = pos.resultados[k];
        final n = enCarrito[p.id] ?? 0;
        final sinStock = p.stockActual <= 0;
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _kSurfaceLow))),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.nombre, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: posT(14.5, w: FontWeight.w700, c: sinStock ? _kTextMuted : _kText)),
                const SizedBox(height: 2),
                Text(
                  [
                    '${p.stockActual.toInt()} und',
                    if (p.referencia.isNotEmpty) p.referencia,
                  ].join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: posT(12.5, c: _kTextMuted),
                ),
              ]),
            ),
            const SizedBox(width: 10),
            Text(pesos(p.precio),
                style: posT(15, w: FontWeight.w800, c: sinStock ? _kTextMuted : _kGreenDark)),
            const SizedBox(width: 12),
            if (sinStock)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: _kErrorBg, borderRadius: BorderRadius.circular(8)),
                child: Text('Agotado', style: posT(11.5, w: FontWeight.w700, c: _kError)),
              )
            else
              PosToque(
                key: Key('agregar_${p.id}'),
                etiqueta: 'Agregar ${p.nombre}',
                onTap: () {
                  pos.agregarAlCarrito(p);
                  _aplicarDescuentoTierSiNecesario();
                  _trasAgregar();
                  HapticFeedback.lightImpact();
                },
                child: Container(
                  width: 44, height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: n > 0 ? _kGreenDark : _kGreenLight,
                    borderRadius: BorderRadius.circular(12),
                    border: n > 0 ? null : Border.all(color: PosC.verdeBorde, width: 1.5),
                  ),
                  child: n > 0
                      ? Text('$n', style: posT(16, w: FontWeight.w800, c: Colors.white))
                      : const Icon(Icons.add_rounded, size: 24, color: _kGreenDark),
                ),
              ),
          ]),
        );
      },
    );
  }

  Widget _cabeceraMovil({required String titulo, required String sub, Widget? accion}) =>
      Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: const BoxDecoration(
          color: _kCard,
          border: Border(bottom: BorderSide(color: _kSurfaceHigh)),
        ),
        child: Row(children: [
          PosToque(
            key: const Key('pos_atras'),
            etiqueta: 'Volver',
            onTap: _atras,
            child: Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _kSurfaceHigh),
              ),
              child: const Icon(Icons.chevron_left_rounded, color: _kTextSub),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: posT(17, w: FontWeight.w800)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: posT(12.5, c: _kTextMuted)),
            ]),
          ),
          ?accion,
        ]),
      );

  Widget _enlace(String texto, VoidCallback onTap, {Color color = _kGreenDark, Key? key}) => PosToque(
        key: key,
        etiqueta: texto,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(texto, style: posT(13.5, w: FontWeight.w700, c: color)),
        ),
      );

  // ══════════════════════════════════════════════════════════
  // LO QUE LLEVA — celular
  // ══════════════════════════════════════════════════════════

  Widget _carritoMovil(PosProvider pos, AuthProvider auth) {
    final carrito = pos.carrito;
    final orden = ordenVisible(carrito);
    return Column(children: [
      _cabeceraMovil(
        titulo: 'Lo que lleva',
        sub: carrito.isEmpty
            ? 'Todavía no hay productos'
            : '${pos.unidades} unidades · ${_nProductos(carrito.length)}',
        accion: _botonCliente(),
      ),
      if (pos.hayTicketsParkados)
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: _tabsTickets(pos)),
      if (_clienteSeleccionado != null) _buildClienteCard(),
      if (_separadosCliente > 0) _buildSeparadosBadge(),
      Expanded(
        child: carrito.isEmpty
            ? _carritoVacio()
            : ListView(children: [
                for (final i in orden)
                  FilaCarritoMovil(
                    key: ValueKey('filam_${carrito[i].producto.id}'),
                    item: carrito[i],
                    nuevo: _esNuevo(pos, i),
                    onMenos: () => pos.decrementar(i),
                    onMas: () => pos.incrementar(i),
                    onMayor: () => pos.alternarMayoreo(i),
                    onQuitar: () => pos.eliminarItem(i),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Wrap(spacing: 18, runSpacing: 8, children: [
                    _enlace('+ Descuento', () => _mostrarDialogPorcentaje(pos)),
                    _enlace('Apartar (separado)', () => _abrirSeparado(pos, auth)),
                    _enlace('Cotización', () => _generarCotizacion(pos, auth)),
                    _enlace('Vaciar', () => _confirmarLimpiar(pos), color: _kError),
                  ]),
                ),
              ]),
      ),
      if (pos.errorMsg.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: _msgBanner(pos.errorMsg, isError: true),
        ),
      if (carrito.isNotEmpty)
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: BoxDecoration(
            color: _kCard,
            border: const Border(top: BorderSide(color: _kSurfaceHigh)),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .06), blurRadius: 18, offset: const Offset(0, -6))],
          ),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _lineasTotal(pos),
              const SizedBox(height: 10),
              SizedBox(
                height: 58,
                width: double.infinity,
                child: FilledButton(
                  key: const Key('pos_cobrar'),
                  onPressed: () => _irACobrar(pos),
                  style: FilledButton.styleFrom(
                    backgroundColor: _kGreenDark,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text('Cobrar ${pesos(pos.totalConDescuento)}',
                      style: posT(18, w: FontWeight.w800, c: Colors.white)),
                ),
              ),
            ]),
          ),
        ),
    ]);
  }

  // ══════════════════════════════════════════════════════════
  // ② COBRAR
  // ══════════════════════════════════════════════════════════

  Widget _cobrarPc(PosProvider pos, AuthProvider auth, double ancho) {
    final (listo, estado) = _estadoPago(pos);
    final config = context.read<ConfigProvider>();
    final sugerir = config.sugerirCliente &&
        _clienteSeleccionado == null &&
        pos.totalConDescuento >= config.umbralSugerirCliente;
    return Column(children: [
      _barraPasos(),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: ancho >= 1200 ? 380 : 330,
            decoration: const BoxDecoration(
              color: _kCard,
              border: Border(right: BorderSide(color: _kSurfaceHigh)),
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              children: [
                _resumenVenta(pos),
                const SizedBox(height: 22),
                _seccionCliente(sugerir),
                const SizedBox(height: 22),
                Text('Descuento', style: posT(14, w: FontWeight.w800)),
                const SizedBox(height: 8),
                _buildDescuentoField(pos),
              ],
            ),
          ),
          Expanded(
            child: Column(children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
                  children: [
                    _bandaTotal(pos, listo, estado, grande: true),
                    const SizedBox(height: 22),
                    Text('¿Cómo paga?', style: posT(15, w: FontWeight.w800)),
                    const SizedBox(height: 10),
                    _gridMetodos(pos, columnas: ancho >= 1250 ? 6 : 3, alto: ancho >= 1250 ? 96 : 80),
                    const SizedBox(height: 22),
                    _panelMetodo(pos, auth, movil: false),
                  ],
                ),
              ),
              _pieConfirmar(pos, auth, listo, movil: false),
            ]),
          ),
        ]),
      ),
    ]);
  }

  Widget _cobrarMovil(PosProvider pos, AuthProvider auth) {
    final (listo, estado) = _estadoPago(pos);
    return Column(children: [
      _cabeceraMovil(
        titulo: 'Cobrar',
        sub: '${pos.unidades} unidades · ${_nProductos(pos.carrito.length)}',
        accion: _botonCliente(),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          children: [
            _bandaTotal(pos, listo, estado, grande: false),
            if (_clienteSeleccionado != null) _buildClienteCard(margen: const EdgeInsets.only(top: 10)),
            const SizedBox(height: 14),
            _gridMetodos(pos, columnas: 3, alto: 72),
            const SizedBox(height: 16),
            _panelMetodo(pos, auth, movil: true),
          ],
        ),
      ),
      _pieConfirmar(pos, auth, listo, movil: true),
    ]);
  }

  Widget _barraPasos() {
    Widget paso(int n, String t, {required bool hecho, required bool actual}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26, height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hecho || actual ? _kGreenDark : _kSurfaceMid,
              ),
              child: hecho
                  ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                  : Text('$n', style: posT(13, w: FontWeight.w800, c: actual ? Colors.white : _kTextMuted)),
            ),
            const SizedBox(width: 8),
            Text(t, style: posT(14, w: actual ? FontWeight.w800 : FontWeight.w600,
                c: actual ? _kText : _kTextMuted)),
          ],
        );
    Widget linea() => Container(
        width: 40, height: 2, margin: const EdgeInsets.symmetric(horizontal: 12), color: _kSurfaceHigh);
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: _kCard,
        border: Border(bottom: BorderSide(color: _kSurfaceHigh)),
      ),
      child: Row(children: [
        OutlinedButton.icon(
          key: const Key('pos_atras'),
          onPressed: _atras,
          icon: const Icon(Icons.chevron_left_rounded, size: 20),
          label: Text('Volver a la venta  (Esc)', style: posT(13.5, w: FontWeight.w700, c: _kTextSub)),
          style: OutlinedButton.styleFrom(
            foregroundColor: _kTextSub,
            side: const BorderSide(color: _kBorder),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const Spacer(),
        paso(1, 'Vender', hecho: true, actual: false),
        linea(),
        paso(2, 'Cobrar', hecho: false, actual: true),
        linea(),
        paso(3, 'Listo', hecho: false, actual: false),
        const Spacer(),
        const SizedBox(width: 160),
      ]),
    );
  }

  Widget _resumenVenta(PosProvider pos) {
    final orden = ordenVisible(pos.carrito);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text('Lo que lleva', style: posT(14, w: FontWeight.w800))),
        _enlace('Cambiar', _atras, key: const Key('pos_editar_lista')),
      ]),
      const SizedBox(height: 6),
      for (final i in orden)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _kSurfaceLow))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 30,
              child: Text('${pos.carrito[i].cantidad}×', style: posT(13.5, w: FontWeight.w800, c: _kTextSub)),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(pos.carrito[i].producto.nombre, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: posT(13.5, w: FontWeight.w600)),
                if (pos.carrito[i].aplicaMayoreo)
                  Text(etiquetaMayor(pos.carrito[i]),
                      style: posT(11.5, w: FontWeight.w700,
                          c: pos.carrito[i].mayoreoAutomatico ? _kGreenDark : PosC.ambarTinta)),
              ]),
            ),
            const SizedBox(width: 8),
            Text(pesos(pos.carrito[i].subtotal), style: posT(13.5, w: FontWeight.w700)),
          ]),
        ),
      const SizedBox(height: 10),
      if (pos.descuento > 0 || pos.ahorroMayoreo > 0) ...[
        Row(children: [
          Text('Subtotal', style: posT(13, c: _kTextMuted)),
          const Spacer(),
          Text(pesos(pos.total), style: posT(13, c: _kTextMuted)),
        ]),
        if (pos.descuento > 0)
          Row(children: [
            Text('Descuento', style: posT(13, c: _kGreenDark, w: FontWeight.w600)),
            const Spacer(),
            Text('− ${pesos(pos.descuento)}', style: posT(13, c: _kGreenDark, w: FontWeight.w600)),
          ]),
        if (pos.ahorroMayoreo > 0)
          Text('Ya incluye ${pesos(pos.ahorroMayoreo)} de ahorro por mayor',
              style: posT(12, c: _kGreenDark, w: FontWeight.w600)),
      ],
    ]);
  }

  Widget _seccionCliente(bool sugerir) {
    if (_clienteSeleccionado != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Cliente', style: posT(14, w: FontWeight.w800)),
        _buildClienteCard(margen: const EdgeInsets.only(top: 8)),
        const SizedBox(height: 6),
        Text('Acumula puntos con esta compra', style: posT(12.5, c: _kGreenDark, w: FontWeight.w600)),
      ]);
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: sugerir ? const Color(0xFFECFDF5) : _kSurfaceLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: sugerir ? _kGreen : _kSurfaceHigh, width: sugerir ? 1.5 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.person_outline_rounded, size: 20, color: _kTextSub),
          const SizedBox(width: 8),
          Expanded(child: Text('¿Es cliente registrado?', style: posT(14, w: FontWeight.w700))),
        ]),
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.only(left: 28),
          child: Text('Si lo registras acumula puntos con esta compra.',
              style: posT(12.5, c: _kTextMuted)),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            key: const Key('pos_buscar_cliente'),
            onPressed: _mostrarAsociarCliente,
            icon: const Icon(Icons.search_rounded, size: 18),
            label: Text('Buscar o crear cliente', style: posT(13.5, w: FontWeight.w700, c: _kGreenDark)),
            style: OutlinedButton.styleFrom(
              foregroundColor: _kGreenDark,
              backgroundColor: Colors.white,
              side: const BorderSide(color: _kGreenDark),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _bandaTotal(PosProvider pos, bool listo, String estado, {required bool grande}) => Container(
        key: const Key('pos_banda_total'),
        padding: EdgeInsets.symmetric(horizontal: grande ? 24 : 18, vertical: grande ? 18 : 14),
        decoration: BoxDecoration(color: _kGreenDark, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total a cobrar',
                  style: posT(grande ? 14 : 13, w: FontWeight.w600, c: Colors.white.withValues(alpha: .85))),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(pesos(pos.totalConDescuento),
                    style: posT(grande ? 48 : 36, w: FontWeight.w800, c: Colors.white, alto: 1.1, espaciado: -1)),
              ),
              if (pos.descuento > 0)
                Text('Antes ${pesos(pos.total)} · descuento − ${pesos(pos.descuento)}',
                    style: posT(12.5, c: Colors.white.withValues(alpha: .8))),
            ]),
          ),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: grande ? 240 : 140),
            child: Container(
              key: const Key('pos_estado_pago'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: listo ? Colors.white : _kErrorBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(estado, textAlign: TextAlign.center,
                  style: posT(grande ? 13.5 : 12, w: FontWeight.w700,
                      c: listo ? _kGreenDark : PosC.errorTinta)),
            ),
          ),
        ]),
      );

  static const _metodos = [
    ('efectivo',      Icons.payments_outlined,        'Efectivo'),
    ('transferencia', Icons.phone_iphone_rounded,     'Transferencia'),
    ('tarjeta',       Icons.credit_card_rounded,      'Tarjeta'),
    ('mixto',         Icons.call_split_rounded,       'Dos formas'),
    ('credito',       Icons.handshake_outlined,       'Fiado'),
    ('bono',          Icons.card_giftcard_rounded,    'Bono'),
  ];

  Widget _gridMetodos(PosProvider pos, {required int columnas, required double alto}) =>
      LayoutBuilder(builder: (_, c) {
        const sep = 10.0;
        final ancho = (c.maxWidth - sep * (columnas - 1)) / columnas;
        return Wrap(
          spacing: sep,
          runSpacing: sep,
          children: [
            for (final (id, icono, texto) in _metodos)
              SizedBox(
                width: ancho, height: alto,
                child: PosToque(
                  key: Key('metodo_$id'),
                  etiqueta: texto,
                  onTap: () => _elegirMetodo(pos, id),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    decoration: BoxDecoration(
                      color: pos.metodoPago == id ? _kGreenDark : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: pos.metodoPago == id ? _kGreenDark : _kSurfaceHigh,
                          width: pos.metodoPago == id ? 2 : 1),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(icono, size: alto >= 90 ? 26 : 20,
                          color: pos.metodoPago == id ? Colors.white : _kGreenDark),
                      const SizedBox(height: 5),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(texto,
                            style: posT(alto >= 90 ? 14.5 : 13, w: FontWeight.w800,
                                c: pos.metodoPago == id ? Colors.white : _kText)),
                      ),
                    ]),
                  ),
                ),
              ),
          ],
        );
      });

  void _elegirMetodo(PosProvider pos, String value) {
    if (value == pos.metodoPago) return;
    pos.setMetodoPago(value);
    _autoCuenta(pos, value);
    if (value == 'efectivo') {
      pos.setMontoRecibido(_leerPesos(_montoCtrl.text));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focoRecibe.requestFocus();
      });
    } else {
      pos.setMontoRecibido(pos.totalConDescuento);
    }
    if (value != 'mixto') _mixtoEfectivoCtrl.clear();
    if (value != 'bono') {
      _bonoCtrl.clear();
      _bonoEfectivoCtrl.clear();
    }
    _refCtrl.clear();
    setState(() {});
  }

  /// Qué falta para poder confirmar. El texto va en la etiqueta del total.
  (bool, String) _estadoPago(PosProvider pos) {
    final total = pos.totalConDescuento;
    switch (pos.metodoPago) {
      case 'efectivo':
        final r = pos.montoRecibido;
        if (r <= 0) return (false, 'Escribe cuánto recibe');
        if (r < total) return (false, 'Falta ${pesos(total - r)}');
        return (true, r == total ? 'Pagó exacto' : 'Devuelve ${pesos(r - total)}');
      case 'transferencia':
      case 'tarjeta':
        final t = pos.metodoPago == 'tarjeta';
        if (_cuentasDeMetodo(pos.metodoPago).isNotEmpty && pos.cuentaDestinoId == null) {
          return (false, t ? 'Elige el datáfono' : 'Elige la cuenta');
        }
        if (!pos.pagoVerificado) return (false, t ? 'Espera la aprobación' : 'Revisa el comprobante');
        return (true, 'Pago revisado');
      case 'mixto':
        final e = pos.mixtoEfectivo;
        if (e <= 0) return (false, 'Escribe el efectivo');
        if (e >= total) return (false, 'El efectivo cubre todo');
        if (_cuentasDeMetodo('mixto').isNotEmpty && pos.cuentaDestinoId == null) {
          return (false, 'Elige a dónde llega el resto');
        }
        if (!pos.pagoVerificado) return (false, 'Revisa el otro pago');
        return (true, 'Listo para confirmar');
      case 'credito':
        final c = _clienteSeleccionado;
        if (c == null) return (false, 'Elige el cliente');
        if (c.limiteCredito <= 0) return (false, 'El cliente no tiene crédito');
        return (true, 'Queda fiado');
      case 'bono':
        final b = pos.bonoValidado;
        if (b == null) return (false, 'Valida el bono');
        if (b['esta_vigente'] != true) return (false, 'El bono no está vigente');
        final f = pos.bonoFaltante;
        if (f > 0) {
          final o = pos.bonoOtroMetodo;
          if (o == null) return (false, 'Falta ${pesos(f)}');
          if (o == 'efectivo' && pos.bonoEfectivoRecibido < f) return (false, 'Falta efectivo');
          if (o == 'transferencia' && pos.bonoOtroCuentaId == null) return (false, 'Elige la cuenta');
        }
        return (true, 'Listo para confirmar');
    }
    return (false, 'Elige cómo paga');
  }

  Widget _panelMetodo(PosProvider pos, AuthProvider auth, {required bool movil}) {
    switch (pos.metodoPago) {
      case 'efectivo':
        return _panelEfectivo(pos, auth, movil: movil);
      case 'transferencia':
      case 'tarjeta':
        return _panelCuentas(pos, pos.metodoPago, monto: pos.totalConDescuento, movil: movil);
      case 'mixto':
        return _panelMixto(pos, movil: movil);
      case 'credito':
        return _panelFiado(pos);
      case 'bono':
        return _buildBonoSection(pos);
    }
    return const SizedBox.shrink();
  }

  // ── Efectivo: se escribe lo que entrega el cliente ────────

  Widget _cajaDinero({required String titulo, required Widget valor, required Color fondo,
          required Color borde, required Color tinta, bool foco = false, Key? key}) =>
      Container(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borde, width: 2),
          boxShadow: foco ? const [BoxShadow(color: Color(0xFFD1FAE5), spreadRadius: 4)] : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: posT(14, w: FontWeight.w800, c: tinta)),
            const SizedBox(height: 4),
            valor,
          ],
        ),
      );

  Widget _campoPesos({required TextEditingController ctrl, required double tam,
      FocusNode? foco, required ValueChanged<String> onChanged, ValueChanged<String>? onSubmitted, Key? key}) =>
      Row(children: [
        Text('\$', style: posT(tam * .75, w: FontWeight.w800, c: _kTextMuted)),
        const SizedBox(width: 4),
        Expanded(
          child: TextField(
            key: key,
            controller: ctrl,
            focusNode: foco,
            keyboardType: TextInputType.number,
            inputFormatters: [_MilesFormatter()],
            style: posT(tam, w: FontWeight.w800, espaciado: -1),
            cursorColor: _kGreenDark,
            decoration: InputDecoration.collapsed(
                hintText: '0', hintStyle: posT(tam, w: FontWeight.w800, c: _kBorder)),
            onChanged: onChanged,
            onSubmitted: onSubmitted,
          ),
        ),
      ]);

  Widget _panelEfectivo(PosProvider pos, AuthProvider auth, {required bool movil}) {
    final total = pos.totalConDescuento;
    final rec = pos.montoRecibido;
    final vacio = rec <= 0;
    final falta = !vacio && rec < total;
    final tam = movil ? 34.0 : 40.0;
    final recibe = _cajaDinero(
      key: const Key('pos_caja_recibe'),
      titulo: 'Recibe',
      fondo: Colors.white, borde: _kGreen, tinta: _kGreenDark, foco: true,
      valor: _campoPesos(
        key: const Key('pos_recibe'),
        ctrl: _montoCtrl,
        foco: _focoRecibe,
        tam: tam,
        onChanged: (v) {
          _teclasRecibe.add(DateTime.now());
          if (_teclasRecibe.length > 6) _teclasRecibe.removeAt(0);
          pos.setMontoRecibido(_leerPesos(v));
        },
        onSubmitted: (_) {
          if (_escritoPorPistola()) return;
          _confirmar(pos, auth);
        },
      ),
    );
    final devuelve = _cajaDinero(
      key: const Key('pos_caja_cambio'),
      titulo: falta ? 'Falta' : 'Devuelve al cliente',
      fondo: vacio ? _kSurfaceLow : falta ? _kErrorBg : _kGreenLight,
      borde: vacio ? _kSurfaceHigh : falta ? const Color(0xFFFCA5A5) : PosC.verdeBorde,
      tinta: vacio ? _kTextMuted : falta ? PosC.errorTinta : _kGreenDark,
      valor: SizedBox(
        height: tam * 1.25,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(vacio ? '—' : pesos((rec - total).abs()),
              style: posT(tam, w: FontWeight.w800, espaciado: -1,
                  c: vacio ? _kTextMuted : falta ? PosC.errorTinta : _kGreenDark)),
        ),
      ),
    );
    final exacto = OutlinedButton(
      key: const Key('pos_exacto'),
      onPressed: () {
        _montoCtrl.text = _miles(total);
        pos.setMontoRecibido(total);
      },
      style: OutlinedButton.styleFrom(
        backgroundColor: _kSurfaceLow,
        side: const BorderSide(color: _kBorder),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: Text('Pagó exacto', style: posT(14, w: FontWeight.w700)),
    );
    if (movil) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        recibe,
        const SizedBox(height: 10),
        devuelve,
        const SizedBox(height: 12),
        Align(alignment: Alignment.centerLeft, child: exacto),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 132,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: recibe),
          const SizedBox(width: 14),
          Expanded(child: devuelve),
        ]),
      ),
      const SizedBox(height: 14),
      Row(children: [
        exacto,
        const SizedBox(width: 14),
        Expanded(
          child: Text('Escribe el valor con el teclado y presiona Enter',
              style: posT(13, c: _kTextMuted)),
        ),
      ]),
    ]);
  }

  /// La pistola escribe varios números muy seguidos y termina con Enter:
  /// eso no es un cajero confirmando, así que se deshace.
  bool _escritoPorPistola() {
    final t = _teclasRecibe;
    if (t.length < 4) return false;
    final ultimas = t.sublist(t.length - 4);
    final ms = ultimas.last.difference(ultimas.first).inMilliseconds;
    if (ms > 150) return false;
    _teclasRecibe.clear();
    return true;
  }

  // ── Transferencia / tarjeta: a qué cuenta o datáfono ──────

  static (Color, Color) _coloresTipo(String tipo) => switch (tipo) {
        'nequi'     => (const Color(0xFFF3E8FF), const Color(0xFF6B21A8)),
        'daviplata' => (const Color(0xFFFFE4E6), const Color(0xFF9F1239)),
        'tarjeta'   => (const Color(0xFFE0E7FF), const Color(0xFF3730A3)),
        _           => (const Color(0xFFFEF9C3), const Color(0xFF854D0E)),
      };

  Widget _tarjetaCuenta(PosProvider pos, CuentaBancaria c) {
    final sel = pos.cuentaDestinoId == c.id;
    final (fondo, tinta) = _coloresTipo(c.tipo);
    return PosToque(
      key: Key('cuenta_${c.id}'),
      etiqueta: c.nombre,
      onTap: () => pos.setCuentaDestino(sel ? null : c.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: sel ? _kGreenLight : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: sel ? _kGreenDark : _kBorder, width: sel ? 2 : 1),
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
            child: Text(c.tipo == 'tarjeta' ? 'Datáfono' : c.tipoDisplay,
                style: posT(11.5, w: FontWeight.w800, c: tinta)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: posT(14, w: FontWeight.w800)),
              Text(c.numero.isNotEmpty ? c.numero : c.tipoDisplay,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: posT(12.5, c: _kTextSub)),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            width: 22, height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: sel ? _kGreenDark : Colors.white,
              border: Border.all(color: sel ? _kGreenDark : _kBorder, width: 2),
            ),
            child: sel ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
          ),
        ]),
      ),
    );
  }

  Widget _panelCuentas(PosProvider pos, String metodo, {required double monto, required bool movil}) {
    final tarjeta = metodo == 'tarjeta';
    final cuentas = _cuentasDeMetodo(pos.metodoPago);
    final sel = cuentas.where((c) => c.id == pos.cuentaDestinoId).firstOrNull;
    final mostrarPasos = sel != null || cuentas.isEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tarjeta ? '¿En qué datáfono pasa la tarjeta?' : '¿A qué cuenta le transfiere?',
          style: posT(15, w: FontWeight.w800)),
      const SizedBox(height: 10),
      if (cuentas.isEmpty)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: _kSurfaceLow, borderRadius: BorderRadius.circular(12)),
          child: Text(
            'No hay ${tarjeta ? 'datáfonos' : 'cuentas'} en Configuración → Cuentas. Igual puedes cobrar.',
            style: posT(13, c: _kTextSub),
          ),
        )
      else
        LayoutBuilder(builder: (_, c) {
          final dos = !movil && c.maxWidth >= 520;
          final ancho = dos ? (c.maxWidth - 10) / 2 : c.maxWidth;
          return Wrap(spacing: 10, runSpacing: 10, children: [
            for (final cu in cuentas) SizedBox(width: ancho, child: _tarjetaCuenta(pos, cu)),
          ]);
        }),
      if (mostrarPasos) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: _kGreenLight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PosC.verdeBorde, width: 1.5),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tarjeta ? 'DIGITA EN EL DATÁFONO' : 'DILE AL CLIENTE QUE ENVÍE',
                style: posT(12, w: FontWeight.w800, c: _kGreenDark, espaciado: .4)),
            const SizedBox(height: 4),
            Text(
              tarjeta || sel == null ? pesos(monto) : '${pesos(monto)} a ${sel.nombre}',
              style: posT(movil ? 21 : 24, w: FontWeight.w800),
            ),
            if (tarjeta)
              Text('Pasa la tarjeta y espera el papel de aprobado.', style: posT(13, c: _kTextSub))
            else if (sel != null && sel.numero.isNotEmpty)
              Row(children: [
                Flexible(child: SelectableText(sel.numero, style: posT(15, w: FontWeight.w700, c: _kTextSub))),
                IconButton(
                  tooltip: 'Copiar número',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.copy_rounded, size: 16, color: _kTextSub),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: sel.numero));
                    _showSnack('Número copiado', _kGreenDark);
                  },
                ),
              ]),
          ]),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('pos_referencia'),
          controller: _refCtrl,
          onChanged: pos.setReferenciaPago,
          style: posT(14),
          decoration: InputDecoration(
            hintText: tarjeta ? 'Número de aprobación (opcional)' : 'Referencia del comprobante (opcional)',
            hintStyle: posT(14, c: _kTextMuted),
            filled: true, fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _kBorder, width: 1.5)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _kGreen, width: 2)),
          ),
        ),
        const SizedBox(height: 10),
        PosToque(
          key: const Key('pos_verificado'),
          etiqueta: tarjeta ? 'Salió aprobada' : 'Ya vi el comprobante',
          onTap: () => pos.setPagoVerificado(!pos.pagoVerificado),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: pos.pagoVerificado ? _kGreenLight : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pos.pagoVerificado ? _kGreenDark : _kBorder, width: 1.5),
            ),
            child: Row(children: [
              Container(
                width: 24, height: 24,
                decoration: BoxDecoration(
                  color: pos.pagoVerificado ? _kGreenDark : Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: _kGreenDark, width: 2),
                ),
                child: pos.pagoVerificado
                    ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(tarjeta ? 'Salió aprobada' : 'Ya vi el comprobante',
                    style: posT(15, w: FontWeight.w700)),
              ),
            ]),
          ),
        ),
      ],
    ]);
  }

  // ── Dos formas: efectivo + transferencia o tarjeta ─────────

  Widget _panelMixto(PosProvider pos, {required bool movil}) {
    final total = pos.totalConDescuento;
    final otro = pos.mixtoOtroMetodo == 'tarjeta' ? 'tarjeta' : 'transferencia';
    final efectivo = _cajaDinero(
      titulo: 'En efectivo',
      fondo: Colors.white, borde: _kGreen, tinta: _kGreenDark, foco: true,
      valor: _campoPesos(
        key: const Key('pos_mixto_efectivo'),
        ctrl: _mixtoEfectivoCtrl,
        tam: movil ? 28 : 32,
        onChanged: (v) {
          pos.setMixtoEfectivo(_leerPesos(v));
          setState(() {});
        },
      ),
    );
    final resto = _cajaDinero(
      titulo: 'El resto, por $otro',
      fondo: _kSurfaceLow, borde: _kSurfaceHigh, tinta: _kTextSub,
      valor: Text(pesos(pos.mixtoOtroMonto),
          style: posT(movil ? 28 : 32, w: FontWeight.w800, espaciado: -1)),
    );
    Widget chip(String m, String t) {
      final sel = pos.mixtoOtroMetodo == m;
      return PosToque(
        key: Key('mixto_$m'),
        etiqueta: t,
        onTap: () {
          pos.setMixtoOtroMetodo(m);
          _autoCuenta(pos, 'mixto');
          _refCtrl.clear();
          setState(() {});
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: sel ? _kGreenDark : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: sel ? _kGreenDark : _kBorder),
          ),
          child: Text(t, style: posT(13.5, w: FontWeight.w700, c: sel ? Colors.white : _kTextSub)),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Una parte en efectivo y el resto por otra forma', style: posT(15, w: FontWeight.w800)),
      const SizedBox(height: 10),
      if (movil) ...[
        efectivo, const SizedBox(height: 10), resto,
      ] else
        SizedBox(
          height: 112,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: efectivo),
            const SizedBox(width: 14),
            Expanded(child: resto),
          ]),
        ),
      if (pos.mixtoEfectivo > 0 && pos.mixtoEfectivo >= total)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('El efectivo cubre todo: mejor elige «Efectivo».',
              style: posT(13, w: FontWeight.w600, c: _kError)),
        ),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('El resto va por:', style: posT(13.5, w: FontWeight.w600, c: _kTextSub)),
        chip('transferencia', 'Transferencia'),
        chip('tarjeta', 'Tarjeta'),
      ]),
      const SizedBox(height: 16),
      _panelCuentas(pos, otro, monto: pos.mixtoOtroMonto, movil: movil),
    ]);
  }

  // ── Fiado ──────────────────────────────────────────────────

  Widget _panelFiado(PosProvider pos) {
    final c = _clienteSeleccionado;
    Widget aviso(String texto, String boton) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFCD34D), width: 1.5),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(texto, style: posT(14, w: FontWeight.w600, c: PosC.ambarTinta)),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const Key('pos_fiado_cliente'),
              onPressed: _mostrarAsociarCliente,
              icon: const Icon(Icons.person_search_rounded, size: 18),
              label: Text(boton, style: posT(13.5, w: FontWeight.w700, c: _kGreenDark)),
              style: OutlinedButton.styleFrom(
                foregroundColor: _kGreenDark,
                backgroundColor: Colors.white,
                side: const BorderSide(color: _kGreenDark),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ]),
        );
    if (c == null) return aviso('Para fiar hay que elegir el cliente (con crédito habilitado).', 'Elegir cliente');
    if (c.limiteCredito <= 0) {
      return aviso('${c.nombreCompleto} no tiene crédito habilitado. Se le da crédito en Clientes.',
          'Elegir otro cliente');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _kGreen, width: 1.5),
        ),
        child: Row(children: [
          Container(
            width: 42, height: 42,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: _kGreenLight, shape: BoxShape.circle),
            child: Text(c.nombre.isNotEmpty ? c.nombre[0].toUpperCase() : '?',
                style: posT(16, w: FontWeight.w800, c: _kGreenDark)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.nombreCompleto, style: posT(15, w: FontWeight.w800)),
              Text('Límite de crédito ${pesos(c.limiteCredito)}', style: posT(12.5, c: _kTextMuted)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFCD34D), width: 1.5),
        ),
        child: Row(children: [
          Expanded(child: Text('Esta venta queda fiada', style: posT(15, w: FontWeight.w800, c: PosC.ambarTinta))),
          Text(pesos(pos.totalConDescuento), style: posT(18, w: FontWeight.w800, c: PosC.ambarTinta)),
        ]),
      ),
    ]);
  }

  // ── Confirmar ──────────────────────────────────────────────

  Widget _pieConfirmar(PosProvider pos, AuthProvider auth, bool listo, {required bool movil}) => Container(
        padding: movil
            ? const EdgeInsets.fromLTRB(16, 12, 16, 16)
            : const EdgeInsets.fromLTRB(28, 14, 28, 22),
        decoration: const BoxDecoration(
          color: _kCard,
          border: Border(top: BorderSide(color: _kSurfaceHigh)),
        ),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (pos.errorMsg.isNotEmpty) _msgBanner(pos.errorMsg, isError: true),
            SizedBox(
              height: movil ? 60 : 64,
              width: double.infinity,
              child: FilledButton(
                key: const Key('pos_confirmar'),
                onPressed: listo && !pos.procesando ? () => _confirmar(pos, auth) : null,
                style: FilledButton.styleFrom(
                  backgroundColor: _kGreenDark,
                  disabledBackgroundColor: pos.procesando ? _kGreenDark : _kTextMuted,
                  disabledForegroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: pos.procesando
                    ? const SizedBox(width: 24, height: 24,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                    : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.check_rounded, size: 22, color: Colors.white),
                        const SizedBox(width: 10),
                        Text(
                          listo
                              ? (movil ? 'Confirmar venta' : 'Confirmar venta  (F2)')
                              : 'Confirmar (falta un paso)',
                          style: posT(17, w: FontWeight.w800, c: Colors.white),
                        ),
                      ]),
              ),
            ),
          ]),
        ),
      );

  String _nombreCuenta(int? id) {
    if (id == null) return '';
    return context.read<ConfigProvider>().cuentas
            .where((c) => c.id == id)
            .map((c) => c.nombre)
            .firstOrNull ??
        '';
  }

  Future<void> _confirmar(PosProvider pos, AuthProvider auth) async {
    final (listo, _) = _estadoPago(pos);
    if (!listo || pos.procesando) return;

    final clienteAntes    = _clienteSeleccionado;
    final tierNombreAntes = clienteAntes?.tierInfo?.nombre;
    final metodo          = pos.metodoPago;
    if (metodo != 'efectivo') pos.setMontoRecibido(pos.totalConDescuento);
    final bonoParcial = metodo == 'bono' && pos.bonoFaltante > 0 && pos.bonoOtroMetodo != null;
    final metodoFinal = bonoParcial ? 'bono_${pos.bonoOtroMetodo}' : metodo;
    final config = context.read<ConfigProvider>();

    // Lo que hay que recordar: el carrito se vacía al cobrar.
    final items     = List<ItemCarrito>.from(pos.carrito);
    final descuento = pos.descuento;
    final total     = pos.totalConDescuento;
    final recibido  = metodoFinal == 'bono_efectivo' ? pos.bonoEfectivoRecibido : pos.montoRecibido;
    final vuelto    = metodoFinal == 'bono_efectivo' ? pos.bonoVuelto : pos.vuelto;
    final efectivoMixto = pos.mixtoEfectivo;
    final otroMixto     = pos.mixtoOtroMonto;
    final montoBono     = pos.bonoMontoUsado;
    final faltanteBono  = pos.bonoFaltante;
    final cuenta = _nombreCuenta(bonoParcial ? pos.bonoOtroCuentaId : pos.cuentaDestinoId);

    final ok = await pos.cobrar(auth.tiendaId, clienteId: clienteAntes?.id);
    if (!mounted || !ok) return;

    final venta = VentaHecha(
      items: items,
      numeroFactura: pos.ultimaVenta?['numero_factura']?.toString() ?? '-',
      metodoPago: metodoFinal,
      metodoRecibo: metodo,
      total: total,
      descuento: descuento,
      recibido: recibido,
      vuelto: vuelto,
      montoEfectivo: efectivoMixto,
      montoOtro: otroMixto,
      montoBono: montoBono,
      faltanteBono: faltanteBono,
      cuentaNombre: cuenta,
      fecha: DateTime.now(),
      clienteNombre: clienteAntes?.nombreCompleto ?? '',
      clienteTelefono: clienteAntes?.telefono ?? '',
      tienda: auth.tiendaNombre,
      cajero: auth.nombre,
      nit: config.nit,
      direccion: config.direccion,
      telefono: config.telefono,
      mensajePie: config.mensajePie,
      venta: pos.ultimaVenta,
    );

    _montoCtrl.clear();
    _descuentoCtrl.clear();
    _mixtoEfectivoCtrl.clear();
    _bonoCtrl.clear();
    _bonoEfectivoCtrl.clear();
    _refCtrl.clear();
    _teclasRecibe.clear();
    pos.limpiarMensajes();
    setState(() {
      _clienteSeleccionado = null;
      _separadosCliente    = 0;
      _ventaHecha          = venta;
      _paso                = _Paso.lista;
    });

    final esCash = metodo == 'efectivo' || metodo == 'mixto' || metodoFinal == 'bono_efectivo';
    if (esCash && PosScreen.efectosDeCaja) unawaited(_kickCajon());

    // El recibo queda guardado (equipo + servidor) aunque no se imprima.
    if (PosScreen.efectosDeCaja) unawaited(ReciboPdfService.imprimirRecibo(
      items: items,
      numeroFactura: venta.numeroFactura,
      tiendaNombre: auth.tiendaNombre, cajeroNombre: auth.nombre,
      metodoPago: metodo, descuento: descuento, total: total,
      montoRecibido: recibido, vuelto: vuelto,
      montoEfectivo: efectivoMixto, montoTarjeta: otroMixto,
      montoBono: montoBono, faltanteBono: faltanteBono,
      mensajePie: config.mensajePie,
      nit: config.nit, direccion: config.direccion, telefono: config.telefono,
      clienteNombre: clienteAntes?.nombre ?? '',
      soloGuardar: true, venta: pos.ultimaVenta,
    ));

    if (clienteAntes != null) {
      final feedback = pos.ultimaVenta?['tier_feedback'] as Map<String, dynamic>?;
      if (feedback != null) {
        final tierData   = feedback['tier_actual']    as Map<String, dynamic>?;
        final siguienteT = feedback['siguiente_tier'] as Map<String, dynamic>?;
        if (tierData != null || siguienteT != null) {
          _mostrarTierFeedback(clienteAntes, feedback, tierNombreAntes);
        }
      }
    }
  }

  void _enviarWhatsApp(VentaHecha v, String telefono) {
    abrirWhatsAppNumero(
      context,
      telefono,
      v.clienteNombre.isEmpty ? 'El cliente' : v.clienteNombre,
      mensaje: v.textoWhatsApp(),
    );
  }

  /// Imprime el recibo de la venta ya guardada. Devuelve el error, si hubo.
  Future<String?> _imprimirVenta(VentaHecha v) async {
    final config    = context.read<ConfigProvider>();
    final tipoPapel = config.tipoPapel;
    try {
      final paperSize = tipoPapel == '58mm' ? PaperSize.mm58 : PaperSize.mm80;
      Future<List<int>> termica() => ThermalPrinterService.buildRecibo(
            items: v.items, numeroFactura: v.numeroFactura,
            tiendaNombre: v.tienda, cajeroNombre: v.cajero,
            metodoPago: v.metodoRecibo, descuento: v.descuento, total: v.total,
            montoRecibido: v.recibido, vuelto: v.vuelto,
            montoEfectivo: v.montoEfectivo, montoTarjeta: v.montoOtro,
            mensajePie: v.mensajePie,
            nit: v.nit, direccion: v.direccion, telefono: v.telefono,
            clienteNombre: v.clienteNombre, paperSize: paperSize,
            montoBono: v.montoBono, faltanteBono: v.faltanteBono,
          );
      if (tipoPapel != 'pdf' && ThermalPrinterService.isWebUsbSupported) {
        // Web: WebUSB ESC/POS
        final device = await ThermalPrinterService.getOrRequestDevice();
        if (device != null) {
          await ThermalPrinterService.printBytes(device, await termica());
          return null;
        }
      } else if (tipoPapel != 'pdf' && !kIsWeb && await WindowsPrinterService.hasSavedPrinter()) {
        // Exe: ESC/POS RAW (COM, USB, red)
        final ok = await WindowsPrinterService.printRaw(await termica());
        return ok ? null : 'La impresora no respondió. Revisa que esté prendida.';
      }
      // Sin impresora térmica: PDF (abre el visor del sistema)
      await ReciboPdfService.imprimirRecibo(
        items: v.items, numeroFactura: v.numeroFactura,
        tiendaNombre: v.tienda, cajeroNombre: v.cajero,
        metodoPago: v.metodoRecibo, descuento: v.descuento, total: v.total,
        montoRecibido: v.recibido, vuelto: v.vuelto,
        montoEfectivo: v.montoEfectivo, montoTarjeta: v.montoOtro,
        montoBono: v.montoBono, faltanteBono: v.faltanteBono,
        mensajePie: v.mensajePie,
        nit: v.nit, direccion: v.direccion, telefono: v.telefono,
        clienteNombre: v.clienteNombre,
        venta: v.venta,
      );
      return null;
    } catch (e) {
      return 'No se pudo imprimir: $e';
    }
  }

  void _toggleNotifMenu(BuildContext context) {
    if (_notifOverlay != null) {
      _closeNotifMenu();
      return;
    }
    final overlay = Overlay.of(context);
    _notifOverlay = OverlayEntry(
      builder: (_) => Stack(
        children: [
          // Tap fuera para cerrar
          Positioned.fill(
            child: GestureDetector(
              onTap: _closeNotifMenu,
              behavior: HitTestBehavior.opaque,
              child: const SizedBox.shrink(),
            ),
          ),
          CompositedTransformFollower(
            link: _notifLink,
            targetAnchor: Alignment.bottomRight,
            followerAnchor: Alignment.topRight,
            offset: const Offset(0, 6),
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(12),
              shadowColor: Colors.black26,
              child: _notifDropdown(),
            ),
          ),
        ],
      ),
    );
    overlay.insert(_notifOverlay!);
    setState(() {});
  }

  void _closeNotifMenu() {
    _notifOverlay?.remove();
    _notifOverlay = null;
    setState(() {});
  }

  Widget _notifDropdown() {
    final vencidos  = _notifProv?.vencidos  ?? [];
    final porVencer = _notifProv?.porVencer ?? [];
    final totalSep  = _notifProv?.totalAlertas ?? 0;
    final total     = _countStockBajo + totalSep;
    final hayAlertas = total > 0;

    return Container(
      width: 310,
      constraints: const BoxConstraints(maxHeight: 420),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Encabezado
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
              child: Row(
                children: [
                  const Icon(Icons.notifications_rounded, size: 15, color: _kGreenDark),
                  const SizedBox(width: 6),
                  const Text('Notificaciones',
                      style: TextStyle(color: _kText, fontSize: 13, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  if (hayAlertas)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                          color: _kErrorBg, borderRadius: BorderRadius.circular(20)),
                      child: Text('$total',
                          style: const TextStyle(
                              color: _kError, fontSize: 10, fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: _kBorder),

            if (!hayAlertas)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24, horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle_outline_rounded, size: 16, color: _kGreenDark),
                    SizedBox(width: 6),
                    Text('Sin alertas pendientes',
                        style: TextStyle(color: _kTextMuted, fontSize: 12)),
                  ],
                ),
              ),

            // Stock bajo
            if (_countStockBajo > 0)
              _notifRow(
                icon: Icons.inventory_2_outlined,
                color: _kError,
                title: 'Stock bajo',
                subtitle: '$_countStockBajo producto${_countStockBajo > 1 ? 's' : ''} requieren reposición',
                onTap: () { _closeNotifMenu(); widget.onNavigate?.call('inventario'); },
              ),

            // Separados vencidos
            if (vencidos.isNotEmpty) ...[
              if (_countStockBajo > 0) const Divider(height: 1, color: _kBorder),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
                child: Text('VENCIDOS',
                    style: const TextStyle(
                        color: _kError, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
              ),
              ...vencidos.take(3).map((v) => _notifRow(
                icon: Icons.bookmark_outlined,
                color: _kError,
                title: v['cliente']?.toString() ?? '—',
                subtitle: 'Hace ${(v['dias_restantes'] as num).abs().toInt()} día(s) · \$${v['saldo_pendiente']}',
                onTap: () { _closeNotifMenu(); widget.onNavigate?.call('clientes'); },
              )),
            ],

            // Por vencer
            if (porVencer.isNotEmpty) ...[
              if (vencidos.isNotEmpty || _countStockBajo > 0)
                const Divider(height: 1, color: _kBorder),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
                child: Text('POR VENCER',
                    style: const TextStyle(
                        color: _kAmber, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
              ),
              ...porVencer.take(3).map((v) => _notifRow(
                icon: Icons.bookmark_add_outlined,
                color: _kAmber,
                title: v['cliente']?.toString() ?? '—',
                subtitle: 'En ${(v['dias_restantes'] as num).toInt()} día(s) · \$${v['saldo_pendiente']}',
                onTap: () { _closeNotifMenu(); widget.onNavigate?.call('clientes'); },
              )),
            ],

            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _notifRow({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) =>
    InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: _kText, fontSize: 12, fontWeight: FontWeight.w600)),
                Text(subtitle, style: const TextStyle(color: _kTextMuted, fontSize: 11)),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios_rounded, size: 11, color: _kTextMuted),
        ]),
      ),
    );

  // ══════════════════════════════════════════════════════════
  // BARRA DE BÚSQUEDA
  // ══════════════════════════════════════════════════════════

  Widget _buildSearchBar(PosProvider pos, AuthProvider auth, NotificacionesProvider notif,
      {bool isMobile = false}) => Container(
    padding: EdgeInsets.fromLTRB(isMobile ? 12 : 20, 12, isMobile ? 12 : 20, 10),
    color: _kCard,
    child: Row(children: [
      // Search field
      Expanded(
        child: Container(
          decoration: BoxDecoration(
            color: _kSurfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kBorder),
          ),
          child: TextField(
            controller: _searchCtrl,
            focusNode: _focoBuscar,
            autofocus: !isMobile,
            style: GoogleFonts.inter(fontSize: 14, color: _kText),
            decoration: InputDecoration(
              hintText: isMobile ? 'Buscar…' : 'Buscar productos por nombre o código de barras…',
              hintStyle: GoogleFonts.inter(color: _kTextMuted, fontSize: 14),
              prefixIcon: const Icon(Icons.search_rounded, color: _kGreenDark, size: 20),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 17, color: _kTextMuted),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {});
                        _cargarTodos();
                      })
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            onChanged: (v) {
              setState(() {});
              _debounceSearch?.cancel();
              _debounceSearch = Timer(const Duration(milliseconds: 300), () {
                final tid = auth.tiendaId;
                if (v.isEmpty) {
                  _cargarTodos();
                } else {
                  pos.cargarProductos(q: v, tiendaId: tid > 0 ? tid : null);
                }
              });
            },
          ),
        ),
      ),

      const SizedBox(width: 8),

      // Cámara para escanear (celular): se queda abierta para varios.
      if (isMobile && !kIsWeb) ...[
        Semantics(
          button: true, label: 'Escanear con la cámara',
          child: Material(
            color: _kGreenDark,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _escanearConCamara,
              child: const SizedBox(width: 46, height: 46,
                  child: Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 22)),
            ),
          ),
        ),
        const SizedBox(width: 8),
      ],

      // Nuevo ticket
      _headerBtn(
        icon: Icons.add_rounded,
        label: isMobile ? '' : 'Nuevo ticket',
        color: _kGreenDark,
        onTap: () {
          final ok = pos.parquearTicket(
            clienteSnap:      _clienteSnap(_clienteSeleccionado),
            separadosCliente: _separadosCliente,
          );
          if (ok) {
            setState(() {
              _clienteSeleccionado = null;
              _separadosCliente    = 0;
            });
            _descuentoCtrl.clear();
          } else {
            _showSnack('El carrito está vacío', _kAmber);
          }
        },
      ),

      const SizedBox(width: 8),

      // Indicador lector de código de barras
      AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color:        _scanActivo ? _kGreenLight : _kSurfaceLow,
          borderRadius: BorderRadius.circular(10),
          border:       Border.all(
            color: _scanActivo ? _kGreen : _kBorder,
          ),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(
            Icons.qr_code_scanner_rounded,
            size: 16,
            color: _scanActivo ? _kGreenDark : _kTextMuted,
          ),
          if (_scanActivo) ...[
            const SizedBox(width: 5),
            Text('OK',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _kGreenDark,
                )),
          ],
        ]),
      ),

      const SizedBox(width: 8),

      // Campana de notificaciones
      CompositedTransformTarget(
        link: _notifLink,
        child: GestureDetector(
          onTap: () => _toggleNotifMenu(context),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _notifOverlay != null ? _kGreenLight : _kSurfaceLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _notifOverlay != null ? _kGreen : _kBorder,
                  ),
                ),
                child: Icon(
                  Icons.notifications_outlined,
                  size: 18,
                  color: _notifOverlay != null ? _kGreenDark : _kTextMuted,
                ),
              ),
              if (_countStockBajo + notif.totalAlertas > 0)
                Positioned(
                  top: -4,
                  right: -4,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: const BoxDecoration(
                      color: _kError,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        (_countStockBajo + notif.totalAlertas) > 9
                            ? '9+'
                            : '${_countStockBajo + notif.totalAlertas}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ]),
  );

  Widget _headerBtn({
    required IconData     icon,
    required String       label,
    required Color        color,
    required VoidCallback onTap,
    int badge = 0,
  }) =>
    GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: color),
          if (label.isNotEmpty) ...[
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
          ],
          if (badge > 0) ...[
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
              child: Text('$badge',
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
            ),
          ],
        ]),
      ),
    );

  // ══════════════════════════════════════════════════════════
  // FILTROS DE CATEGORÍA
  // ══════════════════════════════════════════════════════════

  Widget _buildCategoryTabs({bool conVista = true}) => Container(
    color: _kCard,
    height: 42,
    child: Row(children: [
      // Chips de categoría (scrollable)
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(children: [
            _catChip(null, 'Todo'),
            if (_cargandoCats)
              const Padding(
                padding: EdgeInsets.only(left: 12),
                child: SizedBox(width: 14, height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: _kGreen)),
              )
            else
              ..._categorias.map((c) => Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _catChip(c['id'] as int, c['nombre'] as String),
              )),
          ]),
        ),
      ),
      // Toggle de vista
      if (conVista) Container(
        margin: const EdgeInsets.only(right: 12, bottom: 6),
        decoration: BoxDecoration(
          color: _kSurfaceLow,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _kBorder),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _viewBtn(_ViewMode.gridLarge,  Icons.grid_view_rounded,       'Grande'),
          _viewBtn(_ViewMode.gridMedium, Icons.apps_rounded,            'Mediano'),
          _viewBtn(_ViewMode.gridSmall,  Icons.grid_on_rounded,         'Pequeño'),
          _viewBtn(_ViewMode.list,       Icons.view_list_rounded,       'Lista'),
        ]),
      ),
    ]),
  );

  Widget _viewBtn(_ViewMode mode, IconData icon, String tooltip) {
    final active = _viewMode == mode;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () => setState(() => _viewMode = mode),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: active ? _kGreenDark : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 15,
              color: active ? Colors.white : _kTextMuted),
        ),
      ),
    );
  }

  Widget _catChip(int? id, String label) {
    final selected = _catId == id;
    return GestureDetector(
      onTap: () => _seleccionarCategoria(id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? _kGreen : _kSurfaceLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? _kGreen : _kBorder),
        ),
        child: Text(label, style: GoogleFonts.inter(
          color: selected ? _kGreenDark : _kTextSub,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          letterSpacing: 0.2,
        )),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════
  // GRID DE PRODUCTOS
  // ══════════════════════════════════════════════════════════

  Widget _buildProductGrid(PosProvider pos, AuthProvider auth, {bool isMobile = false}) {
    if (pos.buscando) {
      return const Center(child: CircularProgressIndicator(color: _kGreen, strokeWidth: 2.5));
    }
    if (pos.resultados.isEmpty) {
      final buscando = _searchCtrl.text.isNotEmpty;
      final filtrando = _catId != null;
      return _emptyState(
        icon: buscando
            ? Icons.search_off_rounded
            : filtrando
                ? Icons.inventory_2_outlined
                : Icons.search_rounded,
        title: buscando
            ? 'Sin resultados'
            : filtrando
                ? 'Sin productos'
                : 'Busca un producto',
        sub: buscando
            ? 'No encontramos "${_searchCtrl.text}"'
            : filtrando
                ? 'No hay productos disponibles en esta categoría'
                : 'Escribe el nombre, código o selecciona una categoría',
      );
    }
    if (_viewMode == _ViewMode.list) {
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
        itemCount: pos.resultados.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) => _buildProductCardList(pos.resultados[i], pos),
      );
    }

    final (cols, ratio) = isMobile
        ? switch (_viewMode) {
            _ViewMode.gridLarge  => (2, 0.82),
            _ViewMode.gridMedium => (2, 0.82),
            _ViewMode.gridSmall  => (3, 0.90),
            _ViewMode.list       => (2, 0.82),
          }
        : switch (_viewMode) {
            _ViewMode.gridLarge  => (2, 0.72),
            _ViewMode.gridMedium => (3, 0.82),
            _ViewMode.gridSmall  => (5, 0.88),
            _ViewMode.list       => (3, 0.82),
          };

    final pad = isMobile ? 12.0 : 20.0;
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(pad, 12, pad, 20),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount:   cols,
        crossAxisSpacing: 10,
        mainAxisSpacing:  10,
        childAspectRatio: ratio,
      ),
      itemCount: pos.resultados.length,
      itemBuilder: (_, i) => _buildProductCard(pos.resultados[i], pos),
    );
  }

  Widget _buildProductCard(Producto p, PosProvider pos) {
    final sinStock = p.stockActual <= 0;
    final stockBajo = !sinStock && p.stockActual <= p.stockMinimo && p.stockMinimo > 0;

    return GestureDetector(
      onTap: sinStock ? null : () {
        pos.agregarAlCarrito(p);
        _aplicarDescuentoTierSiNecesario();
        _trasAgregar();
        HapticFeedback.lightImpact();
      },
      child: Container(
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

          // ── Imagen ────────────────────────────────────
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              // Fondo / imagen
              Container(
                color: sinStock ? _kSurfaceHigh : _kSurfaceLow,
                child: p.imagen != null && p.imagen!.isNotEmpty
                    ? Image.network(
                        p.imagen!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, err, st) => _iconProducto(sinStock, p.categoria),
                      )
                    : _iconProducto(sinStock, p.categoria),
              ),

              // Overlay sin stock
              if (sinStock)
                Container(
                  color: Colors.black.withValues(alpha: 0.45),
                  alignment: Alignment.center,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: _kError, borderRadius: BorderRadius.circular(6)),
                    child: const Text('AGOTADO',
                        style: TextStyle(color: Colors.white, fontSize: 9,
                            fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                  ),
                ),

              // Badge stock bajo
              if (stockBajo)
                Positioned(
                  top: 6, right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                        color: _kAmber, borderRadius: BorderRadius.circular(5)),
                    child: Text('${p.stockActual.toInt()}',
                        style: const TextStyle(color: Colors.white, fontSize: 9,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
            ]),
          ),

          // ── Info ──────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 7, 9, 9),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.categoria.toUpperCase(),
                  style: GoogleFonts.inter(
                      color: _kTextMuted, fontSize: 9,
                      fontWeight: FontWeight.w700, letterSpacing: 0.8),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text(p.nombre,
                  style: GoogleFonts.inter(
                      color: sinStock ? _kTextMuted : _kText,
                      fontSize: 12, fontWeight: FontWeight.w600),
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 5),
              Text(pesos(p.precio),
                  style: GoogleFonts.inter(
                      color: sinStock ? _kTextMuted : _kText,
                      fontSize: 15, fontWeight: FontWeight.w800)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _iconProducto(bool sinStock, String categoria) {
    final icon = _iconPorCategoria(categoria);
    return Container(
      color: sinStock ? _kSurfaceHigh : _kGreenLight,
      child: Center(
        child: Icon(icon, size: 36,
            color: sinStock ? _kBorder : _kGreenDark.withValues(alpha: 0.55)),
      ),
    );
  }

  IconData _iconPorCategoria(String cat) {
    final c = cat.toLowerCase();
    if (c.contains('bisut') || c.contains('joya') || c.contains('joyería') || c.contains('diam')) return Icons.diamond_outlined;
    if (c.contains('prenda') || c.contains('ropa') || c.contains('camisa') || c.contains('blusa') || c.contains('vestido')) return Icons.checkroom_outlined;
    if (c.contains('zapato') || c.contains('calzado') || c.contains('bota') || c.contains('sandal')) return Icons.hiking_outlined;
    if (c.contains('bolso') || c.contains('cartera') || c.contains('mochila') || c.contains('bolsa')) return Icons.shopping_bag_outlined;
    if (c.contains('cosmét') || c.contains('maquillaje') || c.contains('belleza') || c.contains('beauty')) return Icons.face_retouching_natural;
    if (c.contains('perfum') || c.contains('fragancia') || c.contains('aroma')) return Icons.spa_outlined;
    if (c.contains('electr') || c.contains('tecno') || c.contains('celular') || c.contains('comput')) return Icons.devices_outlined;
    if (c.contains('hogar') || c.contains('deco') || c.contains('mueble') || c.contains('cocina')) return Icons.chair_outlined;
    if (c.contains('deport') || c.contains('sport') || c.contains('gym') || c.contains('fitness')) return Icons.sports_outlined;
    if (c.contains('aliment') || c.contains('comida') || c.contains('snack') || c.contains('dulce')) return Icons.restaurant_outlined;
    if (c.contains('bebida') || c.contains('licor') || c.contains('agua') || c.contains('jugo')) return Icons.local_drink_outlined;
    if (c.contains('juguete') || c.contains('toy') || c.contains('niño')) return Icons.toys_outlined;
    if (c.contains('libro') || c.contains('papeler') || c.contains('útil')) return Icons.menu_book_outlined;
    if (c.contains('mascota') || c.contains('pet')) return Icons.pets_outlined;
    return Icons.inventory_2_outlined;
  }

  Widget _buildProductCardList(Producto p, PosProvider pos) {
    final sinStock  = p.stockActual <= 0;
    final stockBajo = !sinStock && p.stockActual <= p.stockMinimo && p.stockMinimo > 0;

    return GestureDetector(
      onTap: sinStock ? null : () {
        pos.agregarAlCarrito(p);
        _aplicarDescuentoTierSiNecesario();
        _trasAgregar();
        HapticFeedback.lightImpact();
      },
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kBorder),
        ),
        child: Row(children: [
          // Miniatura
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 56, height: 56,
              child: p.imagen != null && p.imagen!.isNotEmpty
                  ? Image.network(p.imagen!, fit: BoxFit.cover,
                      errorBuilder: (_, err, st) => _iconProducto(sinStock, p.categoria))
                  : _iconProducto(sinStock, p.categoria),
            ),
          ),
          const SizedBox(width: 12),
          // Info
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.categoria.toUpperCase(),
                  style: GoogleFonts.inter(
                      color: _kTextMuted, fontSize: 9,
                      fontWeight: FontWeight.w700, letterSpacing: 0.7),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(p.nombre,
                  style: GoogleFonts.inter(
                      color: sinStock ? _kTextMuted : _kText,
                      fontSize: 13, fontWeight: FontWeight.w600),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              if (stockBajo)
                Text('Stock bajo: ${p.stockActual.toInt()} uds',
                    style: GoogleFonts.inter(
                        color: _kAmber, fontSize: 10, fontWeight: FontWeight.w600)),
            ]),
          ),
          const SizedBox(width: 12),
          // Precio + estado
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(pesos(p.precio),
                style: GoogleFonts.inter(
                    color: sinStock ? _kTextMuted : _kText,
                    fontSize: 15, fontWeight: FontWeight.w800)),
            if (sinStock)
              Container(
                margin: const EdgeInsets.only(top: 3),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                    color: _kError, borderRadius: BorderRadius.circular(5)),
                child: const Text('AGOTADO',
                    style: TextStyle(color: Colors.white, fontSize: 9,
                        fontWeight: FontWeight.w800, letterSpacing: 0.4)),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _ticketTab({
    required String label,
    required double total,
    required int    items,
    required bool   isActive,
    VoidCallback?   onTap,
    VoidCallback?   onClose,
  }) =>
    GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isActive ? _kGreen.withValues(alpha: 0.08) : _kSurfaceLow,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isActive ? _kGreen : _kBorder),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: GoogleFonts.inter(
                color: isActive ? _kGreenDark : _kTextSub,
                fontSize: 11, fontWeight: FontWeight.w700)),
            Text('\$${total.toStringAsFixed(0)} · $items item${items != 1 ? 's' : ''}',
                style: GoogleFonts.inter(
                    color: isActive ? _kText : _kTextMuted, fontSize: 9)),
          ]),
          if (onClose != null) ...[
            const SizedBox(width: 6),
            GestureDetector(
              onTap: onClose,
              child: const Icon(Icons.close_rounded, size: 12, color: _kTextMuted),
            ),
          ],
        ]),
      ),
    );

  // ── Sección cliente ──────────────────────────────────────

  Widget _buildClienteCard({EdgeInsets margen = const EdgeInsets.fromLTRB(14, 10, 14, 0)}) {
    if (_clienteSeleccionado == null) return const SizedBox.shrink();

    final tier      = _clienteSeleccionado!.tierInfo;
    final tierColor = tier != null ? _hexFromString(tier.colorHex) : _kGreenDark;
    final inicial   = _clienteSeleccionado!.nombre.isNotEmpty
        ? _clienteSeleccionado!.nombre[0].toUpperCase()
        : '?';

    return Container(
      margin: margen,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6, offset: const Offset(0, 2)),
        ],
      ),
      child: Row(children: [
        // Barra de acento izquierda
        Container(
          width: 4,
          height: 48,
          decoration: BoxDecoration(
            color: tierColor,
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(10),
                bottomLeft: Radius.circular(10)),
          ),
        ),
        const SizedBox(width: 10),
        // Avatar
        Container(
          width: 30, height: 30,
          decoration: BoxDecoration(
            color: tierColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(inicial,
                style: GoogleFonts.inter(
                    color: tierColor, fontSize: 13, fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(width: 8),
        // Nombre + tier
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_clienteSeleccionado!.nombreCompleto,
                style: GoogleFonts.inter(
                    fontSize: 12, fontWeight: FontWeight.w700, color: _kText),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            if (tier != null)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.star_rounded, size: 10, color: tierColor),
                const SizedBox(width: 3),
                Text(tier.nombre,
                    style: GoogleFonts.inter(
                        fontSize: 10, color: tierColor, fontWeight: FontWeight.w600)),
                if (tier.descuentoPct > 0) ...[
                  const SizedBox(width: 4),
                  Text(
                    '· ${tier.descuentoPct.toStringAsFixed(tier.descuentoPct % 1 == 0 ? 0 : 1)}% desc.',
                    style: GoogleFonts.inter(fontSize: 10, color: _kTextMuted),
                  ),
                ],
              ])
            else if (_clienteSeleccionado!.cedulaNit != null &&
                     _clienteSeleccionado!.cedulaNit!.isNotEmpty)
              Text(_clienteSeleccionado!.cedulaNit!,
                  style: GoogleFonts.inter(fontSize: 10, color: _kTextMuted)),
          ],
        )),
        // Quitar cliente
        GestureDetector(
          onTap: () {
            setState(() {
              _clienteSeleccionado = null;
              _separadosCliente    = 0;
            });
            context.read<PosProvider>().setDescuento(0);
            _descuentoCtrl.clear();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
            child: const Icon(Icons.close_rounded, size: 14, color: _kTextMuted),
          ),
        ),
      ]),
    );
  }

  Map<String, dynamic>? _clienteSnap(Cliente? c) {
    if (c == null) return null;
    return {
      'id':              c.id,
      'nombre':          c.nombre,
      'apellido':        c.apellido,
      'cedula_nit':      c.cedulaNit,
      'telefono':        c.telefono,
      'email':           c.email,
      'direccion':       c.direccion,
      'activo':          c.activo,
      'created_at':      c.createdAt.toIso8601String(),
      'total_acumulado': c.totalAcumulado.toString(),
      'limite_credito':  c.limiteCredito.toString(),
      if (c.tierInfo != null) 'tier_info': {
        'id':            c.tierInfo!.id,
        'nombre':        c.tierInfo!.nombre,
        'descuento_pct': c.tierInfo!.descuentoPct.toString(),
        'color_hex':     c.tierInfo!.colorHex,
      },
    };
  }

  // Convierte un hex string a Color
  Color _hexFromString(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return _kGreen;
    }
  }

  Widget _buildSeparadosBadge() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Row(children: [
        const Icon(Icons.bookmark_rounded, size: 13, color: Color(0xFFEA580C)),
        const SizedBox(width: 7),
        Text(
          '$_separadosCliente apartado${_separadosCliente > 1 ? 's' : ''} pendiente${_separadosCliente > 1 ? 's' : ''}',
          style: GoogleFonts.inter(
              fontSize: 11, fontWeight: FontWeight.w600,
              color: const Color(0xFF9A3412)),
        ),
      ]),
    ),
  );

  // ── Campo descuento ──────────────────────────────────────

  Widget _buildDescuentoField(PosProvider pos) {
    final tier = _clienteSeleccionado?.tierInfo;
    final hasTier = tier != null && tier.descuentoPct > 0;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (hasTier) ...[
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _hexFromString(tier.colorHex).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _hexFromString(tier.colorHex).withValues(alpha: 0.3)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.workspace_premium_rounded, size: 12,
                  color: _hexFromString(tier.colorHex)),
              const SizedBox(width: 5),
              Text(
                'Tier ${tier.nombre} · ${tier.descuentoPct.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')}% aplicado',
                style: GoogleFonts.inter(
                    fontSize: 11, fontWeight: FontWeight.w600,
                    color: _hexFromString(tier.colorHex)),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 6),
      ],
      Row(children: [
      Expanded(
        child: TextField(
        controller: _descuentoCtrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
        style: GoogleFonts.inter(fontSize: 13, color: _kText, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          labelText: 'Descuento',
          labelStyle: GoogleFonts.inter(fontSize: 12, color: _kTextMuted),
          prefixText: '\$ ',
          filled: true, fillColor: _kSurfaceLow,
          isDense: true,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kBorder)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kBorder)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kGreen, width: 2)),
          suffixIcon: pos.descuento > 0
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  if (pos.total > 0)
                    Container(
                      margin: const EdgeInsets.only(right: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: _kGreenLight,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _kGreenDark.withValues(alpha: 0.25)),
                      ),
                      child: Text(
                        '${(pos.descuento / pos.total * 100).toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')}%',
                        style: GoogleFonts.inter(
                            fontSize: 11, fontWeight: FontWeight.w700,
                            color: _kGreenDark),
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 14, color: _kTextMuted),
                    onPressed: () {
                      _descuentoCtrl.clear();
                      pos.setDescuento(0);
                    }),
                ])
              : null,
        ),
        onChanged: (v) => pos.setDescuento(double.tryParse(v) ?? 0),
      ),
    ),
    const SizedBox(width: 6),
    _pctBtn(pos, 5),
    const SizedBox(width: 4),
    _pctBtn(pos, 10),
    const SizedBox(width: 4),
    _pctBtn(pos, 15),
      ]),
    ]);
  }

  Widget _pctBtn(PosProvider pos, int pct) => GestureDetector(
    onTap: () {
      pos.setDescuentoPorcentaje(pct);
      _descuentoCtrl.text = pos.descuento.toStringAsFixed(0);
    },
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      decoration: BoxDecoration(
        color: _kSurfaceMid,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('$pct%', style: GoogleFonts.inter(
          fontSize: 11, fontWeight: FontWeight.w700, color: _kTextSub)),
    ),
  );

  // ── Cuentas destino (Nequi, DaviPlata, Datáfono…) ──────

  /// Cuentas que aplican a un método de pago. En «Dos formas» son las del
  /// otro método (transferencia o tarjeta).
  List<CuentaBancaria> _cuentasDeMetodo(String metodo) {
    final m = metodo == 'mixto' ? context.read<PosProvider>().mixtoOtroMetodo : metodo;
    return context.read<ConfigProvider>().cuentas.where((c) {
      if (m == 'tarjeta')       return c.tipo == 'tarjeta';
      if (m == 'transferencia') return c.tipo != 'tarjeta';
      return false;
    }).toList();
  }

  /// Si para ese método hay UNA sola cuenta, se elige sola: el cajero no
  /// toca nada. Con dos cuentas del mismo tipo hay que elegir.
  void _autoCuenta(PosProvider pos, String metodo) {
    final cs = _cuentasDeMetodo(metodo);
    if (cs.length == 1) pos.setCuentaDestino(cs.first.id);
  }


  static IconData _iconoCuenta(String tipo) {
    switch (tipo) {
      case 'nequi':         return Icons.smartphone_rounded;
      case 'daviplata':     return Icons.phone_android_rounded;
      case 'tarjeta':       return Icons.credit_card_rounded;
      case 'transferencia': return Icons.account_balance_rounded;
      default:              return Icons.payments_rounded;
    }
  }

  // ── Sección bono ─────────────────────────────────────────

  Widget _buildBonoSection(PosProvider pos) {
    final bono = pos.bonoValidado;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: TextField(
            controller: _bonoCtrl,
            textCapitalization: TextCapitalization.characters,
            style: GoogleFonts.inter(
                fontSize: 14, fontWeight: FontWeight.w700,
                color: _kText, letterSpacing: 1.2),
            decoration: InputDecoration(
              labelText: 'Código del bono',
              hintText: 'BON-XXXXXX',
              prefixIcon: const Icon(Icons.card_giftcard_rounded, size: 18),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            onChanged: (v) => pos.setCodigoBono(v.trim().toUpperCase()),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: _validandoBono || _bonoCtrl.text.trim().isEmpty
                ? null
                : () async {
                    final codigo = _bonoCtrl.text.trim().toUpperCase();
                    setState(() => _validandoBono = true);
                    final r = await BonoService().validarBono(codigo);
                    if (!mounted) return;
                    setState(() => _validandoBono = false);
                    if (r['success'] == true) {
                      final b = r['data'];
                      final data = {
                        'codigo':       b.codigo,
                        'saldo':        b.saldo,
                        'esta_vigente': b.estaVigente,
                        'estado':       b.estado,
                        'valor_original': b.valorOriginal,
                      };
                      pos.setBonoValidado(data);
                      _bonoEfectivoCtrl.clear();
                    } else {
                      pos.setBonoValidado(null);
                      _bonoEfectivoCtrl.clear();
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(r['error'] ?? 'Error validando bono'),
                        backgroundColor: Colors.red.shade700,
                      ));
                    }
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: _kGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: _validandoBono
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : Text('Validar', style: GoogleFonts.inter(
                    fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
      if (bono != null) ...[
        const SizedBox(height: 8),
        Builder(builder: (ctx) {
          final vigente   = bono['esta_vigente'] as bool? ?? false;
          final saldo     = (bono['saldo'] as num).toDouble();
          final faltante  = pos.bonoFaltante;
          final esParc    = vigente && faltante > 0;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: vigente
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: vigente
                        ? _kGreenDark.withValues(alpha: 0.4)
                        : Colors.red.shade300,
                  ),
                ),
                child: Row(children: [
                  Icon(
                    vigente
                        ? Icons.check_circle_rounded
                        : Icons.cancel_rounded,
                    size: 16,
                    color: vigente ? _kGreenDark : Colors.red.shade700,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(bono['codigo'] as String,
                          style: GoogleFonts.inter(
                              fontSize: 12, fontWeight: FontWeight.w700,
                              color: _kText, letterSpacing: 1)),
                      Text(
                        vigente
                            ? 'Saldo: \$${saldo.toStringAsFixed(0)}'
                              '${esParc ? '  ·  cubre \$${pos.bonoMontoUsado.toStringAsFixed(0)}' : '  ·  cubre el total'}'
                            : 'No vigente · Estado: ${bono['estado']}',
                        style: GoogleFonts.inter(
                            fontSize: 11, color: _kTextMuted),
                      ),
                    ],
                  )),
                ]),
              ),
              if (esParc) ...[
                const SizedBox(height: 8),
                // ── Selector de método para el faltante ──────────
                _buildBonoFaltanteSelector(pos, faltante),
              ],
            ],
          );
        }),
      ],
    ]);
  }

  // ── Selector de método para faltante de bono ─────────────

  Widget _buildBonoFaltanteSelector(PosProvider pos, double faltante) {
    final todasCuentas = context.watch<ConfigProvider>().cuentas;
    final otroMetodo   = pos.bonoOtroMetodo;
    final metodos = [
      ('efectivo',      'Efectivo',      Icons.payments_outlined),
      ('tarjeta',       'Tarjeta',       Icons.credit_card_outlined),
      ('transferencia', 'Transferencia', Icons.swap_horiz_rounded),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(Icons.warning_amber_rounded, size: 14, color: Colors.amber.shade700),
          const SizedBox(width: 6),
          Expanded(child: Text(
            'Faltante \$${faltante.toStringAsFixed(0)} — ¿cómo se paga?',
            style: GoogleFonts.inter(
                fontSize: 11, fontWeight: FontWeight.w600,
                color: Colors.amber.shade800),
          )),
        ]),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: metodos.map((m) {
            final sel = otroMetodo == m.$1;
            return GestureDetector(
              onTap: () {
                pos.setBonoOtroMetodo(sel ? null : m.$1);
                _bonoEfectivoCtrl.clear();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: sel ? _kGreen.withValues(alpha: 0.10) : _kSurfaceLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: sel ? _kGreen : _kBorder,
                    width: sel ? 1.5 : 1,
                  ),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(m.$3, size: 13, color: sel ? _kGreenDark : _kTextMuted),
                  const SizedBox(width: 5),
                  Text(m.$2, style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: sel ? FontWeight.w700 : FontWeight.w600,
                      color: sel ? _kGreenDark : _kText)),
                ]),
              ),
            );
          }).toList(),
        ),
        // Input de monto recibido cuando el faltante se paga en efectivo
        if (otroMetodo == 'efectivo') ...[
          const SizedBox(height: 8),
          TextField(
            controller: _bonoEfectivoCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: GoogleFonts.inter(
                fontSize: 14, fontWeight: FontWeight.w700, color: _kText),
            decoration: InputDecoration(
              labelText: 'Efectivo recibido',
              hintText: '\$${faltante.toStringAsFixed(0)}',
              prefixIcon: const Icon(Icons.payments_outlined, size: 18),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 10),
            ),
            onChanged: (v) {
              final val = double.tryParse(v) ?? 0;
              pos.setBonoEfectivoRecibido(val);
            },
          ),
          if (pos.bonoEfectivoRecibido >= faltante && pos.bonoVuelto > 0) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: _kGreenDark.withValues(alpha: 0.4)),
              ),
              child: Row(children: [
                Icon(Icons.check_circle_rounded,
                    size: 14, color: _kGreenDark),
                const SizedBox(width: 6),
                Text(
                  'Vuelto: \$${pos.bonoVuelto.toStringAsFixed(0)}',
                  style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _kGreenDark),
                ),
              ]),
            ),
          ],
        ],
        // Selector de cuenta cuando se elige transferencia o tarjeta
        if (otroMetodo == 'transferencia' || otroMetodo == 'tarjeta') ...[
          const SizedBox(height: 8),
          Builder(builder: (ctx) {
            final cuentas = todasCuentas.where((c) =>
              otroMetodo == 'tarjeta' ? c.tipo == 'tarjeta' : c.tipo != 'tarjeta',
            ).toList();
            if (cuentas.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.account_balance_wallet_outlined,
                      size: 13, color: _kTextMuted),
                  const SizedBox(width: 5),
                  Text('¿A qué cuenta llega?',
                    style: GoogleFonts.inter(fontSize: 11, color: _kTextMuted,
                        fontWeight: FontWeight.w500)),
                ]),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: cuentas.map((c) {
                    final sel = pos.bonoOtroCuentaId == c.id;
                    return GestureDetector(
                      onTap: () => pos.setBonoOtroCuentaId(sel ? null : c.id),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: sel
                              ? _kGreen.withValues(alpha: 0.10)
                              : _kSurfaceLow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: sel ? _kGreen : _kBorder,
                            width: sel ? 1.5 : 1,
                          ),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(_iconoCuenta(c.tipo), size: 13,
                              color: sel ? _kGreenDark : _kTextMuted),
                          const SizedBox(width: 5),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(c.nombre,
                                style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: sel
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: sel ? _kGreenDark : _kText)),
                              Text(c.tipoDisplay,
                                style: GoogleFonts.inter(
                                    fontSize: 10, color: _kTextMuted)),
                            ],
                          ),
                        ]),
                      ),
                    );
                  }).toList(),
                ),
              ],
            );
          }),
        ],
      ],
    );
  }

  // ══════════════════════════════════════════════════════════
  // ACCIONES
  // ══════════════════════════════════════════════════════════

  void _abrirSeparado(PosProvider pos, AuthProvider auth) {
    if (_clienteSeleccionado == null) {
      // Abrir picker de cliente y después el formulario de separado
      _mostrarAsociarClienteParaSeparado(pos, auth);
      return;
    }
    _abrirSeparadoForm(pos, auth);
  }

  void _abrirSeparadoForm(PosProvider pos, AuthProvider auth) {
    SeparadoForm.mostrar(
      context,
      tiendaId:       auth.tiendaId,
      fmt:            NumberFormat.currency(locale: 'es_CO', symbol: '\$', decimalDigits: 0),
      clienteInicial: _clienteSeleccionado,
      fechaInicial:   _fechaLimite,
      itemsInciales:  pos.carrito,
      onCreado: () {
        pos.limpiarCarrito();
        setState(() {
          _clienteSeleccionado = null;
          _separadosCliente    = 0;
          _fechaLimite         = null;
          _descuentoCtrl.clear();
        });
      },
    );
  }

  void _mostrarAsociarClienteParaSeparado(PosProvider pos, AuthProvider auth) {
    final clienteProv = context.read<ClienteProvider>();
    clienteProv.cargarClientesSimple(q: '');

    showDialog(
      context: context,
      builder: (ctx) {
        final buscarCtrl = TextEditingController();
        bool buscando = false;
        return StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(children: [
              const Icon(Icons.person_search_rounded, color: _kGreenDark, size: 20),
              const SizedBox(width: 8),
              Text('¿A nombre de quién?',
                  style: GoogleFonts.inter(
                      fontSize: 15, fontWeight: FontWeight.w700, color: _kText)),
            ]),
            content: SizedBox(
              width: 360, height: 300,
              child: Column(children: [
                TextField(
                  controller: buscarCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'Buscar cliente por nombre o cédula…',
                    hintStyle: GoogleFonts.inter(color: _kTextMuted, fontSize: 13),
                    prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _kGreenDark),
                    suffixIcon: buscando
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(width: 16, height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: _kGreenDark)))
                        : null,
                    filled: true, fillColor: _kSurfaceLow,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _kBorder)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _kBorder)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _kGreen, width: 2)),
                  ),
                  onChanged: (v) async {
                    if (v.length < 2) return;
                    setS(() => buscando = true);
                    await clienteProv.cargarClientesSimple(q: v);
                    if (ctx.mounted) setS(() => buscando = false);
                  },
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Consumer<ClienteProvider>(
                    builder: (_, cp, _) => cp.clientesSimple.isEmpty
                        ? Center(
                            child: Text('Escribe al menos 2 caracteres',
                                style: GoogleFonts.inter(color: _kTextMuted, fontSize: 13)))
                        : ListView.builder(
                            itemCount: cp.clientesSimple.length,
                            itemBuilder: (_, i) {
                              final c = cp.clientesSimple[i];
                              return ListTile(
                                dense: true,
                                leading: Container(
                                  width: 36, height: 36,
                                  decoration: const BoxDecoration(
                                      color: _kGreenLight, shape: BoxShape.circle),
                                  child: Center(
                                    child: Text(
                                      c.nombre.isNotEmpty ? c.nombre[0].toUpperCase() : '?',
                                      style: GoogleFonts.inter(
                                          color: _kGreenDark, fontSize: 14,
                                          fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                                title: Text(c.nombreCompleto,
                                    style: GoogleFonts.inter(
                                        fontSize: 13, fontWeight: FontWeight.w600,
                                        color: _kText)),
                                subtitle: (c.cedulaNit != null && c.cedulaNit!.isNotEmpty)
                                    ? Text(c.cedulaNit!,
                                        style: GoogleFonts.inter(
                                            fontSize: 11, color: _kTextMuted))
                                    : null,
                                onTap: () {
                                  setState(() => _clienteSeleccionado = c);
                                  Navigator.pop(ctx);
                                  _abrirSeparadoForm(pos, auth);
                                },
                              );
                            },
                          ),
                  ),
                ),
              ]),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Cancelar',
                    style: GoogleFonts.inter(color: _kTextMuted)),
              ),
            ],
          ),
        );
      },
    );
  }

  void _mostrarAsociarCliente() {
    final clienteProv = context.read<ClienteProvider>();
    clienteProv.cargarClientesSimple(q: '');

    showDialog(
      context: context,
      builder: (ctx) {
        final buscarCtrl      = TextEditingController();
        final nombreCtrl      = TextEditingController();
        final apellidoCtrl    = TextEditingController();
        final telefonoCtrl    = TextEditingController();
        final cedulaCtrl      = TextEditingController();
        final limiteCreditoCtrl = TextEditingController();
        bool buscando  = false;
        bool creando   = false;
        bool guardando = false;
        String? errorCrear;

        return StatefulBuilder(builder: (ctx, setS) {

          // ── Modo búsqueda ─────────────────────────────────
          if (!creando) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(children: [
                const Icon(Icons.person_search_rounded, color: _kGreenDark, size: 20),
                const SizedBox(width: 8),
                Text('Asociar Cliente',
                    style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: _kText)),
              ]),
              content: SizedBox(
                width: 380, height: 320,
                child: Column(children: [
                  TextField(
                    controller: buscarCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'Buscar por nombre o cédula…',
                      hintStyle: GoogleFonts.inter(color: _kTextMuted, fontSize: 13),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _kGreenDark),
                      suffixIcon: buscando
                          ? const Padding(padding: EdgeInsets.all(12),
                              child: SizedBox(width: 16, height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: _kGreenDark)))
                          : null,
                      filled: true, fillColor: _kSurfaceLow,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: _kBorder)),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: _kBorder)),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: _kGreen, width: 2)),
                    ),
                    onChanged: (v) async {
                      if (v.length < 2) return;
                      setS(() => buscando = true);
                      await clienteProv.cargarClientesSimple(q: v);
                      if (ctx.mounted) setS(() => buscando = false);
                    },
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Consumer<ClienteProvider>(
                      builder: (_, cp, __) => cp.clientesSimple.isEmpty
                          ? Center(
                              child: Text('Escribe al menos 2 caracteres para buscar',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.inter(color: _kTextMuted, fontSize: 13)))
                          : ListView.builder(
                              itemCount: cp.clientesSimple.length,
                              itemBuilder: (_, i) {
                                final c      = cp.clientesSimple[i];
                                final tierC  = c.tierInfo;
                                final tColor = tierC != null ? _hexFromString(tierC.colorHex) : _kGreen;
                                return ListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                  leading: Container(
                                    width: 36, height: 36,
                                    decoration: BoxDecoration(
                                      color: tColor.withValues(alpha: 0.12),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(child: Text(
                                      c.nombre.isNotEmpty ? c.nombre[0].toUpperCase() : '?',
                                      style: GoogleFonts.inter(
                                          color: tColor, fontSize: 14, fontWeight: FontWeight.w800),
                                    )),
                                  ),
                                  title: Row(children: [
                                    Expanded(
                                      child: Text(c.nombreCompleto,
                                          style: GoogleFonts.inter(
                                              fontSize: 13, fontWeight: FontWeight.w600, color: _kText),
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                    if (tierC != null) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: tColor.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                                          Icon(Icons.star_rounded, size: 9, color: tColor),
                                          const SizedBox(width: 2),
                                          Text(tierC.nombre,
                                              style: GoogleFonts.inter(
                                                  fontSize: 10, fontWeight: FontWeight.w700,
                                                  color: tColor)),
                                        ]),
                                      ),
                                    ],
                                  ]),
                                  subtitle: (c.cedulaNit != null && c.cedulaNit!.isNotEmpty)
                                      ? Text(c.cedulaNit!,
                                          style: GoogleFonts.inter(fontSize: 11, color: _kTextMuted))
                                      : null,
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    setState(() => _clienteSeleccionado = c);
                                    await _cargarClienteResumen(c.id);
                                  },
                                );
                              },
                            ),
                    ),
                  ),
                ]),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('Cancelar', style: GoogleFonts.inter(color: _kTextMuted)),
                ),
                TextButton.icon(
                  onPressed: () => setS(() => creando = true),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 16, color: _kGreenDark),
                  label: Text('Nuevo cliente',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: _kGreenDark)),
                ),
              ],
            );
          }

          // ── Modo creación rápida ──────────────────────────
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(children: [
              GestureDetector(
                onTap: guardando ? null : () => setS(() { creando = false; errorCrear = null; }),
                child: const Icon(Icons.arrow_back_rounded, size: 20, color: _kTextSub),
              ),
              const SizedBox(width: 10),
              Text('Nuevo Cliente',
                  style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: _kText)),
            ]),
            content: SizedBox(
              width: 380,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (errorCrear != null) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: _kErrorBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _kError.withValues(alpha: 0.3)),
                    ),
                    child: Text(errorCrear!,
                        style: GoogleFonts.inter(fontSize: 12, color: _kError)),
                  ),
                ],
                Row(children: [
                  Expanded(child: _inputCrear(nombreCtrl,   'Nombre *',  Icons.person_rounded)),
                  const SizedBox(width: 8),
                  Expanded(child: _inputCrear(apellidoCtrl, 'Apellido',  null)),
                ]),
                const SizedBox(height: 10),
                _inputCrear(telefonoCtrl, 'Teléfono *', Icons.phone_rounded,
                    tipo: TextInputType.phone),
                const SizedBox(height: 10),
                _inputCrear(cedulaCtrl, 'Cédula / NIT (opcional)', Icons.badge_rounded,
                    tipo: TextInputType.number),
                const SizedBox(height: 10),
                _inputCrear(limiteCreditoCtrl, 'Límite de crédito (opcional)',
                    Icons.credit_score_rounded,
                    tipo: const TextInputType.numberWithOptions(decimal: false)),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('* Campos requeridos',
                      style: GoogleFonts.inter(fontSize: 10, color: _kTextMuted)),
                ),
              ]),
            ),
            actions: [
              TextButton(
                onPressed: guardando ? null : () => setS(() { creando = false; errorCrear = null; }),
                child: Text('Volver', style: GoogleFonts.inter(color: _kTextMuted)),
              ),
              ElevatedButton(
                onPressed: guardando ? null : () async {
                  final nombre = nombreCtrl.text.trim();
                  final tel    = telefonoCtrl.text.trim();
                  if (nombre.isEmpty || tel.isEmpty) {
                    setS(() => errorCrear = 'Nombre y teléfono son requeridos');
                    return;
                  }
                  setS(() { guardando = true; errorCrear = null; });
                  final limiteStr = limiteCreditoCtrl.text.trim();
                  final tiendaId  = context.read<AuthProvider>().tiendaId;
                  final res = await ClienteService().crearCliente({
                    'nombre':    nombre,
                    'apellido':  apellidoCtrl.text.trim(),
                    'telefono':  tel,
                    if (cedulaCtrl.text.trim().isNotEmpty)
                      'cedula_nit': cedulaCtrl.text.trim(),
                    if (limiteStr.isNotEmpty)
                      'limite_credito': double.tryParse(limiteStr) ?? 0,
                    if (tiendaId > 0) 'tienda': tiendaId,
                    'email':     '',
                    'direccion': '',
                    'activo':    true,
                  });
                  if (!ctx.mounted) return;
                  if (res['success'] == true) {
                    final nuevo = res['data'] as Cliente;
                    Navigator.pop(ctx);
                    setState(() => _clienteSeleccionado = nuevo);
                    await _cargarClienteResumen(nuevo.id);
                  } else {
                    setS(() {
                      guardando  = false;
                      errorCrear = res['error']?.toString() ?? 'Error al crear cliente';
                    });
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kGreenDark,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                child: guardando
                    ? const SizedBox(width: 16, height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text('Crear y asociar',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
              ),
            ],
          );
        });
      },
    );
  }

  Widget _inputCrear(
    TextEditingController ctrl,
    String hint,
    IconData? icon, {
    TextInputType tipo = TextInputType.text,
  }) =>
    TextField(
      controller: ctrl,
      keyboardType: tipo,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.inter(color: _kTextMuted, fontSize: 13),
        prefixIcon: icon != null ? Icon(icon, size: 17, color: _kTextSub) : null,
        filled: true,
        fillColor: _kSurfaceLow,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kBorder)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kGreen, width: 2)),
      ),
    );

  void _confirmarDescartarTicket(PosProvider pos, int index) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('¿Descartar ticket?',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 16, color: _kText)),
        content: Text('Se eliminarán los productos de este ticket.',
            style: GoogleFonts.inter(fontSize: 13, color: _kTextSub)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancelar', style: GoogleFonts.inter(color: _kTextMuted))),
          TextButton(
            onPressed: () { pos.descartarTicketParkado(index); Navigator.pop(context); },
            child: Text('Descartar',
                style: GoogleFonts.inter(color: _kError, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Future<void> _generarCotizacion(PosProvider pos, AuthProvider auth) async {
    if (pos.carrito.isEmpty) return;
    try {
      await CotizacionPdfService.generarCotizacion(
        items:          List.from(pos.carrito),
        descuento:      pos.descuento,
        total:          pos.totalConDescuento,
        empresaNombre:  auth.empresaNombre.isNotEmpty ? auth.empresaNombre : 'Empresa',
        tiendaNombre:   auth.tiendaNombre.isNotEmpty  ? auth.tiendaNombre  : 'Tienda',
        cajeroNombre:   auth.nombre,
        clienteNombre:  _clienteSeleccionado?.nombreCompleto,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al generar cotización: $e'),
          backgroundColor: _kError,
        ),
      );
    }
  }

  Future<void> _kickCajon() async {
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

  void _mostrarDialogPorcentaje(PosProvider pos) {
    final ctrl = TextEditingController();
    const presets = [5, 10, 15, 20, 25, 30];
    int? selPreset;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          title: Row(children: [
            const Icon(Icons.percent_rounded, size: 20, color: _kGreenDark),
            const SizedBox(width: 8),
            Text('Descuento rápido',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700,
                    fontSize: 16, color: _kText)),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            // Chips de preset
            Wrap(spacing: 6, runSpacing: 6, children: presets.map((p) {
              final sel = selPreset == p;
              return GestureDetector(
                onTap: () => setS(() {
                  selPreset = p;
                  ctrl.text = '$p';
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 130),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color:   sel ? _kGreenDark : _kSurfaceLow,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: sel ? _kGreenDark : _kBorder),
                  ),
                  child: Text('$p%',
                      style: GoogleFonts.inter(
                          fontSize: 13, fontWeight: FontWeight.w600,
                          color: sel ? Colors.white : _kTextSub)),
                ),
              );
            }).toList()),
            const SizedBox(height: 14),
            // Campo personalizado
            TextField(
              controller: ctrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,1}')),
              ],
              autofocus: true,
              style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600,
                  color: _kText),
              decoration: InputDecoration(
                hintText: 'Porcentaje personalizado',
                hintStyle: GoogleFonts.inter(fontSize: 13, color: _kTextMuted),
                suffixText: '%',
                suffixStyle: GoogleFonts.inter(
                    fontSize: 15, fontWeight: FontWeight.w700, color: _kGreenDark),
                filled: true, fillColor: _kSurfaceLow,
                isDense: true,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _kBorder)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _kBorder)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _kGreenDark, width: 2)),
              ),
              onChanged: (_) => setS(() => selPreset = null),
            ),
          ]),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancelar',
                  style: GoogleFonts.inter(color: _kTextMuted, fontSize: 13)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _kGreenDark,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                final pct = double.tryParse(ctrl.text) ?? 0;
                if (pct > 0) {
                  pos.setDescuentoPorcentaje(pct.round());
                  _descuentoCtrl.text = pos.descuento.toStringAsFixed(0);
                }
                Navigator.pop(ctx);
              },
              child: Text('Aplicar',
                  style: GoogleFonts.inter(
                      fontSize: 13, fontWeight: FontWeight.w600,
                      color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmarLimpiar(PosProvider pos) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('¿Vaciar carrito?',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 16, color: _kText)),
        content: Text('Se eliminarán todos los productos del carrito.',
            style: GoogleFonts.inter(fontSize: 13, color: _kTextSub)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancelar', style: GoogleFonts.inter(color: _kTextMuted))),
          TextButton(
            onPressed: () {
              pos.limpiarCarrito();
              _descuentoCtrl.clear();
              _montoCtrl.clear();
              _mixtoEfectivoCtrl.clear();
              _refCtrl.clear();
              setState(() => _paso = _Paso.vender);
              Navigator.pop(context);
            },
            child: Text('Vaciar',
                style: GoogleFonts.inter(color: _kError, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════
  // HELPERS
  // ══════════════════════════════════════════════════════════

  Widget _msgBanner(String msg, {required bool isError}) {
    final bgColor   = isError ? _kError   : _kGreen;
    final textColor = isError ? _kError   : _kGreenDark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: bgColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: bgColor.withValues(alpha: 0.3)),
      ),
      child: Text(msg,
          style: GoogleFonts.inter(color: textColor, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }

  Widget _emptyState({required IconData icon, required String title, required String sub}) =>
    Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Container(
        width: 80, height: 80,
        decoration: BoxDecoration(color: _kSurfaceLow, borderRadius: BorderRadius.circular(20)),
        child: Icon(icon, size: 36, color: _kBorder),
      ),
      const SizedBox(height: 14),
      Text(title, style: GoogleFonts.inter(color: _kTextSub, fontSize: 15, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text(sub, style: GoogleFonts.inter(color: _kTextMuted, fontSize: 12), textAlign: TextAlign.center),
    ]));

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.all(16),
    ));
  }

  void _mostrarTierFeedback(
    Cliente cliente,
    Map<String, dynamic> feedback,
    String? tierNombreAntes,
  ) {
    final tierData        = feedback['tier_actual']    as Map<String, dynamic>?;
    final siguienteTier   = feedback['siguiente_tier'] as Map<String, dynamic>?;
    final tierNombreAhora = tierData?['nombre'] as String?;
    final subioTier = tierNombreAntes != tierNombreAhora && tierNombreAhora != null;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _TierFeedbackSheet(
        clienteNombre:  cliente.nombreCompleto,
        totalAcumulado: (feedback['total_acumulado'] as num?)?.toDouble() ?? 0,
        tierActual:     tierData,
        siguienteTier:  siguienteTier,
        subioTier:      subioTier,
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// TIER FEEDBACK BOTTOM SHEET
// ══════════════════════════════════════════════════════════════════════════════

class _TierFeedbackSheet extends StatelessWidget {
  final String                  clienteNombre;
  final double                  totalAcumulado;
  final Map<String, dynamic>?   tierActual;
  final Map<String, dynamic>?   siguienteTier;
  final bool                    subioTier;

  const _TierFeedbackSheet({
    required this.clienteNombre,
    required this.totalAcumulado,
    required this.subioTier,
    this.tierActual,
    this.siguienteTier,
  });

  Color _color(String? hex, Color fallback) {
    if (hex == null) return fallback;
    try { return Color(int.parse(hex.replaceFirst('#', '0xFF'))); } catch (_) { return fallback; }
  }

  @override
  Widget build(BuildContext context) {
    final tierColor = _color(
      tierActual?['color_hex'] as String?,
      siguienteTier != null ? _kGreenDark : _kGreenDark,
    );

    final fmt = NumberFormat('#,##0', 'es');

    // Progreso hacia siguiente tier (0.0 – 1.0)
    double progress = 0;
    double faltante = 0;
    if (siguienteTier != null) {
      final umbral = (siguienteTier!['umbral_min'] as num?)?.toDouble() ?? 0;
      if (umbral > 0) {
        progress = (totalAcumulado / umbral).clamp(0.0, 1.0);
        faltante = (umbral - totalAcumulado).clamp(0.0, double.infinity);
      }
    }

    final esMaxTier = tierActual != null && siguienteTier == null;

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(top: 10),
              width: 36, height: 4,
              decoration: BoxDecoration(
                color: _kBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              child: Column(
                children: [
                  // Header
                  if (subioTier) ...[
                    Icon(Icons.workspace_premium_rounded, size: 52, color: tierColor),
                    const SizedBox(height: 8),
                    Text('¡Subiste de nivel!',
                        style: GoogleFonts.inter(
                            fontSize: 22, fontWeight: FontWeight.w800, color: tierColor)),
                    Text(clienteNombre,
                        style: GoogleFonts.inter(fontSize: 13, color: _kTextMuted)),
                  ] else ...[
                    Row(children: [
                      Icon(Icons.star_rounded, size: 16, color: _kAmber),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('Puntos de $clienteNombre',
                            style: GoogleFonts.inter(
                                fontSize: 13, fontWeight: FontWeight.w700, color: _kText),
                            overflow: TextOverflow.ellipsis),
                      ),
                    ]),
                  ],

                  const SizedBox(height: 14),

                  // Total acumulado
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: _kGreenLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: _kGreenDark.withValues(alpha: 0.2)),
                    ),
                    child: Column(children: [
                      Text('Total acumulado',
                          style: GoogleFonts.inter(
                              fontSize: 11, color: _kTextMuted,
                              fontWeight: FontWeight.w500)),
                      const SizedBox(height: 4),
                      Text('\$${fmt.format(totalAcumulado)}',
                          style: GoogleFonts.inter(
                              fontSize: 28, fontWeight: FontWeight.w800,
                              color: _kGreenDark)),
                    ]),
                  ),

                  const SizedBox(height: 12),

                  // Badge tier actual
                  if (tierActual != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: tierColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: tierColor.withValues(alpha: 0.3)),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.workspace_premium_rounded, size: 14, color: tierColor),
                        const SizedBox(width: 6),
                        Text(
                          subioTier
                              ? '¡Ahora eres ${tierActual!['nombre']}!'
                              : 'Nivel ${tierActual!['nombre']}',
                          style: GoogleFonts.inter(
                              fontSize: 13, fontWeight: FontWeight.w700,
                              color: tierColor),
                        ),
                      ]),
                    ),

                  // Progreso hacia siguiente tier
                  if (siguienteTier != null) ...[
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Próximo: ${siguienteTier!['nombre']}',
                            style: GoogleFonts.inter(fontSize: 11, color: _kTextMuted)),
                        Text('Faltan \$${fmt.format(faltante)}',
                            style: GoogleFonts.inter(
                                fontSize: 11, fontWeight: FontWeight.w600,
                                color: _kText)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        backgroundColor: _kSurfaceMid,
                        valueColor: AlwaysStoppedAnimation(tierColor),
                        minHeight: 8,
                      ),
                    ),
                  ] else if (esMaxTier) ...[
                    const SizedBox(height: 10),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.emoji_events_rounded, size: 14, color: _kAmber),
                      const SizedBox(width: 5),
                      Text('¡Estás en el nivel más alto!',
                          style: GoogleFonts.inter(fontSize: 12, color: _kTextMuted)),
                    ]),
                  ],

                  const SizedBox(height: 20),

                  // Botón cerrar
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context),
                      style: FilledButton.styleFrom(
                        backgroundColor: _kGreenDark,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text('Continuar',
                          style: GoogleFonts.inter(
                              fontSize: 14, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Plata escrita con puntos de miles mientras se teclea: «250.000».
class _MilesFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var d = newValue.text.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');
    if (d.length > 10) d = d.substring(0, 10);
    final t = d.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}
