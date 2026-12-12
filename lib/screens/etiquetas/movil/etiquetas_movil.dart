// lib/screens/etiquetas/movil/etiquetas_movil.dart
//
// Etiquetas en el celular: se arma una lista escaneando (o buscando) los
// productos, cada uno con cuántas etiquetas, se ve cómo van a salir y se
// imprime o se comparte el PDF. El diseño a mano libre se sigue haciendo en
// el computador; aquí solo se escoge plantilla, tamaño y qué partes salen.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../../models/producto.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/proveedores_provider.dart';
import '../../../services/barcode_service.dart';
import '../../../services/etiqueta_service.dart';
import '../../../widgets/common/escaneo_productos.dart';
import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import '../../compras/movil/nueva_orden_movil.dart' show escanearConCamara;
import '../imprimir_rollo.dart';
import '../vista_etiqueta_pdf.dart';

// ── Reglas ────────────────────────────────────────────────────

/// Con qué se reconoce un producto en la lista.
String claveProducto(Map<String, dynamic> p) =>
    '${p['id'] ?? p['codigo_barras'] ?? p['nombre']}';

/// Suma [cantidad] etiquetas de [producto]: si ya estaba, sube su cantidad.
List<LoteItem> agregarEtiquetas(List<LoteItem> lista, Map<String, dynamic> producto, int cantidad) {
  final clave = claveProducto(producto);
  final nueva = [for (final i in lista) LoteItem(producto: i.producto, cantidad: i.cantidad)];
  final ya = nueva.where((i) => claveProducto(i.producto) == clave).firstOrNull;
  if (ya != null) {
    ya.cantidad += cantidad;
  } else {
    nueva.add(LoteItem(producto: producto, cantidad: cantidad));
  }
  return nueva;
}

int totalEtiquetas(List<LoteItem> lista) => lista.fold(0, (a, i) => a + i.cantidad);

String _mm(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

String tamanoTexto(PlantillaEtiqueta p) => '${_mm(p.anchoMm)} × ${_mm(p.altoMm)} mm';

/// Tamaños que se ofrecen en el celular (el rollo SAT primero).
const tamanosMovil = <(double, double)>[(32, 15), (58, 30), (80, 40), (100, 50)];

/// Cambia el tamaño y acomoda lo que estaba puesto a mano (diseño libre).
PlantillaEtiqueta plantillaConTamano(PlantillaEtiqueta p, double ancho, double alto) {
  final sx = p.anchoMm > 0 ? ancho / p.anchoMm : 1.0;
  final sy = p.altoMm > 0 ? alto / p.altoMm : 1.0;
  final sf = (sx + sy) / 2;
  final pos = <String, ElemPos>{};
  p.posiciones.forEach((k, e) {
    pos[k] = e.copyWith(
      x: (e.x * sx).clamp(0.0, ancho - 1.0),
      y: (e.y * sy).clamp(0.0, alto - 1.0),
      fontSize: (e.fontSize * sf).clamp(5.0, 72.0),
      wMm: e.wMm != null ? (e.wMm! * sx).clamp(2.0, ancho) : null,
      hMm: e.hMm != null ? (e.hMm! * sy).clamp(1.5, alto) : null,
    );
  });
  return p.copyWith(anchoMm: ancho, altoMm: alto, posiciones: pos);
}

bool mismaPlantilla(PlantillaEtiqueta a, PlantillaEtiqueta b) =>
    jsonEncode(a.toJson()) == jsonEncode(b.toJson());

double _stock(Map<String, dynamic> p) => double.tryParse('${p['stock_actual'] ?? ''}') ?? 0;

/// Nombre de la plantilla guardada igual a [p], o null.
String? nombrePlantilla(PlantillaEtiqueta p, List<PlantillaGuardada> guardadas) {
  for (final g in guardadas) {
    if (mismaPlantilla(g.plantilla, p)) return g.nombre;
  }
  return null;
}

String _disenoTexto(PlantillaEtiqueta p, List<PlantillaGuardada> guardadas) {
  final n = nombrePlantilla(p, guardadas) ?? (p.estilo == 'libre' ? 'Libre' : 'Centrado');
  return '$n · ${tamanoTexto(p)}';
}

// ── Pantalla ──────────────────────────────────────────────────

typedef BuscarProductos = Future<List<Map<String, dynamic>>> Function(String q);
typedef ResolverCodigo = Future<Producto?> Function(BuildContext context, String codigo);
typedef ImprimirEtiquetas = Future<String?> Function(List<LoteItem> items);
typedef CompartirEtiquetas = Future<void> Function(PlantillaEtiqueta p, List<LoteItem> items);

Future<void> compartirPdfEtiquetas(PlantillaEtiqueta p, List<LoteItem> items) async {
  final rollo = await RolloGuardado.cargar();
  final bytes = await EtiquetaService().generarPdfRolloFilas(p, items,
      separacionMm: rollo.separacionMm, margenMm: rollo.margenMm, negritaForzada: rollo.negrita);
  await Printing.sharePdf(bytes: bytes, filename: 'etiquetas.pdf');
}

class EtiquetasMovil extends StatefulWidget {
  /// Para pruebas: lo que hace cada botón. Si son null se usa lo real.
  final BuscarProductos? buscar;
  final ResolverCodigo? resolver;
  final Future<String?> Function(BuildContext context)? escanear;
  final ImprimirEtiquetas? imprimir;
  final CompartirEtiquetas? compartir;
  final EtiquetaService? servicio;

  const EtiquetasMovil({super.key, this.buscar, this.resolver, this.escanear,
      this.imprimir, this.compartir, this.servicio});

  @override
  State<EtiquetasMovil> createState() => _EtiquetasMovilState();
}

class _EtiquetasMovilState extends State<EtiquetasMovil> {
  late final EtiquetaService _servicio = widget.servicio ?? EtiquetaService();
  final _buscarCtrl = TextEditingController();
  Timer? _espera;
  StreamSubscription<String>? _lector;

  PlantillaEtiqueta _plantilla = PlantillaEtiqueta.defaults();
  List<PlantillaGuardada> _guardadas = [];
  List<LoteItem> _lista = [];
  List<Map<String, dynamic>> _sugerencias = [];
  bool _buscando = false;

  bool get _hayCamara =>
      widget.escanear != null ||
      (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS));

  int? get _tiendaId {
    try {
      final id = context.read<AuthProvider>().tiendaId;
      return id > 0 ? id : null;
    } catch (_) {
      return null;
    }
  }

  String get _tiendaNombre {
    try {
      return context.read<AuthProvider>().tiendaNombre;
    } catch (_) {
      return '';
    }
  }

  @override
  void initState() {
    super.initState();
    _cargar();
    _lector = BarcodeService.instance.onBarcode.listen((c) {
      if (mounted && ModalRoute.of(context)?.isCurrent != false) _porCodigo(c);
    });
  }

  @override
  void dispose() {
    _buscarCtrl.dispose();
    _espera?.cancel();
    _lector?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    final p = await _servicio.cargarPlantilla();
    final g = await _servicio.listarPlantillas();
    if (mounted) setState(() { _plantilla = p; _guardadas = g; });
  }

  // ── Agregar ─────────────────────────────────────────────

  Future<void> _escanear() async {
    final c = await (widget.escanear ?? escanearConCamara)(context);
    if (c != null && c.trim().isNotEmpty && mounted) _porCodigo(c.trim());
  }

  Future<void> _porCodigo(String codigo) async {
    final resolver = widget.resolver ??
        (BuildContext c, String x) => resolverEscaneo(c, x, tiendaId: _tiendaId);
    final p = await resolver(context, codigo);
    if (p == null || !mounted) return;
    await _pedirCantidad(p.toJson(), escaneado: true);
  }

  void _alEscribir(String q) {
    _espera?.cancel();
    if (q.trim().length < 2) {
      setState(() { _sugerencias = []; _buscando = false; });
      return;
    }
    final buscar = widget.buscar ??
        (String x) => context.read<ProveedoresProvider>().buscarProductos(q: x, tiendaId: _tiendaId);
    _espera = Timer(const Duration(milliseconds: 300), () async {
      if (!mounted) return;
      setState(() => _buscando = true);
      final r = await buscar(q.trim());
      if (mounted && _buscarCtrl.text.trim() == q.trim()) {
        setState(() { _sugerencias = r; _buscando = false; });
      }
    });
  }

  Future<void> _elegido(Map<String, dynamic> p) async {
    FocusScope.of(context).unfocus();
    setState(() { _sugerencias = []; _buscarCtrl.clear(); });
    await _pedirCantidad(p, escaneado: false);
  }

  Future<void> _pedirCantidad(Map<String, dynamic> p, {required bool escaneado}) async {
    final tienda = _tiendaNombre;
    final producto = {...p, if (tienda.isNotEmpty) 'tienda_nombre': tienda};
    final r = await pedirCantidadEtiquetas(context,
        producto: producto, escaneado: escaneado, conStock: _tiendaId != null);
    if (r == null || !mounted) return;
    setState(() => _lista = agregarEtiquetas(_lista, producto, r.cantidad));
    if (r.seguir && _hayCamara) _escanear();
  }

  void _cambiar(int i, int delta) {
    setState(() {
      final n = _lista[i].cantidad + delta;
      if (n < 1) {
        _lista = [..._lista]..removeAt(i);
      } else {
        _lista[i].cantidad = n;
      }
    });
  }

  Future<void> _vaciar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('¿Vaciar la lista?', style: cf(size: 17, w: FontWeight.w800, color: CM.oscuro)),
        content: Text('Se quitan las ${totalEtiquetas(_lista)} etiquetas. No se imprime nada.',
            style: cf(size: 13, color: CM.gris)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false),
              child: Text('Cancelar', style: cf(w: FontWeight.w700, color: CM.gris2))),
          FilledButton(
            key: const Key('em_vaciar_si'),
            onPressed: () => Navigator.pop(d, true),
            style: FilledButton.styleFrom(backgroundColor: CM.rojo),
            child: Text('Vaciar', style: cf(w: FontWeight.w800, color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true && mounted) setState(() => _lista = []);
  }

  Future<void> _diseno() async {
    final p = await editarDisenoMovil(context, plantilla: _plantilla, guardadas: _guardadas, servicio: _servicio);
    if (p != null && mounted) setState(() => _plantilla = p);
  }

  Future<void> _verEImprimir() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VistaEtiquetasMovil(
        items: _lista,
        plantilla: _plantilla,
        guardadas: _guardadas,
        servicio: _servicio,
        imprimir: widget.imprimir ?? imprimirEtiquetasRollo,
        compartir: widget.compartir ?? compartirPdfEtiquetas,
        alCambiarDiseno: (p) { if (mounted) setState(() => _plantilla = p); },
      ),
    ));
  }

  // ── Vista ───────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: CM.fondo,
      child: Column(children: [
        Expanded(child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
          children: [
            _tarjetaDiseno(),
            const SizedBox(height: 12),
            if (_hayCamara) ...[
              _botonEscanear(),
              const SizedBox(height: 12),
            ],
            _buscador(),
            if (_sugerencias.isNotEmpty || _buscando) _listaSugerencias(),
            const SizedBox(height: 12),
            if (_lista.isEmpty) _vacia() else _tarjetaLista(),
            if (_lista.isNotEmpty) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('Escanea un producto y se suma aquí. Si lo escaneas otra vez, sube la cantidad.',
                    style: cf(size: 12, color: CM.gris, h: 1.45)),
              ),
            ],
          ],
        )),
        if (_lista.isNotEmpty) _barraAbajo(),
      ]),
    );
  }

  Widget _tarjetaDiseno() => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const Key('em_diseno'),
          borderRadius: BorderRadius.circular(14),
          onTap: _diseno,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
                border: Border.all(color: CM.borde)),
            child: Row(children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.sell_outlined, color: CM.verde, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('DISEÑO', style: cf(size: 11, w: FontWeight.w700, color: CM.gris2, ls: 0.5)),
                const SizedBox(height: 1),
                Text(_disenoTexto(_plantilla, _guardadas), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: cf(size: 14, w: FontWeight.w800)),
              ])),
              const SizedBox(width: 8),
              Text('Cambiar', style: cf(size: 13, w: FontWeight.w800, color: CM.verdeOs)),
            ]),
          ),
        ),
      );

  Widget _botonEscanear() => SizedBox(
        height: 52,
        child: FilledButton.icon(
          key: const Key('em_escanear'),
          onPressed: _escanear,
          icon: const Icon(Icons.qr_code_scanner_rounded, size: 22),
          label: Text('Escanear código', style: cf(size: 15, w: FontWeight.w800, color: Colors.white)),
          style: FilledButton.styleFrom(
            backgroundColor: CM.verde,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      );

  Widget _buscador() => TextField(
        key: const Key('em_buscar'),
        controller: _buscarCtrl,
        onChanged: _alEscribir,
        style: cf(size: 14),
        decoration: InputDecoration(
          hintText: _hayCamara ? 'O busca por nombre o código' : 'Busca por nombre o código',
          hintStyle: cf(size: 14, color: const Color(0xFF94A3B8)),
          prefixIcon: const Icon(Icons.search_rounded, color: CM.gris2, size: 20),
          suffixIcon: _buscarCtrl.text.isEmpty ? null : IconButton(
            tooltip: 'Borrar',
            icon: const Icon(Icons.close_rounded, size: 18, color: CM.gris2),
            onPressed: () { _buscarCtrl.clear(); _alEscribir(''); },
          ),
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0), width: 1.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: CM.verde, width: 1.5)),
        ),
      );

  Widget _listaSugerencias() => Container(
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
            border: Border.all(color: CM.borde)),
        child: _buscando && _sugerencias.isEmpty
            ? const Padding(padding: EdgeInsets.all(14),
                child: Center(child: SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: CM.verde))))
            : Column(children: [
                for (final (i, p) in _sugerencias.take(8).indexed)
                  InkWell(
                    key: Key('em_sug_$i'),
                    onTap: () => _elegido(p),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(border: i == 0 ? null
                          : const Border(top: BorderSide(color: Color(0xFFECFDF5)))),
                      child: Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${p['nombre'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: cf(size: 13.5, w: FontWeight.w700)),
                          Text('${p['codigo_barras'] ?? ''} · ${pesosCO(double.tryParse('${p['precio_venta']}') ?? 0)}',
                              style: cf(size: 12, color: CM.gris)),
                        ])),
                        const Icon(Icons.add_circle_outline_rounded, color: CM.verde, size: 22),
                      ]),
                    ),
                  ),
              ]),
      );

  Widget _vacia() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: CM.borde)),
        child: Column(children: [
          const Icon(Icons.sell_outlined, size: 34, color: CM.borde2),
          const SizedBox(height: 10),
          Text('Todavía no hay etiquetas', style: cf(size: 15, w: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(_hayCamara
                  ? 'Escanea un producto o búscalo arriba. Cada uno se suma a la lista con las etiquetas que quieras.'
                  : 'Busca un producto arriba. Cada uno se suma a la lista con las etiquetas que quieras.',
              textAlign: TextAlign.center, style: cf(size: 12.5, color: CM.gris, h: 1.45)),
        ]),
      );

  Widget _tarjetaLista() => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: CM.borde)),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 2),
            child: Row(children: [
              Expanded(child: Text('Para imprimir (${_lista.length})', style: cf(size: 14, w: FontWeight.w800))),
              TextButton(
                key: const Key('em_vaciar'),
                onPressed: _vaciar,
                child: Text('Vaciar', style: cf(size: 13, w: FontWeight.w700, color: CM.rojo)),
              ),
            ]),
          ),
          for (final (i, it) in _lista.indexed) _fila(i, it),
        ]),
      );

  Widget _fila(int i, LoteItem it) {
    final p = it.producto;
    final precio = pesosCO(double.tryParse('${p['precio_venta']}') ?? 0);
    final codigo = '${p['codigo_barras'] ?? ''}'.trim();
    return Container(
      key: Key('em_fila_$i'),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFECFDF5)))),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${p['nombre'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
              style: cf(size: 13.5, w: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(codigo.isEmpty ? precio : '$codigo · $precio', maxLines: 1, overflow: TextOverflow.ellipsis,
              style: cf(size: 12, color: CM.gris)),
        ])),
        const SizedBox(width: 6),
        _botonCant(Key('em_menos_$i'), Icons.remove_rounded, 'Una menos', it.cantidad > 1 ? () => _cambiar(i, -1) : null),
        SizedBox(width: 30, child: Text('${it.cantidad}', key: Key('em_cant_$i'), textAlign: TextAlign.center,
            style: cf(size: 16, w: FontWeight.w800))),
        _botonCant(Key('em_mas_$i'), Icons.add_rounded, 'Una más', () => _cambiar(i, 1)),
        const SizedBox(width: 6),
        Semantics(
          button: true, label: 'Quitar ${p['nombre']} de la lista',
          child: Material(
            color: const Color(0xFFFFF1F2),
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              key: Key('em_quitar_$i'),
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _lista = [..._lista]..removeAt(i)),
              child: const SizedBox(width: 40, height: 40,
                  child: Icon(Icons.delete_outline_rounded, size: 19, color: CM.rojo)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _barraAbajo() {
    final total = totalEtiquetas(_lista);
    final n = _lista.length;
    return Container(
      color: CM.oscuro,
      padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
      child: Row(children: [
        Expanded(child: Text.rich(TextSpan(style: cf(size: 13, color: Colors.white, h: 1.35), children: [
          TextSpan(text: '$total ${total == 1 ? 'etiqueta' : 'etiquetas'}', style: cf(size: 13, w: FontWeight.w800, color: Colors.white)),
          TextSpan(text: '\nde $n ${n == 1 ? 'producto' : 'productos'}'),
        ]))),
        SizedBox(
          height: 46,
          child: FilledButton.icon(
            key: const Key('em_ver'),
            onPressed: _verEImprimir,
            icon: const Icon(Icons.visibility_outlined, size: 18),
            label: Text('Ver e imprimir', style: cf(size: 14, w: FontWeight.w800, color: Colors.white)),
            style: FilledButton.styleFrom(
              backgroundColor: CM.verde,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ]),
    );
  }
}

Widget _botonCant(Key key, IconData icono, String etiqueta, VoidCallback? onTap) => Semantics(
      button: true, label: etiqueta,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            width: 40, height: 40,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5)),
            child: Icon(icono, size: 20, color: onTap == null ? const Color(0xFFCBD5E1) : CM.tinta),
          ),
        ),
      ),
    );

// ── Hoja: ¿cuántas etiquetas? ─────────────────────────────────

class CantidadEtiquetas {
  final int cantidad;
  /// true = al cerrar, abrir la cámara para escanear otro.
  final bool seguir;
  const CantidadEtiquetas(this.cantidad, {required this.seguir});
}

Future<CantidadEtiquetas?> pedirCantidadEtiquetas(BuildContext context,
    {required Map<String, dynamic> producto, required bool escaneado, bool conStock = true}) {
  return showModalBottomSheet<CantidadEtiquetas>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => HojaCantidadEtiquetas(producto: producto, escaneado: escaneado, conStock: conStock),
  );
}

class HojaCantidadEtiquetas extends StatefulWidget {
  final Map<String, dynamic> producto;
  final bool escaneado;
  final bool conStock;
  const HojaCantidadEtiquetas({super.key, required this.producto, required this.escaneado, this.conStock = true});

  @override
  State<HojaCantidadEtiquetas> createState() => _HojaCantidadEtiquetasState();
}

class _HojaCantidadEtiquetasState extends State<HojaCantidadEtiquetas> {
  int _n = 1;

  @override
  Widget build(BuildContext context) {
    final p = widget.producto;
    final stock = _stock(p).floor();
    final todas = widget.conStock && stock > 0;
    final codigo = '${p['codigo_barras'] ?? ''}'.trim();
    Widget chip(String txt, int v, {bool verde = false}) {
      final on = _n == v;
      return SizedBox(
        height: 44,
        child: OutlinedButton(
          key: Key('em_chip_$v${verde ? '_todas' : ''}'),
          onPressed: () => setState(() => _n = v),
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            backgroundColor: on ? CM.verde : (verde ? const Color(0xFFECFDF5) : Colors.white),
            side: BorderSide(color: on ? CM.verde : (verde ? CM.borde2 : const Color(0xFFE2E8F0)), width: 1.5),
            shape: const StadiumBorder(),
          ),
          child: Text(txt, style: cf(size: verde ? 13 : 14, w: FontWeight.w800,
              color: on ? Colors.white : (verde ? CM.verdeOs : const Color(0xFF334155)))),
        ),
      );
    }

    Widget grande(IconData icono, String etiqueta, VoidCallback? onTap, Key key) => Semantics(
          button: true, label: etiqueta,
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: key,
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Container(
                width: 56, height: 56,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5)),
                child: Icon(icono, size: 26, color: onTap == null ? const Color(0xFFCBD5E1) : CM.tinta),
              ),
            ),
          ),
        );

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 12, 24, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 40, height: 4,
              decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 16),
          Row(children: [
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(14)),
              child: Icon(widget.escaneado ? Icons.check_rounded : Icons.sell_outlined, color: CM.verde, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.escaneado ? 'Código leído' : 'Producto elegido',
                  style: cf(size: 12, w: FontWeight.w700, color: CM.verdeOs)),
              Text('${p['nombre'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: cf(size: 17, w: FontWeight.w800, h: 1.25)),
            ])),
          ]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(child: Text(codigo.isEmpty ? 'Sin código' : codigo, style: cf(size: 13, color: CM.gris))),
              Text(pesosCO(double.tryParse('${p['precio_venta']}') ?? 0), style: cf(size: 13, w: FontWeight.w800)),
              if (widget.conStock) ...[
                const SizedBox(width: 14),
                Text(stock > 0 ? 'Hay $stock aquí' : 'Sin unidades aquí', style: cf(size: 13, color: CM.gris)),
              ],
            ]),
          ),
          const SizedBox(height: 18),
          Text('¿Cuántas etiquetas?', style: cf(size: 15, w: FontWeight.w800)),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            grande(Icons.remove_rounded, 'Una menos', _n > 1 ? () => setState(() => _n--) : null, const Key('em_hoja_menos')),
            const SizedBox(width: 16),
            Container(
              constraints: const BoxConstraints(minWidth: 76),
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: CM.verde, width: 2)),
              child: Text('$_n', key: const Key('em_hoja_n'), style: cf(size: 28, w: FontWeight.w800)),
            ),
            const SizedBox(width: 16),
            grande(Icons.add_rounded, 'Una más', () => setState(() => _n++), const Key('em_hoja_mas')),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: chip('1', 1)),
            const SizedBox(width: 8),
            Expanded(child: chip('2', 2)),
            const SizedBox(width: 8),
            Expanded(child: chip('5', 5)),
            if (todas) ...[
              const SizedBox(width: 8),
              Expanded(child: chip('Todas · $stock', stock, verde: true)),
            ],
          ]),
          if (todas) ...[
            const SizedBox(height: 8),
            Text('«Todas» pone una etiqueta por cada unidad que hay en la tienda.',
                style: cf(size: 12, color: CM.gris2, h: 1.4)),
          ],
          const SizedBox(height: 18),
          SizedBox(
            height: 52,
            child: FilledButton(
              key: const Key('em_hoja_seguir'),
              onPressed: () => Navigator.pop(context, CantidadEtiquetas(_n, seguir: widget.escaneado)),
              style: FilledButton.styleFrom(backgroundColor: CM.verde,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              child: Text(widget.escaneado ? 'Agregar y escanear otro' : 'Agregar a la lista',
                  style: cf(size: 15, w: FontWeight.w800, color: Colors.white)),
            ),
          ),
          if (widget.escaneado) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: OutlinedButton(
                key: const Key('em_hoja_lista'),
                onPressed: () => Navigator.pop(context, CantidadEtiquetas(_n, seguir: false)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: CM.borde2, width: 1.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Agregar y ver la lista', style: cf(size: 14, w: FontWeight.w800, color: CM.verdeOs)),
              ),
            ),
          ],
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancelar', style: cf(size: 14, w: FontWeight.w700, color: CM.gris2)),
          ),
        ]),
      ),
    );
  }
}

// ── Vista previa e imprimir ───────────────────────────────────

class VistaEtiquetasMovil extends StatefulWidget {
  final List<LoteItem> items;
  final PlantillaEtiqueta plantilla;
  final List<PlantillaGuardada> guardadas;
  final EtiquetaService servicio;
  final ImprimirEtiquetas imprimir;
  final CompartirEtiquetas compartir;
  final ValueChanged<PlantillaEtiqueta> alCambiarDiseno;

  const VistaEtiquetasMovil({super.key, required this.items, required this.plantilla,
      required this.guardadas, required this.servicio, required this.imprimir,
      required this.compartir, required this.alCambiarDiseno});

  @override
  State<VistaEtiquetasMovil> createState() => _VistaEtiquetasMovilState();
}

class _VistaEtiquetasMovilState extends State<VistaEtiquetasMovil> {
  late PlantillaEtiqueta _plantilla = widget.plantilla;
  int _i = 0;
  bool _ocupado = false;

  int get _total => totalEtiquetas(widget.items);

  Future<void> _diseno() async {
    final p = await editarDisenoMovil(context, plantilla: _plantilla,
        guardadas: widget.guardadas, servicio: widget.servicio);
    if (p == null || !mounted) return;
    setState(() => _plantilla = p);
    widget.alCambiarDiseno(p);
  }

  void _aviso(String txt, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(txt, style: cf(size: 13, w: FontWeight.w600, color: Colors.white)),
      backgroundColor: error ? CM.rojo : CM.verdeOs,
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  Future<void> _imprimir() async {
    setState(() => _ocupado = true);
    final error = await widget.imprimir(widget.items);
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (error != null) _aviso(error, error: true);
  }

  Future<void> _compartir() async {
    setState(() => _ocupado = true);
    try {
      await widget.compartir(_plantilla, widget.items);
    } catch (e) {
      if (mounted) _aviso('No se pudo armar el PDF: $e', error: true);
    }
    if (mounted) setState(() => _ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final it = items[_i.clamp(0, items.length - 1)];
    final n = items.length;
    final total = _total;
    return Scaffold(
      backgroundColor: CM.fondo,
      body: SafeArea(child: Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(color: Colors.white,
              border: Border(bottom: BorderSide(color: CM.borde2))),
          child: Row(children: [
            Semantics(
              button: true, label: 'Volver a la lista',
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  key: const Key('em_volver'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => Navigator.of(context).maybePop(),
                  child: Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5)),
                    child: const Icon(Icons.chevron_left_rounded, color: CM.tinta),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Así van a salir', style: cf(size: 17, w: FontWeight.w800)),
              Text('$total ${total == 1 ? 'etiqueta' : 'etiquetas'} · $n ${n == 1 ? 'producto' : 'productos'}',
                  style: cf(size: 12, color: CM.gris2)),
            ])),
          ]),
        ),
        Expanded(child: ListView(padding: const EdgeInsets.all(14), children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 22, 14, 14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                border: Border.all(color: CM.borde)),
            child: Column(children: [
              LayoutBuilder(builder: (_, c) {
                // La etiqueta lo más grande que quepa, con su forma real.
                final ancho = c.maxWidth.clamp(0.0, 300.0);
                final alto = ancho * _plantilla.altoMm / _plantilla.anchoMm;
                return Container(
                  width: ancho, height: alto.clamp(40.0, 260.0),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: CM.tinta),
                    boxShadow: const [BoxShadow(color: Color(0x24059669), blurRadius: 10, offset: Offset(0, 2))],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: VistaEtiquetaPdf(
                    key: const Key('em_vista'),
                    plantilla: _plantilla, producto: it.producto, servicio: widget.servicio),
                );
              }),
              const SizedBox(height: 12),
              Text('${_disenoTexto(_plantilla, widget.guardadas)} · tamaño real',
                  textAlign: TextAlign.center, style: cf(size: 12, color: CM.gris2)),
              if (n > 1) ...[
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFECFDF5)),
                const SizedBox(height: 12),
                Row(children: [
                  _botonCant(const Key('em_ant'), Icons.chevron_left_rounded, 'Producto anterior',
                      _i > 0 ? () => setState(() => _i--) : null),
                  Expanded(child: Column(children: [
                    Text('Producto ${_i + 1} de $n', style: cf(size: 14, w: FontWeight.w800)),
                    Text('${it.cantidad} ${it.cantidad == 1 ? 'etiqueta' : 'etiquetas'} de este',
                        style: cf(size: 12, w: FontWeight.w700, color: CM.verdeOs)),
                  ])),
                  _botonCant(const Key('em_sig'), Icons.chevron_right_rounded, 'Producto siguiente',
                      _i < n - 1 ? () => setState(() => _i++) : null),
                ]),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                border: Border.all(color: CM.borde)),
            child: Column(children: [
              for (final (j, x) in items.indexed)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(border: j == 0 ? null
                      : const Border(top: BorderSide(color: Color(0xFFECFDF5)))),
                  child: Row(children: [
                    Expanded(child: Text('${x.producto['nombre'] ?? ''}', maxLines: 1,
                        overflow: TextOverflow.ellipsis, style: cf(size: 13, color: CM.gris))),
                    const SizedBox(width: 10),
                    Text('× ${x.cantidad}', style: cf(size: 13, w: FontWeight.w800)),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 4),
          Center(child: TextButton(
            key: const Key('em_vista_diseno'),
            onPressed: _diseno,
            child: Text('Cambiar diseño', style: cf(size: 13, w: FontWeight.w800, color: CM.verdeOs)),
          )),
        ])),
        Container(
          color: CM.oscuro,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  key: const Key('em_pdf'),
                  onPressed: _ocupado ? null : _compartir,
                  icon: const Icon(Icons.ios_share_rounded, size: 18, color: Colors.white),
                  label: Text('PDF', style: cf(size: 14, w: FontWeight.w800, color: Colors.white)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF34D399), width: 1.5),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: SizedBox(
                height: 48,
                child: FilledButton.icon(
                  key: const Key('em_imprimir'),
                  onPressed: _ocupado ? null : _imprimir,
                  icon: _ocupado
                      ? const SizedBox(width: 16, height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.print_rounded, size: 19),
                  label: Text('Imprimir $total ${total == 1 ? 'etiqueta' : 'etiquetas'}',
                      style: cf(size: 15, w: FontWeight.w800, color: Colors.white)),
                  style: FilledButton.styleFrom(
                    backgroundColor: CM.verde,
                    disabledBackgroundColor: Colors.white24,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              )),
            ]),
            const SizedBox(height: 8),
            Text('«Imprimir» abre la ventana de impresión del celular. «PDF» lo comparte, por si tu impresora usa su propia app.',
                style: cf(size: 11.5, color: CM.borde2, h: 1.4)),
          ]),
        ),
      ])),
    );
  }
}

// ── Hoja: diseño de la etiqueta ───────────────────────────────

/// Abre la hoja de diseño. Devuelve la plantilla nueva (ya guardada) o null
/// si no se cambió nada.
Future<PlantillaEtiqueta?> editarDisenoMovil(BuildContext context, {
  required PlantillaEtiqueta plantilla,
  required List<PlantillaGuardada> guardadas,
  required EtiquetaService servicio,
}) async {
  final p = await showModalBottomSheet<PlantillaEtiqueta>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => HojaDisenoEtiqueta(plantilla: plantilla, guardadas: guardadas),
  );
  if (p == null || mismaPlantilla(p, plantilla)) return null;
  await servicio.guardarPlantilla(p);
  return p;
}

class HojaDisenoEtiqueta extends StatefulWidget {
  final PlantillaEtiqueta plantilla;
  final List<PlantillaGuardada> guardadas;
  const HojaDisenoEtiqueta({super.key, required this.plantilla, required this.guardadas});

  @override
  State<HojaDisenoEtiqueta> createState() => _HojaDisenoEtiquetaState();
}

class _HojaDisenoEtiquetaState extends State<HojaDisenoEtiqueta> {
  late PlantillaEtiqueta _p = widget.plantilla;

  Widget _titulo(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(t, style: cf(size: 11, w: FontWeight.w700, color: CM.gris2, ls: 0.5)),
      );

  Widget _opcion(Key key, String nombre, String detalle, bool on, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Material(
          color: on ? const Color(0xFFECFDF5) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 54),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: on ? CM.verde : const Color(0xFFE2E8F0), width: 1.5)),
              child: Row(children: [
                Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    size: 20, color: on ? CM.verde : const Color(0xFFCBD5E1)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nombre, style: cf(size: 14, w: on ? FontWeight.w800 : FontWeight.w700)),
                  Text(detalle, style: cf(size: 12, color: CM.gris)),
                ])),
              ]),
            ),
          ),
        ),
      );

  Widget _interruptor(String nombre, bool valor, PlantillaEtiqueta Function(bool v) cambiar) => Container(
        height: 48,
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFECFDF5)))),
        child: Row(children: [
          Expanded(child: Text(nombre, style: cf(size: 14, w: FontWeight.w600))),
          Switch(
            key: Key('em_parte_$nombre'),
            value: valor,
            activeThumbColor: Colors.white,
            activeTrackColor: CM.verde,
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: const Color(0xFFCBD5E1),
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
            onChanged: (v) => setState(() => _p = cambiar(v)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final guardadas = widget.guardadas;
    final tamanoActual = (_p.anchoMm, _p.altoMm);
    final tamanos = [
      ...tamanosMovil,
      if (!tamanosMovil.contains(tamanoActual)) tamanoActual,
    ];
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(width: 40, height: 4,
                decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Row(children: [
              Container(
                width: 48, height: 48,
                decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.sell_outlined, color: CM.verde, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text('Diseño de la etiqueta', style: cf(size: 19, w: FontWeight.w800))),
            ]),
            const SizedBox(height: 16),
            _titulo('FORMA'),
            _opcion(const Key('em_estilo_centrado'), 'Centrado',
                'Nombre arriba, barras al medio, código y precio abajo',
                _p.estilo == 'centrado', () => setState(() => _p = _p.copyWith(estilo: 'centrado'))),
            _opcion(const Key('em_estilo_libre'), 'Libre',
                'Cada parte donde la pusieron en el computador',
                _p.estilo == 'libre', () => setState(() => _p = _p.copyWith(estilo: 'libre'))),
            if (guardadas.isNotEmpty) ...[
              const SizedBox(height: 8),
              _titulo('PLANTILLAS GUARDADAS'),
              for (final (i, g) in guardadas.indexed)
                _opcion(Key('em_plantilla_$i'), g.nombre, tamanoTexto(g.plantilla),
                    mismaPlantilla(g.plantilla, _p), () => setState(() => _p = g.plantilla)),
            ],
            const SizedBox(height: 8),
            _titulo('TAMAÑO (MM)'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (w, h) in tamanos)
                SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    key: Key('em_tam_${_mm(w)}x${_mm(h)}'),
                    onPressed: () => setState(() => _p = plantillaConTamano(_p, w, h)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      backgroundColor: (w, h) == tamanoActual ? CM.verde : Colors.white,
                      side: BorderSide(color: (w, h) == tamanoActual ? CM.verde : const Color(0xFFE2E8F0), width: 1.5),
                      shape: const StadiumBorder(),
                    ),
                    child: Text('${_mm(w)}×${_mm(h)}', style: cf(size: 13, w: FontWeight.w800,
                        color: (w, h) == tamanoActual ? Colors.white : const Color(0xFF334155))),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            _titulo('QUÉ MOSTRAR'),
            _interruptor('Nombre del producto', _p.mostrarNombre, (v) => _p.copyWith(mostrarNombre: v)),
            _interruptor('Precio', _p.mostrarPrecio, (v) => _p.copyWith(mostrarPrecio: v)),
            _interruptor('Precio por mayor', _p.mostrarPrecioMayoreo, (v) => _p.copyWith(mostrarPrecioMayoreo: v)),
            _interruptor('Código de barras', _p.mostrarBarcode, (v) => _p.copyWith(mostrarBarcode: v)),
            _interruptor('Nombre de la tienda', _p.mostrarTienda, (v) => _p.copyWith(mostrarTienda: v)),
            _interruptor('Categoría', _p.mostrarCategoria, (v) => _p.copyWith(mostrarCategoria: v)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(12)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.desktop_windows_outlined, size: 18, color: CM.gris),
                const SizedBox(width: 10),
                Expanded(child: Text(
                    'Para mover cada parte o cambiar las letras, usa Etiquetas en el computador.',
                    style: cf(size: 12, color: CM.gris, h: 1.4))),
              ]),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 52,
              child: FilledButton(
                key: const Key('em_diseno_listo'),
                onPressed: () => Navigator.pop(context, _p),
                style: FilledButton.styleFrom(backgroundColor: CM.verde,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                child: Text('Listo', style: cf(size: 15, w: FontWeight.w800, color: Colors.white)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
