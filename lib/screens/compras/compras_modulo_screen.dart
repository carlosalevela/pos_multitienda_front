// lib/screens/compras/compras_modulo_screen.dart

import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/proveedores_provider.dart';
import '../../core/api_client.dart';
import '../../services/compras_pdf_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import 'compras_theme.dart';
import 'widgets/nueva_orden_dialog.dart';
import 'recibir_pc.dart';
import 'pc/recibir_pasos_pc.dart';
import 'pc/nueva_orden_pc.dart';
import 'pc/ordenes_pc.dart';
import 'pc/cuentas_pagar_pc.dart';
import 'pc/ordenes_reglas.dart' show vencidasPorPagar;
import 'pc/etiquetas_recepcion.dart';
import '../etiquetas/imprimir_rollo.dart' show imprimirEtiquetasRollo;
import '../inventario/reorganizar/etiquetas_por_imprimir.dart';
import '../../services/pdf/carta_pdf.dart' show abrirPdfCarta;
import '../proveedores/widgets/proveedor_form_dialog.dart';
import 'movil/compras_movil_screen.dart';
import 'movil/orden_movil.dart' show HojaPagoProveedor;
import '../../models/cuenta_bancaria.dart';
import '../../services/compra_service.dart';
import '../../services/cuenta_bancaria_service.dart';
import '../../services/gastos_service.dart';

class ComprasModuloScreen extends StatefulWidget {
  const ComprasModuloScreen({super.key});

  @override
  State<ComprasModuloScreen> createState() => _ComprasModuloScreenState();
}

class _ComprasModuloScreenState extends State<ComprasModuloScreen>
    with SingleTickerProviderStateMixin {
  // ── Tabs ──────────────────────────────────────────────────
  late TabController _tabCtrl;
  int _currentTab = 0;

  // ── Búsqueda y filtros ────────────────────────────────────
  final _searchProvCtrl = TextEditingController();
  Timer? _debounce;

  // ── Selección ─────────────────────────────────────────────
  Map<String, dynamic>? _provSel;
  Map<String, dynamic>? _ordSel;
  Map<String, dynamic>? _ordDetalle;

  // ── Cuentas por pagar ─────────────────────────────────────
  List<Map<String, dynamic>> _cuentasPagar = [];
  bool   _cargandoCuentas = false;
  List<Map<String, dynamic>> _porRecibirCredito = [];
  int?   _marcandoPagada;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargarTodo());
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchProvCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  // ── Carga de datos ────────────────────────────────────────

  void _cargarTodo() {
    final auth = context.read<AuthProvider>();
    final prov = context.read<ProveedoresProvider>();
    prov.cargarProveedores();
    prov.cargarCompras(
      tiendaId: auth.tiendaId == 0 ? null : auth.tiendaId,
    );
    if (_currentTab == 2 || _cuentasPagar.isNotEmpty) _cargarCuentasPagar();
    final empId = int.tryParse(auth.empresaId) ?? 0;
    if (empId > 0) prov.cargarConfigMayoreo(empId);
  }

  // ── Navegación entre tabs ─────────────────────────────────

  void _switchTab(int t) {
    setState(() => _currentTab = t);
    _tabCtrl.animateTo(t);
    if (t == 2 && _cuentasPagar.isEmpty && !_cargandoCuentas) {
      _cargarCuentasPagar();
    }
  }

  Future<void> _cargarCuentasPagar() async {
    setState(() => _cargandoCuentas = true);
    try {
      final r = await ApiClient.instance.get('/proveedores/cuentas-pagar/');
      final data = r.data as Map<String, dynamic>;
      setState(() {
        _cuentasPagar = (data['compras'] as List?)
                ?.cast<Map<String, dynamic>>() ?? [];
        _porRecibirCredito = (data['por_recibir'] as List?)
                ?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
        _cargandoCuentas = false;
      });
    } catch (_) {
      setState(() => _cargandoCuentas = false);
    }
  }

  /// La tienda de la compra (o la primera de su reparto si es multi-tienda),
  /// para saber qué cuentas puede usar y si tiene la caja abierta.
  Future<int?> _tiendaDePago(Map<String, dynamic> compra) async {
    if (compra['tienda_id'] is int) return compra['tienda_id'] as int;
    final auth = context.read<AuthProvider>();
    final propia = auth.tiendaId == 0 ? null : auth.tiendaId;
    try {
      final r = await ApiClient.instance.get('/proveedores/compras/${compra['id']}/');
      final d = Map<String, dynamic>.from(r.data as Map);
      if (d['tienda'] is int) return d['tienda'] as int;
      for (final det in (d['detalles'] as List? ?? const [])) {
        for (final rep in ((det as Map)['distribuciones'] as List? ?? const [])) {
          if ((rep as Map)['tienda'] is int) return rep['tienda'] as int;
        }
      }
    } catch (_) {}
    return propia;
  }

  /// Pregunta cómo se pagó (efectivo o transferencia, de qué cuenta y qué
  /// día) y registra el pago. Antes se marcaba sin preguntar y quedaba como
  /// transferencia sin cuenta: no salía en el extracto de ninguna cuenta.
  Future<void> _marcarPagada(Map<String, dynamic> compra) async {
    final id = compra['id'] as int;
    setState(() => _marcandoPagada = id);
    final tienda = await _tiendaDePago(compra);
    var cuentas = const <CuentaBancaria>[];
    var caja = false;
    if (tienda != null) {
      final r = await Future.wait([
        CuentaBancariaService().listar(tienda),
        GastosService().cajaAbierta(tienda),
      ]);
      cuentas = (r[0] as List<CuentaBancaria>).where((c) => c.activo).toList();
      caja = r[1] as bool;
    }
    if (!mounted) return;
    setState(() => _marcandoPagada = null);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: HojaPagoProveedor(
              compra: compra, cuentas: cuentas, cajaAbierta: caja, hoy: DateTime.now(),
              dialogo: true,
              onPagar: (pago) async {
                final e = await CompraService().pagar(id, pago);
                if (e == null && ctx.mounted) Navigator.pop(ctx, true);
                return e;
              },
            ),
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _cuentasPagar.removeWhere((c) => c['id'] == id);
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Pago registrado; quedó en Gastos como Proveedor.'),
      backgroundColor: Color(0xFF16A34A),
      behavior: SnackBarBehavior.floating,
    ));
  }

  // ── Búsqueda proveedores ──────────────────────────────────

  void _onSearchProv(String v) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => context.read<ProveedoresProvider>().cargarProveedores(q: v),
    );
  }

  void _clearSearchProv() {
    _searchProvCtrl.clear();
    context.read<ProveedoresProvider>().cargarProveedores();
  }

  // ── Selección de orden (carga detalle async) ──────────────

  Future<void> _selOrden(Map<String, dynamic> c) async {
    setState(() {
      _ordSel = c;
      _ordDetalle = null;
    });
    final d = await context.read<ProveedoresProvider>().obtenerCompra(c['id'] as int);
    if (mounted) {
      setState(() {
        _ordDetalle = d;
      });
    }
  }

  // ── Acciones ──────────────────────────────────────────────

  /// En el computador: pantalla completa que solo arma el pedido desde la
  /// factura PDF. En pantallas angostas queda la ventana de antes.
  Future<void> _nuevaOrden() async {
    if (MediaQuery.sizeOf(context).width < 900) {
      await showDialog(context: context, builder: (_) => const NuevaOrdenDialog());
      _cargarTodo();
      return;
    }
    final prov = context.read<ProveedoresProvider>();
    if (prov.proveedoresSimple.isEmpty) await prov.cargarProveedoresSimple();
    if (!mounted) return;
    final orden = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
      builder: (_) => NuevaOrdenPc(
        proveedores: prov.proveedoresSimple,
        hoy: DateTime.now(),
        onElegirPdf: () async {
          final r = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
          final f = r?.files.single;
          if (f == null || f.bytes == null) return null;
          return (f.bytes!, f.name);
        },
        onLeer: (bytes, nombre, proveedor) => CompraService().leerFactura(bytes, nombre, proveedorId: proveedor),
        onCrear: (cuerpo, pdf, nombrePdf) async {
          final r = await CompraService().crear(cuerpo);
          if (r['success'] != true) return (null, '${r['error'] ?? 'No se pudo crear la orden.'}');
          final orden = Map<String, dynamic>.from(r['data'] as Map);
          if (pdf != null) {
            final e = await CompraService().guardarFactura(orden['id'] as int, pdf, nombrePdf ?? 'factura.pdf');
            if (e != null) orden['_aviso_factura'] = e;
          }
          return (orden, null);
        },
      ),
    ));
    if (orden == null || !mounted) return;
    ComprasPDFService.instance.abrirOrdenCompra(orden).ignore();
    _cargarTodo();
    final aviso = orden['_aviso_factura'];
    _showSnack(
        aviso == null
            ? 'Orden ${orden['numero_orden'] ?? ''} creada.'
            : 'Orden ${orden['numero_orden'] ?? ''} creada, pero la factura no se guardó: $aviso',
        aviso == null);
  }

  void _nuevoProveedor() {
    final auth = context.read<AuthProvider>();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => ProveedorFormDialog(
        esSuperadmin: auth.esSuperadmin,
        empresaIdFija: auth.esSuperadmin ? null : auth.empresaId,
        tiendaIdFijo: auth.esSuperadmin ? null : auth.tiendaId,
        onGuardado: (ok, _) {
          if (!mounted) return;
          _showSnack(ok ? 'Proveedor creado correctamente' : 'Error al crear proveedor', ok);
          if (ok) _cargarTodo();
        },
      ),
    );
  }

  void _editarProveedor(Map<String, dynamic> p) {
    final auth = context.read<AuthProvider>();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => ProveedorFormDialog(
        proveedor: p,
        esSuperadmin: auth.esSuperadmin,
        empresaIdFija: auth.esSuperadmin ? null : auth.empresaId,
        tiendaIdFijo: auth.esSuperadmin ? null : auth.tiendaId,
        onGuardado: (ok, _) {
          if (!mounted) return;
          _showSnack(ok ? 'Proveedor actualizado' : 'Error al actualizar', ok);
          if (ok) {
            _cargarTodo();
            setState(() => _provSel = null);
          }
        },
      ),
    );
  }

  /// Recibir en pantalla completa, en 5 pasos: lo que llegó, productos
  /// (unir o nuevo), precios, a dónde va y confirmar. Si el servidor todavía
  /// no tiene el barrido (no se ha actualizado), abre la pantalla de antes.
  Future<void> _recibirOrden(Map<String, dynamic> c) async {
    final id = c['id'] as int;
    final res = await Future.wait([CompraService().obtener(id), CompraService().revisar(id)]);
    final orden = res[0] as Map<String, dynamic>? ?? _ordDetalle ?? c;
    final (revision, _) = res[1] as (Map<String, dynamic>?, String?);
    final tienda = await _tiendaDePago(orden);
    var cuentas = const <CuentaBancaria>[];
    var caja = false;
    if (tienda != null) {
      final r = await Future.wait([
        CuentaBancariaService().listar(tienda),
        GastosService().cajaAbierta(tienda),
      ]);
      cuentas = (r[0] as List<CuentaBancaria>).where((c) => c.activo).toList();
      caja = r[1] as bool;
    }
    if (!mounted) return;
    if (revision == null) return _recibirComoAntes(orden, cuentas, caja);

    final hecha = await Navigator.of(context).push<RecepcionHecha>(MaterialPageRoute(
      builder: (_) => RecibirPasosPc(
        orden: orden,
        revision: revision,
        cuentas: cuentas,
        cajaAbierta: caja,
        hoy: DateTime.now(),
        onCompararFactura: orden['factura'] == null ? null : () => CompraService().compararFactura(id),
        onConfirmar: (cuerpo) => CompraService().recibirLineas(id, cuerpo),
      ),
    ));
    if (hecha == null || !mounted) return;
    final data = hecha.resultado;
    if (hecha.pdf) ComprasPDFService.instance.abrirRecepcion(compra: orden, resultado: data).ignore();
    setState(() {
      _ordSel = null;
      _ordDetalle = null;
    });
    _cargarTodo();
    _showSnack(
        data['estado'] == 'parcial'
            ? '${data['detail'] ?? 'Llegó una parte.'} Lo que llegó ya está en el inventario.'
            : 'Mercancía recibida: ya está en el inventario.',
        true);
    final (etiquetas, tiendas) = etiquetasDeRecepcion(hecha);
    if (etiquetas.isEmpty || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 640, maxHeight: MediaQuery.sizeOf(ctx).height * .85),
          child: EtiquetasPorImprimir(
            etiquetas: etiquetas,
            tiendas: tiendas,
            tienda: tiendas.first.id!,
            imprimir: imprimirEtiquetasRollo,
            rollo: rolloGuardadoTexto,
            impresas: const {},
            onImpresas: (_) {},
          ),
        ),
      ),
    );
  }

  /// La pantalla de recibir de antes (servidor sin actualizar).
  Future<void> _recibirComoAntes(Map<String, dynamic> orden, List<CuentaBancaria> cuentas, bool caja) async {
    final prov = context.read<ProveedoresProvider>();
    final id = orden['id'] as int;
    final data = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
      builder: (ctx) => RecibirPc(
        orden: orden,
        manejaMayoreo: prov.manejaM,
        cuentas: cuentas,
        cajaAbierta: caja,
        hoy: DateTime.now(),
        onSubirFactura: () async {
          final archivo = await _elegirPdf();
          if (archivo == null) return (null, null);
          return CompraService().subirFactura(id, archivo);
        },
        onCompararFactura: () => CompraService().compararFactura(id),
        onBytesFactura: () => CompraService().bytesFactura(id),
        onAbrirFactura: () => _verFactura(orden),
        onConfirmar: (cuerpo) async {
          final (r, e) = await CompraService().recibirLineas(id, cuerpo);
          if (r == null) return e;
          ComprasPDFService.instance.abrirRecepcion(compra: orden, resultado: r).ignore();
          if (ctx.mounted) Navigator.pop(ctx, r);
          return null;
        },
      ),
    ));
    if (data == null || !mounted) return;
    setState(() {
      _ordSel = null;
      _ordDetalle = null;
    });
    _cargarTodo();
    _showSnack(
        data['estado'] == 'parcial'
            ? '${data['detail'] ?? 'Llegó una parte.'} Lo que llegó ya está en el inventario.'
            : 'Mercancía recibida: ya está en el inventario.',
        true);
  }

  Future<File?> _elegirPdf() async {
    final r = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final path = r?.files.single.path;
    return path == null ? null : File(path);
  }

  Future<void> _verFactura(Map<String, dynamic> orden) async {
    final bytes = await CompraService().bytesFactura(orden['id'] as int);
    if (!mounted) return;
    if (bytes == null) return _showSnack('No se pudo abrir la factura.', false);
    final f = orden['factura'];
    final nombre = f is Map && '${f['nombre'] ?? ''}'.isNotEmpty
        ? '${f['nombre']}'
        : 'factura_${orden['numero_orden']}.pdf';
    await abrirPdfCarta(bytes, nombre);
  }

  /// Subir la factura a una orden sin recibirla (o ya recibida).
  Future<void> _subirFactura(Map<String, dynamic> orden) async {
    final archivo = await _elegirPdf();
    if (archivo == null || !mounted) return;
    final (r, e) = await CompraService().subirFactura(orden['id'] as int, archivo);
    if (!mounted) return;
    if (r == null) return _showSnack(e ?? 'No se pudo subir la factura.', false);
    _showSnack('Factura guardada con ${orden['numero_orden']}.', true);
    _cargarTodo();
  }

  Future<void> _cancelarOrden(Map<String, dynamic> c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.xl),
        title: Text('Cancelar orden',
            style: AppTextStyles.headlineSm.copyWith(fontWeight: FontWeight.w800)),
        content: Text(
          '¿Seguro que deseas cancelar ${c['numero_orden']}? Esta acción no se puede deshacer.',
          style: AppTextStyles.bodyMd,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No, mantener'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: AppColors.onError,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: AppRadius.lg),
            ),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final res = await context.read<ProveedoresProvider>().cancelarCompra(c['id']);
    if (!mounted) return;
    _showSnack(res ? 'Orden cancelada' : 'Error al cancelar', res);
    if (res) {
      setState(() {
        _ordSel = null;
        _ordDetalle = null;
      });
      _cargarTodo();
    }
  }

  void _showSnack(String msg, bool ok) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(color: Colors.white)),
      backgroundColor: ok ? AppColors.secondary : AppColors.error,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lg),
      margin: const EdgeInsets.all(AppSpacing.md),
    ));
  }

  // ─────────────────────────────────────────── BUILD ────────

  @override
  Widget build(BuildContext context) {
    // En el celular, su propia vista (órdenes, proveedores y por pagar).
    if (MediaQuery.sizeOf(context).width < 600) return const ComprasMovilScreen();
    final prov = context.watch<ProveedoresProvider>();
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(),
          _buildTabBar(),
          if (_currentTab == 0) _buildKpiRow(prov),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildProveedoresTab(prov),
                _buildOrdenesTab(prov),
                _buildCuentasPagarTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────

  Widget _buildHeader() {
    final auth = context.watch<AuthProvider>();
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        border: Border(
          bottom: BorderSide(color: AppColors.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          Text(
            'Compras',
            style: AppTextStyles.headlineMd.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              border: Border.all(color: AppColors.outlineVariant),
              borderRadius: AppRadius.full,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.store_outlined,
                    size: 13, color: AppColors.secondary),
                const SizedBox(width: 5),
                Text(
                  auth.tiendaNombre,
                  style: AppTextStyles.labelMd
                      .copyWith(color: AppColors.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Tab switcher ──────────────────────────────────────────

  Widget _buildTabBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      color: AppColors.surfaceContainerLowest,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              border: Border.all(color: AppColors.outlineVariant),
              borderRadius: AppRadius.lg,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _tabBtn(0, Icons.business_outlined, 'Proveedores'),
                const SizedBox(width: 2),
                _tabBtn(1, Icons.receipt_long_outlined, 'Órdenes'),
                const SizedBox(width: 2),
                _tabBtn(2, Icons.account_balance_wallet_outlined, 'Cuentas por pagar',
                    aviso: vencidasPorPagar(context.watch<ProveedoresProvider>().compras, DateTime.now())),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabBtn(int index, IconData icon, String label, {int aviso = 0}) {
    final active = _currentTab == index;
    return GestureDetector(
      onTap: () => _switchTab(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? AppColors.surfaceContainerLowest : Colors.transparent,
          borderRadius: AppRadius.md,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.07),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  )
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active
                  ? AppColors.onSecondaryContainer
                  : AppColors.outline,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTextStyles.labelMd.copyWith(
                color: active
                    ? AppColors.onSecondaryContainer
                    : AppColors.outline,
                letterSpacing: 0.2,
              ),
            ),
            if (aviso > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(99)),
                child: Text(aviso == 1 ? '1 vencida' : '$aviso vencidas',
                    style: AppTextStyles.labelMd.copyWith(fontSize: 11, color: const Color(0xFF991B1B))),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── KPI row ───────────────────────────────────────────────

  Widget _buildKpiRow(ProveedoresProvider prov) {
    final pendientes = prov.compras
        .where((c) => c['estado'] == 'pendiente' || c['estado'] == 'parcial').length;
    final total = prov.compras.length;

    return Container(
      color: AppColors.surfaceContainerLowest,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Row(
        children: [
          Expanded(
            child: _kpiCard(
              icon: Icons.attach_money_rounded,
              iconBg: const Color(0xFFDAE2FD),
              iconColor: const Color(0xFF3B4BA0),
              label: 'Total invertido',
              value: '\$${ComprasTheme.fmt(prov.totalComprasRecibidas)}',
              hint: 'en órdenes recibidas',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _kpiCard(
              icon: Icons.pending_actions_rounded,
              iconBg: AppColors.warningContainer,
              iconColor: AppColors.warning,
              label: 'Órdenes pendientes',
              value: '$pendientes',
              hint: 'de $total totales',
              valueColor: pendientes > 0 ? AppColors.warning : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _kpiCard(
              icon: Icons.business_rounded,
              iconBg: AppColors.secondaryContainer,
              iconColor: AppColors.onSecondaryContainer,
              label: 'Proveedores activos',
              value: '${prov.totalProveedores}',
              hint: 'en catálogo',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _kpiCard(
              icon: Icons.receipt_long_rounded,
              iconBg: AppColors.surfaceContainerHighest,
              iconColor: AppColors.onSurfaceVariant,
              label: 'Total órdenes',
              value: '$total',
              hint: 'en el período',
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required String value,
    required String hint,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        border: Border.all(color: AppColors.outlineVariant),
        borderRadius: AppRadius.xl,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration:
                BoxDecoration(color: iconBg, borderRadius: AppRadius.lg),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTextStyles.labelSm),
                Text(
                  value,
                  style: AppTextStyles.numericData.copyWith(
                    fontSize: 18,
                    color: valueColor ?? AppColors.onSurface,
                  ),
                ),
                Text(hint,
                    style: AppTextStyles.bodySm.copyWith(fontSize: 10)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────── TAB: PROVEEDORES ─────────────────

  Widget _buildProveedoresTab(ProveedoresProvider prov) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: LayoutBuilder(builder: (_, c) {
        final mostrarPanel = c.maxWidth >= 760;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _buildProveedoresTable(prov)),
            if (mostrarPanel) ...[
              const SizedBox(width: 16),
              SizedBox(width: 280, child: _buildProveedorPanel(prov)),
            ],
          ],
        );
      }),
    );
  }

  Widget _buildProveedoresTable(ProveedoresProvider prov) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        border: Border.all(color: AppColors.outlineVariant),
        borderRadius: AppRadius.xl,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadius.xl,
        child: Column(
          children: [
            // Toolbar
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              color: AppColors.surfaceContainerLow,
              child: Row(
                children: [
                  Text(
                    'Proveedores',
                    style: AppTextStyles.headlineSm.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: 210,
                    child: TextField(
                      controller: _searchProvCtrl,
                      onChanged: _onSearchProv,
                      style: AppTextStyles.bodyMd.copyWith(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Buscar…',
                        hintStyle: AppTextStyles.bodyMd.copyWith(
                          color: AppColors.outline,
                          fontSize: 13,
                        ),
                        prefixIcon: const Icon(Icons.search_rounded,
                            size: 16, color: AppColors.outline),
                        suffixIcon: _searchProvCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded,
                                    size: 14, color: AppColors.outline),
                                onPressed: _clearSearchProv,
                              )
                            : null,
                        filled: true,
                        fillColor: AppColors.surfaceContainerLowest,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 8),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.lg,
                          borderSide:
                              const BorderSide(color: AppColors.outlineVariant),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: AppRadius.lg,
                          borderSide:
                              const BorderSide(color: AppColors.outlineVariant),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: AppRadius.lg,
                          borderSide:
                              const BorderSide(color: AppColors.secondary),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _nuevoProveedor,
                    icon: const Icon(Icons.add_rounded, size: 15),
                    label: const Text('Nuevo'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secondary,
                      foregroundColor: AppColors.onSecondary,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.lg),
                      textStyle: AppTextStyles.labelMd
                          .copyWith(letterSpacing: 0.2),
                    ),
                  ),
                ],
              ),
            ),
            // Column headers
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: AppColors.surfaceContainerLow,
              child: Row(
                children: [
                  const SizedBox(width: 42),
                  Expanded(
                      flex: 3,
                      child: Text('PROVEEDOR', style: _colHdrStyle)),
                  Expanded(
                      flex: 2,
                      child: Text('CIUDAD / NIT', style: _colHdrStyle)),
                  Expanded(
                      flex: 2,
                      child: Text('TELÉFONO', style: _colHdrStyle)),
                  SizedBox(
                      width: 72, child: Text('ESTADO', style: _colHdrStyle)),
                  const SizedBox(width: 20),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.outlineVariant),
            // Rows
            Expanded(
              child: prov.cargandoProveedores
                  ? const Center(child: CircularProgressIndicator())
                  : prov.proveedores.isEmpty
                      ? _emptyState(
                          'No hay proveedores',
                          Icons.business_outlined,
                          _nuevoProveedor,
                          'Agregar proveedor',
                        )
                      : ListView.separated(
                          itemCount: prov.proveedores.length,
                          separatorBuilder: (_, __) => const Divider(
                              height: 1,
                              color: AppColors.outlineVariant),
                          itemBuilder: (_, i) =>
                              _buildProvRow(prov.proveedores[i]),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProvRow(Map<String, dynamic> p) {
    final sel = _provSel?['id'] == p['id'];
    final activo = p['activo'] as bool? ?? true;
    final nombre = p['nombre'] as String? ?? '';

    return InkWell(
      onTap: () => setState(() => _provSel = p),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        color: sel
            ? AppColors.secondaryContainer.withOpacity(0.35)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            // Avatar
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: sel
                    ? AppColors.secondaryContainer
                    : AppColors.surfaceContainerHighest,
                borderRadius: AppRadius.md,
              ),
              child: Center(
                child: Text(
                  nombre.isNotEmpty ? nombre[0].toUpperCase() : '?',
                  style: AppTextStyles.labelMd.copyWith(
                    color: sel
                        ? AppColors.onSecondaryContainer
                        : AppColors.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Nombre
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nombre,
                    style: AppTextStyles.bodyMd.copyWith(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  if ((p['empresa_nombre'] ?? '').toString().isNotEmpty)
                    Text(
                      p['empresa_nombre'].toString(),
                      style:
                          AppTextStyles.bodySm.copyWith(fontSize: 11),
                    ),
                ],
              ),
            ),
            // Ciudad / NIT
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _valOrDash(p['ciudad']),
                    style: AppTextStyles.bodyMd.copyWith(
                        fontSize: 12,
                        color: AppColors.onSurfaceVariant),
                  ),
                  Text(
                    _valOrDash(p['nit']),
                    style:
                        AppTextStyles.bodySm.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
            // Teléfono
            Expanded(
              flex: 2,
              child: Text(
                _valOrDash(p['telefono']),
                style: AppTextStyles.bodyMd
                    .copyWith(fontSize: 12, color: AppColors.onSurfaceVariant),
              ),
            ),
            // Estado chip
            SizedBox(
              width: 72,
              child: _activoChip(activo),
            ),
            // Arrow
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: sel ? AppColors.secondary : AppColors.outlineVariant,
            ),
          ],
        ),
      ),
    );
  }

  // ── Panel proveedor ───────────────────────────────────────

  Widget _buildProveedorPanel(ProveedoresProvider prov) {
    if (_provSel == null) {
      return _emptyPanel(
        icon: Icons.business_outlined,
        message:
            'Selecciona un proveedor\npara ver su información',
      );
    }

    final p = _provSel!;
    final nombre = p['nombre'] as String? ?? '';
    final activo = p['activo'] as bool? ?? true;
    final comprasProv = prov.compras
        .where((c) => c['proveedor_nombre'] == nombre)
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        border: Border.all(color: AppColors.outlineVariant),
        borderRadius: AppRadius.xl,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadius.xl,
        child: Column(
          children: [
            // Panel header
            Container(
              padding: const EdgeInsets.all(16),
              color: AppColors.surfaceContainerLow,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nombre,
                          style: AppTextStyles.headlineSm.copyWith(
                              fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        if ((p['empresa_nombre'] ?? '')
                            .toString()
                            .isNotEmpty)
                          Text(
                            p['empresa_nombre'].toString(),
                            style: AppTextStyles.bodySm
                                .copyWith(fontSize: 11),
                          ),
                      ],
                    ),
                  ),
                  _activoChip(activo),
                ],
              ),
            ),
            // Panel body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionLabel('Información'),
                    _infoRow('Teléfono', _valOrDash(p['telefono'])),
                    _infoRow('Email', _valOrDash(p['email'])),
                    _infoRow('Ciudad', _valOrDash(p['ciudad'])),
                    _infoRow('NIT', _valOrDash(p['nit'])),
                    const SizedBox(height: 12),
                    const Divider(color: AppColors.outlineVariant),
                    const SizedBox(height: 8),
                    _sectionLabel(
                        'Órdenes recientes (${comprasProv.length})'),
                    if (comprasProv.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'Sin órdenes registradas',
                          style: AppTextStyles.bodySm,
                        ),
                      )
                    else
                      ...comprasProv
                          .take(4)
                          .map((c) => _miniOrdRow(c)),
                  ],
                ),
              ),
            ),
            // Footer buttons
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                border: Border(
                    top: BorderSide(color: AppColors.outlineVariant)),
                color: AppColors.surfaceContainerLow,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _editarProveedor(_provSel!),
                      icon: const Icon(Icons.edit_rounded, size: 14),
                      label: const Text('Editar'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.onSurfaceVariant,
                        side: const BorderSide(
                            color: AppColors.outlineVariant),
                        padding:
                            const EdgeInsets.symmetric(vertical: 9),
                        shape: RoundedRectangleBorder(
                            borderRadius: AppRadius.lg),
                        textStyle: AppTextStyles.labelMd
                            .copyWith(letterSpacing: 0.2),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _nuevaOrden,
                      icon: const Icon(Icons.add_rounded, size: 14),
                      label: const Text('Nueva OC'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.secondary,
                        foregroundColor: AppColors.onSecondary,
                        elevation: 0,
                        padding:
                            const EdgeInsets.symmetric(vertical: 9),
                        shape: RoundedRectangleBorder(
                            borderRadius: AppRadius.lg),
                        textStyle: AppTextStyles.labelMd
                            .copyWith(letterSpacing: 0.2),
                      ),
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

  Widget _miniOrdRow(Map<String, dynamic> c) {
    final estado = c['estado'] as String? ?? '';
    final total = double.tryParse(c['total'].toString()) ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.md,
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c['numero_orden'] ?? '—',
                  style: AppTextStyles.labelMd.copyWith(
                      color: AppColors.secondary,
                      letterSpacing: 0.3,
                      fontSize: 11),
                ),
                Text(
                  '\$${ComprasTheme.fmt(total)}',
                  style: AppTextStyles.bodyMd.copyWith(
                      fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ],
            ),
          ),
          _estadoBadge(estado),
        ],
      ),
    );
  }

  // ──────────────────────── TAB: ÓRDENES ────────────────────

  Widget _buildOrdenesTab(ProveedoresProvider prov) => OrdenesPc(
        ordenes: prov.compras,
        cargando: prov.cargandoCompras,
        hoy: DateTime.now(),
        seleccionId: _ordSel?['id'],
        onSeleccionar: _selOrden,
        onNueva: _nuevaOrden,
        onRecibir: _recibirOrden,
        onVerFactura: _verFactura,
        onSubirFactura: _subirFactura,
        onPdfOrden: (o) => ComprasPDFService.instance.abrirOrdenCompra(o).ignore(),
        onCancelar: _cancelarOrden,
        onIrCuentas: () => _switchTab(2),
      );

  Widget _buildCuentasPagarTab() => CuentasPagarPc(
        compras: _cuentasPagar,
        porRecibir: _porRecibirCredito,
        cargando: _cargandoCuentas,
        hoy: DateTime.now(),
        pagando: _marcandoPagada,
        onPagar: _marcarPagada,
        onActualizar: _cargarCuentasPagar,
      );

  // ── Panel orden ───────────────────────────────────────────

  // ── Shared widgets ────────────────────────────────────────

  Widget _activoChip(bool activo) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: activo
              ? AppColors.secondaryContainer
              : AppColors.surfaceContainerHighest,
          borderRadius: AppRadius.full,
        ),
        child: Text(
          activo ? 'Activo' : 'Inactivo',
          style: AppTextStyles.labelSm.copyWith(
            color: activo
                ? AppColors.onSecondaryContainer
                : AppColors.onSurfaceVariant,
            fontSize: 10,
          ),
        ),
      );

  Widget _estadoBadge(String estado) {
    late Color bg, fg;
    switch (estado) {
      case 'pendiente':
        bg = const Color(0xFFDAE2FD);
        fg = const Color(0xFF3B4BA0);
        break;
      case 'parcial':
        bg = const Color(0xFFE0F2FE);
        fg = const Color(0xFF075985);
        break;
      case 'recibida':
        bg = AppColors.secondaryContainer;
        fg = AppColors.onSecondaryContainer;
        break;
      case 'cancelada':
        bg = AppColors.errorContainer;
        fg = AppColors.onErrorContainer;
        break;
      default:
        bg = AppColors.surfaceContainerHighest;
        fg = AppColors.onSurfaceVariant;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.full),
      child: Text(
        ComprasTheme.labelEstado(estado),
        style: AppTextStyles.labelSm
            .copyWith(color: fg, fontSize: 10, letterSpacing: 0.4),
      ),
    );
  }

  Widget _emptyPanel({required IconData icon, required String message}) =>
      Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          border: Border.all(color: AppColors.outlineVariant),
          borderRadius: AppRadius.xl,
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 36, color: AppColors.outlineVariant),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodySm.copyWith(fontSize: 12),
              ),
            ],
          ),
        ),
      );

  Widget _emptyState(
    String msg,
    IconData icon,
    VoidCallback onAction,
    String btnLabel,
  ) =>
      Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 40, color: AppColors.outlineVariant),
            const SizedBox(height: 10),
            Text(msg, style: AppTextStyles.bodySm),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add_rounded, size: 14),
              label: Text(btnLabel),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.secondary,
                foregroundColor: AppColors.onSecondary,
                elevation: 0,
                shape:
                    RoundedRectangleBorder(borderRadius: AppRadius.lg),
                textStyle:
                    AppTextStyles.labelMd.copyWith(letterSpacing: 0.2),
              ),
            ),
          ],
        ),
      );

  Widget _sectionLabel(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          label.toUpperCase(),
          style: AppTextStyles.labelSm.copyWith(
              letterSpacing: 0.8, fontSize: 10, color: AppColors.outline),
        ),
      );

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.bodyMd.copyWith(
                    fontSize: 12,
                    color: AppColors.onSurfaceVariant),
              ),
            ),
            Text(
              value,
              style: AppTextStyles.bodyMd.copyWith(
                  fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );

  TextStyle get _colHdrStyle => AppTextStyles.labelSm.copyWith(
        letterSpacing: 0.8,
        fontSize: 10,
        color: AppColors.outline,
      );

  String _valOrDash(dynamic v) {
    if (v == null) return '—';
    final s = v.toString().trim();
    return s.isEmpty ? '—' : s;
  }

  // ── Cuentas por Pagar Tab ─────────────────────────────────

}
