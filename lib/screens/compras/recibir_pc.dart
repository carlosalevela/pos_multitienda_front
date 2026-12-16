// lib/screens/compras/recibir_pc.dart
//
// Recibir mercancía en el computador: una sola pantalla. A la izquierda la
// factura PDF del proveedor abierta; a la derecha una tarjeta plegable por
// producto con 3 preguntas (① cuántos llegaron ② a cuánto lo vendes ③ a
// dónde va); abajo los totales, el pago y Confirmar. Las reglas son las
// mismas del celular (movil/recibir_reglas.dart).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../../models/cuenta_bancaria.dart';
import '../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../clientes/widgets/clientes_movil.dart' show cf;
import 'movil/compras_reglas.dart';
import 'movil/orden_movil.dart' show FormaPago;
import 'movil/recibir_movil.dart' show ComparacionFactura;
import 'movil/recibir_reglas.dart';

const _bg = Color(0xFFF4F6FA);
const _borde = Color(0xFFE1E5EB);
const _suave = Color(0xFFFAFBFC);
const _tinta = Color(0xFF0F1A14);
const _gris = Color(0xFF5B6170);
const _gris2 = Color(0xFF8A90A0);
const _verde = Color(0xFF059669);
const _verdeOs = Color(0xFF065F46);
const _verdeFondo = Color(0xFFECFDF5);
const _verdeBorde = Color(0xFFA7F3D0);
const _ambar = Color(0xFF92400E);
const _ambarFondo = Color(0xFFFEF3C7);
const _ambarBorde = Color(0xFFFCD34D);
const _ambarSuave = Color(0xFFFFFBEB);
const _bod = Color(0xFF7C2D12);
const _bodFondo = Color(0xFFFFF7ED);
const _bodBorde = Color(0xFFFED7AA);
const _bodBarra = Color(0xFFC2410C);
const _azul = Color(0xFF075985);
const _azulFondo = Color(0xFFE0F2FE);
const _rojo = Color(0xFFB91C1C);
const _oscuro = Color(0xFF0F1A14);
const _mesa = Color(0xFF525866);
const _coloresTienda = [Color(0xFF0E7490), Color(0xFF4F46E5), Color(0xFF0D9488), Color(0xFF7C3AED),
    Color(0xFF2563EB), Color(0xFFBE185D)];

String _miles(num v) => v.round().toString()
    .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.');
String _unid(double v) => v == v.roundToDouble() ? _miles(v) : v.toStringAsFixed(1).replaceAll('.', ',');
double? _pesos(String t) {
  final d = t.replaceAll(RegExp(r'[^\d]'), '');
  return d.isEmpty ? null : double.tryParse(d);
}
double? _cant(String t) {
  final d = t.replaceAll('.', '').replaceAll(',', '.').replaceAll(RegExp(r'[^\d.]'), '');
  return d.isEmpty ? null : double.tryParse(d);
}

/// Hay que mirarla: algo distinto a la orden, sin precio o el reparto no cuadra.
bool porRevisar(LineaRecibo l) =>
    etiquetaDiferencia(l) != null || (l.llego && (l.venta <= 0 || l.repartido != l.cantidad));

class RecibirPc extends StatefulWidget {
  final Map<String, dynamic> orden;
  final bool manejaMayoreo;
  final List<CuentaBancaria> cuentas;
  final bool cajaAbierta;
  final DateTime hoy;

  /// Elige el PDF y lo sube. (comparación, error); los dos null si no eligió.
  final Future<(ComparacionFactura?, String?)> Function()? onSubirFactura;

  /// La comparación de la factura que ya tenía la orden.
  final Future<ComparacionFactura?> Function()? onCompararFactura;

  /// Los bytes del PDF, para verlo al lado.
  final Future<List<int>?> Function()? onBytesFactura;

  /// Abrirlo en el visor de PDF del computador.
  final VoidCallback? onAbrirFactura;

  /// null si se recibió; si no, el error.
  final Future<String?> Function(Map<String, dynamic> cuerpo) onConfirmar;

  /// Para las pruebas: cómo se dibuja el PDF (por defecto, las páginas).
  final Widget Function(Uint8List bytes)? visorPdf;

  const RecibirPc({super.key, required this.orden, required this.manejaMayoreo, required this.cuentas,
      required this.cajaAbierta, required this.hoy, required this.onConfirmar, this.onSubirFactura,
      this.onCompararFactura, this.onBytesFactura, this.onAbrirFactura, this.visorPdf});

  @override
  State<RecibirPc> createState() => _RecibirPcState();
}

class _RecibirPcState extends State<RecibirPc> {
  late final List<LineaRecibo> _l = lineasDeOrden(widget.orden);
  late final List<Destino> _dest = destinosDe(widget.orden);
  final Map<String, TextEditingController> _c = {};
  final _buscar = TextEditingController();

  Map<String, dynamic>? _factura;
  ResumenFactura? _res;
  bool _leida = true;
  List<Map> _comparacion = const [];
  int _sinEmparejar = 0;
  Uint8List? _bytes;
  bool _cargandoPdf = false;
  bool _subiendo = false;

  late Set<String> _abiertas = {for (final l in _l) if (porRevisar(l)) l.id};
  bool _soloRevisar = false;
  final Set<String> _editCosto = {};
  final Set<String> _editPct = {};
  final Set<String> _conMayoreo = {};
  String? _hover;

  late Map<String, dynamic> _pago = {
    'metodo_pago': 'transferencia',
    if (widget.cuentas.length == 1) 'cuenta_bancaria': widget.cuentas.first.id,
    'fecha': _fechaIso(widget.hoy),
    'de_caja': false,
  };
  bool _guardando = false;
  String? _error;

  Map get _o => widget.orden;
  bool get _contado => !esCredito(_o);
  bool get _parcial => _o['estado'] == 'parcial';

  static String _fechaIso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    final f = _o['factura'];
    if (f is Map) {
      _factura = Map<String, dynamic>.from(f);
      if (widget.onCompararFactura != null) _comparar();
      _cargarPdf();
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _buscar.dispose();
    super.dispose();
  }

  // ── Factura ────────────────────────────────────────────────

  Future<void> _cargarPdf() async {
    if (widget.onBytesFactura == null) return;
    setState(() => _cargandoPdf = true);
    final b = await widget.onBytesFactura!();
    if (!mounted) return;
    setState(() {
      _cargandoPdf = false;
      _bytes = b == null ? null : Uint8List.fromList(b);
    });
  }

  Future<void> _comparar() async {
    setState(() => _subiendo = true);
    final comp = await widget.onCompararFactura!();
    if (!mounted) return;
    setState(() {
      _subiendo = false;
      if (comp != null) _aplicar(comp);
    });
  }

  void _aplicar(ComparacionFactura comp) {
    if (comp['factura'] is Map) _factura = Map<String, dynamic>.from(comp['factura'] as Map);
    _leida = comp['leida'] == true;
    _comparacion = [for (final c in (comp['comparacion'] as List? ?? const [])) c as Map];
    _sinEmparejar = (comp['sin_emparejar'] as List? ?? const []).length;
    _res = _leida ? aplicarFactura(_o, _l, comp) : null;
    _abiertas = {for (final l in _l) if (porRevisar(l)) l.id};
    _sincronizar();
  }

  Future<void> _subir() async {
    if (widget.onSubirFactura == null) return;
    setState(() {
      _subiendo = true;
      _error = null;
    });
    final (comp, err) = await widget.onSubirFactura!();
    if (!mounted) return;
    setState(() {
      _subiendo = false;
      _error = err;
      if (comp != null) _aplicar(comp);
    });
    if (comp != null) _cargarPdf();
  }

  // ── Campos ─────────────────────────────────────────────────

  TextEditingController _ctl(String k, String v) => _c.putIfAbsent(k, () => TextEditingController(text: v));

  void _poner(String k, String v) {
    final c = _c[k];
    if (c != null && c.text != v) c.text = v;
  }

  /// Después de cambios que no escribió la persona (factura, % a todos...).
  void _sincronizar({String? menos}) {
    for (final l in _l) {
      void p(String k, String v) {
        if (k != menos) _poner(k, v);
      }
      p('cant_${l.id}', _unid(l.cantidad));
      p('costo_${l.id}', _miles(l.costo));
      p('venta_${l.id}', _miles(l.venta));
      p('pct_${l.id}', '${l.ganancia.round()}');
      p('may_${l.id}', l.mayoreo == null ? '' : _miles(l.mayoreo!));
      for (final d in _dest) {
        p('rep_${l.id}_${d.clave}', _unid(l.reparto[d.clave] ?? 0));
      }
    }
  }

  void _cambio(VoidCallback f, {String? menos}) => setState(() {
        f();
        _error = null;
        _sincronizar(menos: menos);
      });

  // ── Confirmar ──────────────────────────────────────────────

  String? get _problema => errorLlego(_l) ?? errorPrecios(_l) ?? errorReparto(_l);

  Future<void> _confirmar() async {
    final e = _problema;
    if (e != null) return setState(() => _error = e);
    final t = totales(_l);
    final pagaAhora = _contado && t.pagas > 0;
    if (pagaAhora && _pago['metodo_pago'] == 'transferencia' && widget.cuentas.isNotEmpty &&
        _pago['cuenta_bancaria'] == null) {
      setState(() => _error = 'Elige de qué cuenta salió el pago.');
      return _elegirPago();
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final err = await widget.onConfirmar(cuerpoRecibir(_l,
        manejaMayoreo: widget.manejaMayoreo, pago: pagaAhora ? _pago : null));
    if (mounted) {
      setState(() {
        _guardando = false;
        _error = err;
      });
    }
  }

  Future<void> _elegirPago() async {
    var pago = Map<String, dynamic>.from(_pago);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Cómo le pagaste al proveedor?', style: cf(size: 16, w: FontWeight.w800)),
        content: SizedBox(
          width: 400,
          child: FormaPago(cuentas: widget.cuentas, cajaAbierta: widget.cajaAbierta, hoy: widget.hoy,
              inicial: _pago, onCambio: (p) => pago = p),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: _verde), child: const Text('Listo')),
        ],
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        _pago = pago;
        if (_error == 'Elige de qué cuenta salió el pago.') _error = null;
      });
    }
  }

  Future<void> _otroPorcentaje() async {
    final c = TextEditingController();
    final pct = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ganancia para todos', style: cf(size: 16, w: FontWeight.w800)),
        content: TextField(
          controller: c, autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(suffixText: '%', hintText: 'Ej. 60'),
          onSubmitted: (t) => Navigator.pop(ctx, double.tryParse(t)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, double.tryParse(c.text)),
              style: FilledButton.styleFrom(backgroundColor: _verde), child: const Text('Aplicar')),
        ],
      ),
    );
    c.dispose();
    if (pct != null) _cambio(() => gananciaATodos(_l, pct));
  }

  // ── Pantalla ───────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: Column(children: [
        _arriba(),
        Expanded(
          child: LayoutBuilder(builder: (ctx, bc) {
            final ancho = bc.maxWidth >= 1000;
            if (!ancho) return _principal(facturaArriba: true);
            final izq = _factura != null ? (bc.maxWidth * .34).clamp(320.0, 560.0) : 290.0;
            return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(width: izq, child: _factura != null ? _visor() : _subirPanel()),
              Expanded(child: _principal()),
            ]);
          }),
        ),
        _pie(),
      ]),
    );
  }

  // ── Arriba ─────────────────────────────────────────────────

  Widget _arriba() {
    final difs = _l.where((l) => etiquetaDiferencia(l) != null).length;
    final sinPrecio = _l.any((l) => l.llego && l.venta <= 0);
    final repMal = errorReparto(_l) != null;
    final cred = esCredito(_o);
    final vence = DateTime.tryParse('${_o['fecha_vencimiento'] ?? ''}');
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 20, 12),
      child: Row(children: [
        OutlinedButton.icon(
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_rounded, size: 17),
          label: Text('Órdenes', style: cf(size: 13, w: FontWeight.w700, color: _gris)),
          style: OutlinedButton.styleFrom(foregroundColor: _gris, side: const BorderSide(color: _borde),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_parcial ? 'Recibir lo que falta de' : 'Recibir'} ${_o['numero_orden'] ?? ''} · '
                '${_o['proveedor_nombre'] ?? ''}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: cf(size: 18, w: FontWeight.w800, color: _oscuro)),
            const SizedBox(height: 3),
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('${_l.length} ${_l.length == 1 ? 'producto' : 'productos'}'
                  '${_o['empleado_nombre'] != null ? ' · pedida por ${_o['empleado_nombre']}' : ''}',
                  style: cf(size: 12.5, color: _gris)),
              _chip(cred ? 'A crédito${vence != null ? ' · vence ${vence.day}/${vence.month}' : ''}' : 'De contado',
                  cred ? const Color(0xFFEDE9FE) : _ambarFondo, cred ? const Color(0xFF5B21B6) : _ambar),
              if (_parcial) _chip('Ya llegó una parte', _azulFondo, _azul),
            ]),
          ]),
        ),
        const SizedBox(width: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          _revision(_factura != null, _factura != null ? 'Factura subida' : 'Sin factura', mal: _factura == null),
          _revision(difs == 0, difs == 0 ? 'Todo cuadra' : '$difs con diferencias', mal: difs > 0),
          _revision(!sinPrecio, 'Precios', mal: sinPrecio),
          _revision(!repMal, 'Reparto', mal: repMal),
        ]),
      ]),
    );
  }

  Widget _chip(String t, Color fondo, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99)),
        child: Text(t, style: cf(size: 11.5, w: FontWeight.w700, color: color)),
      );

  Widget _revision(bool ok, String t, {bool mal = false}) {
    final (fondo, borde, color) = ok
        ? (_verdeFondo, _verdeBorde, _verdeOs)
        : mal ? (_ambarSuave, _ambarBorde, _ambar) : (_suave, _borde, _gris);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: fondo, border: Border.all(color: borde),
          borderRadius: BorderRadius.circular(9)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 18, height: 18,
          decoration: BoxDecoration(color: ok ? _verde : _ambarBorde, shape: BoxShape.circle),
          child: Icon(ok ? Icons.check_rounded : Icons.priority_high_rounded, size: 12,
              color: ok ? Colors.white : _ambar),
        ),
        const SizedBox(width: 6),
        Text(t, style: cf(size: 12, w: FontWeight.w700, color: color)),
      ]),
    );
  }

  // ── Izquierda: factura ─────────────────────────────────────

  Widget _subirPanel() => Container(
        decoration: const BoxDecoration(color: Colors.white, border: Border(right: BorderSide(color: _borde))),
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(child: _subirTarjeta()),
      );

  Widget _subirTarjeta() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: _verdeFondo, borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _verdeBorde, width: 1.5)),
          child: Column(children: [
            Container(
              width: 44, height: 44, alignment: Alignment.center,
              decoration: BoxDecoration(color: const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(10)),
              child: Text('PDF', style: cf(size: 11, w: FontWeight.w800, color: _rojo)),
            ),
            const SizedBox(height: 8),
            Text('Sube la factura del proveedor', textAlign: TextAlign.center,
                style: cf(size: 13.5, w: FontWeight.w800, color: _verdeOs)),
            const SizedBox(height: 4),
            Text('Queda guardada con la orden, se abre aquí al lado y se compara sola con lo que pediste.',
                textAlign: TextAlign.center, style: cf(size: 12, color: _gris, h: 1.4)),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _subiendo || widget.onSubirFactura == null ? null : _subir,
              style: FilledButton.styleFrom(backgroundColor: _verde,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              icon: _subiendo
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(_subiendo ? 'Leyendo…' : 'Buscar PDF…',
                  style: cf(size: 13, w: FontWeight.w800, color: Colors.white)),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: _ambarFondo, borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _ambarBorde)),
          child: Text('Sin factura: escribe tú lo que llegó y su costo. Puedes subirla después desde la orden.',
              style: cf(size: 12, color: _ambar, h: 1.4)),
        ),
      ]);

  Widget _visor() {
    final f = _factura!;
    final Widget hoja;
    if (_bytes != null) {
      hoja = widget.visorPdf?.call(_bytes!) ??
          PdfPreview(
            build: (_) async => _bytes!,
            useActions: false,
            allowPrinting: false,
            allowSharing: false,
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
            maxPageWidth: 760,
            scrollViewDecoration: const BoxDecoration(color: _mesa),
          );
    } else {
      hoja = Center(
        child: _cargandoPdf
            ? const CircularProgressIndicator(color: Colors.white)
            : Text('No se pudo mostrar el PDF aquí.\nÁbrelo aparte.', textAlign: TextAlign.center,
                style: cf(size: 12.5, color: Colors.white70)),
      );
    }
    return Container(
      color: _mesa,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: const Color(0xFF3F4451),
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          child: Row(children: [
            Expanded(
              child: Text('${f['nombre'] ?? 'Factura'}${f['size_kb'] != null ? ' · ${f['size_kb']} KB' : ''}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: cf(size: 12, w: FontWeight.w700, color: const Color(0xFFD1FAE5))),
            ),
            if (widget.onAbrirFactura != null) _botonOscuro('Abrir aparte', widget.onAbrirFactura!),
            if (widget.onSubirFactura != null) _botonOscuro(_subiendo ? 'Leyendo…' : 'Cambiar', _subiendo ? null : _subir),
          ]),
        ),
        Expanded(flex: 3, child: hoja),
        Flexible(flex: 2, child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: _resumenFactura(),
        )),
      ]),
    );
  }

  Widget _botonOscuro(String t, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(backgroundColor: _mesa, foregroundColor: Colors.white,
              minimumSize: const Size(0, 30), padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7))),
          child: Text(t, style: cf(size: 11.5, w: FontWeight.w700, color: Colors.white)),
        ),
      );

  Widget _resumenFactura() {
    final r = _res;
    final totalOrden = _l.fold<double>(0, (a, l) => a + l.pendiente * l.costoOrden);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_subiendo && r == null)
          Text('Leyendo la factura…', style: cf(size: 12.5, color: _gris))
        else if (!_leida)
          Text('No pudimos leer los productos de este PDF. Queda guardado con la orden; '
              'escribe tú lo que llegó.', style: cf(size: 12, color: _ambar, h: 1.4))
        else if (r != null) ...[
          Row(children: [
            Icon(r.diferencias.isEmpty ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                size: 17, color: r.diferencias.isEmpty ? _verde : _ambar),
            const SizedBox(width: 6),
            Expanded(child: Text(
                r.diferencias.isEmpty
                    ? 'Todo cuadra con la orden'
                    : '${r.diferencias.length} con diferencias'
                        '${r.iguales > 0 ? ' · ${r.iguales} ${r.iguales == 1 ? 'igual' : 'iguales'}' : ''}',
                style: cf(size: 12.5, w: FontWeight.w800))),
          ]),
          if (_comparacion.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('LO QUE DICE LA FACTURA', style: cf(size: 10, w: FontWeight.w800, color: _verdeOs, ls: .8)),
            const SizedBox(height: 4),
            for (final c in _comparacion) _lineaFactura(c),
          ],
          if (_sinEmparejar > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('$_sinEmparejar ${_sinEmparejar == 1 ? 'línea de la factura no está' : 'líneas de la factura no están'} '
                  'en la orden.', style: cf(size: 11.5, color: _ambar)),
            ),
        ],
        const SizedBox(height: 8),
        _filaDato('Total de la orden', pesosCO(totalOrden)),
        if (r?.total != null)
          _filaDato('Total de la factura', pesosCO(r!.total!),
              color: (r.total! - totalOrden).abs() < 1 ? _tinta : _ambar),
        if (r != null && r.diferencias.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Ya puse en las tarjetas lo que dice la factura. Revisa lo amarillo.',
                style: cf(size: 11.5, color: _gris)),
          ),
      ]),
    );
  }

  Widget _lineaFactura(Map c) {
    final id = '${c['detalle_id']}';
    final marcada = _hover == id;
    final coincide = c['coincide'] == true;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: marcada ? const Color(0xFFBBF7D0) : coincide ? null : _ambarSuave,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(children: [
        Expanded(child: Text('${c['nombre_factura'] ?? c['producto'] ?? ''}', maxLines: 1,
            overflow: TextOverflow.ellipsis, style: cf(size: 11.5, w: FontWeight.w600))),
        Text('${_unid(numDe(c['cantidad']))} × ${pesosCO(numDe(c['costo']))}',
            style: cf(size: 11.5, color: coincide ? _gris : _ambar, w: FontWeight.w700)),
      ]),
    );
  }

  Widget _filaDato(String t, String v, {Color color = _tinta}) => Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(children: [
          Expanded(child: Text(t, style: cf(size: 12.5, color: _gris))),
          Text(v, style: cf(size: 12.5, w: FontWeight.w800, color: color)),
        ]),
      );

  // ── Derecha: productos ─────────────────────────────────────

  Widget _principal({bool facturaArriba = false}) {
    final q = _buscar.text.trim().toLowerCase();
    final visibles = [
      for (final l in _l)
        if ((!_soloRevisar || porRevisar(l)) &&
            (q.isEmpty || l.nombre.toLowerCase().contains(q) ||
                '${l.detalle['codigo_barras_input'] ?? l.detalle['producto_codigo'] ?? ''}'.contains(q)))
          l,
    ];
    final nRev = _l.where(porRevisar).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        if (facturaArriba) ...[
          if (_factura == null) _subirTarjeta() else _resumenFactura(),
          const SizedBox(height: 12),
        ],
        if (_parcial)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text('Ya llegó una parte de esta orden. Aquí recibes lo que falta.',
                style: cf(size: 12.5, color: _azul, w: FontWeight.w700)),
          ),
        _atajos(),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('${_l.length} ${_l.length == 1 ? 'producto' : 'productos'} · '
              '${nRev == 0 ? 'todos listos' : '$nRev por revisar'}',
              style: cf(size: 13, w: FontWeight.w800)),
          const SizedBox(width: 12),
          _boton('Ver solo lo que hay que revisar', () => setState(() => _soloRevisar = !_soloRevisar),
              activo: _soloRevisar),
          _boton('Abrir todos', () => setState(() => _abiertas = {for (final l in _l) l.id})),
          _boton('Cerrar todos', () => setState(() => _abiertas = {})),
        ]),
        const SizedBox(height: 12),
        if (visibles.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_soloRevisar ? 'Nada por revisar: todo está listo.' : 'Ningún producto con ese nombre.',
                textAlign: TextAlign.center, style: cf(size: 13, color: _gris)),
          ),
        for (final l in visibles) ...[_tarjeta(l), const SizedBox(height: 12)],
        Text('Lo de la bodega se pasa luego a las tiendas con Transferir, en Inventario. '
            'El precio queda en el producto para todas las tiendas.',
            style: cf(size: 12, color: _gris, h: 1.5)),
      ],
    );
  }

  Widget _atajos() => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Atajos para todos:', style: cf(size: 12, w: FontWeight.w700, color: _gris)),
            for (final p in const [30, 50, 80, 100])
              _boton(p == 30 ? 'Ganar 30 %' : '$p %', () => _cambio(() => gananciaATodos(_l, p.toDouble()))),
            _boton('Otro %', _otroPorcentaje),
            Container(width: 1, height: 24, color: _borde, margin: const EdgeInsets.symmetric(horizontal: 4)),
            _boton('Repartir como en la orden', () => _cambio(() => comoEnLaOrden(_o, _l))),
            _boton('Todo a la bodega', () => _cambio(() => todoABodega(_l)), bodega: true),
            SizedBox(
              width: 220, height: 36,
              child: TextField(
                controller: _buscar,
                onChanged: (_) => setState(() {}),
                style: cf(size: 13),
                decoration: InputDecoration(
                  isDense: true, hintText: 'Buscar producto o código…',
                  hintStyle: cf(size: 12.5, color: _gris2),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _gris2),
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9),
                      borderSide: const BorderSide(color: _borde)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9),
                      borderSide: const BorderSide(color: _verde)),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Text.rich(TextSpan(style: cf(size: 11.5, color: _gris2), children: [
            const TextSpan(text: 'Cada producto tiene 3 preguntas: '),
            TextSpan(text: '1. cuántos llegaron', style: cf(size: 11.5, w: FontWeight.w800, color: _gris)),
            const TextSpan(text: ', '),
            TextSpan(text: '2. a cuánto lo vendes', style: cf(size: 11.5, w: FontWeight.w800, color: _gris)),
            const TextSpan(text: ' y '),
            TextSpan(text: '3. a dónde va', style: cf(size: 11.5, w: FontWeight.w800, color: _gris)),
            const TextSpan(text: '. Lo que está en recuadro se puede cambiar; lo demás es solo para que lo veas.'),
          ])),
        ]),
      );

  Widget _boton(String t, VoidCallback onTap, {bool activo = false, bool bodega = false}) => SizedBox(
        height: 36,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            backgroundColor: activo ? _verdeFondo : bodega ? _bodFondo : Colors.white,
            side: BorderSide(color: activo ? _verde : bodega ? _bodBorde : _borde),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
          child: Text(t, style: cf(size: 12.5, w: FontWeight.w700,
              color: activo ? _verdeOs : bodega ? _bod : _tinta)),
        ),
      );

  // ── Tarjeta de un producto ─────────────────────────────────

  Color _colorDestino(Destino d) {
    if (d.bodega) return _bodBarra;
    final i = _dest.where((x) => !x.bodega).toList().indexOf(d);
    return _coloresTienda[i % _coloresTienda.length];
  }

  String _estado(LineaRecibo l) {
    if (!l.llego) return l.noLlega ? 'No va a llegar' : 'No llegó: llega después';
    if (l.venta <= 0) return 'Falta el precio';
    return textoReparto(l) ?? 'Listo';
  }

  Widget _tarjeta(LineaRecibo l) {
    final dif = etiquetaDiferencia(l);
    final abierta = _abiertas.contains(l.id);
    final est = _estado(l);
    final ok = est == 'Listo';
    final cod = '${l.detalle['codigo_barras_input'] ?? l.detalle['producto_codigo'] ?? ''}';
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = l.id),
      onExit: (_) => setState(() => _hover = null),
      child: Container(
        key: ValueKey('tarjeta_${l.id}'),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: dif != null ? _ambarBorde : _borde)),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Material(
            color: dif != null ? _ambarSuave : Colors.white,
            child: InkWell(
              onTap: () => setState(() => abierta ? _abiertas.remove(l.id) : _abiertas.add(l.id)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 16, 11),
                child: Row(children: [
                  AnimatedRotation(
                    turns: abierta ? .25 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      width: 26, height: 26,
                      decoration: BoxDecoration(color: _suave, borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _borde)),
                      child: const Icon(Icons.chevron_right_rounded, size: 18, color: _gris),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Text(l.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: cf(size: 15, w: FontWeight.w800)),
                  ),
                  if (cod.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(cod, style: cf(size: 12, color: _gris2)),
                  ],
                  if (l.nuevo) ...[const SizedBox(width: 8), _tag('Producto nuevo', _azulFondo, _azul)],
                  if (dif != null) ...[const SizedBox(width: 8), _tag(dif, _ambarFondo, _ambar)],
                  const SizedBox(width: 10),
                  Expanded(child: abierta ? const SizedBox() : _resumen(l)),
                  const SizedBox(width: 10),
                  Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, size: 16,
                      color: ok ? _verde : !l.llego ? _gris : _rojo),
                  const SizedBox(width: 4),
                  Text(est, style: cf(size: 12, w: FontWeight.w800,
                      color: ok ? _verde : !l.llego ? _gris : _rojo)),
                ]),
              ),
            ),
          ),
          if (abierta) ...[
            const Divider(height: 1, color: _borde),
            LayoutBuilder(builder: (ctx, bc) {
              final cols = [_colLlego(l), _colPrecio(l), _colReparto(l)];
              if (bc.maxWidth < 820) {
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var i = 0; i < cols.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: _borde),
                    cols[i],
                  ],
                ]);
              }
              return IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 9, child: cols[0]),
                  const VerticalDivider(width: 1, color: _borde),
                  Expanded(flex: 13, child: cols[1]),
                  const VerticalDivider(width: 1, color: _borde),
                  Expanded(flex: 11, child: cols[2]),
                ]),
              );
            }),
          ],
        ]),
      ),
    );
  }

  Widget _tag(String t, Color fondo, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: cf(size: 10.5, w: FontWeight.w700, color: color)),
      );

  Widget _resumen(LineaRecibo l) {
    Widget r(String t, {bool bodega = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: bodega ? _bodFondo : _suave, borderRadius: BorderRadius.circular(7),
              border: Border.all(color: bodega ? _bodBorde : _borde)),
          child: Text(t, style: cf(size: 12, color: bodega ? _bod : _gris, w: FontWeight.w600)),
        );
    return Align(
      alignment: Alignment.centerLeft,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          r('Llegaron ${_unid(l.cantidad)} de ${_unid(l.pendiente)}'),
          if (l.llego) ...[
            const SizedBox(width: 6),
            r('${pesosCO(l.costo)} → ${pesosCO(l.venta)} · ${l.ganancia.round()} %'),
            for (final d in _dest)
              if ((l.reparto[d.clave] ?? 0) > 0) ...[
                const SizedBox(width: 6),
                r('${d.bodega ? 'Bodega' : d.nombre} ${_unid(l.reparto[d.clave]!)}', bodega: d.bodega),
              ],
          ],
        ]),
      ),
    );
  }

  Widget _pregunta(int n, String t, Color color) => Row(children: [
        Container(
          width: 20, height: 20, alignment: Alignment.center,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Text('$n', style: cf(size: 11, w: FontWeight.w800, color: Colors.white)),
        ),
        const SizedBox(width: 7),
        Text(t.toUpperCase(), style: cf(size: 11, w: FontWeight.w800, color: color, ls: .7)),
      ]);

  Widget _linea(String etiqueta, List<Widget> hijos) => Padding(
        padding: const EdgeInsets.only(top: 9),
        child: Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: 92, child: Text(etiqueta, style: cf(size: 13.5, color: _gris))),
          ...hijos,
        ]),
      );

  Widget _col(List<Widget> hijos) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: hijos),
      );

  /// − [campo] +
  Widget _paso(String clave, double valor, {required ValueChanged<double> onValor, Color? borde, Color? fondo,
      Color? color, double ancho = 52}) {
    void sumar(double d) {
      final v = valor + d < 0 ? 0.0 : valor + d;
      _cambio(() => onValor(v));
    }

    Widget b(IconData i, double d) => InkWell(
          onTap: () => sumar(d),
          child: Container(width: 30, height: 34, color: _suave,
              child: Icon(i, size: 16, color: _gris)),
        );
    return Container(
      decoration: BoxDecoration(color: fondo ?? Colors.white, borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borde ?? _borde, width: 1.5)),
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        b(Icons.remove_rounded, -1),
        SizedBox(
          width: ancho,
          child: TextField(
            key: ValueKey(clave),
            controller: _ctl(clave, _unid(valor)),
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
            onChanged: (t) => _cambio(() => onValor(_cant(t) ?? 0), menos: clave),
            style: cf(size: 14, w: FontWeight.w800, color: color ?? _tinta),
            decoration: const InputDecoration(isDense: true, border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 8)),
          ),
        ),
        b(Icons.add_rounded, 1),
      ]),
    );
  }

  /// $ [campo]
  Widget _precio(String clave, String inicial, {required ValueChanged<String> onCambio, bool chico = false,
      String prefijo = r'$', double? ancho}) => Container(
        width: ancho ?? (chico ? 120 : 140),
        height: chico ? 34 : 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10),
            border: Border.all(color: chico ? _borde : _verdeBorde, width: 1.5)),
        child: Row(children: [
          Text(prefijo, style: cf(size: 13, w: FontWeight.w700, color: _gris2)),
          const SizedBox(width: 4),
          Expanded(
            child: TextField(
              key: ValueKey(clave),
              controller: _ctl(clave, inicial),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
              onChanged: onCambio,
              style: cf(size: chico ? 13.5 : 15, w: FontWeight.w800),
              decoration: const InputDecoration(isDense: true, border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 8)),
            ),
          ),
        ]),
      );

  Widget _enlace(String t, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Text(t, style: cf(size: 12, w: FontWeight.w700, color: _verdeOs)
            .copyWith(decoration: TextDecoration.underline)),
      );

  // ① ¿Cuántos llegaron?
  Widget _colLlego(LineaRecibo l) {
    final distinta = l.cantidad != l.pendiente;
    return _col([
      _pregunta(1, '¿Cuántos llegaron?', _azul),
      _linea(_parcial ? 'Faltaban' : 'Pediste',
          [Text(_unid(l.pendiente), style: cf(size: 14, w: FontWeight.w800))]),
      _linea('Llegaron', [
        _paso('cant_${l.id}', l.cantidad,
            borde: distinta ? _ambarBorde : null, fondo: distinta ? _ambarFondo : null,
            color: distinta ? _ambar : null,
            onValor: (v) => cambiarCantidad(_o, l, v)),
      ]),
      if (l.falta > 0) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
          decoration: BoxDecoration(color: _ambarSuave, borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _ambarBorde)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Faltan ${_unid(l.falta)}. ¿Qué pasa con ${l.falta == 1 ? 'ella' : 'ellos'}?',
                style: cf(size: 12.5, w: FontWeight.w800, color: _ambar)),
            _opcionFalta(l, false, 'Llegan después', 'La orden queda abierta como «Llegó en parte».'),
            _opcionFalta(l, true, 'No van a llegar', 'Se quitan de la orden.'),
          ]),
        ),
      ],
    ]);
  }

  Widget _opcionFalta(LineaRecibo l, bool noLlega, String t, String sub) => InkWell(
        onTap: () => _cambio(() => l.noLlega = noLlega),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(l.noLlega == noLlega ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                size: 18, color: l.noLlega == noLlega ? _verde : _gris2),
            const SizedBox(width: 7),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: cf(size: 12.5, w: FontWeight.w700)),
              Text(sub, style: cf(size: 11.5, color: _gris)),
            ])),
          ]),
        ),
      );

  // ② ¿A cuánto lo vendes?
  Widget _colPrecio(LineaRecibo l) {
    if (!l.llego) {
      return _col([
        _pregunta(2, '¿A cuánto lo vendes?', _verde),
        const SizedBox(height: 10),
        Text('No llegó: el precio queda como está.', style: cf(size: 12.5, color: _gris2)),
      ]);
    }
    final gan = l.venta - l.costo;
    final pct = l.ganancia;
    final subio = costoSubio(l);
    final editCosto = _editCosto.contains(l.id);
    final editPct = _editPct.contains(l.id);
    final may = widget.manejaMayoreo;
    return _col([
      _pregunta(2, '¿A cuánto lo vendes?', _verde),
      _linea('Te cuesta', [
        if (editCosto)
          _precio('costo_${l.id}', _miles(l.costo), chico: true,
              onCambio: (t) => _cambio(() => l.costo = _pesos(t) ?? 0, menos: 'costo_${l.id}'))
        else
          Text.rich(TextSpan(children: [
            TextSpan(text: pesosCO(l.costo), style: cf(size: 14, w: FontWeight.w800)),
            TextSpan(text: ' c/u', style: cf(size: 12, color: _gris2)),
          ])),
        if (l.costo != l.costoOrden)
          Text('${pesosCO(l.costoOrden)} en la orden', style: cf(size: 12, color: _gris2)
              .copyWith(decoration: TextDecoration.lineThrough)),
        if (!editCosto) _enlace('cambiar', () => setState(() => _editCosto.add(l.id))),
      ]),
      _linea('Lo vendes a', [
        _precio('venta_${l.id}', _miles(l.venta),
            onCambio: (t) => _cambio(() => l.venta = _pesos(t) ?? 0, menos: 'venta_${l.id}')),
        if (l.ventaAnterior > 0)
          Text(l.venta == l.ventaAnterior ? '(el mismo de antes)' : 'antes ${pesosCO(l.ventaAnterior)}',
              style: cf(size: 12, color: _gris2)),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text.rich(TextSpan(style: cf(size: 13), children: gan < 0
            ? [
                const TextSpan(text: 'Pierdes '),
                TextSpan(text: pesosCO(-gan), style: cf(size: 13, w: FontWeight.w800, color: _rojo)),
                const TextSpan(text: ' por cada uno'),
              ]
            : [
                const TextSpan(text: 'Ganas '),
                TextSpan(text: pesosCO(gan), style: cf(size: 13, w: FontWeight.w800, color: _verdeOs)),
                const TextSpan(text: ' por cada uno · '),
                TextSpan(text: '${pct.round()} %', style: cf(size: 13, w: FontWeight.w800, color: _verdeOs)),
              ])),
        if (editPct)
          _precio('pct_${l.id}', '${pct.round()}', chico: true, prefijo: '%', ancho: 90,
              onCambio: (t) => _cambio(() => l.venta = precioConGanancia(l.costo, _pesos(t) ?? 0),
                  menos: 'pct_${l.id}'))
        else
          _enlace('poner %', () => setState(() => _editPct.add(l.id))),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(
          value: (pct.abs() / 200).clamp(.03, 1.0),
          minHeight: 7,
          backgroundColor: _borde,
          color: gan < 0 ? _rojo : _verde,
        ),
      ),
      if (subio != null) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          decoration: BoxDecoration(color: _verdeFondo, borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _verdeBorde)),
          child: Row(children: [
            Expanded(child: Text('El costo subió. Antes ganabas ${subio.$1.round()} %; para ganar igual, '
                'véndelo a ${pesosCO(subio.$2)}.', style: cf(size: 12, color: _verdeOs, h: 1.35))),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => _cambio(() => l.venta = subio.$2),
              style: FilledButton.styleFrom(backgroundColor: _verde, minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
              child: Text('Usar ${pesosCO(subio.$2)}', style: cf(size: 12, w: FontWeight.w800, color: Colors.white)),
            ),
          ]),
        ),
      ],
      if (may)
        _linea('Por mayor', [
          if ((l.mayoreo ?? 0) > 0 || _conMayoreo.contains(l.id))
            _precio('may_${l.id}', l.mayoreo == null ? '' : _miles(l.mayoreo!), chico: true,
                onCambio: (t) => _cambio(() => l.mayoreo = _pesos(t), menos: 'may_${l.id}'))
          else
            _enlace('+ poner precio por mayor', () => setState(() => _conMayoreo.add(l.id))),
        ]),
    ]);
  }

  // ③ ¿A dónde va?
  Widget _colReparto(LineaRecibo l) {
    if (!l.llego) {
      return _col([
        _pregunta(3, '¿A dónde va?', _bod),
        const SizedBox(height: 10),
        Text('No llegó nada, no hay qué repartir.', style: cf(size: 12.5, color: _gris2)),
      ]);
    }
    final sinLugar = l.cantidad - l.repartido;
    return _col([
      _pregunta(3, '¿A dónde va?', _bod),
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 26,
          child: Row(children: [
            for (final d in _dest)
              if ((l.reparto[d.clave] ?? 0) > 0)
                Expanded(
                  flex: ((l.reparto[d.clave]!) * 100).round(),
                  child: Container(
                    color: _colorDestino(d), alignment: Alignment.center,
                    child: Text('${d.bodega ? 'Bodega' : d.nombre.split(' ').first} ${_unid(l.reparto[d.clave]!)}',
                        maxLines: 1, overflow: TextOverflow.clip,
                        style: cf(size: 11, w: FontWeight.w800, color: Colors.white)),
                  ),
                ),
            if (sinLugar > 0)
              Expanded(
                flex: (sinLugar * 100).round(),
                child: Container(
                  color: const Color(0xFFFEE2E2), alignment: Alignment.center,
                  child: Text('sin lugar ${_unid(sinLugar)}', maxLines: 1,
                      style: cf(size: 11, w: FontWeight.w800, color: _rojo)),
                ),
              ),
          ]),
        ),
      ),
      for (final d in _dest) _filaDestino(l, d),
    ]);
  }

  Widget _filaDestino(LineaRecibo l, Destino d) {
    final enOrden = _enOrden(l, d.clave);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        Container(width: 10, height: 10,
            decoration: BoxDecoration(color: _colorDestino(d), borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: cf(size: 13, w: d.bodega ? FontWeight.w700 : FontWeight.w500, color: d.bodega ? _bod : _tinta)),
          if (enOrden > 0) Text('en la orden: ${_unid(enOrden)}', style: cf(size: 11, color: _gris2)),
        ])),
        _paso('rep_${l.id}_${d.clave}', l.reparto[d.clave] ?? 0,
            borde: d.bodega ? _bodBorde : null,
            onValor: (v) {
              if (v > 0) {
                l.reparto[d.clave] = v;
              } else {
                l.reparto.remove(d.clave);
              }
            }),
      ]),
    );
  }

  double _enOrden(LineaRecibo l, String clave) => repartoOrden(_o, l.detalle, l.pendiente)[clave] ?? 0;

  // ── Abajo ──────────────────────────────────────────────────

  Widget _pie() {
    final t = totales(_l);
    final dest = totalesPorDestino(_l);
    final problema = _problema;
    final pagaAhora = _contado && t.pagas > 0;
    Widget k(String et, String v, {Color color = Colors.white}) => Padding(
          padding: const EdgeInsets.only(right: 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(et.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w700, color: const Color(0xFFA5B4C8), ls: .6)),
            Text(v, style: cf(size: 18, w: FontWeight.w800, color: color)),
          ]),
        );
    final metodo = switch (_pago['metodo_pago']) {
      'efectivo' => 'Efectivo${_pago['de_caja'] == true ? ' de la caja' : ''}',
      _ => () {
          final c = widget.cuentas.where((c) => c.id == _pago['cuenta_bancaria']).firstOrNull;
          return c == null ? 'Transferencia' : 'Transferencia · ${c.nombre}';
        }(),
    };
    final faltaDespues = _l.any((l) => l.falta > 0 && !l.noLlega);
    return Container(
      color: _oscuro,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Row(children: [
        Expanded(
          child: Wrap(spacing: 0, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            k('Unidades', _unid(t.unidades)),
            k('Pagas', pesosCO(t.pagas)),
            k('Si vendes todo', pesosCO(t.vendes)),
            k('Ganas', t.pagas > 0 ? '${pesosCO(t.ganas)} · ${t.pct.round()} %' : pesosCO(t.ganas),
                color: const Color(0xFF6EE7B7)),
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final d in _dest)
                  if ((dest[d.clave] ?? 0) > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                          color: d.bodega ? const Color(0xFF4A2A17) : const Color(0xFF26304A),
                          borderRadius: BorderRadius.circular(8)),
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: '${d.bodega ? 'Bodega' : d.nombre} '),
                        TextSpan(text: _unid(dest[d.clave]!), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]), style: cf(size: 12, color: d.bodega ? _bodBorde : Colors.white)),
                    ),
              ]),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: pagaAhora
                  ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text('Pagas ahora ${pesosCO(t.pagas)} (solo lo que llegó)',
                          style: cf(size: 12, color: const Color(0xFFCBD5E1))),
                      const SizedBox(height: 4),
                      OutlinedButton.icon(
                        onPressed: _elegirPago,
                        icon: const Icon(Icons.edit_outlined, size: 14),
                        label: Text(metodo, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: cf(size: 12, w: FontWeight.w700, color: Colors.white)),
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFF3B4560)),
                            minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                      ),
                    ])
                  : Text(
                      _contado
                          ? 'No llegó nada: no se paga ahora.'
                          : 'A crédito: queda en Cuentas por pagar${faltaDespues ? '\ny se paga cuando llegue todo' : ''}.',
                      style: cf(size: 12, color: const Color(0xFFCBD5E1), h: 1.4)),
            ),
          ]),
        ),
        const SizedBox(width: 16),
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          FilledButton.icon(
            onPressed: _guardando || _subiendo || problema != null ? null : _confirmar,
            style: FilledButton.styleFrom(
              backgroundColor: _verde, disabledBackgroundColor: const Color(0xFF3F5249),
              minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 22),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: _guardando
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : const Icon(Icons.check_rounded, size: 19),
            label: Text('Confirmar recepción', style: cf(size: 15, w: FontWeight.w800,
                color: problema != null ? const Color(0xFF6B7A73) : Colors.white)),
          ),
          if ((_error ?? problema) != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(_error ?? problema!, textAlign: TextAlign.right,
                    style: cf(size: 12, w: FontWeight.w700, color: const Color(0xFFFCA5A5))),
              ),
            ),
        ]),
      ]),
    );
  }
}
