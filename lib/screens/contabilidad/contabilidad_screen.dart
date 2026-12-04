import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';

import '../../providers/contabilidad_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/empleado_service.dart';
import '../../widgets/encabezado_movil.dart';

import 'tabs/tab_resumen.dart';
import 'movil/clientes_conta_movil.dart';
import 'movil/comun_movil.dart' show MantenerVivo;
import 'movil/finanzas_movil.dart';
import 'movil/productos_conta_movil.dart';
import 'movil/tiendas_movil.dart';
import 'tabs/tab_top_productos.dart';
import 'tabs/tab_comparativo.dart';
import 'tabs/tab_ventas_y_vendedores.dart';
import 'tabs/tab_finanzas.dart';
import 'tabs/tab_clientes_y_cartera.dart';
import 'cuentas/tab_cuentas.dart';

class ContabilidadScreen extends StatefulWidget {
  const ContabilidadScreen({super.key});
  @override
  State<ContabilidadScreen> createState() => _ContabilidadScreenState();
}

class _ContabilidadScreenState extends State<ContabilidadScreen>
    with SingleTickerProviderStateMixin {

  late TabController _tabCtrl;
  final _fmt = NumberFormat('#,##0', 'es_CO');

  List<Map<String, dynamic>> _tiendas        = [];
  int?                        _tiendaAdmin;
  bool                        _cargandoTiendas = false;


  // ── LIFECYCLE ──────────────────────────────────────

  @override
  void initState() {
    super.initState();
    final auth  = context.read<AuthProvider>();
    final esCaj = auth.rol == 'cajero';

    _tabCtrl = TabController(length: _buildTabs(esCaj, auth).length, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final cont = context.read<ContabilidadProvider>();
      final tid  = auth.tiendaId == 0 ? null : auth.tiendaId;

      if (auth.esSuperadmin || auth.esAdmin || auth.esSupervisor) {
        setState(() => _cargandoTiendas = true);
        try {
          final tiendas = await EmpleadoService().getTiendas();
          if (mounted) setState(() { _tiendas = tiendas; _cargandoTiendas = false; });
        } catch (e) {
          debugPrint('❌ Error cargando tiendas: $e');
          if (mounted) setState(() => _cargandoTiendas = false);
        }
      }

      final tiendaEfectiva = (auth.esSuperadmin || auth.esAdmin || auth.esSupervisor) ? _tiendaAdmin : tid;
      _cargarTodo(cont, auth, tiendaEfectiva);
    });
  }

  @override
  void dispose() {
    EncabezadoMovil.quitar(this);
    _tabCtrl.dispose();
    super.dispose();
  }

  // ── Celular: la tienda va en la barra de la app ─────

  bool get _puedeCambiarTienda {
    final a = context.read<AuthProvider>();
    return a.esSuperadmin || a.esAdmin || a.esSupervisor;
  }

  /// Pone en la barra de arriba la tienda que se está viendo (o la quita en
  /// el computador). Se llama después de cada build.
  void _sincronizarEncabezado(bool movil, AuthProvider auth) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!movil) return EncabezadoMovil.quitar(this);
      EncabezadoMovil.poner(SelectorEncabezado(
        etiqueta: _labelTienda(auth),
        duenio: this,
        onTap: _puedeCambiarTienda && _tiendas.isNotEmpty ? _elegirTiendaMovil : null,
      ));
    });
  }

  Future<void> _elegirTiendaMovil() async {
    final elegida = await elegirTiendaMovil(context,
        tiendas: _tiendas, actual: _tiendaAdmin);
    if (elegida == null || !mounted) return;
    final id = elegida.id;
    if (id == _tiendaAdmin) return;
    setState(() => _tiendaAdmin = id);
    _recargarTodo();
  }

  // ── HELPERS ────────────────────────────────────────

  int? get _tiendaId {
    final auth = context.read<AuthProvider>();
    if (auth.esSuperadmin || auth.esAdmin || auth.esSupervisor) return _tiendaAdmin;
    return auth.tiendaId == 0 ? null : auth.tiendaId;
  }

  // El resumen del día lo carga el Dashboard y el P&L la pestaña Finanzas,
  // cada uno con la fecha o el período que está mostrando. Antes también se
  // pedían aquí: salían pedidos repetidos y, al cambiar de tienda, Finanzas
  // volvía a "este mes" aunque mostrara otro período.
  void _cargarTodo(
      ContabilidadProvider cont, AuthProvider auth, int? tiendaId) {
    // Los "más vendidos" de siempre solo los usa la pestaña Productos vieja
    // (computador y cajero). En el celular del admin, Productos pide lo suyo.
    final movilAdmin = MediaQuery.sizeOf(context).width < 600 && _puedeCambiarTienda;
    if (!movilAdmin) cont.cargarTopProductos(tiendaId: tiendaId);
  }

  void _recargarTodo() {
    final cont = context.read<ContabilidadProvider>();
    final auth = context.read<AuthProvider>();
    _cargarTodo(cont, auth, _tiendaId);
  }

  String _labelTienda(AuthProvider auth) {
    if (auth.esSuperadmin || auth.esAdmin || auth.esSupervisor) {
      if (_tiendaAdmin == null) return 'Todas las tiendas';
      final t = _tiendas.firstWhere(
        (t) => t['id'] == _tiendaAdmin,
        orElse: () => <String, dynamic>{},
      );
      return t['nombre']?.toString() ?? 'Tienda';
    }
    return auth.tiendaNombre.isNotEmpty ? auth.tiendaNombre : 'Mi tienda';
  }

  // ── BUILD ──────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cont  = context.watch<ContabilidadProvider>();
    final auth  = context.watch<AuthProvider>();
    final esCaj = auth.rol == 'cajero';
    final movil = MediaQuery.sizeOf(context).width < 600;
    _sincronizarEncabezado(movil, auth);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [

        // ── Header + Tabs integrados (fondo blanco) ─────────
        Container(
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              // Fila del título (en el celular ya está en la barra de la app)
              if (!movil) Padding(
                padding: movil
                    ? const EdgeInsets.fromLTRB(14, 12, 14, 8)
                    : const EdgeInsets.fromLTRB(24, 20, 24, 12),
                child: Row(children: [

                  // Ícono
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.mintLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.account_balance_rounded,
                        color: AppColors.secondary, size: 20),
                  ),
                  const SizedBox(width: 12),

                  // Título + tienda activa
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Contabilidad',
                            style: GoogleFonts.inter(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppColors.onSurface)),
                        Row(children: [
                          const Icon(Icons.store_rounded,
                              size: 11, color: AppColors.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            _labelTienda(auth),
                            style: GoogleFonts.inter(
                                fontSize: 11,
                                color: AppColors.onSurfaceVariant),
                          ),
                        ]),
                      ],
                    ),
                  ),

                  // Selector de tienda (superadmin / admin / supervisor)
                  if (auth.esSuperadmin || auth.esAdmin || auth.esSupervisor)
                    SizedBox(
                      width: 160,
                      child: _cargandoTiendas
                          ? _storeSelectorSkeleton()
                          : _tiendas.isNotEmpty
                              ? _storeSelector()
                              : const SizedBox.shrink(),
                    ),

                ]),
              ),

              // Banners (success/error)
              if (cont.successMsg.isNotEmpty)
                Padding(
                  padding: EdgeInsets.fromLTRB(movil ? 12 : 24, movil ? 8 : 0, movil ? 12 : 24, 0),
                  child: _banner(cont.successMsg,
                      isError: false, onClose: cont.limpiarMensajes),
                ),
              if (cont.errorMsg.isNotEmpty)
                Padding(
                  padding: EdgeInsets.fromLTRB(movil ? 12 : 24, movil ? 8 : 0, movil ? 12 : 24, 0),
                  child: _banner(cont.errorMsg,
                      isError: true, onClose: cont.limpiarMensajes),
                ),

              // ── TabBar estilo underline ─────────────────
              TabBar(
                controller: _tabCtrl,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelStyle: GoogleFonts.inter(
                    fontWeight: FontWeight.w600, fontSize: 13),
                unselectedLabelStyle: GoogleFonts.inter(fontSize: 13),
                labelColor: AppColors.secondary,
                unselectedLabelColor: AppColors.onSurfaceVariant,
                indicator: const UnderlineTabIndicator(
                  borderSide: BorderSide(width: 2.5, color: AppColors.secondary),
                  insets: EdgeInsets.symmetric(horizontal: 8),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: AppColors.outlineVariant,
                padding: EdgeInsets.symmetric(horizontal: movil ? 4 : 16),
                tabs: _buildTabs(esCaj, auth),
              ),

            ],
          ),
        ),

        // ── Área de contenido ──────────────────────────────
        Expanded(
          child: Container(
            color: AppColors.surfaceContainerLow,
            // En el celular el Dashboard va de borde a borde (tiene su propio
            // encabezado) y las demás pestañas con un margen más angosto.
            child: Padding(
              padding: movil ? EdgeInsets.zero : const EdgeInsets.all(24),
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  // En el celular las pestañas del admin tienen su propio diseño de
                  // borde a borde; las del cajero (Dashboard y Productos de siempre)
                  // van con margen.
                  for (final (i, v) in _buildViews(esCaj, cont, auth, movil: movil).indexed)
                    // En el celular las pestañas quedan vivas al pasar a otra: no
                    // vuelven a cargar ni pierden el período escogido.
                    movil
                        ? MantenerVivo(child: esCaj && i != 1 ? Padding(padding: const EdgeInsets.all(12), child: v) : v)
                        : v,
                ],
              ),
            ),
          ),
        ),

      ],
    );
  }

  // ── STORE SELECTOR ─────────────────────────────────

  Widget _storeSelectorSkeleton() {
    return Container(
      width: 160,
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        const SizedBox(
          width: 14, height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.secondary,
          ),
        ),
        const SizedBox(width: 8),
        Text('Cargando tiendas…',
            style: GoogleFonts.inter(
                fontSize: 11, color: AppColors.onSurfaceVariant)),
      ]),
    );
  }

  Widget _storeSelector() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Row(children: [
        const Icon(Icons.store_rounded, size: 14, color: AppColors.onSurfaceVariant),
        const SizedBox(width: 5),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int?>(
              value: _tiendaAdmin,
              isDense: true,
              isExpanded: true,
              dropdownColor: Colors.white,
              icon: const Icon(Icons.keyboard_arrow_down_rounded,
                  size: 16, color: AppColors.onSurfaceVariant),
              style: GoogleFonts.inter(fontSize: 12, color: AppColors.onSurface),
              items: [
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Todas las tiendas',
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.secondary)),
                ),
                ..._tiendas.map((t) => DropdownMenuItem<int?>(
                      value: t['id'] as int?,
                      child: Text(t['nombre'] ?? '',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                              fontSize: 12, color: AppColors.onSurface)),
                    )),
              ],
              onChanged: (val) {
                setState(() => _tiendaAdmin = val);
                _recargarTodo();
              },
            ),
          ),
        ),
      ]),
    );
  }

  // ── TABS — etiquetas ───────────────────────────────
  // cajero : [0]Dashboard  [1]Ventas  [2]Productos
  // supervisor: [0]Dashboard  [1]Ventas  [2]Finanzas  [3]Clientes  [4]Productos  [5]Tiendas
  // admin      : igual, con [3]Cuentas después de Finanzas (solo admin y superadmin)

  /// Cuentas (entradas, salidas y cuánto debería haber) solo para el admin y
  /// el superadmin.
  static bool _veCuentas(AuthProvider a) => a.esAdmin || a.esSuperadmin;

  List<Tab> _buildTabs(bool esCaj, AuthProvider auth) {
    const dashboard = Tab(text: 'Dashboard');
    const ventas    = Tab(text: 'Ventas');
    const finanzas  = Tab(text: 'Finanzas');
    const clientes  = Tab(text: 'Clientes');
    const productos = Tab(text: 'Productos');
    const tiendas   = Tab(text: 'Tiendas');
    const cuentas   = Tab(text: 'Cuentas');
    return esCaj
        ? [dashboard, ventas, productos]
        : [dashboard, ventas, finanzas, if (_veCuentas(auth)) cuentas, clientes, productos, tiendas];
  }

  // ── TABS — contenido ───────────────────────────────
  // cajero : Dashboard | Ventas | Productos
  // admin  : Dashboard | Ventas | Finanzas | Clientes | Productos | Tiendas

  List<Widget> _buildViews(
      bool esCaj, ContabilidadProvider cont, AuthProvider auth, {bool movil = false}) {

    final tabDashboard = TabResumen(
      cont: cont, fmt: _fmt, tiendaId: _tiendaId, esCajero: esCaj,
    );
    final tabVentas = TabVentasYVendedores(tiendaId: _tiendaId, auth: auth);
    final tabProductos = TabTopProductos(cont: cont, fmt: _fmt);

    if (esCaj) return [tabDashboard, tabVentas, tabProductos];

    final tabCuentas = TabCuentas(
      tiendaId: _tiendaId,
      empresaId: auth.esSuperadmin && auth.empresaId.isNotEmpty ? auth.empresaId : null,
    );

    if (movil) {
      return [
        tabDashboard,
        tabVentas,
        FinanzasMovil(tiendaId: _tiendaId),
        if (_veCuentas(auth)) tabCuentas,
        ClientesContaMovil(tiendaId: _tiendaId, tiendaNombre: _labelTienda(auth)),
        ProductosContaMovil(tiendaId: _tiendaId),
        const TiendasMovil(),
      ];
    }

    return [
      tabDashboard,
      tabVentas,
      TabFinanzas(cont: cont, fmt: _fmt, tiendaId: _tiendaId),
      if (_veCuentas(auth)) tabCuentas,
      TabClientesYCartera(fmt: _fmt, tiendaId: _tiendaId),
      tabProductos,
      TabComparativo(fmt: _fmt),
    ];
  }

  // ── BANNER éxito / error ───────────────────────────

  Widget _banner(String msg,
      {required bool isError, required VoidCallback onClose}) {
    final color = isError ? AppColors.error : AppColors.secondary;
    final bg    = isError ? AppColors.errorContainer : AppColors.mintLight;
    final icon      = isError ? Icons.error_outline : Icons.check_circle_outline;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(msg,
              style: GoogleFonts.inter(color: color, fontSize: 13)),
        ),
        IconButton(
          icon: Icon(Icons.close_rounded,
              size: 16, color: color.withValues(alpha: 0.7)),
          onPressed: onClose,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
      ]),
    );
  }
}
