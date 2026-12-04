// lib/screens/inventario/cuadre/cuadre_inventario.dart
//
// Cuadre de inventario contra ventas. Solo admin y superadmin.
//
// - CuadreInventarioScreen: carga los datos y maneja exportar, ajustar y
//   el kardex.
// - CuadreVista: la pantalla en sí ("tonta", se prueba sin servidor). En
//   computador (≥ 900 px) va con tabla y panel lateral; en celular, con la
//   paleta mentolada de Inventario móvil.
// - DetalleCuadre: por qué un producto no cuadra, con sus movimientos del
//   período.
// - ExportarCuadre: Excel (con hojas a elegir) o PDF de una hoja.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';

import '../../../models/cuadre.dart';
import '../../../services/inventario_service.dart';
import '../../../services/pdf/cuadre_pdf.dart';
import '../../../utils/file_downloader.dart';
import '../widgets/inventario_movil.dart'
    show
        AjusteStockMovil,
        InventarioMovil,
        KardexMovil,
        LineaKardex,
        MovimientoKardexMovil,
        TiendaMovil,
        TonoMovil,
        describirMovimiento,
        mostrarAjusteStockMovil,
        mostrarKardexMovil;

// ── Paleta ────────────────────────────────────────────────────

class _K {
  // Computador (la de Inventario escritorio)
  static const fondo    = Color(0xFFF7F9FB);
  static const borde    = Color(0xFFE0E3E5);
  static const tinta    = Color(0xFF191C1E);
  static const gris     = Color(0xFF45464D);
  static const gris2    = Color(0xFF76777D);
  static const verde    = Color(0xFF006C49);
  static const superf   = Color(0xFFF2F4F6);

  // Celular (la de Inventario móvil)
  static const mFondo   = Color(0xFFF0FDF4);
  static const mBorde   = Color(0xFFD1FAE5);
  static const mTinta   = Color(0xFF0F172A);
  static const mGris    = Color(0xFF64748B);
  static const mVerde   = Color(0xFF059669);
  static const mVerdeOs = Color(0xFF047857);
  static const mVerde50 = Color(0xFFECFDF5);
  static const mTitulo  = Color(0xFF064E3B);

  // Avisos (los dos)
  static const rojo     = Color(0xFFBE123C);
  static const rojo50   = Color(0xFFFDECEF);
  static const ambar    = Color(0xFFB45309);
  static const ambar50  = Color(0xFFFFF7E0);
  static const ambarBo  = Color(0xFFFDE68A);
  static const neutro50 = Color(0xFFF1F3F5);
}

TextStyle _f({
  double size = 13,
  FontWeight w = FontWeight.w400,
  Color color = _K.tinta,
  double? ls,
  double? h,
}) {
  final fuente = InventarioMovil.fuenteDePrueba;
  if (fuente != null) {
    return TextStyle(fontFamily: fuente, fontSize: size, fontWeight: w,
        color: color, letterSpacing: ls, height: h);
  }
  return GoogleFonts.inter(fontSize: size, fontWeight: w, color: color,
      letterSpacing: ls, height: h);
}

Color _tonoColor(TonoMovil t) => switch (t) {
      TonoMovil.verde    => _K.mVerde,
      TonoMovil.turquesa => const Color(0xFF0D9488),
      TonoMovil.lima     => const Color(0xFF65A30D),
      TonoMovil.ambar    => _K.ambar,
      TonoMovil.rojo     => _K.rojo,
      TonoMovil.gris     => _K.mGris,
    };

/// Texto y color de la diferencia de un producto.
({String linea1, String? linea2, Color color}) _difUi(CuadreProducto p) {
  if (p.sinStockInicial) {
    return (linea1: 'Sin stock inicial', linea2: 'No es faltante', color: _K.gris2);
  }
  if (p.cuadra) return (linea1: 'Cuadra', linea2: null, color: _K.mVerde);
  final und = conSignoCuadre(p.diferencia!);
  return (
    linea1: und,
    linea2: plataCuadre(p.valor ?? 0),
    color: p.falta ? _K.rojo : _K.ambar,
  );
}

const _hojasNombres = {
  'stock':   'Stock que debería haber',
  'ventas':  'Ventas contra salidas',
  'revisar': 'Movimientos para revisar',
};

// ══════════════════════════════════════════════════════════════
// PANTALLA (carga y acciones)
// ══════════════════════════════════════════════════════════════

class CuadreInventarioScreen extends StatefulWidget {
  /// Tiendas que puede cuadrar (sin "Todas": el cuadre es por tienda).
  final List<TiendaMovil> tiendas;
  final int?   tiendaInicial;
  /// Quién genera el reporte (va en el PDF).
  final String quien;
  final InventarioService? service;

  const CuadreInventarioScreen({
    super.key,
    required this.tiendas,
    required this.quien,
    this.tiendaInicial,
    this.service,
  });

  @override
  State<CuadreInventarioScreen> createState() => _CuadreInventarioScreenState();
}

class _CuadreInventarioScreenState extends State<CuadreInventarioScreen> {
  late final InventarioService _service = widget.service ?? InventarioService();
  late int? _tienda = widget.tiendaInicial ??
      (widget.tiendas.isEmpty ? null : widget.tiendas.first.id);
  PeriodoCuadre _periodo = PeriodoCuadre.semana;
  DateTime?     _fecha;
  CuadreDatos?  _datos;
  bool          _cargando = true;
  String?       _error;
  int           _pedido = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  DateTime get _desde =>
      inicioPeriodoCuadre(_periodo, DateTime.now(), fecha: _fecha);

  String get _nombreTienda =>
      widget.tiendas.where((t) => t.id == _tienda).firstOrNull?.nombre ??
      _datos?.tienda ?? 'Tienda';

  Future<void> _cargar() async {
    final tienda = _tienda;
    if (tienda == null) {
      setState(() {
        _cargando = false;
        _error = 'No hay una tienda para cuadrar.';
      });
      return;
    }
    final pedido = ++_pedido;
    setState(() {
      _cargando = true;
      _error = null;
    });
    final r = await _service.getCuadre(
        tiendaId: tienda, desde: fechaIsoCuadre(_desde));
    // Si cambiaron de tienda o período mientras cargaba, gana lo último.
    if (!mounted || pedido != _pedido) return;
    setState(() {
      _cargando = false;
      if (r['success'] == true) {
        _datos = CuadreDatos.fromJson(r['data'] as Map<String, dynamic>);
      } else {
        _error = (r['error'] ?? 'No se pudo hacer el cuadre').toString();
      }
    });
  }

  void _snack(String texto, {bool error = false, SnackBarAction? accion}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(texto),
      backgroundColor: error ? _K.rojo : _K.verde,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 5),
      action: accion,
    ));
  }

  // ── Exportar ────────────────────────────────────────────────

  Future<void> _exportar() async {
    final datos = _datos;
    if (datos == null) return;
    final ancho = MediaQuery.sizeOf(context).width >= 900;
    Widget cuerpo(VoidCallback cerrar) => ExportarCuadre(
          tienda: datos.tienda,
          periodo: '${periodoTextoCuadre(_periodo, datos.desde).toLowerCase()} '
              '(${rangoCuadre(datos.desde, datos.hasta)})',
          productos: datos.resumen.productos,
          onCerrar: cerrar,
          onExportar: (pdf, hojas, soloDif) async {
            final error = pdf
                ? await _exportarPdf(datos)
                : await _exportarExcel(datos, hojas, soloDif);
            if (error == null) cerrar();
            return error;
          },
        );
    if (ancho) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.all(24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: cuerpo(() => Navigator.of(ctx).pop()),
          ),
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (ctx) => SafeArea(
          top: false,
          child: cuerpo(() => Navigator.of(ctx).pop()),
        ),
      );
    }
  }

  static String _slug(String s) {
    const con = 'áéíóúüñÁÉÍÓÚÜÑ';
    const sin = 'aeiouunAEIOUUN';
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final i = con.indexOf(ch);
      b.write(i >= 0 ? sin[i] : ch);
    }
    return b.toString().toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  String _nombreArchivo(CuadreDatos d, String ext) =>
      'cuadre_${_slug(d.tienda)}_${fechaIsoCuadre(d.desde)}_'
      '${fechaIsoCuadre(d.hasta)}.$ext';

  Future<String?> _exportarExcel(
      CuadreDatos d, Set<String> hojas, bool soloDif) async {
    final r = await _service.exportarCuadre(
      tiendaId: d.tiendaId,
      desde: fechaIsoCuadre(d.desde),
      hojas: hojas,
      soloDiferencias: soloDif,
    );
    if (r['success'] != true) {
      return (r['error'] ?? 'No se pudo exportar el cuadre').toString();
    }
    final nombre = _nombreArchivo(d, 'xlsx');
    final ruta = await guardarArchivoExcel(r['bytes'] as List<int>, nombre);
    if (!mounted) return null;
    _snack(kIsWeb ? 'Descargado: $nombre' : 'Guardado: $ruta',
        accion: kIsWeb
            ? null
            : SnackBarAction(
                label: 'Abrir',
                textColor: Colors.white,
                onPressed: () => abrirArchivo(ruta)));
    return null;
  }

  Future<String?> _exportarPdf(CuadreDatos d) async {
    try {
      final bytes = await cuadrePdfBytes(d,
          quien: widget.quien,
          periodo: periodoTextoCuadre(_periodo, d.desde));
      await Printing.sharePdf(bytes: bytes, filename: _nombreArchivo(d, 'pdf'));
      return null;
    } catch (e) {
      return 'No se pudo armar el PDF';
    }
  }

  // ── Producto ────────────────────────────────────────────────

  Future<List<MovimientoKardexMovil>> _movimientos(CuadreProducto p) async {
    final r = await _service.getMovimientosProducto(
        productoId: p.id, tiendaId: _datos!.tiendaId);
    if (r['success'] != true) {
      throw Exception(r['error'] ?? 'No se pudieron cargar los movimientos');
    }
    return (r['data'] as List)
        .whereType<Map<String, dynamic>>()
        .map(MovimientoKardexMovil.fromJson)
        .toList();
  }

  Future<void> _abrirProducto(CuadreProducto p) async {
    final datos = _datos;
    if (datos == null) return;
    final ancho = MediaQuery.sizeOf(context).width >= 900;
    Widget detalle(VoidCallback cerrar) => DetalleCuadre(
          producto: p,
          desde: datos.desde,
          hasta: datos.hasta,
          periodo: periodoTextoCuadre(_periodo, datos.desde),
          ventas: datos.ventas.where((v) => v.productoId == p.id).toList(),
          cargar: () => _movimientos(p),
          onCerrar: cerrar,
          onAjustar: () {
            cerrar();
            _contarYAjustar(p);
          },
          onKardex: (todos) => mostrarKardexMovil(
              context,
              (_) => KardexMovil(
                    producto: p.nombre,
                    tienda: datos.tienda,
                    stockActual: p.hay,
                    movimientos: todos,
                  )),
        );
    if (ancho) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.all(24),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: 480,
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.88),
            child: detalle(() => Navigator.of(ctx).pop()),
          ),
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => Container(
          height: MediaQuery.sizeOf(ctx).height * 0.9,
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(
            color: _K.mFondo,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(top: false, child: detalle(() => Navigator.of(ctx).pop())),
        ),
      );
    }
  }

  Future<void> _contarYAjustar(CuadreProducto p) async {
    final datos = _datos;
    if (datos == null) return;
    await mostrarAjusteStockMovil(context, (cerrar) => AjusteStockMovil(
          producto: p.nombre,
          tienda: datos.tienda,
          stock: p.hay,
          tipoInicial: 'ajuste',
          soloEnteros: p.hay == p.hay.roundToDouble(),
          onCerrar: cerrar,
          onConfirmar: (tipo, cantidad, obs) async {
            final r = await _service.ajustarStock(
              productoId: p.id,
              tiendaId: datos.tiendaId,
              cantidad: cantidad,
              tipo: tipo,
              observacion: obs,
            );
            if (r['success'] != true) {
              return (r['error'] ?? 'No se pudo ajustar el stock').toString();
            }
            cerrar();
            if (mounted) {
              _snack('Listo · ${p.nombre} ajustado. Se actualizó el cuadre.');
              _cargar();
            }
            return null;
          },
        ));
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      backgroundColor: ancho ? _K.fondo : _K.mFondo,
      body: SafeArea(
        child: CuadreVista(
          datos: _datos,
          cargando: _cargando,
          error: _error,
          tiendas: widget.tiendas,
          tienda: _tienda,
          tiendaNombre: _nombreTienda,
          periodo: _periodo,
          desde: _desde,
          onTienda: (id) {
            if (id == _tienda) return;
            setState(() {
              _tienda = id;
              _datos = null;
            });
            _cargar();
          },
          onPeriodo: (p, fecha) {
            setState(() {
              _periodo = p;
              _fecha = fecha;
            });
            _cargar();
          },
          onReintentar: _cargar,
          onProducto: _abrirProducto,
          onExportar: _exportar,
          onVolver: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
// VISTA
// ══════════════════════════════════════════════════════════════

class CuadreVista extends StatefulWidget {
  final CuadreDatos? datos;
  final bool    cargando;
  final String? error;
  final List<TiendaMovil> tiendas;
  final int?    tienda;
  final String  tiendaNombre;
  final PeriodoCuadre periodo;
  final DateTime desde;
  final ValueChanged<int?> onTienda;
  final void Function(PeriodoCuadre periodo, DateTime? fecha) onPeriodo;
  final VoidCallback onReintentar;
  final ValueChanged<CuadreProducto> onProducto;
  final VoidCallback onExportar;
  final VoidCallback? onVolver;
  /// Para las pruebas: hoy (el selector de fecha no deja pasar de aquí).
  final DateTime? ahora;

  const CuadreVista({
    super.key,
    required this.datos,
    required this.tiendas,
    required this.tienda,
    required this.tiendaNombre,
    required this.periodo,
    required this.desde,
    required this.onTienda,
    required this.onPeriodo,
    required this.onReintentar,
    required this.onProducto,
    required this.onExportar,
    this.cargando = false,
    this.error,
    this.onVolver,
    this.ahora,
  });

  @override
  State<CuadreVista> createState() => _CuadreVistaState();
}

class _CuadreVistaState extends State<CuadreVista> {
  int  _tab = 0;
  bool _soloNoCuadran = false;
  bool _verCuadran = false;

  Future<void> _elegirFecha() async {
    final hoy = widget.ahora ?? DateTime.now();
    final f = await showDatePicker(
      context: context,
      initialDate: widget.desde.isAfter(hoy) ? hoy : widget.desde,
      firstDate: DateTime(hoy.year - 3),
      lastDate: hoy,
      helpText: 'Cuadrar desde',
    );
    if (f != null) widget.onPeriodo(PeriodoCuadre.fecha, f);
  }

  void _periodo(PeriodoCuadre p) {
    if (p == PeriodoCuadre.fecha) {
      _elegirFecha();
    } else if (p != widget.periodo) {
      widget.onPeriodo(p, null);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => c.maxWidth >= 900 ? _computador() : _celular(),
      );

  Widget _estado({required bool movil}) {
    if (widget.error != null && widget.datos == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline_rounded, color: _K.rojo, size: 36),
            const SizedBox(height: 10),
            Text(widget.error!, textAlign: TextAlign.center,
                style: _f(size: 14, color: movil ? _K.mTinta : _K.tinta)),
            const SizedBox(height: 12),
            OutlinedButton(
                onPressed: widget.onReintentar, child: const Text('Reintentar')),
          ]),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator());
  }

  // ══════════════════════════════════════════════════════════
  // COMPUTADOR
  // ══════════════════════════════════════════════════════════

  Widget _computador() {
    final d = widget.datos;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _encabezadoPc(),
        const SizedBox(height: 16),
        if (d == null)
          Expanded(child: _estado(movil: false))
        else ...[
          if (widget.cargando) const LinearProgressIndicator(minHeight: 2),
          _kpisPc(d),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (_, c) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _tablaPc(d)),
                const SizedBox(width: 16),
                SizedBox(width: c.maxWidth >= 1200 ? 320 : 270, child: _panelPc(d)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _encabezadoPc() {
    final d = widget.datos;
    return Wrap(
      spacing: 16,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (widget.onVolver != null)
            IconButton(
              tooltip: 'Volver a Inventario',
              onPressed: widget.onVolver,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(
                color: _K.verde, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.fact_check_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 14),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Cuadre de inventario',
                style: _f(size: 20, w: FontWeight.w700, ls: -0.3)),
            const SizedBox(height: 2),
            Text('Lo que se vendió contra lo que salió del inventario, '
                'y el stock que debería haber',
                style: _f(size: 13, color: _K.gris)),
          ]),
        ]),
        Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
          if (widget.tiendas.length > 1) ...[
            Text('Tienda', style: _f(size: 12, w: FontWeight.w600, color: _K.gris)),
            const SizedBox(width: 8),
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _K.borde),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: widget.tienda,
                  style: _f(size: 13, w: FontWeight.w600),
                  items: [
                    for (final t in widget.tiendas)
                      if (t.id != null)
                        DropdownMenuItem(value: t.id, child: Text(t.nombre)),
                  ],
                  onChanged: widget.onTienda,
                ),
              ),
            ),
          ] else
            Text(widget.tiendaNombre,
                style: _f(size: 13, w: FontWeight.w600, color: _K.gris)),
          _periodosPc(),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _K.verde,
              minimumSize: const Size(0, 40),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: d == null ? null : widget.onExportar,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Exportar reporte'),
          ),
        ]),
      ],
    );
  }

  Widget _periodosPc() {
    Widget chip(PeriodoCuadre p, String texto) {
      final on = widget.periodo == p;
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _periodo(p),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: on ? _K.verde : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(texto,
              style: _f(size: 12.5, w: FontWeight.w600,
                  color: on ? Colors.white : _K.gris)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _K.borde),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        chip(PeriodoCuadre.hoy, 'Hoy'),
        chip(PeriodoCuadre.semana, 'Esta semana'),
        chip(PeriodoCuadre.mes, 'Este mes'),
        chip(PeriodoCuadre.fecha,
            widget.periodo == PeriodoCuadre.fecha
                ? 'Desde ${diaCuadre(widget.desde)}'
                : 'Elegir fecha'),
      ]),
    );
  }

  Widget _kpisPc(CuadreDatos d) {
    final r = d.resumen;
    final ventasDetalle = d.ventasPorProducto;
    Widget kpi(String titulo, String valor, String detalle,
        {Color? color, IconData? icono}) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _K.borde),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (icono != null) ...[
                  Icon(icono, size: 16, color: color ?? _K.gris2),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(titulo,
                      overflow: TextOverflow.ellipsis,
                      style: _f(size: 12.5, w: FontWeight.w600, color: _K.gris)),
                ),
              ]),
              const SizedBox(height: 8),
              Text(valor,
                  style: _f(size: 24, w: FontWeight.w800, color: color ?? _K.tinta,
                      ls: -0.5)),
              const SizedBox(height: 4),
              Text(detalle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _f(size: 12, color: _K.gris)),
            ]),
          ),
        );

    final faltaColor = r.faltanteCosto > 0 ? _K.rojo : _K.verde;
    final conDif = r.faltan + r.sobran;
    return IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      kpi('Faltante a precio de costo', plataCuadre(r.faltanteCosto),
          r.unidadesFaltantes > 0
              ? '${undCuadre(r.unidadesFaltantes)} unidad${r.unidadesFaltantes == 1 ? '' : 'es'} '
                  'que deberían estar y no están'
              : 'No falta nada',
          color: faltaColor, icono: Icons.inventory_2_outlined),
      const SizedBox(width: 12),
      kpi('Productos que cuadran', '${r.cuadran} de ${r.productos}',
          [
            if (conDif > 0) '$conDif con diferencia',
            if (r.sinStockInicial > 0) '${r.sinStockInicial} sin stock inicial',
          ].join(' · ').ifEmpty('Todos cuadran'),
          icono: Icons.check_circle_outline_rounded),
      const SizedBox(width: 12),
      kpi('Ventas que no descontaron', '${undCuadre(r.unidadesSinDescontar)} und',
          ventasDetalle.isEmpty
              ? 'Todas las facturas descontaron'
              : '${ventasDetalle.first.producto} · en '
                  '${ventasDetalle.first.facturas.length} factura'
                  '${ventasDetalle.first.facturas.length == 1 ? '' : 's'}'
                  '${ventasDetalle.length > 1 ? ' y ${ventasDetalle.length - 1} más' : ''}',
          color: r.ventasSinCuadrar > 0 ? _K.ambar : null,
          icono: Icons.receipt_long_outlined),
      const SizedBox(width: 12),
      kpi('Movimientos para revisar', '${r.movimientosRevisar}',
          r.movimientosRevisar == 0
              ? 'Nada raro en el período'
              : d.revisar.map((x) => x.tipo).toSet().take(3).join(', '),
          color: r.movimientosRevisar > 0 ? _K.ambar : null,
          icono: Icons.flag_outlined),
    ]));
  }

  Widget _tablaPc(CuadreDatos d) {
    Widget tab(int i, String texto, int? n) {
      final on = _tab == i;
      return InkWell(
        onTap: () => setState(() => _tab = i),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: on ? _K.verde : Colors.transparent, width: 2)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(texto,
                style: _f(size: 13, w: on ? FontWeight.w700 : FontWeight.w500,
                    color: on ? _K.verde : _K.gris)),
            if (n != null && n > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                    color: _K.ambar50, borderRadius: BorderRadius.circular(10)),
                child: Text('$n',
                    style: _f(size: 11, w: FontWeight.w700, color: _K.ambar)),
              ),
            ],
          ]),
        ),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _K.borde),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _K.borde))),
          child: Row(children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  tab(0, 'Stock que debería haber', null),
                  tab(1, 'Ventas contra salidas', d.ventas.length),
                  tab(2, 'Movimientos para revisar', d.revisar.length),
                ]),
              ),
            ),
            if (_tab == 0) ...[
              Text('Solo los que no cuadran',
                  style: _f(size: 12.5, w: FontWeight.w600, color: _K.gris)),
              Switch(
                value: _soloNoCuadran,
                activeTrackColor: _K.verde,
                onChanged: (v) => setState(() => _soloNoCuadran = v),
              ),
              const SizedBox(width: 8),
            ],
          ]),
        ),
        Expanded(
          child: switch (_tab) {
            1 => _ventasPc(d),
            2 => _revisarPc(d),
            _ => _stockPc(d),
          },
        ),
      ]),
    );
  }

  static const _colsStock = [
    ('PRODUCTO', 3), ('HABÍA', 1), ('ENTRÓ', 1), ('VENDIDO', 1),
    ('OTRAS SALIDAS', 1), ('AVERÍAS Y AJUSTES', 1), ('DEBERÍA HABER', 1),
    ('HAY', 1), ('DIFERENCIA', 2),
  ];

  Widget _encabezadoTabla(List<(String, int)> cols, {required Set<int> derecha}) =>
      Container(
        color: _K.superf,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          for (var i = 0; i < cols.length; i++)
            Expanded(
              flex: cols[i].$2,
              child: Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 10),
                child: Text(cols[i].$1,
                  textAlign: derecha.contains(i) ? TextAlign.right : TextAlign.left,
                  style: _f(size: 10.5, w: FontWeight.w700, color: _K.gris2,
                      ls: 0.4)),
              ),
            ),
        ]),
      );

  Widget _stockPc(CuadreDatos d) {
    final filas = _soloNoCuadran ? d.noCuadran : d.productos;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _encabezadoTabla(_colsStock, derecha: {1, 2, 3, 4, 5, 6, 7, 8}),
      Expanded(
        child: filas.isEmpty
            ? Center(
                child: Text(
                    d.productos.isEmpty
                        ? 'Esta tienda no tiene productos activos.'
                        : 'Todos los productos cuadran.',
                    style: _f(size: 14, color: _K.gris)))
            : ListView.separated(
                itemCount: filas.length + 1,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, color: _K.borde),
                itemBuilder: (_, i) {
                  if (i == filas.length) {
                    return Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                          'Primero salen los que no cuadran. Toca un producto '
                          'para ver sus movimientos del período.',
                          style: _f(size: 12, color: _K.gris2)),
                    );
                  }
                  return _filaStockPc(filas[i]);
                },
              ),
      ),
    ]);
  }

  Widget _filaStockPc(CuadreProducto p) {
    final dif = _difUi(p);
    final fondo = p.sinStockInicial
        ? _K.neutro50
        : p.falta
            ? _K.rojo50
            : p.sobra
                ? _K.ambar50
                : Colors.white;
    Widget num(String t, {Color? color, bool fuerte = false}) => Expanded(
          child: Text(t,
              maxLines: 1,
              textAlign: TextAlign.right,
              style: _f(size: 13, w: fuerte ? FontWeight.w700 : FontWeight.w500,
                  color: color ?? _K.tinta)),
        );
    String? sub;
    Color subColor = _K.gris2;
    if (p.sinStockInicial) {
      sub = 'SIN STOCK INICIAL REGISTRADO';
    } else if (p.ventasSinDescontar > 0) {
      sub = '${undCuadre(p.ventasSinDescontar)} vendida'
          '${p.ventasSinDescontar == 1 ? '' : 's'} sin descontar · ver Ventas';
      subColor = _K.ambar;
    } else if (!p.cuadra) {
      sub = 'Costo ${plataCuadre(p.costo)}';
    }
    return Material(
      color: fondo,
      child: InkWell(
        onTap: () => widget.onProducto(p),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            Expanded(
              flex: 3,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.nombre,
                    overflow: TextOverflow.ellipsis,
                    style: _f(size: 13, w: FontWeight.w600)),
                if (sub != null)
                  Text(sub,
                      overflow: TextOverflow.ellipsis,
                      style: _f(size: 11, w: FontWeight.w600, color: subColor,
                          ls: p.sinStockInicial ? 0.3 : null)),
              ]),
            ),
            num(p.habia == null ? '—' : undCuadre(p.habia!)),
            num(conSignoCuadre(p.entro), color: _K.mVerdeOs),
            num(conSignoCuadre(-p.vendido)),
            num(conSignoCuadre(-p.otrasSalidas)),
            num(conSignoCuadre(p.ajustes)),
            num(p.deberia == null ? '—' : undCuadre(p.deberia!), fuerte: true),
            num(undCuadre(p.hay), fuerte: true),
            Expanded(
              flex: 2,
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(dif.linea1,
                    style: _f(size: 13, w: FontWeight.w800, color: dif.color)),
                if (dif.linea2 != null)
                  Text(dif.linea2!,
                      style: _f(size: 11.5, w: FontWeight.w600, color: dif.color)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _ventasPc(CuadreDatos d) {
    const cols = [('FACTURA', 2), ('FECHA', 2), ('PRODUCTO', 3), ('FACTURADO', 1),
        ('SALIÓ', 1), ('DIFERENCIA', 1), ('NOTA', 3)];
    if (d.ventas.isEmpty) {
      return Center(
          child: Text('Todas las facturas del período descontaron bien del inventario.',
              style: _f(size: 14, color: _K.gris)));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _encabezadoTabla(cols, derecha: {3, 4, 5}),
      Expanded(
        child: ListView.separated(
          itemCount: d.ventas.length,
          separatorBuilder: (_, _) => const Divider(height: 1, color: _K.borde),
          itemBuilder: (_, i) {
            final v = d.ventas[i];
            final p = d.producto(v.productoId);
            var col = 0;
            Widget c(String t, int flex, {bool der = false, Color? color, bool fuerte = false}) =>
                Expanded(
                  flex: flex,
                  child: Padding(
                    padding: EdgeInsets.only(left: col++ == 0 ? 0 : 10),
                    child: Text(t,
                        overflow: TextOverflow.ellipsis,
                        textAlign: der ? TextAlign.right : TextAlign.left,
                        style: _f(size: 13,
                            w: fuerte ? FontWeight.w700 : FontWeight.w500,
                            color: color ?? _K.tinta)),
                  ),
                );
            return InkWell(
              onTap: p == null ? null : () => widget.onProducto(p),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  c(v.factura + (v.anulada ? ' (anulada)' : ''), 2, fuerte: true),
                  c(v.fecha == null ? '' : '${diaCuadre(v.fecha!)} · ${_hora(v.fecha!)}', 2),
                  c(v.producto, 3),
                  c(undCuadre(v.facturado), 1, der: true),
                  c(undCuadre(v.salio), 1, der: true),
                  c(conSignoCuadre(v.diferencia), 1, der: true, color: _K.ambar, fuerte: true),
                  c(v.nota, 3, color: _K.gris),
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }

  Widget _revisarPc(CuadreDatos d) {
    const cols = [('FECHA', 2), ('PRODUCTO', 3), ('QUÉ PASÓ', 2), ('DETALLE', 3),
        ('QUIÉN', 2), ('OBSERVACIÓN', 3)];
    if (d.revisar.isEmpty) {
      return Center(
          child: Text('Nada para revisar en el período.',
              style: _f(size: 14, color: _K.gris)));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _encabezadoTabla(cols, derecha: const {}),
      Expanded(
        child: ListView.separated(
          itemCount: d.revisar.length,
          separatorBuilder: (_, _) => const Divider(height: 1, color: _K.borde),
          itemBuilder: (_, i) {
            final m = d.revisar[i];
            final p = d.producto(m.productoId);
            var col = 0;
            Widget c(String t, int flex, {Color? color, bool fuerte = false}) =>
                Expanded(
                  flex: flex,
                  child: Padding(
                    padding: EdgeInsets.only(left: col++ == 0 ? 0 : 10),
                    child: Text(t,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
                        style: _f(size: 13,
                            w: fuerte ? FontWeight.w700 : FontWeight.w500,
                            color: color ?? _K.tinta)),
                  ),
                );
            return InkWell(
              onTap: p == null ? null : () => widget.onProducto(p),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  c(m.fecha == null ? 'En el período' : '${diaCuadre(m.fecha!)} · ${_hora(m.fecha!)}', 2),
                  c(m.producto, 3, fuerte: true),
                  c(m.tipo, 2, color: _K.ambar, fuerte: true),
                  c(m.detalle, 3),
                  c(m.empleado, 2, color: _K.gris),
                  c(m.observacion, 3, color: _K.gris),
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }

  Widget _panelPc(CuadreDatos d) {
    Widget tarjeta(String titulo, List<Widget> hijos, {Color? fondo, Color? borde}) =>
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: fondo ?? Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borde ?? _K.borde),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo,
                style: _f(size: 11, w: FontWeight.w800, color: _K.gris, ls: 0.6)),
            const SizedBox(height: 8),
            ...hijos,
          ]),
        );

    final grupos = d.ventasPorProducto;
    return ListView(children: [
      tarjeta('CÓMO SE CALCULA', [
        Text.rich(
          TextSpan(style: _f(size: 13, h: 1.45), children: [
            const TextSpan(text: 'Había al empezar + lo que entró − lo vendido − '
                'otras salidas ± averías y ajustes = '),
            TextSpan(text: 'lo que debería haber',
                style: _f(size: 13, w: FontWeight.w700, h: 1.45)),
            const TextSpan(text: '.'),
          ]),
        ),
        const SizedBox(height: 6),
        Text('Si el stock del sistema es distinto, algo cambió el stock sin '
            'dejar movimiento.',
            style: _f(size: 12.5, color: _K.gris, h: 1.4)),
      ]),
      const SizedBox(height: 12),
      tarjeta(
        'VENTAS QUE NO DESCONTARON',
        grupos.isEmpty
            ? [Text('Todas las facturas del período descontaron bien.',
                style: _f(size: 13, color: _K.gris))]
            : [
                for (final g in grupos.take(3)) ...[
                  Text.rich(TextSpan(style: _f(size: 13, h: 1.4), children: [
                    TextSpan(text: g.producto,
                        style: _f(size: 13, w: FontWeight.w700, h: 1.4)),
                    TextSpan(text: ': ${undCuadre(g.facturado)} facturada'
                        '${g.facturado == 1 ? '' : 's'}, ${undCuadre(g.salio)} '
                        'salieron del inventario.'),
                  ])),
                  Text(_listaFacturas(g.facturas),
                      style: _f(size: 12, color: _K.gris, h: 1.4)),
                  const SizedBox(height: 8),
                ],
                if (grupos.length > 3)
                  Text('y ${grupos.length - 3} producto${grupos.length - 3 == 1 ? '' : 's'} más',
                      style: _f(size: 12, color: _K.gris)),
                if (d.resumen.unidadesSinDescontar > 0)
                  Text('En la estantería hay ${undCuadre(d.resumen.unidadesSinDescontar)} '
                      'menos de lo que dice el sistema.',
                      style: _f(size: 12.5, color: _K.ambar, w: FontWeight.w600, h: 1.4)),
                const SizedBox(height: 4),
                TextButton(
                  style: TextButton.styleFrom(
                      padding: EdgeInsets.zero, foregroundColor: _K.verde),
                  onPressed: () => setState(() => _tab = 1),
                  child: const Text('Ver las facturas'),
                ),
              ],
        fondo: grupos.isEmpty ? null : _K.ambar50,
        borde: grupos.isEmpty ? null : _K.ambarBo,
      ),
      const SizedBox(height: 12),
      tarjeta(
        'MOVIMIENTOS PARA REVISAR',
        d.revisar.isEmpty
            ? [Text('Nada raro en el período.', style: _f(size: 13, color: _K.gris))]
            : [
                for (final m in d.revisar.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(m.tipo, style: _f(size: 13, w: FontWeight.w700)),
                      Text(_lineaRevisar(m),
                          style: _f(size: 12, color: _K.gris, h: 1.35)),
                    ]),
                  ),
                if (d.revisar.length > 5 || _tab != 2)
                  TextButton(
                    style: TextButton.styleFrom(
                        padding: EdgeInsets.zero, foregroundColor: _K.verde),
                    onPressed: () => setState(() => _tab = 2),
                    child: Text(d.revisar.length > 5
                        ? 'Ver los ${d.revisar.length}'
                        : 'Ver en la tabla'),
                  ),
              ],
      ),
    ]);
  }

  // ══════════════════════════════════════════════════════════
  // CELULAR
  // ══════════════════════════════════════════════════════════

  Widget _celular() {
    final d = widget.datos;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _encabezadoMovil(),
      if (widget.cargando && d != null) const LinearProgressIndicator(minHeight: 2),
      Expanded(
        child: d == null
            ? _estado(movil: true)
            : RefreshIndicator(
                onRefresh: () async => widget.onReintentar(),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: _cuerpoMovil(d),
                ),
              ),
      ),
    ]);
  }

  Widget _encabezadoMovil() {
    Widget chip(PeriodoCuadre p, String texto) {
      final on = widget.periodo == p;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(texto),
          selected: on,
          showCheckmark: false,
          onSelected: (_) => _periodo(p),
          labelStyle: _f(size: 13, w: FontWeight.w700,
              color: on ? Colors.white : _K.mVerdeOs),
          selectedColor: _K.mVerde,
          backgroundColor: Colors.white,
          side: BorderSide(color: on ? _K.mVerde : _K.mBorde, width: 1.5),
          shape: const StadiumBorder(),
          materialTapTargetSize: MaterialTapTargetSize.padded,
        ),
      );
    }

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(4, 6, 8, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (widget.onVolver != null)
            IconButton(
              tooltip: 'Volver',
              onPressed: widget.onVolver,
              icon: const Icon(Icons.arrow_back_rounded, color: _K.mTitulo),
            )
          else
            const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Cuadre de inventario',
                  style: _f(size: 18, w: FontWeight.w800, color: _K.mTitulo)),
              Text(widget.tiendaNombre,
                  overflow: TextOverflow.ellipsis,
                  style: _f(size: 12.5, color: _K.mGris)),
            ]),
          ),
          IconButton(
            tooltip: 'Exportar el reporte',
            onPressed: widget.datos == null ? null : widget.onExportar,
            icon: const Icon(Icons.download_rounded, color: _K.mVerdeOs),
          ),
        ]),
        if (widget.tiendas.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
            child: Row(children: [
              for (final t in widget.tiendas)
                if (t.id != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(t.nombre),
                      selected: t.id == widget.tienda,
                      showCheckmark: false,
                      onSelected: (_) => widget.onTienda(t.id),
                      labelStyle: _f(size: 12, w: FontWeight.w600,
                          color: t.id == widget.tienda ? _K.mTitulo : _K.mGris),
                      selectedColor: _K.mVerde50,
                      backgroundColor: Colors.white,
                      side: BorderSide(
                          color: t.id == widget.tienda ? _K.mVerde : _K.mBorde),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
            ]),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: Row(children: [
            chip(PeriodoCuadre.hoy, 'Hoy'),
            chip(PeriodoCuadre.semana, 'Esta semana'),
            chip(PeriodoCuadre.mes, 'Este mes'),
            chip(PeriodoCuadre.fecha,
                widget.periodo == PeriodoCuadre.fecha
                    ? 'Desde ${diaCuadre(widget.desde)}'
                    : 'Fechas'),
          ]),
        ),
      ]),
    );
  }

  List<Widget> _cuerpoMovil(CuadreDatos d) {
    final r = d.resumen;
    final falta = r.faltanteCosto > 0;
    final noCuadran = d.noCuadran;
    final cuadran = d.cuadranLista;

    Widget seccion(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
          child: Text(t,
              style: _f(size: 11.5, w: FontWeight.w800, color: _K.mVerdeOs, ls: 1.1)),
        );

    Widget mini(String titulo, String valor, {Color? color}) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _K.mBorde),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: _f(size: 12, color: _K.mGris, w: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(valor,
                  style: _f(size: 18, w: FontWeight.w800, color: color ?? _K.mTinta)),
            ]),
          ),
        );

    return [
      // Faltante
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: falta ? _K.rojo50 : _K.mVerde50,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: falta ? const Color(0xFFFBCFD8) : _K.mBorde),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(falta ? 'Faltan a precio de costo' : 'No falta nada',
              style: _f(size: 13, w: FontWeight.w700,
                  color: falta ? _K.rojo : _K.mVerdeOs)),
          const SizedBox(height: 4),
          Text(plataCuadre(r.faltanteCosto),
              style: _f(size: 32, w: FontWeight.w800, ls: -0.8,
                  color: falta ? _K.rojo : _K.mVerdeOs)),
          Text(
              falta
                  ? '${undCuadre(r.unidadesFaltantes)} unidad${r.unidadesFaltantes == 1 ? '' : 'es'} '
                      'que deberían estar y no están'
                  : 'Lo que hay coincide con lo que entró y salió · '
                      '${rangoCuadre(d.desde, d.hasta)}',
              style: _f(size: 12.5, color: _K.mGris)),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        mini('Cuadran', '${r.cuadran} de ${r.productos}'),
        const SizedBox(width: 10),
        mini('Para revisar',
            '${r.movimientosRevisar} movimiento${r.movimientosRevisar == 1 ? '' : 's'}',
            color: r.movimientosRevisar > 0 ? _K.ambar : null),
      ]),
      for (final g in d.ventasPorProducto.take(3)) ...[
        const SizedBox(height: 10),
        Material(
          color: _K.ambar50,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: d.producto(g.productoId) == null
                ? null
                : () => widget.onProducto(d.producto(g.productoId)!),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _K.ambarBo),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.receipt_long_outlined, color: _K.ambar, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      g.diferencia > 0
                          ? '${undCuadre(g.diferencia)} de ${g.producto} vendida'
                              '${g.diferencia == 1 ? '' : 's'} sin descontar del '
                              'inventario (${_listaFacturas(g.facturas, corta: true)}).'
                          : '${g.producto}: salió ${undCuadre(-g.diferencia)} más de lo '
                              'facturado (${_listaFacturas(g.facturas, corta: true)}).',
                      style: _f(size: 13, color: _K.mTinta, h: 1.4)),
                ),
              ]),
            ),
          ),
        ),
      ],
      if (noCuadran.isNotEmpty) ...[
        seccion('NO CUADRAN'),
        _listaMovil([for (final p in noCuadran) _filaProductoMovil(p)]),
      ],
      if (d.revisar.isNotEmpty) ...[
        seccion('REVISAR'),
        _listaMovil([
          for (final m in d.revisar.take(_verTodoRevisar ? d.revisar.length : 6))
            _filaRevisarMovil(d, m),
        ]),
        if (d.revisar.length > 6 && !_verTodoRevisar)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: _K.mVerdeOs),
            onPressed: () => setState(() => _verTodoRevisar = true),
            child: Text('Ver los ${d.revisar.length}'),
          ),
      ],
      if (cuadran.isNotEmpty) ...[
        const SizedBox(height: 14),
        if (_verCuadran) ...[
          seccion('CUADRAN'),
          _listaMovil([for (final p in cuadran) _filaProductoMovil(p)]),
        ] else
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: _K.mVerdeOs,
              minimumSize: const Size.fromHeight(46),
              side: const BorderSide(color: _K.mBorde, width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => setState(() => _verCuadran = true),
            child: Text('Ver los ${cuadran.length} que cuadran'),
          ),
      ],
      if (d.productos.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Text('Esta tienda no tiene productos activos.',
              textAlign: TextAlign.center, style: _f(size: 14, color: _K.mGris)),
        ),
    ];
  }

  bool _verTodoRevisar = false;

  Widget _listaMovil(List<Widget> filas) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _K.mBorde),
        ),
        child: Column(children: [
          for (var i = 0; i < filas.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: _K.mBorde),
            filas[i],
          ],
        ]),
      );

  Widget _filaProductoMovil(CuadreProducto p) {
    final dif = _difUi(p);
    final sub = p.sinStockInicial
        ? 'Sin stock inicial registrado · no es faltante'
        : 'Debería haber ${undCuadre(p.deberia ?? 0)} · hay ${undCuadre(p.hay)}'
            '${p.ventasSinDescontar > 0 ? ' · ${undCuadre(p.ventasSinDescontar)} sin descontar' : ''}';
    return InkWell(
      onTap: () => widget.onProducto(p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.nombre,
                  overflow: TextOverflow.ellipsis,
                  style: _f(size: 14, w: FontWeight.w700, color: _K.mTinta)),
              const SizedBox(height: 2),
              Text(sub, style: _f(size: 12, color: _K.mGris)),
            ]),
          ),
          const SizedBox(width: 10),
          if (!p.sinStockInicial)
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(p.cuadra ? 'Cuadra' : dif.linea1,
                  style: _f(size: 14, w: FontWeight.w800, color: dif.color)),
              if (!p.cuadra && dif.linea2 != null)
                Text(dif.linea2!,
                    style: _f(size: 11.5, w: FontWeight.w600, color: dif.color)),
            ])
          else
            const Icon(Icons.chevron_right_rounded, color: _K.mGris),
        ]),
      ),
    );
  }

  Widget _filaRevisarMovil(CuadreDatos d, CuadreRevisar m) {
    final p = d.producto(m.productoId);
    return InkWell(
      onTap: p == null ? null : () => widget.onProducto(p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.flag_outlined, color: _K.ambar, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.tipo, style: _f(size: 13.5, w: FontWeight.w700, color: _K.mTinta)),
              const SizedBox(height: 2),
              Text(_lineaRevisar(m), style: _f(size: 12, color: _K.mGris, h: 1.35)),
            ]),
          ),
        ]),
      ),
    );
  }
}

String _hora(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// "FAC-1 y FAC-2" · "FAC-1, FAC-2 y 3 más".
String _listaFacturas(List<String> f, {bool corta = false}) {
  final max = corta ? 2 : 4;
  if (f.isEmpty) return '';
  if (f.length == 1) return f.first;
  if (f.length <= max) {
    return '${f.sublist(0, f.length - 1).join(', ')} y ${f.last}';
  }
  return '${f.take(max).join(', ')} y ${f.length - max} más';
}

/// "Correa negra · 1 und · Andrea R. · 28 nov"
String _lineaRevisar(CuadreRevisar m) => [
      m.producto,
      if (m.detalle.isNotEmpty) m.detalle,
      if (m.empleado.isNotEmpty) m.empleado,
      if (m.fecha != null) diaCuadre(m.fecha!),
      if (m.observacion.isNotEmpty) '“${m.observacion}”',
    ].join(' · ');

extension on String {
  String ifEmpty(String otro) => isEmpty ? otro : this;
}

// ══════════════════════════════════════════════════════════════
// DETALLE DE UN PRODUCTO
// ══════════════════════════════════════════════════════════════

class DetalleCuadre extends StatefulWidget {
  final CuadreProducto producto;
  final DateTime desde;
  final DateTime hasta;
  final String   periodo;
  /// Facturas de este producto que no cuadran.
  final List<CuadreVenta> ventas;
  /// Todo el kardex del producto en la tienda (el detalle filtra el período).
  final Future<List<MovimientoKardexMovil>> Function() cargar;
  final VoidCallback onCerrar;
  final VoidCallback onAjustar;
  final void Function(List<MovimientoKardexMovil> todos) onKardex;

  const DetalleCuadre({
    super.key,
    required this.producto,
    required this.desde,
    required this.hasta,
    required this.periodo,
    required this.cargar,
    required this.onCerrar,
    required this.onAjustar,
    required this.onKardex,
    this.ventas = const [],
  });

  @override
  State<DetalleCuadre> createState() => _DetalleCuadreState();
}

/// Una línea de la lista de movimientos del período (las ventas van
/// juntas en una sola).
class _LineaDetalle {
  final LineaKardex linea;
  final String      sub;
  const _LineaDetalle(this.linea, this.sub);
}

class _DetalleCuadreState extends State<DetalleCuadre> {
  List<MovimientoKardexMovil>? _todos;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final t = await widget.cargar();
      if (mounted) setState(() => _todos = t);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  List<_LineaDetalle> _lineas() {
    final todos = _todos ?? const <MovimientoKardexMovil>[];
    final periodo = todos
        .where((m) => m.fecha != null && !m.fecha!.isBefore(widget.desde))
        .toList()
      ..sort((a, b) => a.fecha!.compareTo(b.fecha!));
    final ventas = periodo
        .where((m) => m.tipo == 'salida' && m.referencia == 'venta')
        .toList();
    final out = <_LineaDetalle>[];
    var ventasPuestas = false;
    for (final m in periodo) {
      if (ventas.length > 1 && m.tipo == 'salida' && m.referencia == 'venta') {
        if (ventasPuestas) continue;
        ventasPuestas = true;
        final total = ventas.fold<double>(0, (s, v) => s + v.cantidad.abs());
        out.add(_LineaDetalle(
          LineaKardex(
            titulo: 'Ventas',
            cantidad: '−${undCuadre(total)}',
            tono: TonoMovil.rojo,
            icono: Icons.shopping_cart_outlined,
            filtros: const {},
            efectoStock: -total,
          ),
          '${ventas.length} ventas · '
          '${rangoCuadre(ventas.first.fecha!, ventas.last.fecha!)}',
        ));
        continue;
      }
      final l = describirMovimiento(m);
      out.add(_LineaDetalle(l, [
        if (l.observacion != null) '“${l.observacion}”',
        diaCuadre(m.fecha!),
        if (m.empleado.isNotEmpty) m.empleado,
      ].join(' · ')));
    }
    return out;
  }

  String _explicacion() {
    final p = widget.producto;
    final ventasMal = widget.ventas.fold<double>(0, (s, v) => s + v.diferencia);
    final ventasTxt = ventasMal > 0
        ? ' Además, ${undCuadre(ventasMal)} vendida${ventasMal == 1 ? '' : 's'} '
            'no se descontaron del inventario: en la estantería hay '
            '${undCuadre(ventasMal)} menos de lo que dice el sistema.'
        : p.vendido > 0
            ? ' Las ventas sí cuadran: todo lo facturado salió del inventario.'
            : '';
    if (p.sinStockInicial) {
      return 'Este producto no tiene un stock inicial registrado, así que no se '
          'puede saber cuánto debería haber. Cuéntalo y ajústalo: desde ese '
          'ajuste ya se puede cuadrar.';
    }
    if (p.falta) {
      final n = undCuadre(-p.diferencia!);
      return 'Ningún movimiento explica esas $n. Puede ser un cambio de stock '
          'que no dejó registro, un error al contar o una pérdida.$ventasTxt';
    }
    if (p.sobra) {
      final n = undCuadre(p.diferencia!);
      return 'Hay $n más de lo que debería. Puede ser mercancía que se cargó '
          'sin dejar movimiento o un error al contar.$ventasTxt';
    }
    return ventasMal > 0
        ? 'El sistema cuadra con sus movimientos, pero '
            '${undCuadre(ventasMal)} vendida${ventasMal == 1 ? '' : 's'} no se '
            'descontaron: en la estantería hay ${undCuadre(ventasMal)} menos de '
            'lo que dice el sistema.'
        : 'Cuadra: todo lo que entró y salió explica el stock.$ventasTxt';
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.producto;
    final dif = _difUi(p);

    Widget fila(String k, String v, {bool fuerte = false, Color? color, Color? fondo}) =>
        Container(
          color: fondo,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(children: [
            Text(k, style: _f(size: 13.5, color: fuerte ? _K.mTinta : _K.mGris,
                w: fuerte ? FontWeight.w700 : FontWeight.w500)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(v,
                  textAlign: TextAlign.right,
                  style: _f(size: 14, w: fuerte ? FontWeight.w800 : FontWeight.w600,
                      color: color ?? _K.mTinta)),
            ),
          ]),
        );

    // Lo facturado = lo que salió por ventas + lo que no se descontó.
    final facturadas = p.vendido +
        widget.ventas.fold<double>(0, (s, v) => s + v.diferencia);
    final cuenta = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _K.mBorde),
      ),
      child: Column(children: [
        fila('Había el ${diaCuadre(widget.desde)}',
            p.habia == null ? '—' : undCuadre(p.habia!)),
        fila('Entró', conSignoCuadre(p.entro), color: _K.mVerdeOs),
        fila(
            widget.ventas.isEmpty
                ? 'Vendido'
                : 'Vendido (${undCuadre(facturadas)} en facturas)',
            conSignoCuadre(-p.vendido)),
        if (p.otrasSalidas != 0) fila('Otras salidas', conSignoCuadre(-p.otrasSalidas)),
        if (p.ajustes != 0) fila('Averías y ajustes', conSignoCuadre(p.ajustes)),
        const Divider(height: 1, color: _K.mBorde),
        fila('Debería haber', p.deberia == null ? '—' : undCuadre(p.deberia!),
            fuerte: true),
        fila('Dice el sistema', undCuadre(p.hay), fuerte: true),
        fila(
          p.sinStockInicial
              ? 'Sin stock inicial'
              : p.falta
                  ? 'Faltan'
                  : p.sobra
                      ? 'Sobran'
                      : 'Cuadra',
          p.sinStockInicial || p.cuadra
              ? ''
              : '${undCuadre(p.diferencia!.abs())} · ${plataCuadre((p.valor ?? 0).abs())}',
          fuerte: true,
          color: dif.color,
          fondo: p.falta
              ? _K.rojo50
              : p.sobra
                  ? _K.ambar50
                  : p.sinStockInicial
                      ? _K.neutro50
                      : _K.mVerde50,
        ),
      ]),
    );

    final lineas = _todos == null ? const <_LineaDetalle>[] : _lineas();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(18, 14, 6, 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.nombre,
                  style: _f(size: 18, w: FontWeight.w800, color: _K.mTitulo)),
              Text('${widget.periodo} · ${rangoCuadre(widget.desde, widget.hasta)}',
                  style: _f(size: 12.5, color: _K.mGris)),
            ]),
          ),
          IconButton(
            tooltip: 'Cerrar',
            onPressed: widget.onCerrar,
            icon: const Icon(Icons.close_rounded, color: _K.mGris),
          ),
        ]),
      ),
      Expanded(
        child: Container(
          color: _K.mFondo,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            children: [
              cuenta,
              const SizedBox(height: 10),
              Text(_explicacion(), style: _f(size: 13, color: _K.mTinta, h: 1.45)),
              if (widget.ventas.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final v in widget.ventas)
                  Text('${v.factura}${v.anulada ? ' (anulada)' : ''}: '
                      '${undCuadre(v.facturado)} facturada'
                      '${v.facturado == 1 ? '' : 's'}, salió ${undCuadre(v.salio)}',
                      style: _f(size: 12.5, color: _K.ambar, w: FontWeight.w600, h: 1.4)),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
                child: Text('MOVIMIENTOS DEL PERÍODO',
                    style: _f(size: 11.5, w: FontWeight.w800, color: _K.mVerdeOs, ls: 1.1)),
              ),
              if (_error != null)
                Column(children: [
                  Text(_error!, style: _f(size: 13, color: _K.rojo)),
                  TextButton(onPressed: _cargar, child: const Text('Reintentar')),
                ])
              else if (_todos == null)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (lineas.isEmpty)
                Text('Sin movimientos en el período.',
                    style: _f(size: 13, color: _K.mGris))
              else
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _K.mBorde),
                  ),
                  child: Column(children: [
                    for (var i = 0; i < lineas.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: _K.mBorde),
                      _filaMovimiento(lineas[i]),
                    ],
                  ]),
                ),
            ],
          ),
        ),
      ),
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _K.mVerde,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: widget.onAjustar,
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text('Contar y ajustar'),
          ),
          const SizedBox(height: 6),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: _K.mVerdeOs),
            onPressed: _todos == null ? null : () => widget.onKardex(_todos!),
            child: const Text('Ver el kardex completo'),
          ),
        ]),
      ),
    ]);
  }

  Widget _filaMovimiento(_LineaDetalle d) {
    final color = _tonoColor(d.linea.tono);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(children: [
        Icon(d.linea.icono, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.linea.titulo,
                style: _f(size: 13.5, w: FontWeight.w700, color: _K.mTinta)),
            Text(d.sub, style: _f(size: 12, color: _K.mGris, h: 1.3)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(d.linea.cantidad,
              style: _f(size: 14, w: FontWeight.w800, color: color)),
          if (d.linea.nota != null)
            Text(d.linea.nota!, style: _f(size: 11, color: _K.mGris)),
        ]),
      ]),
    );
  }
}

// ══════════════════════════════════════════════════════════════
// EXPORTAR
// ══════════════════════════════════════════════════════════════

class ExportarCuadre extends StatefulWidget {
  final String tienda;
  /// "esta semana (27 nov al 3 dic)"
  final String periodo;
  final int    productos;
  /// (pdf, hojas, soloDiferencias) → null si salió bien o el error.
  final Future<String?> Function(bool pdf, Set<String> hojas, bool soloDiferencias)
      onExportar;
  final VoidCallback onCerrar;

  const ExportarCuadre({
    super.key,
    required this.tienda,
    required this.periodo,
    required this.productos,
    required this.onExportar,
    required this.onCerrar,
  });

  @override
  State<ExportarCuadre> createState() => _ExportarCuadreState();
}

class _ExportarCuadreState extends State<ExportarCuadre> {
  bool _pdf = false;
  final Set<String> _hojas = {..._hojasNombres.keys};
  bool _soloDif = false;
  bool _enviando = false;
  String? _error;

  Future<void> _exportar() async {
    setState(() {
      _enviando = true;
      _error = null;
    });
    final e = await widget.onExportar(_pdf, Set.of(_hojas), _soloDif);
    if (!mounted) return;
    setState(() {
      _enviando = false;
      _error = e;
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget formato(bool pdf, String titulo, String sub) {
      final on = _pdf == pdf;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _enviando ? null : () => setState(() => _pdf = pdf),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: on ? _K.mVerde50 : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? _K.mVerde : _K.mBorde, width: on ? 1.8 : 1.5),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: _f(size: 14, w: FontWeight.w700, color: _K.mTinta)),
              const SizedBox(height: 2),
              Text(sub, style: _f(size: 11.5, color: _K.mGris)),
            ]),
          ),
        ),
      );
    }

    Widget seccion(String t) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(t,
              style: _f(size: 11, w: FontWeight.w800, color: _K.mVerdeOs, ls: 0.6)),
        );

    Widget check(String texto, bool valor, ValueChanged<bool>? cambio, {String? nota}) =>
        InkWell(
          onTap: cambio == null || _enviando ? null : () => cambio(!valor),
          child: SizedBox(
            height: 42,
            child: Row(children: [
              Checkbox(
                value: valor,
                activeColor: _K.mVerde,
                onChanged: cambio == null || _enviando ? null : (v) => cambio(v ?? false),
              ),
              Text(texto, style: _f(size: 13.5, color: _K.mTinta)),
              if (nota != null) ...[
                const SizedBox(width: 6),
                Text(nota, style: _f(size: 11.5, color: _K.mGris)),
              ],
            ]),
          ),
        );

    final sinHojas = !_pdf && _hojas.isEmpty;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Exportar el reporte',
                  style: _f(size: 17, w: FontWeight.w800, color: _K.mTitulo)),
              Text('${widget.tienda} · ${widget.periodo}',
                  style: _f(size: 12, color: _K.mGris)),
            ]),
          ),
          IconButton(
            tooltip: 'Cerrar',
            onPressed: _enviando ? null : widget.onCerrar,
            icon: const Icon(Icons.close_rounded, color: _K.mGris),
          ),
        ]),
        seccion('FORMATO'),
        Row(children: [
          formato(false, 'Excel', 'Todas las hojas, para revisar y filtrar'),
          const SizedBox(width: 8),
          formato(true, 'PDF', 'Una hoja de resumen, para enviar'),
        ]),
        if (_pdf) ...[
          seccion('QUÉ LLEVA'),
          Text('El resumen, los productos que no cuadran, las ventas que no '
              'descontaron y los movimientos para revisar.',
              style: _f(size: 13, color: _K.mGris, h: 1.4)),
        ] else ...[
          seccion('QUÉ LLEVA'),
          check('Resumen', true, null, nota: '(siempre)'),
          for (final e in _hojasNombres.entries)
            check(e.value, _hojas.contains(e.key), (v) => setState(() {
                  v ? _hojas.add(e.key) : _hojas.remove(e.key);
                })),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _enviando || !_hojas.contains('stock')
                ? null
                : () => setState(() => _soloDif = !_soloDif),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _K.mBorde, width: 1.5),
              ),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Solo los productos que no cuadran',
                        style: _f(size: 13.5, w: FontWeight.w700, color: _K.mTinta)),
                    Text(_soloDif
                        ? 'Solo van los que tienen diferencia'
                        : 'Apagado: van los ${widget.productos}',
                        style: _f(size: 11.5, color: _K.mGris)),
                  ]),
                ),
                Switch(
                  value: _soloDif && _hojas.contains('stock'),
                  activeTrackColor: _K.mVerde,
                  onChanged: _enviando || !_hojas.contains('stock')
                      ? null
                      : (v) => setState(() => _soloDif = v),
                ),
              ]),
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: _f(size: 13, color: _K.rojo, w: FontWeight.w600)),
        ],
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _K.mVerde,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _enviando || sinHojas ? null : _exportar,
          icon: _enviando
              ? const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.download_rounded, size: 18),
          label: Text(_enviando
              ? 'Preparando…'
              : _pdf ? 'Exportar PDF' : 'Exportar Excel'),
        ),
      ]),
    );
  }
}
