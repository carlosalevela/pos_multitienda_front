// lib/screens/compras/movil/recibir_movil.dart
//
// Recibir mercancía en el celular, en 5 pasos: ① factura PDF del proveedor
// (opcional, se compara con la orden) ② lo que llegó de verdad (cantidad y
// costo de la factura) ③ precios con el % de ganancia ④ a la bodega
// central o a las tiendas ⑤ pago y confirmar. Las reglas están en
// recibir_reglas.dart.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/cuenta_bancaria.dart';
import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import 'compras_reglas.dart';
import 'orden_movil.dart' show FormaPago, botonVerde;
import 'recibir_reglas.dart';

const _meses = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _pasos = ['Factura', 'Llegó', 'Precios', 'Repartir', 'Confirmar'];

const _ambar = Color(0xFF92400E);
const _ambarFondo = Color(0xFFFEF3C7);
const _ambarBorde = Color(0xFFFCD34D);
const _bodega = Color(0xFF7C2D12);
const _bodegaFondo = Color(0xFFFFF7ED);
const _bodegaBorde = Color(0xFFFED7AA);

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

/// Lo que devuelve el servidor al subir o comparar la factura.
typedef ComparacionFactura = Map<String, dynamic>;

class RecibirMovil extends StatefulWidget {
  final Map<String, dynamic> orden;
  final bool manejaMayoreo;
  final List<CuentaBancaria> cuentas;
  final bool cajaAbierta;
  final DateTime hoy;

  /// Elige el PDF y lo sube. (comparación, error); los dos null si no eligió.
  final Future<(ComparacionFactura?, String?)> Function()? onSubirFactura;

  /// La comparación de la factura que ya tenía la orden.
  final Future<ComparacionFactura?> Function()? onCompararFactura;
  final VoidCallback? onVerFactura;

  /// null si se recibió; si no, el error.
  final Future<String?> Function(Map<String, dynamic> cuerpo) onConfirmar;

  const RecibirMovil({super.key, required this.orden, required this.manejaMayoreo,
      required this.cuentas, required this.cajaAbierta, required this.hoy, required this.onConfirmar,
      this.onSubirFactura, this.onCompararFactura, this.onVerFactura});

  @override
  State<RecibirMovil> createState() => _RecibirMovilState();
}

class _RecibirMovilState extends State<RecibirMovil> {
  late final List<LineaRecibo> _l = lineasDeOrden(widget.orden);
  late final List<Destino> _dest = destinosDe(widget.orden);
  final Map<String, TextEditingController> _c = {};
  final Set<String> _editando = {};
  int _paso = 0;
  Map<String, dynamic>? _factura;
  ResumenFactura? _res;
  bool _leida = true;
  int _sinEmparejar = 0;
  bool _subiendo = false;
  Map<String, dynamic>? _pago;
  bool _guardando = false;
  String? _error;

  Map get _o => widget.orden;
  bool get _contado => !esCredito(_o);
  bool get _parcial => _o['estado'] == 'parcial';
  List<LineaRecibo> get _llegan => _l.where((l) => l.llego).toList();

  @override
  void initState() {
    super.initState();
    final f = _o['factura'];
    if (f is Map) {
      _factura = Map<String, dynamic>.from(f);
      if (widget.onCompararFactura != null) _comparar();
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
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
    _sinEmparejar = (comp['sin_emparejar'] as List? ?? const []).length;
    _res = _leida ? aplicarFactura(_o, _l, comp) : null;
    _editando.clear();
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
  }

  // ── Campos ─────────────────────────────────────────────────

  TextEditingController _ctl(String k, String v) => _c.putIfAbsent(k, () => TextEditingController(text: v));

  void _poner(String k, String v) {
    final c = _c[k];
    if (c != null && c.text != v) c.text = v;
  }

  /// Después de cambios que no escribió la persona (factura, % a todos...).
  void _sincronizar() {
    for (final l in _l) {
      _poner('cant_${l.id}', _unid(l.cantidad));
      _poner('costo_${l.id}', _miles(l.costo));
      _poner('venta_${l.id}', _miles(l.venta));
      _poner('pct_${l.id}', '${l.ganancia.round()}');
      for (final d in _dest) {
        _poner('rep_${l.id}_${d.clave}', _unid(l.reparto[d.clave] ?? 0));
      }
    }
  }

  // ── Pasos ──────────────────────────────────────────────────

  void _ir(int paso) => setState(() {
        _paso = paso;
        _error = null;
      });

  void _siguiente() {
    switch (_paso) {
      case 0:
        _ir(1);
      case 1:
        final e = errorLlego(_l);
        if (e != null) return setState(() => _error = e);
        _sincronizar();
        _ir(_llegan.isEmpty ? 4 : 2);
      case 2:
        final e = errorPrecios(_l);
        if (e != null) return setState(() => _error = e);
        _ir(3);
      case 3:
        final e = errorReparto(_l);
        if (e != null) return setState(() => _error = e);
        _ir(4);
      default:
        _confirmar();
    }
  }

  void _atras() {
    if (_paso == 4 && _llegan.isEmpty) return _ir(1);
    _ir(_paso - 1);
  }

  Future<void> _confirmar() async {
    final t = totales(_l);
    final pagaAhora = _contado && t.pagas > 0;
    if (pagaAhora && _pago?['metodo_pago'] == 'transferencia' && widget.cuentas.isNotEmpty &&
        _pago?['cuenta_bancaria'] == null) {
      return setState(() => _error = 'Elige de qué cuenta salió el pago.');
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final e = await widget.onConfirmar(cuerpoRecibir(_l,
        manejaMayoreo: widget.manejaMayoreo, pago: pagaAhora ? _pago : null));
    if (mounted) {
      setState(() {
        _guardando = false;
        _error = e;
      });
    }
  }

  // ── Pantalla ───────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _paso == 0,
      onPopInvokedWithResult: (pop, _) {
        if (!pop) _atras();
      },
      child: Scaffold(
        backgroundColor: CM.fondo,
        appBar: AppBar(
          backgroundColor: Colors.white, surfaceTintColor: Colors.white, foregroundColor: CM.verdeOs,
          titleSpacing: 0,
          leading: IconButton(
            tooltip: _paso == 0 ? 'Salir' : 'Paso anterior',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => _paso == 0 ? Navigator.maybePop(context) : _atras(),
          ),
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Recibir ${_o['numero_orden'] ?? ''}', style: cf(size: 16, w: FontWeight.w800, color: CM.oscuro)),
            Text(_subtitulo(), maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11.5, color: CM.gris)),
          ]),
          bottom: PreferredSize(preferredSize: const Size.fromHeight(34), child: _progreso()),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          children: switch (_paso) {
            0 => _pasoFactura(),
            1 => _pasoLlego(),
            2 => _pasoPrecios(),
            3 => _pasoRepartir(),
            _ => _pasoConfirmar(),
          },
        ),
        bottomNavigationBar: _abajo(),
      ),
    );
  }

  String _subtitulo() {
    final prov = '${_o['proveedor_nombre'] ?? ''}';
    if (_paso == 0) return '$prov · ${_l.length} producto${_l.length == 1 ? '' : 's'} · ${pesosCO(numDe(_o['total']))}';
    if (_paso == 4) return '$prov · revisa y confirma';
    final t = totales(_l);
    return '$prov · ${_unid(t.unidades)} unidades · ${pesosCO(t.pagas)}';
  }

  Widget _progreso() => Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
        child: Row(children: [
          for (var i = 0; i < _pasos.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Container(height: 4, decoration: BoxDecoration(
                  color: i <= _paso ? CM.verde : CM.borde, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 4),
              Text(_pasos[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 10.5,
                  w: i == _paso ? FontWeight.w800 : FontWeight.w600, color: i <= _paso ? CM.verdeOs : CM.gris2)),
            ])),
          ],
        ]),
      );

  Widget _titulo(String t, String sub) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: cf(size: 18, w: FontWeight.w800, color: CM.oscuro)),
          const SizedBox(height: 3),
          Text(sub, style: cf(size: 12.5, color: CM.gris, h: 1.35)),
        ]),
      );

  Widget _tarjeta(Widget child, {Color borde = CM.borde, Color fondo = Colors.white, EdgeInsets? padding}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: padding ?? const EdgeInsets.fromLTRB(12, 10, 12, 11),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borde, width: 1.5)),
        child: child,
      );

  Widget _etiqueta(String t, {Color c = _ambar, Color bg = _ambarFondo}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: cf(size: 11, w: FontWeight.w800, color: c)),
      );

  Widget _nuevo() => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: _etiqueta('NUEVO', c: const Color(0xFF1D4ED8), bg: const Color(0xFFDBEAFE)),
      );

  Widget _campo(String clave, String inicial, {required String label, required ValueChanged<String> onCambio,
      bool pesos = false, String? sufijo, Color borde = CM.borde, Color? fondo, Color? color, Color? labelColor,
      FontWeight labelW = FontWeight.w700}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: cf(size: 10.5, w: labelW, color: labelColor ?? CM.gris)),
      const SizedBox(height: 3),
      TextField(
        controller: _ctl(clave, inicial),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
        onChanged: onCambio,
        style: cf(size: 14, w: FontWeight.w800, color: color ?? CM.tinta),
        decoration: InputDecoration(
          isDense: true,
          filled: fondo != null, fillColor: fondo,
          prefixText: pesos ? r'$ ' : null,
          prefixStyle: cf(size: 13, w: FontWeight.w700, color: CM.gris2),
          suffixText: sufijo,
          suffixStyle: cf(size: 13, w: FontWeight.w700, color: CM.gris2),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: borde, width: 1.4)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: CM.verde, width: 1.6)),
        ),
      ),
    ]);
  }

  Widget _boton(String t, bool activo, VoidCallback onTap, {double alto = 36}) => SizedBox(
        height: alto,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            backgroundColor: activo ? const Color(0xFFECFDF5) : Colors.white,
            side: BorderSide(color: activo ? CM.verde : CM.borde, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: cf(size: 12, w: activo ? FontWeight.w800 : FontWeight.w700,
                  color: activo ? CM.verdeOs : const Color(0xFF334155))),
        ),
      );

  // ── ① Factura ──────────────────────────────────────────────

  List<Widget> _pasoFactura() {
    final f = _factura;
    return [
      _titulo('Sube la factura del proveedor',
          'Queda guardada con la orden. Si se puede leer, la comparamos sola con lo que pediste.'),
      if (_parcial)
        _tarjeta(Text('Ya llegó una parte de esta orden. Ahora recibes lo que falta.',
            style: cf(size: 12.5, color: _ambar, w: FontWeight.w600)), borde: _ambarBorde, fondo: const Color(0xFFFFFBEB)),
      if (f == null)
        _tarjeta(
          Column(children: [
            const Icon(Icons.upload_file_rounded, size: 34, color: CM.verde),
            const SizedBox(height: 6),
            Text('Elige el PDF que te mandó el proveedor', textAlign: TextAlign.center,
                style: cf(size: 13.5, w: FontWeight.w800)),
            Text('Se lee y se compara con la orden: cantidades y costos.', textAlign: TextAlign.center,
                style: cf(size: 12, color: CM.gris)),
            if (_subiendo) ...[
              const SizedBox(height: 10),
              const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: CM.verde)),
            ],
          ]),
          borde: CM.borde2, padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        )
      else ...[
        _tarjeta(Row(children: [
          Container(
            width: 42, height: 50, alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFFFFE4E6), borderRadius: BorderRadius.circular(8)),
            child: Text('PDF', style: cf(size: 11, w: FontWeight.w800, color: CM.rojo)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${f['nombre'] ?? 'Factura'}', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: cf(size: 13.5, w: FontWeight.w800)),
            Text('${_o['proveedor_nombre'] ?? ''}${f['size_kb'] != null ? ' · ${f['size_kb']} KB' : ''}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11.5, color: CM.gris)),
          ])),
          if (widget.onVerFactura != null)
            IconButton(tooltip: 'Ver la factura', onPressed: widget.onVerFactura,
                icon: const Icon(Icons.visibility_outlined, color: CM.verdeOs)),
          if (widget.onSubirFactura != null) _boton('Cambiar', false, _subiendo ? () {} : _subir),
        ]), borde: CM.borde2),
        if (_subiendo)
          const Padding(padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(color: CM.verde)))
        else if (!_leida)
          _tarjeta(Text('No pudimos leer los productos de este PDF. Queda guardado con la orden; '
              'revisa a mano lo que llegó en el siguiente paso.', style: cf(size: 12.5, color: CM.gris, h: 1.35)))
        else if (_res != null)
          _resumenFactura(_res!),
      ],
    ];
  }

  Widget _resumenFactura(ResumenFactura r) {
    final totalOrden = _l.fold<double>(0, (a, l) => a + l.pendiente * l.costoOrden);
    return _tarjeta(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('LO QUE DICE LA FACTURA', style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs, ls: .8)),
      const SizedBox(height: 8),
      if (r.iguales > 0)
        _filaIcono(Icons.check_rounded, CM.verde,
            '${r.iguales} producto${r.iguales == 1 ? '' : 's'} igual${r.iguales == 1 ? '' : 'es'} a la orden'),
      if (r.diferencias.isNotEmpty)
        _filaIcono(Icons.warning_amber_rounded, CM.ambar,
            '${r.diferencias.length} con diferencias', detalle: r.diferencias.join('\n')),
      if (_sinEmparejar > 0)
        _filaIcono(Icons.help_outline_rounded, CM.gris2,
            '$_sinEmparejar línea${_sinEmparejar == 1 ? '' : 's'} de la factura no se parece${_sinEmparejar == 1 ? '' : 'n'} a nada de la orden'),
      const Divider(color: Color(0xFFECFDF5), height: 16),
      Row(children: [
        Expanded(child: Text('Total de la orden', style: cf(size: 13, color: CM.gris))),
        Text(pesosCO(totalOrden), style: cf(size: 13, w: FontWeight.w700)),
      ]),
      if (r.total != null) ...[
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: Text('Total de la factura', style: cf(size: 13, color: CM.gris))),
          Text(pesosCO(r.total!), style: cf(size: 13, w: FontWeight.w800,
              color: r.total == totalOrden ? CM.tinta : CM.ambar)),
        ]),
      ],
    ]));
  }

  Widget _filaIcono(IconData i, Color c, String t, {String? detalle}) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 18, color: c),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: cf(size: 13, w: FontWeight.w700)),
            if (detalle != null) Text(detalle, style: cf(size: 12, color: CM.gris, h: 1.35)),
          ])),
        ]),
      );

  // ── ② Lo que llegó ─────────────────────────────────────────

  List<Widget> _pasoLlego() => [
        _titulo('¿Qué llegó de verdad?',
            'Cuenta lo que llegó y deja el costo de la factura. Lo que cuadra con la orden viene marcado.'),
        for (final l in _l)
          if (l.cuadra && !_editando.contains(l.id)) _filaCuadra(l) else _tarjetaLlego(l),
      ];

  Widget _filaCuadra(LineaRecibo l) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _editando.add(l.id)),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: CM.borde, width: 1.5)),
              child: Row(children: [
                const Icon(Icons.check_rounded, size: 20, color: CM.verde),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(child: Text(l.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: cf(size: 13.5, w: FontWeight.w800))),
                    if (l.nuevo) _nuevo(),
                  ]),
                  Text('${_unid(l.cantidad)} de ${_unid(l.pendiente)} · ${pesosCO(l.costo)} c/u',
                      style: cf(size: 11.5, color: CM.gris)),
                ])),
                Text(pesosCO(l.cantidad * l.costo), style: cf(size: 13, w: FontWeight.w800)),
                const SizedBox(width: 4),
                const Icon(Icons.edit_outlined, size: 16, color: CM.gris2),
              ]),
            ),
          ),
        ),
      );

  Widget _tarjetaLlego(LineaRecibo l) {
    final dif = etiquetaDiferencia(l);
    final costoDistinto = l.costo != l.costoOrden;
    final cantDistinta = l.cantidad != l.pendiente;
    return _tarjeta(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Flexible(child: Text(l.nombre, style: cf(size: 13.5, w: FontWeight.w800))),
        if (l.nuevo) _nuevo(),
        const Spacer(),
        if (dif != null) _etiqueta(dif),
      ]),
      const SizedBox(height: 8),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _campo('cant_${l.id}', _unid(l.cantidad),
            label: 'Llegaron (pediste ${_unid(l.pendiente)})',
            borde: cantDistinta ? const Color(0xFFF59E0B) : CM.borde,
            color: cantDistinta ? _ambar : null,
            onCambio: (t) => setState(() => cambiarCantidad(_o, l, _cant(t) ?? 0)))),
        const SizedBox(width: 8),
        Expanded(child: _campo('costo_${l.id}', _miles(l.costo), pesos: true,
            label: costoDistinto ? 'Costo factura (orden ${pesosCO(l.costoOrden)})' : 'Costo factura',
            borde: costoDistinto ? const Color(0xFFF59E0B) : CM.borde,
            color: costoDistinto ? _ambar : null,
            onCambio: (t) => setState(() => l.costo = _pesos(t) ?? 0))),
      ]),
      if (l.falta > 0) ...[
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _boton(
              l.falta == 1 ? 'La que falta llega después' : 'Las ${_unid(l.falta)} llegan después',
              !l.noLlega, () => setState(() => l.noLlega = false), alto: 38)),
          const SizedBox(width: 6),
          Expanded(child: _boton('No van a llegar', l.noLlega,
              () => setState(() => l.noLlega = true), alto: 38)),
        ]),
      ],
    ]), borde: dif != null ? _ambarBorde : CM.borde);
  }

  // ── ③ Precios ──────────────────────────────────────────────

  List<Widget> _pasoPrecios() => [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Ganancia a todos:', style: cf(size: 12, w: FontWeight.w700, color: CM.gris)),
            for (final p in const [30, 50, 80, 100])
              _boton('$p %', false, () => setState(() {
                    gananciaATodos(_l, p.toDouble());
                    _sincronizar();
                  }), alto: 34),
            _boton('Otro', false, _otroPorcentaje, alto: 34),
          ]),
        ),
        for (final l in _llegan) _tarjetaPrecio(l),
      ];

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
              style: FilledButton.styleFrom(backgroundColor: CM.verde), child: const Text('Aplicar')),
        ],
      ),
    );
    c.dispose();
    if (pct == null || pct <= 0 || !mounted) return;
    setState(() {
      gananciaATodos(_l, pct);
      _sincronizar();
    });
  }

  Widget _tarjetaPrecio(LineaRecibo l) {
    final subio = costoSubio(l);
    final bajo = l.venta > 0 && l.venta < l.costo;
    final (txt, nivel) = textoMargen(l.costo, l.venta);
    return _tarjeta(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Flexible(child: Text(l.nombre, style: cf(size: 13.5, w: FontWeight.w800))),
        if (l.nuevo) _nuevo(),
        const Spacer(),
        Text('${_unid(l.cantidad)} und', style: cf(size: 11.5, color: CM.gris)),
      ]),
      const SizedBox(height: 7),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Costo', style: cf(size: 10.5, w: FontWeight.w700, color: CM.gris)),
          const SizedBox(height: 3),
          Container(
            width: double.infinity, height: 44, alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
                color: subio != null ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: subio != null ? _ambarBorde : const Color(0xFFE2E8F0))),
            child: Text(pesosCO(l.costo), maxLines: 1,
                style: cf(size: 13.5, w: FontWeight.w800, color: subio != null ? _ambar : CM.gris)),
          ),
        ])),
        const SizedBox(width: 6),
        Expanded(child: _campo('pct_${l.id}', '${l.ganancia.round()}', label: 'Ganancia', sufijo: '%',
            color: bajo ? CM.rojo : CM.verdeOs,
            onCambio: (t) => setState(() {
                  l.venta = precioConGanancia(l.costo, _cant(t) ?? 0);
                  _poner('venta_${l.id}', _miles(l.venta));
                }))),
        const SizedBox(width: 6),
        Expanded(child: _campo('venta_${l.id}', _miles(l.venta), label: 'Precio venta', pesos: true,
            onCambio: (t) => setState(() {
                  l.venta = _pesos(t) ?? 0;
                  _poner('pct_${l.id}', '${l.ganancia.round()}');
                }))),
      ]),
      const SizedBox(height: 7),
      if (bajo)
        Text('Bajo el costo: pierdes ${pesosCO(l.costo - l.venta)} por unidad.',
            style: cf(size: 11.5, w: FontWeight.w700, color: CM.rojo))
      else if (nivel == 1)
        Text('$txt: ganas ${pesosCO(l.venta - l.costo)} por unidad.',
            style: cf(size: 11.5, w: FontWeight.w700, color: _ambar))
      else
        Text.rich(TextSpan(style: cf(size: 11.5, color: CM.gris), children: [
          const TextSpan(text: 'Ganas '),
          TextSpan(text: pesosCO(l.venta - l.costo), style: cf(size: 11.5, w: FontWeight.w800, color: CM.verdeOs)),
          const TextSpan(text: ' por unidad'),
        ])),
      if (subio != null) ...[
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: Text('Subió el costo: antes ganabas ${subio.$1.round()} %. '
              'Con ${pesosCO(subio.$2)} vuelves a ganar lo mismo.',
              style: cf(size: 11.5, color: _ambar, h: 1.35))),
          const SizedBox(width: 6),
          _boton('Usar ${pesosCO(subio.$2)}', true, () => setState(() {
                l.venta = subio.$2;
                _sincronizar();
              }), alto: 34),
        ]),
      ],
      if (widget.manejaMayoreo) ...[
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Text('Precio por mayor', style: cf(size: 12, w: FontWeight.w700, color: CM.gris))),
          SizedBox(width: 130, child: _campo('may_${l.id}', l.mayoreo == null ? '' : _miles(l.mayoreo!),
              label: 'Mayoreo', pesos: true, onCambio: (t) => l.mayoreo = _pesos(t))),
        ]),
      ],
    ]), borde: bajo ? const Color(0xFFFECDD3) : subio != null ? _ambarBorde : CM.borde);
  }

  // ── ④ Repartir ─────────────────────────────────────────────

  List<Widget> _pasoRepartir() => [
        _titulo('¿A dónde va cada cosa?',
            'Lo de la bodega central queda guardado y se pasa a las tiendas con Transferir, en Inventario.'),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Expanded(child: _boton('Como en la orden', false, () => setState(() {
                  comoEnLaOrden(_o, _l);
                  _sincronizar();
                }))),
            const SizedBox(width: 6),
            Expanded(child: _boton('Todo a bodega', false, () => setState(() {
                  todoABodega(_l);
                  _sincronizar();
                }))),
          ]),
        ),
        for (final l in _llegan) _tarjetaReparto(l),
      ];

  Widget _tarjetaReparto(LineaRecibo l) {
    final aviso = textoReparto(l);
    return _tarjeta(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(l.nombre, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: cf(size: 13.5, w: FontWeight.w800))),
        Text(aviso ?? '${_unid(l.cantidad)} de ${_unid(l.cantidad)} ✓',
            style: cf(size: 12, w: FontWeight.w800, color: aviso == null ? CM.verdeOs : _ambar)),
      ]),
      const SizedBox(height: 7),
      LayoutBuilder(builder: (ctx, c) {
        final n = _dest.length.clamp(1, 3);
        final ancho = (c.maxWidth - 6 * (n - 1)) / n;
        return Wrap(spacing: 6, runSpacing: 8, children: [
          for (final d in _dest)
            SizedBox(width: ancho, child: _campo('rep_${l.id}_${d.clave}', _unid(l.reparto[d.clave] ?? 0),
                label: d.bodega ? 'BODEGA' : d.nombre,
                labelColor: d.bodega ? _bodega : null,
                labelW: d.bodega ? FontWeight.w800 : FontWeight.w700,
                borde: d.bodega ? _bodegaBorde : CM.borde,
                fondo: d.bodega ? _bodegaFondo : null,
                onCambio: (t) => setState(() {
                      final q = _cant(t) ?? 0;
                      if (q > 0) {
                        l.reparto[d.clave] = q;
                      } else {
                        l.reparto.remove(d.clave);
                      }
                    }))),
        ]);
      }),
    ]), borde: aviso == null ? CM.borde : _ambarBorde);
  }

  Widget _chipsDestino() {
    final tot = totalesPorDestino(_l);
    return Row(children: [
      for (var i = 0; i < _dest.length; i++) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(color: _dest[i].bodega ? _bodegaFondo : const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(8)),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '${_dest[i].bodega ? 'Bodega' : _dest[i].nombre} '),
            TextSpan(text: _unid(tot[_dest[i].clave] ?? 0), style: const TextStyle(fontWeight: FontWeight.w800)),
          ]), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: cf(size: 12, w: FontWeight.w600, color: _dest[i].bodega ? _bodega : CM.oscuro)),
        )),
      ],
    ]);
  }

  // ── ⑤ Confirmar ────────────────────────────────────────────

  List<Widget> _pasoConfirmar() {
    final t = totales(_l);
    final nuevos = _llegan.where((l) => l.nuevo).toList();
    final despues = _l.where((l) => l.falta > 0 && !l.noLlega).toList();
    final noLlegan = _l.where((l) => l.falta > 0 && l.noLlega).toList();
    final tot = totalesPorDestino(_l);
    final venc = fechaDe(_o['fecha_vencimiento']);
    Widget fila(Widget w, {bool linea = true}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(border: linea
              ? const Border(bottom: BorderSide(color: Color(0xFFECFDF5))) : null),
          child: w,
        );
    final filas = <Widget>[
      fila(Row(children: [
        Container(
          width: 30, height: 34, alignment: Alignment.center,
          decoration: BoxDecoration(color: _factura != null ? const Color(0xFFFFE4E6) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(6)),
          child: Text('PDF', style: cf(size: 9, w: FontWeight.w800, color: _factura != null ? CM.rojo : CM.gris2)),
        ),
        const SizedBox(width: 10),
        Expanded(child: _factura != null
            ? _dosLineas('${_factura!['nombre'] ?? 'Factura'}', 'Se guarda con la orden')
            : _dosLineas('Sin factura', 'Puedes subirla después desde la orden', color: _ambar)),
      ])),
      if (_llegan.isNotEmpty)
        fila(_dosLineas('${_unid(t.unidades)} unidades de ${_llegan.length} producto${_llegan.length == 1 ? '' : 's'}',
            nuevos.isEmpty ? null : '${nuevos.length == 1 ? '1 producto nuevo' : '${nuevos.length} productos nuevos'}: '
                '${nuevos.map((l) => l.nombre).join(', ')}')),
      if (tot.isNotEmpty)
        fila(Text([
          for (final d in _dest)
            if ((tot[d.clave] ?? 0) > 0) '${d.nombre} ${_unid(tot[d.clave]!)}',
        ].join(' · '), style: cf(size: 13, w: FontWeight.w700))),
      if (despues.isNotEmpty)
        fila(_dosLineas(
            'Faltan ${despues.map((l) => '${_unid(l.falta)} ${l.nombre}').join(', ')}',
            'La orden queda abierta por eso. Se recibe aparte cuando llegue.', color: _ambar)),
      if (noLlegan.isNotEmpty)
        fila(_dosLineas(
            'No llegan ${noLlegan.map((l) => '${_unid(l.falta)} ${l.nombre}').join(', ')}',
            'La orden se ajusta a lo que llegó.', color: CM.gris)),
    ];
    if (filas.isNotEmpty) {
      final ultima = filas.removeLast() as Container;
      filas.add(Container(padding: const EdgeInsets.symmetric(vertical: 9), child: ultima.child));
    }
    return [
      if (_llegan.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: CM.oscuro, borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ESTA RECEPCIÓN', style: cf(size: 11, w: FontWeight.w800, color: CM.borde2, ls: .8)),
            const SizedBox(height: 10),
            Row(children: [
              _datoOscuro('Pagas', pesosCO(t.pagas)),
              _datoOscuro('Vendes', pesosCO(t.vendes)),
              _datoOscuro('Ganas', '${t.pct.round()} %', color: const Color(0xFF6EE7B7)),
            ]),
          ]),
        ),
      _tarjeta(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: filas),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2)),
      const SizedBox(height: 4),
      if (_contado && t.pagas > 0)
        _tarjeta(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Es de contado: se paga ahora', style: cf(size: 13.5, w: FontWeight.w800)),
          Text('Se paga lo que llegó, ${pesosCO(t.pagas)}. Queda como gasto de Proveedor.',
              style: cf(size: 12, color: CM.gris)),
          const SizedBox(height: 12),
          FormaPago(cuentas: widget.cuentas, cajaAbierta: widget.cajaAbierta, hoy: widget.hoy,
              onCambio: (p) => _pago = p),
        ]))
      else if (!_contado)
        _tarjeta(Text(
            despues.isNotEmpty
                ? 'Es a crédito: queda en Por pagar cuando llegue todo.'
                : venc == null ? 'Es a crédito: queda en Por pagar.'
                : 'Es a crédito: se paga el ${venc.day} ${_meses[venc.month]}.',
            style: cf(size: 13, w: FontWeight.w700, color: const Color(0xFF5B21B6)))),
    ];
  }

  Widget _dosLineas(String a, String? b, {Color color = CM.tinta}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(a, style: cf(size: 13, w: FontWeight.w800, color: color)),
          if (b != null) Text(b, style: cf(size: 11.5, color: color == CM.tinta ? CM.gris : color)),
        ],
      );

  Widget _datoOscuro(String t, String v, {Color color = Colors.white}) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: cf(size: 11, color: CM.borde)),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(v, style: cf(size: 17, w: FontWeight.w800, color: color))),
        ]),
      );

  // ── Abajo ──────────────────────────────────────────────────

  Widget _abajo() {
    final t = totales(_l);
    final hijos = <Widget>[
      if (_error != null) ...[
        Text(_error!, style: cf(size: 12.5, w: FontWeight.w700, color: CM.rojo)),
        const SizedBox(height: 8),
      ],
    ];
    switch (_paso) {
      case 0:
        if (_factura == null) {
          hijos.addAll([
            FilledButton.icon(
              onPressed: _subiendo || widget.onSubirFactura == null ? null : _subir,
              style: botonVerde(),
              icon: const Icon(Icons.upload_file_rounded, size: 19),
              label: Text('Subir PDF de la factura', style: cf(size: 14.5, w: FontWeight.w800, color: Colors.white)),
            ),
            TextButton(
              onPressed: _subiendo ? null : () => _ir(1),
              child: Text('No tengo la factura, seguir sin ella',
                  style: cf(size: 13, w: FontWeight.w700, color: CM.gris)),
            ),
          ]);
          return _barra(hijos);
        }
      case 1:
        final orden = _l.fold<double>(0, (a, l) => a + l.pendiente * l.costoOrden);
        hijos.addAll([
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Text('Recibes ${_unid(t.unidades)} unidades', style: cf(size: 12.5, color: CM.gris))),
            if (orden != t.pagas) ...[
              Text(pesosCO(orden), style: cf(size: 12, color: CM.gris2)
                  .copyWith(decoration: TextDecoration.lineThrough)),
              const SizedBox(width: 6),
            ],
            Text(pesosCO(t.pagas), style: cf(size: 16, w: FontWeight.w800)),
          ]),
          const SizedBox(height: 10),
        ]);
      case 2:
        hijos.addAll([
          Row(children: [
            _datoClaro('Inviertes', pesosCO(t.pagas)),
            _datoClaro('Si vendes todo', pesosCO(t.vendes)),
            _datoClaro('Ganas', '${pesosCO(t.ganas)} · ${t.pct.round()} %', color: CM.verdeOs),
          ]),
          const SizedBox(height: 10),
        ]);
      case 3:
        hijos.addAll([_chipsDestino(), const SizedBox(height: 10)]);
    }
    final texto = switch (_paso) {
      0 => 'Siguiente: lo que llegó',
      1 => _llegan.isEmpty ? 'Siguiente: confirmar' : 'Siguiente: precios',
      2 => 'Siguiente: repartir',
      3 => 'Siguiente: confirmar',
      _ => 'Confirmar recepción',
    };
    final etiqueta = Text(texto, style: cf(size: 14.5, w: FontWeight.w800, color: Colors.white));
    final listo = _guardando || _subiendo ? null : _siguiente;
    hijos.add(_paso == 4
        ? FilledButton.icon(
            onPressed: listo,
            style: botonVerde(),
            icon: _guardando
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : const Icon(Icons.check_rounded, size: 19),
            label: etiqueta,
          )
        : FilledButton(onPressed: listo, style: botonVerde(), child: etiqueta));
    if (_paso == 4) {
      hijos.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text('Después puedes imprimir las etiquetas de lo que llegó.', textAlign: TextAlign.center,
            style: cf(size: 11.5, color: CM.gris)),
      ));
    }
    return _barra(hijos);
  }

  Widget _datoClaro(String t, String v, {Color color = CM.tinta}) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: cf(size: 10.5, w: FontWeight.w700, color: CM.gris)),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(v, style: cf(size: 14, w: FontWeight.w800, color: color))),
        ]),
      );

  Widget _barra(List<Widget> hijos) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: CM.borde))),
        child: SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos)),
      );
}
