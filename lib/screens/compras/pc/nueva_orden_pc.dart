// lib/screens/compras/pc/nueva_orden_pc.dart
//
// Crear la orden de compra en el computador (pantalla completa). Solo el
// pedido: la factura del proveedor a la izquierda y a la derecha el
// proveedor, cómo se paga y lo que se leyó de la factura. Solo la cantidad
// se cambia aquí; lo demás se decide al recibir. Reglas en
// nueva_orden_reglas.dart.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show cf;
import 'nueva_orden_reglas.dart';

const _bg = Color(0xFFECFDF5);
const _blanco = Colors.white;
const _borde = Color(0xFFE1E5EB);
const _linea = Color(0xFFEEF1F5);
const _suave = Color(0xFFFAFBFC);
const _tinta = Color(0xFF0F1A14);
const _gris = Color(0xFF5B6170);
const _gris3 = Color(0xFF6B7A73);
const _verde = Color(0xFF047857);
const _verdeFondo = Color(0xFFECFDF5);
const _verdeBorde = Color(0xFFA7F3D0);
const _menta = Color(0xFF34D399);
const _oscuro = Color(0xFF064E3B);
const _oscuroTexto = Color(0xFFA7F3D0);
const _ambar = Color(0xFF92400E);
const _ambarFondo = Color(0xFFFEF3C7);
const _ambarBorde = Color(0xFFFCD34D);
const _rojo = Color(0xFF991B1B);
const _rojoFondo = Color(0xFFFEF2F2);
const _mesa = Color(0xFF2B2F38);

String _miles(num v) => v.round().toString()
    .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.');
String _unid(double v) => v == v.roundToDouble() ? _miles(v) : v.toStringAsFixed(1).replaceAll('.', ',');
double? _num(String t) {
  final d = t.replaceAll(RegExp(r'[^\d]'), '');
  return d.isEmpty ? null : double.tryParse(d);
}

class _Miles extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    final d = nuevo.text.replaceAll(RegExp(r'[^\d]'), '');
    final t = d.isEmpty ? '' : _miles(double.parse(d));
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

typedef LeerFactura = Future<(Map<String, dynamic>?, String?)> Function(Uint8List bytes, String nombre, int? proveedor);
typedef CrearOrden = Future<(Map<String, dynamic>?, String?)> Function(
    Map<String, dynamic> cuerpo, Uint8List? pdf, String? nombrePdf);

class NuevaOrdenPc extends StatefulWidget {
  /// [{id, nombre, nit}]
  final List<Map<String, dynamic>> proveedores;
  final DateTime hoy;

  /// Abre el selector de archivos: (bytes, nombre) o null si no eligió.
  final Future<(Uint8List, String)?> Function() onElegirPdf;
  final LeerFactura onLeer;

  /// Crea la orden (y guarda el PDF con ella). (orden, error).
  final CrearOrden onCrear;

  /// Para las pruebas: cómo se dibuja el PDF.
  final Widget Function(Uint8List bytes)? visorPdf;

  const NuevaOrdenPc({super.key, required this.proveedores, required this.hoy, required this.onElegirPdf,
      required this.onLeer, required this.onCrear, this.visorPdf});

  @override
  State<NuevaOrdenPc> createState() => _NuevaOrdenPcState();
}

class _NuevaOrdenPcState extends State<NuevaOrdenPc> {
  int? _proveedor;
  bool _aCredito = false;
  late DateTime _vence = widget.hoy.add(const Duration(days: 30));
  final _notas = TextEditingController();

  Uint8List? _pdf;
  String? _nombrePdf;
  bool _leyendo = false;
  int _repetidas = 0;

  /// Lo leído de la factura y lo agregado a mano (al final).
  List<LineaOrden> _leidas = [];
  final List<LineaOrden> _aMano = [];
  List<LineaOrden> get _lineas => [..._leidas, ..._aMano];

  final Map<LineaOrden, TextEditingController> _c = {};
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _notas.dispose();
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ════════════════════════════════════════════════════════════
  // Acciones

  Future<void> _elegir() async {
    final r = await widget.onElegirPdf();
    if (r == null || !mounted) return;
    setState(() {
      _pdf = r.$1;
      _nombrePdf = r.$2;
    });
    await _leer(conservarCantidades: false);
  }

  /// Lee la factura. Al cambiar de proveedor se vuelve a leer (para saber
  /// cuáles ya tienes) sin perder las cantidades que cambiaste.
  Future<void> _leer({required bool conservarCantidades}) async {
    if (_pdf == null) return;
    setState(() {
      _leyendo = true;
      _error = null;
    });
    final (lectura, e) = await widget.onLeer(_pdf!, _nombrePdf ?? 'factura.pdf', _proveedor);
    if (!mounted) return;
    setState(() {
      _leyendo = false;
      if (lectura == null) {
        _error = e ?? 'No se pudo leer el PDF.';
        return;
      }
      final nuevas = lineasDeLectura(lectura);
      if (conservarCantidades && nuevas.length == _leidas.length) {
        for (var i = 0; i < nuevas.length; i++) {
          nuevas[i].cantidad = _leidas[i].cantidad;
        }
      }
      for (final l in _leidas) {
        _c.remove(l)?.dispose();
      }
      _leidas = nuevas;
      _repetidas = ((lectura['resumen'] as Map?)?['repetidas'] as num?)?.toInt() ?? 0;
      if (nuevas.isEmpty) _error = 'No encontré productos en ese PDF. Agrégalos a mano.';
    });
  }

  void _quitar(LineaOrden l) => setState(() {
        _leidas.remove(l);
        _aMano.remove(l);
        _c.remove(l)?.dispose();
      });

  Future<void> _agregar() async {
    final l = await showDialog<LineaOrden>(context: context, builder: (_) => const _AgregarProducto());
    if (l != null) setState(() => _aMano.add(l));
  }

  Future<void> _elegirFecha() async {
    final f = await showDatePicker(
      context: context,
      initialDate: _vence,
      firstDate: widget.hoy,
      lastDate: widget.hoy.add(const Duration(days: 365)),
      helpText: 'Pagar antes del',
    );
    if (f != null) setState(() => _vence = f);
  }

  Future<void> _crear() async {
    final err = _errorActual;
    if (err != null || _guardando) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final cuerpo = cuerpoOrden(proveedor: _proveedor!, lineas: _lineas, aCredito: _aCredito,
        vence: _vence, notas: _notas.text);
    final (orden, e) = await widget.onCrear(cuerpo, _pdf, _nombrePdf);
    if (!mounted) return;
    if (orden == null) {
      setState(() {
        _guardando = false;
        _error = e ?? 'No se pudo crear la orden.';
      });
      return;
    }
    Navigator.of(context).pop(orden);
  }

  String? get _errorActual =>
      errorOrden(proveedor: _proveedor, lineas: _lineas, aCredito: _aCredito, vence: _vence, hoy: widget.hoy);

  String _fecha(DateTime f) {
    const m = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
    return '${f.day} ${m[f.month - 1]} ${f.year}';
  }

  // ════════════════════════════════════════════════════════════
  // Pantalla

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Column(children: [
            _cabecera(),
            const Divider(height: 1, color: _borde),
            Expanded(
              child: LayoutBuilder(builder: (_, c) {
                final conVisor = c.maxWidth >= 1050;
                return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (conVisor) SizedBox(width: (c.maxWidth * .4).clamp(380, 620), child: _factura()),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 24, 18),
                      child: _derecha(!conVisor),
                    ),
                  ),
                ]);
              }),
            ),
            _pie(),
          ]),
        ),
      );

  Widget _cabecera() => Container(
        color: _blanco,
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
        child: Row(children: [
          OutlinedButton(
            key: const Key('no_volver'),
            onPressed: () => Navigator.of(context).maybePop(),
            style: OutlinedButton.styleFrom(foregroundColor: _gris, side: const BorderSide(color: _borde),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text('← Órdenes', style: cf(size: 13, w: FontWeight.w700, color: _gris)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Nueva orden de compra', style: cf(size: 19, w: FontWeight.w800, color: _tinta)),
              Text('Solo el pedido: qué y cuánto. Precios de venta, categorías y a dónde va cada cosa se deciden al recibir.',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: cf(size: 13, color: _gris)),
            ]),
          ),
        ]),
      );

  // ── Izquierda: la factura ──────────────────────────────────

  Widget _factura() {
    if (_pdf == null) {
      return Container(
        color: _mesa,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.picture_as_pdf_outlined, size: 56, color: Color(0xFFA7F3D0)),
          const SizedBox(height: 14),
          Text('Sube la factura del proveedor', textAlign: TextAlign.center,
              style: cf(size: 17, w: FontWeight.w800, color: _blanco)),
          const SizedBox(height: 6),
          Text('La leo y lleno la lista sola: nombre, código del proveedor, cantidad y costo.',
              textAlign: TextAlign.center, style: cf(size: 13, color: const Color(0xFFA7F3D0), h: 1.4)),
          const SizedBox(height: 18),
          _botonPdf(),
        ]),
      );
    }
    final hoja = widget.visorPdf?.call(_pdf!) ??
        PdfPreview(
          build: (_) async => _pdf!,
          useActions: false,
          allowPrinting: false,
          allowSharing: false,
          canChangeOrientation: false,
          canChangePageFormat: false,
          canDebug: false,
          maxPageWidth: 700,
          scrollViewDecoration: const BoxDecoration(color: _mesa),
        );
    return Container(
      color: _mesa,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: const Color(0xFF3F4451),
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          child: Row(children: [
            Expanded(
              child: Text(_nombrePdf ?? 'Factura', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: cf(size: 12, w: FontWeight.w700, color: const Color(0xFFD1FAE5))),
            ),
            TextButton(
              key: const Key('no_cambiar_pdf'),
              onPressed: _leyendo || _guardando ? null : _elegir,
              child: Text('Cambiar PDF', style: cf(size: 12, w: FontWeight.w700, color: _blanco)),
            ),
          ]),
        ),
        Expanded(child: hoja),
      ]),
    );
  }

  Widget _botonPdf() => FilledButton.icon(
        key: const Key('no_elegir_pdf'),
        onPressed: _leyendo || _guardando ? null : _elegir,
        icon: _leyendo
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00382A)))
            : const Icon(Icons.upload_file_rounded, size: 18),
        label: Text(_leyendo ? 'Leyendo…' : (_pdf == null ? 'Elegir PDF' : 'Cambiar PDF'),
            style: cf(size: 14, w: FontWeight.w800, color: const Color(0xFF00382A))),
        style: FilledButton.styleFrom(
          backgroundColor: _menta, foregroundColor: const Color(0xFF00382A),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  // ── Derecha: datos y productos ─────────────────────────────

  Widget _derecha(bool sinVisor) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 4, child: _cajaProveedor()),
          const SizedBox(width: 14),
          Expanded(flex: 5, child: _cajaPago()),
          const SizedBox(width: 14),
          Expanded(flex: 4, child: _cajaNotas()),
        ]),
        const SizedBox(height: 14),
        if (sinVisor) ...[
          Row(children: [
            _botonPdf(),
            const SizedBox(width: 12),
            if (_nombrePdf != null)
              Expanded(child: Text(_nombrePdf!, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: cf(size: 13, color: _gris))),
          ]),
          const SizedBox(height: 14),
        ],
        if (_leidas.isNotEmpty) ...[_aviso(), const SizedBox(height: 14)],
        Expanded(child: _tabla()),
      ]);

  Widget _caja(String titulo, List<Widget> hijos) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _blanco, borderRadius: BorderRadius.circular(14), border: Border.all(color: _borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(titulo.toUpperCase(), style: cf(size: 11, w: FontWeight.w800, color: _gris, ls: .6)),
          const SizedBox(height: 8),
          ...hijos,
        ]),
      );

  InputDecoration _deco([String? pista]) => InputDecoration(
        hintText: pista,
        hintStyle: cf(size: 13.5, color: _gris3),
        isDense: true,
        filled: true,
        fillColor: _blanco,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _borde, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _verde, width: 1.5)),
      );

  Widget _cajaProveedor() => _caja('Proveedor', [
        DropdownButtonFormField<int>(
          key: const Key('no_proveedor'),
          initialValue: _proveedor,
          isExpanded: true,
          decoration: _deco('Elige el proveedor'),
          style: cf(size: 14, w: FontWeight.w700, color: _tinta),
          items: [
            for (final p in widget.proveedores)
              DropdownMenuItem(value: p['id'] as int, child: Text('${p['nombre']}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: _guardando
              ? null
              : (v) {
                  if (v == _proveedor) return;
                  setState(() => _proveedor = v);
                  _leer(conservarCantidades: true);
                },
        ),
      ]);

  Widget _cajaPago() => _caja('¿Cómo se paga?', [
        Row(children: [
          Expanded(child: _opcion('De contado', !_aCredito, () => setState(() => _aCredito = false), const Key('no_contado'))),
          const SizedBox(width: 8),
          Expanded(child: _opcion('A crédito', _aCredito, () => setState(() => _aCredito = true), const Key('no_credito'))),
        ]),
        if (_aCredito) ...[
          const SizedBox(height: 8),
          InkWell(
            key: const Key('no_vence'),
            onTap: _elegirFecha,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: _borde, width: 1.5)),
              child: Row(children: [
                Text('Pagar antes del ', style: cf(size: 13, color: _gris)),
                Expanded(child: Text(_fecha(_vence), style: cf(size: 13.5, w: FontWeight.w800, color: _tinta))),
                const Icon(Icons.calendar_today_rounded, size: 16, color: _gris),
              ]),
            ),
          ),
        ],
      ]);

  Widget _opcion(String t, bool sel, VoidCallback onTap, Key key) => InkWell(
        key: key,
        onTap: _guardando ? null : onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel ? _verdeFondo : _blanco,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: sel ? _verde : _borde, width: 1.5),
          ),
          child: Text(t, style: cf(size: 13.5, w: FontWeight.w800, color: sel ? _verde : _gris)),
        ),
      );

  Widget _cajaNotas() => _caja('Notas (opcional)', [
        TextField(
          key: const Key('no_notas'),
          controller: _notas,
          maxLines: 1,
          style: cf(size: 13.5, color: _tinta),
          decoration: _deco('Ej.: llega el viernes'),
        ),
      ]);

  Widget _aviso() {
    final t = totalesOrden(_leidas);
    final conProv = _proveedor != null;
    final detalle = !conProv
        ? 'Elige el proveedor y te digo cuáles ya tienes.'
        : t.tienes == 0
            ? 'Ninguno lo reconocí todavía por el código de este proveedor: se revisan al recibir, con calma.'
            : '${t.tienes} ya ${t.tienes == 1 ? 'lo tienes' : 'los tienes'} (los reconocí por el código del proveedor) '
                'y ${t.revisar} ${t.revisar == 1 ? 'está' : 'están'} por revisar: eso se hace al recibir, con calma.';
    return Container(
      key: const Key('no_aviso'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: _verdeFondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: _verdeBorde)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 26, height: 26,
          decoration: const BoxDecoration(color: _verde, shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, size: 17, color: _blanco),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Leí ${t.productos} ${t.productos == 1 ? 'producto' : 'productos'} de la factura.',
                style: cf(size: 14, w: FontWeight.w800, color: _tinta)),
            const SizedBox(height: 2),
            Text(detalle, style: cf(size: 13, color: _gris, h: 1.35)),
            if (_repetidas > 0)
              Text(_repetidas == 1
                  ? '1 línea venía repetida y la sumé con la otra.'
                  : '$_repetidas líneas venían repetidas y las sumé.',
                  style: cf(size: 13, color: _ambar, h: 1.35)),
          ]),
        ),
      ]),
    );
  }

  static const _flex = [1, 9, 3, 4, 3, 3, 1];

  Widget _tabla() {
    final l = _lineas;
    return Container(
      decoration: BoxDecoration(color: _blanco, borderRadius: BorderRadius.circular(14), border: Border.all(color: _borde)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Productos del pedido', style: cf(size: 15, w: FontWeight.w800, color: _tinta)),
                Text('Solo la cantidad se cambia aquí.', style: cf(size: 12.5, color: _gris)),
              ]),
            ),
            OutlinedButton.icon(
              key: const Key('no_agregar'),
              onPressed: _guardando ? null : _agregar,
              icon: const Icon(Icons.add_rounded, size: 17),
              label: Text('Agregar producto', style: cf(size: 13, w: FontWeight.w700, color: _verde)),
              style: OutlinedButton.styleFrom(foregroundColor: _verde, side: const BorderSide(color: _verdeBorde),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            ),
          ]),
        ),
        Container(
          color: _suave,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            for (final (i, t) in ['#', 'Producto (como dice la factura)', 'En inventario', 'Cantidad', 'Costo c/u', 'Subtotal', '']
                .indexed)
              Expanded(
                flex: _flex[i],
                child: Text(t.toUpperCase(), textAlign: i >= 4 ? TextAlign.right : TextAlign.left,
                    style: cf(size: 10.5, w: FontWeight.w800, color: _gris, ls: .5)),
              ),
          ]),
        ),
        const Divider(height: 1, color: _linea),
        Expanded(
          child: l.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        _leyendo
                            ? 'Leyendo la factura…'
                            : 'Todavía no hay productos. Sube la factura en PDF o agrégalos a mano.',
                        textAlign: TextAlign.center,
                        style: cf(size: 13.5, color: _gris)),
                  ),
                )
              : ListView.separated(
                  itemCount: l.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, color: _linea),
                  itemBuilder: (_, i) => _fila(i, l[i]),
                ),
        ),
      ]),
    );
  }

  Widget _fila(int i, LineaOrden p) {
    final (chip, fondo, tinta) = p.loTienes
        ? ('Ya lo tienes', _verdeFondo, _verde)
        : _proveedor == null
            ? ('Sin revisar', _linea, _gris)
            : ('Por revisar', _ambarFondo, _ambar);
    return Container(
      key: Key('no_fila_$i'),
      color: p.cantidad <= 0 || p.costo <= 0 ? _rojoFondo : _blanco,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Expanded(flex: _flex[0], child: Text('${i + 1}', style: cf(size: 12.5, color: _gris3))),
        Expanded(
          flex: _flex[1],
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.nombre, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: cf(size: 13.5, w: FontWeight.w700, color: _tinta)),
            Text([
              if (p.codigo.isNotEmpty) 'Cód. proveedor ${p.codigo}',
              if (p.loTienes && p.producto!['nombre'] != null && '${p.producto!['nombre']}' != p.nombre)
                'En inventario: ${p.producto!['nombre']}',
              if (p.repetido > 1) 'venía ${p.repetido} veces',
              if (_aMano.contains(p)) 'agregado a mano',
            ].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11.5, color: _gris)),
          ]),
        ),
        Expanded(
          flex: _flex[2],
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99)),
              child: Text(chip, style: cf(size: 11.5, w: FontWeight.w800, color: tinta)),
            ),
          ),
        ),
        Expanded(flex: _flex[3], child: Padding(padding: const EdgeInsets.only(right: 12), child: _contador(i, p))),
        Expanded(
          flex: _flex[4],
          child: Text(p.costo > 0 ? pesosCO(p.costo) : 'Sin costo', textAlign: TextAlign.right,
              style: cf(size: 13.5, w: FontWeight.w600, color: p.costo > 0 ? _tinta : _rojo)),
        ),
        Expanded(
          flex: _flex[5],
          child: Text(pesosCO(p.subtotal), textAlign: TextAlign.right,
              style: cf(size: 13.5, w: FontWeight.w800, color: _tinta)),
        ),
        Expanded(
          flex: _flex[6],
          child: Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              key: Key('no_quitar_$i'),
              tooltip: 'Quitar del pedido',
              onPressed: _guardando ? null : () => _quitar(p),
              icon: const Icon(Icons.close_rounded, size: 18, color: _gris3),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _contador(int i, LineaOrden p) {
    final c = _c.putIfAbsent(p, () => TextEditingController(text: _unid(p.cantidad)));
    void poner(double v) {
      final x = v < 0 ? 0.0 : v;
      setState(() => p.cantidad = x);
      final t = _unid(x);
      if (c.text != t) c.text = t;
    }
    Widget boton(String s, VoidCallback f, String k) => InkWell(
          key: Key(k),
          onTap: _guardando ? null : f,
          child: Container(width: 30, alignment: Alignment.center, color: const Color(0xFFF4F6FA),
              child: Text(s, style: cf(size: 16, w: FontWeight.w800, color: _gris))),
        );
    return Container(
      height: 36,
      decoration: BoxDecoration(color: _blanco, borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.cantidad <= 0 ? _rojo : _borde, width: 1.5)),
      clipBehavior: Clip.antiAlias,
      child: Row(children: [
        boton('−', () => poner(p.cantidad - 1), 'no_cant_${i}_menos'),
        Expanded(
          child: TextField(
            key: Key('no_cant_$i'),
            controller: c,
            enabled: !_guardando,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [_Miles()],
            onChanged: (t) => setState(() => p.cantidad = _num(t) ?? 0),
            style: cf(size: 14, w: FontWeight.w800, color: _tinta),
            decoration: const InputDecoration(border: InputBorder.none, isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 9)),
          ),
        ),
        boton('+', () => poner(p.cantidad + 1), 'no_cant_${i}_mas'),
      ]),
    );
  }

  Widget _pie() {
    final t = totalesOrden(_lineas);
    final err = _errorActual;
    final nota = _aCredito
        ? 'A crédito: queda en Cuentas por pagar, vence el ${_fecha(_vence)}.'
        : 'De contado: con qué se paga se elige al recibir.';
    return Container(
      color: _oscuro,
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      child: Row(children: [
        for (final (k, v) in [
          ('Productos', '${t.productos}'),
          ('Unidades', _unid(t.unidades)),
          ('Total del pedido', pesosCO(t.total)),
        ]) ...[
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(k.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w700, color: _oscuroTexto, ls: .6)),
            Text(v, style: cf(size: 18, w: FontWeight.w800, color: k == 'Total del pedido' ? _menta : _blanco)),
          ]),
          const SizedBox(width: 28),
        ],
        Expanded(
          child: Text(_error ?? nota, key: const Key('no_nota_pie'), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: cf(size: 13, w: _error != null ? FontWeight.w700 : FontWeight.w500,
                  color: _error != null ? _ambarBorde : _oscuroTexto)),
        ),
        const SizedBox(width: 14),
        FilledButton(
          key: const Key('no_crear'),
          onPressed: _guardando || err != null ? null : _crear,
          style: FilledButton.styleFrom(
            backgroundColor: _menta, foregroundColor: const Color(0xFF00382A),
            disabledBackgroundColor: const Color(0xFF0F6B4E), disabledForegroundColor: _oscuroTexto,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _guardando
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFF00382A)))
              : Text(err != null ? err.replaceAll(RegExp(r'\.$'), '') : 'Crear orden y sacar PDF',
                  style: cf(size: 15, w: FontWeight.w800, color: err != null ? _oscuroTexto : const Color(0xFF00382A))),
        ),
      ]),
    );
  }
}

/// Agregar a mano un producto que no venía en la factura.
class _AgregarProducto extends StatefulWidget {
  const _AgregarProducto();
  @override
  State<_AgregarProducto> createState() => _AgregarProductoState();
}

class _AgregarProductoState extends State<_AgregarProducto> {
  final _nombre = TextEditingController();
  final _codigo = TextEditingController();
  final _cant = TextEditingController(text: '1');
  final _costo = TextEditingController();

  @override
  void dispose() {
    for (final c in [_nombre, _codigo, _cant, _costo]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _falta {
    if (_nombre.text.trim().isEmpty) return 'Escribe el nombre';
    if ((_num(_cant.text) ?? 0) <= 0) return 'Pon la cantidad';
    if ((_num(_costo.text) ?? 0) <= 0) return 'Pon el costo';
    return null;
  }

  Widget _campo(String label, TextEditingController c, String k, {bool numero = false, String? pista}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: cf(size: 12.5, w: FontWeight.w700, color: _gris)),
          const SizedBox(height: 4),
          TextField(
            key: Key(k),
            controller: c,
            onChanged: (_) => setState(() {}),
            keyboardType: numero ? TextInputType.number : TextInputType.text,
            inputFormatters: numero ? [_Miles()] : null,
            style: cf(size: 14, color: _tinta),
            decoration: InputDecoration(
              hintText: pista,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: _borde, width: 1.5)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: _verde, width: 1.5)),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final falta = _falta;
    return Dialog(
      backgroundColor: _blanco,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Agregar producto', style: cf(size: 17, w: FontWeight.w800, color: _tinta)),
            Text('Si ya lo tienes o es nuevo se decide al recibir.', style: cf(size: 12.5, color: _gris)),
            const SizedBox(height: 16),
            _campo('Nombre (como dice la factura)', _nombre, 'no_a_nombre'),
            const SizedBox(height: 10),
            _campo('Código del proveedor (opcional)', _codigo, 'no_a_codigo'),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _campo('Cantidad', _cant, 'no_a_cant', numero: true)),
              const SizedBox(width: 10),
              Expanded(child: _campo('Costo c/u', _costo, 'no_a_costo', numero: true, pista: '\$')),
            ]),
            const SizedBox(height: 18),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('Cancelar', style: cf(size: 13.5, w: FontWeight.w700, color: _gris)),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('no_a_listo'),
                onPressed: falta != null
                    ? null
                    : () => Navigator.pop(
                        context,
                        LineaOrden(
                          nombre: _nombre.text.trim(),
                          codigo: _codigo.text.trim().toUpperCase(),
                          cantidad: _num(_cant.text) ?? 0,
                          costo: _num(_costo.text) ?? 0,
                        )),
                style: FilledButton.styleFrom(backgroundColor: _verde,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                child: Text(falta ?? 'Agregar', style: cf(size: 13.5, w: FontWeight.w800, color: _blanco)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
