// lib/screens/compras/movil/compras_movil_screen.dart
//
// Compras en el celular: carga los datos y une la vista (ComprasMovil) con
// el detalle de la orden, recibir, pagar y la nueva orden por pasos.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../../models/cuenta_bancaria.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/proveedores_provider.dart';
import '../../../services/compra_service.dart';
import '../../../services/compras_pdf_service.dart';
import '../../../services/cuenta_bancaria_service.dart';
import '../../../services/gastos_service.dart';
import '../../clientes/widgets/cliente_contacto.dart'
    show abrirWhatsAppNumero, llamarNumero, pesosCO, telefonoBonito;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf, compactoPesos;
import '../widgets/pdf_preview_dialog.dart';
import 'compras_movil.dart';
import 'compras_reglas.dart';
import 'nueva_orden_movil.dart';
import 'orden_movil.dart';
import 'proveedor_form_movil.dart';
import 'recibir_movil.dart';
import '../../../widgets/common/revisar_nuevos.dart';

class ComprasMovilScreen extends StatefulWidget {
  const ComprasMovilScreen({super.key});

  @override
  State<ComprasMovilScreen> createState() => _ComprasMovilScreenState();
}

class _ComprasMovilScreenState extends State<ComprasMovilScreen> {
  final _buscador = TextEditingController();
  final _compraService = CompraService();
  PestanaCompras _pestana = PestanaCompras.ordenes;
  FiltroOrdenes _filtro = FiltroOrdenes.todas;
  String _filtroProv = 'activos';
  Map<String, dynamic>? _porPagar;
  bool _cargandoPagar = false;
  String? _error;

  ProveedoresProvider get _prov => context.read<ProveedoresProvider>();
  AuthProvider get _auth => context.read<AuthProvider>();
  int? get _tiendaUsuario => _auth.tiendaId == 0 ? null : _auth.tiendaId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargar());
  }

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final empId = int.tryParse(_auth.empresaId) ?? 0;
    await Future.wait([
      _prov.cargarCompras(tiendaId: _tiendaUsuario),
      _prov.cargarProveedores(estado: _filtroProv == 'inactivos' ? 'inactivos' : null),
      _cargarPorPagar(),
      if (empId > 0) _prov.cargarConfigMayoreo(empId),
    ]);
  }

  Future<void> _cargarPorPagar() async {
    setState(() => _cargandoPagar = true);
    try {
      final d = await _compraService.cuentasPorPagar();
      if (mounted) setState(() => _porPagar = d);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo cargar Por pagar.');
    }
    if (mounted) setState(() => _cargandoPagar = false);
  }

  void _msg(String t, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t), behavior: SnackBarBehavior.floating,
      backgroundColor: error ? CM.rojo : const Color(0xFF047857),
    ));
  }

  Future<(List<CuentaBancaria>, bool)> _pagoDe(int? tiendaId) async {
    final t = tiendaId ?? _tiendaUsuario;
    if (t == null) return (const <CuentaBancaria>[], false);
    final r = await Future.wait([
      CuentaBancariaService().listar(t),
      GastosService().cajaAbierta(t),
    ]);
    return ((r[0] as List<CuentaBancaria>).where((c) => c.activo).toList(), r[1] as bool);
  }

  int? _tiendaDe(Map<String, dynamic> c) {
    if (c['tienda'] is int) return c['tienda'] as int;
    if (c['tienda_id'] is int) return c['tienda_id'] as int;
    for (final d in (c['detalles'] as List? ?? const [])) {
      for (final r in ((d as Map)['distribuciones'] as List? ?? const [])) {
        if ((r as Map)['tienda'] is int) return r['tienda'] as int;
      }
    }
    return null;
  }

  // ── Orden ─────────────────────────────────────────────────

  Future<void> _verOrden(Map<String, dynamic> resumen) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => _OrdenPagina(
          id: resumen['id'] as int,
          inicial: resumen,
          telefono: _telefonoProveedor(resumen['proveedor']),
          onRecibir: _recibir,
          onPagar: _pagar,
          onCancelar: _cancelar,
          onVerFactura: _verFactura,
          onSubirFactura: _subirFacturaSuelta,
        )),
      );

  String? _telefonoProveedor(Object? id) =>
      _prov.proveedores.where((p) => p['id'] == id).firstOrNull?['telefono'] as String?;

  /// true si se recibió (aunque sea en parte).
  Future<bool> _recibir(Map<String, dynamic> orden) async {
    final id = orden['id'] as int;
    final (cuentas, caja) = await _pagoDe(_tiendaDe(orden));
    if (!mounted) return false;
    final data = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
      builder: (ctx) => RecibirMovil(
        orden: orden,
        manejaMayoreo: _prov.manejaM,
        cuentas: cuentas,
        cajaAbierta: caja,
        hoy: DateTime.now(),
        onSubirFactura: () async {
          final archivo = await _elegirPdf();
          if (archivo == null) return (null, null);
          return _compraService.subirFactura(id, archivo);
        },
        onCompararFactura: () => _compraService.compararFactura(id),
        onVerFactura: () => _verFactura(orden),
        onConfirmar: (cuerpo) async {
          final (r, e) = await _compraService.recibirLineas(id, cuerpo);
          if (r == null) return e;
          ComprasPDFService.instance.abrirRecepcion(compra: orden, resultado: r).ignore();
          if (ctx.mounted) Navigator.pop(ctx, r);
          return null;
        },
      ),
    ));
    if (data != null) {
      _msg(data['estado'] == 'parcial'
          ? '${data['detail'] ?? 'Llegó una parte'} Lo que llegó ya está en el inventario.'
          : 'Mercancía recibida: ya está en el inventario.');
      unawaited(_cargar());
    }
    return data != null;
  }

  Future<File?> _elegirPdf() async {
    final r = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final path = r?.files.single.path;
    return path == null ? null : File(path);
  }

  Future<void> _verFactura(Map<String, dynamic> orden) async {
    final bytes = await _compraService.bytesFactura(orden['id'] as int);
    if (bytes == null) return _msg('No se pudo abrir la factura.', error: true);
    final f = orden['factura'];
    final nombre = f is Map && '${f['nombre'] ?? ''}'.isNotEmpty
        ? '${f['nombre']}' : 'factura_${orden['numero_orden']}.pdf';
    await Printing.sharePdf(bytes: Uint8List.fromList(bytes), filename: nombre);
  }

  /// Subir la factura a una orden sin recibir (o ya recibida). true si subió.
  Future<bool> _subirFacturaSuelta(Map<String, dynamic> orden) async {
    final archivo = await _elegirPdf();
    if (archivo == null) return false;
    final (r, e) = await _compraService.subirFactura(orden['id'] as int, archivo);
    if (r == null) {
      _msg(e ?? 'No se pudo subir la factura.', error: true);
      return false;
    }
    _msg('Factura guardada con ${orden['numero_orden']}.');
    unawaited(_cargar());
    return true;
  }

  /// true si se pagó.
  Future<bool> _pagar(Map<String, dynamic> compra) async {
    final (cuentas, caja) = await _pagoDe(_tiendaDe(compra));
    if (!mounted) return false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => HojaPagoProveedor(
        compra: compra, cuentas: cuentas, cajaAbierta: caja, hoy: DateTime.now(),
        onPagar: (pago) async {
          final e = await _compraService.pagar(compra['id'] as int, pago);
          if (e == null && ctx.mounted) Navigator.pop(ctx, true);
          return e;
        },
      ),
    );
    if (ok == true) {
      _msg('Pago registrado; quedó en Gastos como Proveedor.');
      unawaited(_cargar());
    }
    return ok == true;
  }

  Future<bool> _cancelar(Map<String, dynamic> c) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Cancelar ${c['numero_orden']}?', style: cf(size: 16, w: FontWeight.w800)),
        content: Text('La orden queda cancelada y no se puede recibir.', style: cf(size: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Volver')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: CM.rojo), child: const Text('Cancelar orden')),
        ],
      ),
    );
    if (si != true) return false;
    final ok = await _prov.cancelarCompra(c['id'] as int);
    _msg(ok ? 'Orden cancelada' : (_prov.errorMsg ?? 'No se pudo cancelar'), error: !ok);
    if (ok) unawaited(_cargar());
    return ok;
  }

  // ── Nueva orden ───────────────────────────────────────────

  Future<void> _nuevaOrden({int? proveedor}) async {
    await Future.wait([
      _prov.cargarProveedoresSimple(),
      _prov.cargarTiendasSimple(conBodega: true),
      _prov.cargarCategoriasSimple(),
    ]);
    if (!mounted) return;
    final esAdmin = _auth.rol == 'admin' || _auth.rol == 'superadmin';
    final movil = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (ctx) => NuevaOrdenMovil(
        proveedores: _prov.proveedoresSimple,
        tiendas: _prov.tiendasSimple,
        categorias: [for (final c in _prov.categoriasSimple) '${c['nombre'] ?? ''}'],
        tiendaFija: esAdmin ? null : _tiendaUsuario,
        proveedorInicial: proveedor,
        hoy: DateTime.now(),
        buscar: (q) => _prov.buscarProductos(q: q),
        escanear: movil ? () => escanearConCamara(ctx) : null,
        factura: () => _leerFactura(ctx),
        revisar: (c, items) => revisarProductosNuevos(c, items),
        onCrear: (cuerpo) async {
          final compra = await _prov.crearCompra(cuerpo);
          if (compra == null) return _prov.errorMsg ?? 'No se pudo crear la orden.';
          ComprasPDFService.instance.abrirOrdenCompra(compra).ignore();
          if (ctx.mounted) Navigator.pop(ctx);
          _msg('Orden ${compra['numero_orden']} creada');
          unawaited(_cargar());
          return null;
        },
      ),
    ));
  }

  Future<List<Map<String, dynamic>>?> _leerFactura(BuildContext ctx) async {
    final r = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final path = r?.files.single.path;
    if (path == null) return null;
    final productos = await _compraService.parsearFactura(File(path));
    if (!ctx.mounted) return null;
    if (productos.isEmpty) {
      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
          content: Text('No se encontraron productos en el PDF. Agrégalos a mano.'),
          behavior: SnackBarBehavior.floating));
      return null;
    }
    return PdfPreviewDialog.mostrar(ctx, productos);
  }

  // ── Proveedores ───────────────────────────────────────────

  /// Hoja de celular para crear o editar. El superadmin elige la empresa;
  /// los demás crean en la suya (el servidor la pone).
  Future<void> _formProveedor([Map<String, dynamic>? p]) async {
    final prov = _prov;
    var empresas = const <Map<String, dynamic>>[];
    if (_auth.esSuperadmin) {
      if (prov.empresasSimple.isEmpty) await prov.cargarEmpresasSimple();
      empresas = prov.empresasSimple;
    }
    if (!mounted) return;
    final ok = await HojaProveedorForm.mostrar(
      context,
      proveedor: p,
      empresas: empresas,
      onGuardar: (datos) async {
        final listo = p == null
            ? await prov.crearProveedor(datos)
            : await prov.editarProveedor(p['id'] as int, datos);
        return listo ? null : (prov.errorMsg ?? 'No se pudo guardar el proveedor.');
      },
    );
    if (ok == true && mounted) {
      _msg(p == null ? 'Proveedor creado' : 'Proveedor actualizado');
      unawaited(_cargar());
    }
  }

  void _verProveedor(Map<String, dynamic> p) {
    final ordenes = context.read<ProveedoresProvider>().compras
        .where((c) => c['proveedor'] == p['id']).toList();
    final esAdmin = _auth.rol == 'admin' || _auth.rol == 'superadmin';
    final debe = ordenes.where(porPagar).toList();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => HojaProveedorCompras(
        proveedor: p,
        ordenes: ordenes,
        hoy: DateTime.now(),
        onEditar: () {
          Navigator.pop(ctx);
          _formProveedor(p);
        },
        onOrden: (o) {
          Navigator.pop(ctx);
          _verOrden(o);
        },
        onNuevaOrden: p['activo'] == false ? null : () {
          Navigator.pop(ctx);
          _nuevaOrden(proveedor: p['id'] as int);
        },
        // Una sola por pagar: se paga ahí; varias: a la pestaña Por pagar.
        onPagarDeuda: numDe(p['deuda']) <= 0 ? null : () {
          Navigator.pop(ctx);
          if (debe.length == 1) {
            _pagar(debe.first);
          } else {
            setState(() => _pestana = PestanaCompras.porPagar);
          }
        },
        onRecibir: (o) {
          Navigator.pop(ctx);
          _recibir(o);
        },
        onVerFactura: _verFactura,
        onSubirFactura: (o) {
          Navigator.pop(ctx);
          _subirFacturaSuelta(o);
        },
        onActivo: esAdmin ? () {
          Navigator.pop(ctx);
          _cambiarActivo(p);
        } : null,
      ),
    );
  }

  Future<void> _cambiarActivo(Map<String, dynamic> p) async {
    final activo = p['activo'] != false;
    if (activo) {
      final si = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('¿Desactivar ${p['nombre']}?', style: cf(size: 16, w: FontWeight.w800)),
          content: Text('No sale para nuevas órdenes. Sus órdenes y lo que se le debe siguen igual. '
              'Se puede activar otra vez desde Inactivos.', style: cf(size: 13)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Volver')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(backgroundColor: CM.rojo), child: const Text('Desactivar')),
          ],
        ),
      );
      if (si != true) return;
    }
    final ok = activo
        ? await _prov.eliminarProveedor(p['id'] as int)
        : await _prov.editarProveedor(p['id'] as int, {'activo': true});
    _msg(ok ? (activo ? 'Proveedor desactivado' : 'Proveedor activado')
        : (_prov.errorMsg ?? 'No se pudo cambiar el proveedor'), error: !ok);
    if (ok) unawaited(_cargar());
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<ProveedoresProvider>();
    return ComprasMovil(
      buscador: _buscador,
      datos: DatosComprasMovil(
        hoy: DateTime.now(),
        pestana: _pestana,
        ordenes: prov.compras,
        filtro: _filtro,
        busqueda: _buscador.text,
        proveedores: prov.proveedores,
        filtroProveedores: _filtroProv,
        porPagar: _porPagar,
        cargando: prov.cargandoCompras || prov.cargandoProveedores || _cargandoPagar,
        error: _error,
      ),
      acciones: AccionesComprasMovil(
        onPestana: (p) => setState(() {
          _pestana = p;
          _buscador.clear();
        }),
        onFiltro: (f) => setState(() => _filtro = f),
        onBuscar: (_) => setState(() {}),
        onOrden: _verOrden,
        onNuevaOrden: _nuevaOrden,
        onFiltroProveedores: (f) {
          final antes = _filtroProv;
          setState(() => _filtroProv = f);
          if ((antes == 'inactivos') != (f == 'inactivos')) {
            _prov.cargarProveedores(estado: f == 'inactivos' ? 'inactivos' : null);
          }
        },
        onProveedor: _verProveedor,
        onNuevoProveedor: () => _formProveedor(),
        onPagar: _pagar,
        onRefrescar: _cargar,
      ),
    );
  }
}

// ── Página del detalle (carga la orden completa) ───────────────

class _OrdenPagina extends StatefulWidget {
  final int id;
  final Map<String, dynamic> inicial;
  final String? telefono;
  final Future<bool> Function(Map<String, dynamic>) onRecibir;
  final Future<bool> Function(Map<String, dynamic>) onPagar;
  final Future<bool> Function(Map<String, dynamic>) onCancelar;
  final Future<void> Function(Map<String, dynamic>) onVerFactura;
  final Future<bool> Function(Map<String, dynamic>) onSubirFactura;
  const _OrdenPagina({required this.id, required this.inicial, required this.onRecibir,
      required this.onPagar, required this.onCancelar, required this.onVerFactura,
      required this.onSubirFactura, this.telefono});

  @override
  State<_OrdenPagina> createState() => _OrdenPaginaState();
}

class _OrdenPaginaState extends State<_OrdenPagina> {
  late Map<String, dynamic> _orden = widget.inicial;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    final d = await context.read<ProveedoresProvider>().obtenerCompra(widget.id);
    if (!mounted) return;
    setState(() {
      if (d != null) _orden = d;
      _cargando = false;
    });
  }

  @override
  Widget build(BuildContext context) => OrdenDetalleMovil(
        orden: _orden,
        telefonoProveedor: widget.telefono,
        cargando: _cargando,
        hoy: DateTime.now(),
        onRecibir: () async {
          if (await widget.onRecibir(_orden)) await _cargar();
        },
        onPagar: () async {
          if (await widget.onPagar(_orden)) await _cargar();
        },
        onPdf: () => ComprasPDFService.instance.abrirOrdenCompra(_orden),
        onVerFactura: () => widget.onVerFactura(_orden),
        onSubirFactura: () async {
          if (await widget.onSubirFactura(_orden)) await _cargar();
        },
        onCancelar: () async {
          if (await widget.onCancelar(_orden) && context.mounted) Navigator.pop(context);
        },
      );
}

// ── Hoja del proveedor (acciones, por recibir, órdenes y facturas) ──

class HojaProveedorCompras extends StatelessWidget {
  final Map<String, dynamic> proveedor;
  final List<Map<String, dynamic>> ordenes;
  final DateTime hoy;
  final VoidCallback onEditar;
  final ValueChanged<Map<String, dynamic>> onOrden;
  final VoidCallback? onNuevaOrden;
  final VoidCallback? onPagarDeuda;
  final ValueChanged<Map<String, dynamic>> onRecibir;
  final ValueChanged<Map<String, dynamic>> onVerFactura;
  final ValueChanged<Map<String, dynamic>> onSubirFactura;
  /// Desactivar (o activar si ya está inactivo). Solo admin.
  final VoidCallback? onActivo;
  const HojaProveedorCompras({super.key, required this.proveedor, required this.ordenes, required this.hoy,
      required this.onEditar, required this.onOrden, required this.onRecibir,
      required this.onVerFactura, required this.onSubirFactura,
      this.onNuevaOrden, this.onPagarDeuda, this.onActivo});

  @override
  Widget build(BuildContext context) {
    final p = proveedor;
    final nombre = '${p['nombre'] ?? ''}';
    final tel = '${p['telefono'] ?? ''}';
    final deuda = numDe(p['deuda']);
    final activo = p['activo'] != false;
    final ini = nombre.trim().split(RegExp(r'\s+')).take(2)
        .map((x) => x.isEmpty ? '' : x[0]).join().toUpperCase();
    final enCamino = ordenes.where(porRecibir).toList();
    final resto = ordenes.where((o) => !porRecibir(o)).toList();
    Widget dato(String k, String v, {Color? col, Color fondo = CM.fondo}) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(k, style: cf(size: 10.5, w: FontWeight.w700, color: col ?? CM.gris)),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                  child: Text(v, style: cf(size: 14.5, w: FontWeight.w800, color: col ?? CM.oscuro))),
            ]),
          ),
        );
    Widget titulo(String t) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(t, style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs, ls: .8)),
        );
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
      decoration: const BoxDecoration(color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)))),
          Row(children: [
            Container(
              width: 46, height: 46, alignment: Alignment.center,
              decoration: BoxDecoration(color: CM.borde, borderRadius: BorderRadius.circular(13)),
              child: Text(ini, style: cf(size: 16, w: FontWeight.w800, color: CM.verdeOs)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: cf(size: 17, w: FontWeight.w800, color: CM.oscuro))),
                if (!activo) ...[const SizedBox(width: 6), etiquetaCompra('Inactivo', CM.gris, const Color(0xFFF1F5F9))],
              ]),
              Text([
                if ('${p['nit'] ?? ''}'.isNotEmpty) 'NIT ${p['nit']}',
                if (tel.isNotEmpty) telefonoBonito(tel),
                if ('${p['ciudad'] ?? ''}'.isNotEmpty) '${p['ciudad']}',
              ].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12, color: CM.gris)),
            ])),
            if (onActivo != null)
              PopupMenuButton<String>(
                tooltip: 'Más opciones',
                icon: const Icon(Icons.more_vert_rounded, color: CM.gris),
                onSelected: (_) => onActivo!(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'activo', child: Text(activo ? 'Desactivar proveedor' : 'Activar proveedor',
                      style: TextStyle(color: activo ? CM.rojo : CM.verdeOs))),
                ],
              ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: tel.isEmpty ? null : () => llamarNumero(context, tel, nombre),
              icon: const Icon(Icons.phone_outlined, size: 16, color: CM.verdeOs),
              label: Text('Llamar', style: cf(size: 12.5, w: FontWeight.w800, color: CM.verdeOs)),
              style: _borde(),
            )),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(
              onPressed: tel.isEmpty ? null : () => abrirWhatsAppNumero(context, tel, nombre),
              icon: const Icon(Icons.chat_outlined, size: 16, color: Color(0xFF15803D)),
              label: Text('WhatsApp', style: cf(size: 12.5, w: FontWeight.w800, color: const Color(0xFF15803D))),
              style: _borde(),
            )),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(
              onPressed: onEditar,
              icon: const Icon(Icons.edit_outlined, size: 16, color: CM.verdeOs),
              label: Text('Editar', style: cf(size: 12.5, w: FontWeight.w800, color: CM.verdeOs)),
              style: _borde(),
            )),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            dato('Le debemos', deuda > 0 ? pesosCO(deuda) : 'Nada',
                col: deuda > 0 ? const Color(0xFF5B21B6) : null,
                fondo: deuda > 0 ? const Color(0xFFF5F3FF) : CM.fondo),
            const SizedBox(width: 8),
            dato('Comprado', compactoPesos(numDe(p['total_comprado']))),
            const SizedBox(width: 8),
            dato('Órdenes', '${p['n_ordenes'] ?? ordenes.length}'),
          ]),
          if (onNuevaOrden != null) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: onNuevaOrden,
              style: FilledButton.styleFrom(backgroundColor: CM.verde, minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              icon: const Icon(Icons.add_rounded, size: 19),
              label: Text('Nueva orden a $nombre', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: cf(size: 13.5, w: FontWeight.w800, color: Colors.white)),
            ),
          ],
          if (onPagarDeuda != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: onPagarDeuda,
              style: OutlinedButton.styleFrom(backgroundColor: const Color(0xFFF5F3FF),
                  minimumSize: const Size(0, 44),
                  side: const BorderSide(color: Color(0xFFDDD6FE), width: 1.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              child: Text('Pagar lo que le debemos · ${pesosCO(deuda)}',
                  style: cf(size: 13.5, w: FontWeight.w800, color: const Color(0xFF5B21B6))),
            ),
          ],
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              if (enCamino.isNotEmpty) ...[
                titulo('POR RECIBIR'),
                for (final o in enCamino) _porRecibir(o),
              ],
              titulo('ÓRDENES Y FACTURAS'),
              if (resto.isEmpty)
                Padding(padding: const EdgeInsets.all(12),
                    child: Text(enCamino.isEmpty ? 'Sin órdenes en esta tienda.' : 'Aún no hay órdenes recibidas.',
                        textAlign: TextAlign.center, style: cf(size: 13, color: CM.gris)))
              else
                for (var i = 0; i < resto.length; i++) _filaOrden(resto[i], linea: i < resto.length - 1),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _porRecibir(Map<String, dynamic> o) {
    final f = fechaDe(o['fecha_orden']);
    final dias = f == null ? null : DateTime(hoy.year, hoy.month, hoy.day)
        .difference(DateTime(f.year, f.month, f.day)).inDays;
    final n = (o['detalles'] as List? ?? const []).length;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFCD34D), width: 1.5)),
      child: Row(children: [
        Expanded(child: InkWell(
          onTap: () => onOrden(o),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${o['numero_orden']} · ${pesosCO(numDe(o['total']))}', style: cf(size: 13.5, w: FontWeight.w800)),
            Text([
              if (esParcial(o)) 'Llegó en parte' else if (dias != null)
                dias == 0 ? 'Pedida hoy' : dias == 1 ? 'Pedida ayer' : 'Pedida hace $dias días',
              if (n > 0) '$n producto${n == 1 ? '' : 's'}',
            ].join(' · '), style: cf(size: 11.5, color: const Color(0xFF92400E))),
          ]),
        )),
        FilledButton(
          onPressed: () => onRecibir(o),
          style: FilledButton.styleFrom(backgroundColor: CM.verde, minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: Text('Recibir', style: cf(size: 12.5, w: FontWeight.w800, color: Colors.white)),
        ),
      ]),
    );
  }

  Widget _filaOrden(Map<String, dynamic> o, {bool linea = true}) {
    final (t, c, bg) = porPagar(o)
        ? ('Por pagar', const Color(0xFF5B21B6), const Color(0xFFEDE9FE))
        : estadoOrden(o);
    final f = o['factura'] is Map ? o['factura'] as Map : null;
    final recibida = fechaDe(o['fecha_recepcion']);
    final cancelada = o['estado'] == 'cancelada';
    return Container(
      decoration: BoxDecoration(border: linea ? const Border(bottom: BorderSide(color: Color(0xFFECFDF5))) : null),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(child: InkWell(
          onTap: () => onOrden(o),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('${o['numero_orden']}', style: cf(size: 13, w: FontWeight.w800)),
                const SizedBox(width: 6),
                Flexible(child: etiquetaCompra(t, c, bg)),
              ]),
              Text([
                if (recibida != null) 'Recibida ${fechaCortaCompra(recibida, hoy)}'
                else fechaCortaCompra(fechaDe(o['fecha_orden']), hoy),
                if (!cancelada) f != null ? 'con factura' : 'sin factura',
              ].join(' · '), style: cf(size: 11.5, color: CM.gris)),
            ]),
          ),
        )),
        if (!cancelada)
          f != null
              ? _botonPdf('PDF', 'Ver la factura de ${o['numero_orden']}', () => onVerFactura(o),
                  fondo: const Color(0xFFFFF1F2), borde: const Color(0xFFFECDD3), color: CM.rojo)
              : _botonPdf('+', 'Subir la factura de ${o['numero_orden']}', () => onSubirFactura(o),
                  fondo: Colors.white, borde: const Color(0xFFCBD5E1), color: CM.gris2, tam: 16),
        const SizedBox(width: 8),
        Text(pesosCO(numDe(o['total'])), style: cf(size: 13, w: FontWeight.w800)),
      ]),
    );
  }

  Widget _botonPdf(String t, String tip, VoidCallback onTap,
          {required Color fondo, required Color borde, required Color color, double tam = 9.5}) =>
      Tooltip(
        message: tip,
        child: SizedBox(
          width: 40, height: 40,
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, backgroundColor: fondo,
                side: BorderSide(color: borde, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text(t, style: cf(size: tam, w: FontWeight.w800, color: color)),
          ),
        ),
      );

  ButtonStyle _borde() => OutlinedButton.styleFrom(
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        side: const BorderSide(color: CM.borde2, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );
}
