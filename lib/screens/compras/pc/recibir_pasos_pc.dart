// lib/screens/compras/pc/recibir_pasos_pc.dart
//
// Recibir mercancía en el computador, en 5 pasos (pantalla completa):
// ① Lo que llegó ② Productos (unir o nuevo, con categoría sugerida)
// ③ Precios (por mayor solo si se maneja) ④ A dónde va (tiendas y bodega)
// ⑤ Confirmar (todo producto por producto, cómo se paga, etiquetas).
// Las reglas están en recibir_pasos_reglas.dart.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/cuenta_bancaria.dart';
import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show cf;
import '../movil/compras_reglas.dart';
import '../movil/orden_movil.dart' show FormaPago;
import '../movil/recibir_reglas.dart';
import 'recibir_pasos_reglas.dart';

// Paleta verde de la app.
const _bg = Color(0xFFECFDF5);
const _blanco = Colors.white;
const _borde = Color(0xFFE1E5EB);
const _linea = Color(0xFFEEF1F5);
const _suave = Color(0xFFFAFBFC);
const _tinta = Color(0xFF0F1A14);
const _gris = Color(0xFF5B6170);
const _gris2 = Color(0xFF4F5F57);
const _gris3 = Color(0xFF6B7A73);
const _verde = Color(0xFF047857);
const _verdeBarra = Color(0xFF059669);
const _verdeFondo = Color(0xFFECFDF5);
const _verdeBorde = Color(0xFFA7F3D0);
const _menta = Color(0xFF34D399);
const _oscuro = Color(0xFF064E3B);
const _oscuroTexto = Color(0xFFA7F3D0);
const _ambar = Color(0xFF92400E);
const _ambarFondo = Color(0xFFFEF3C7);
const _ambarBorde = Color(0xFFFCD34D);
const _ambarSuave = Color(0xFFFFFBEB);
const _ambarPunto = Color(0xFFF59E0B);
const _rojo = Color(0xFF991B1B);
const _rojoFondo = Color(0xFFFEF2F2);
const _rojoBorde = Color(0xFFFCA5A5);
const _rojoBarra = Color(0xFFDC2626);
const _azul = Color(0xFF075985);
const _azulFondo = Color(0xFFE0F2FE);
const _azulSuave = Color(0xFFF0F9FF);
const _azulBorde = Color(0xFFBAE6FD);
const _morado = Color(0xFF5B21B6);
const _moradoFondo = Color(0xFFEDE9FE);
const _bod = Color(0xFF7C2D12);
const _bodFondo = Color(0xFFFFF7ED);
const _bodBorde = Color(0xFFFED7AA);
const _bodBarra = Color(0xFFC2410C);
const _coloresTienda = [Color(0xFF059669), Color(0xFF0284C7), Color(0xFF7C3AED), Color(0xFF0D9488),
    Color(0xFFDB2777), Color(0xFF4F46E5)];

String _miles(num v) => v.round().toString()
    .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.');
String _unid(double v) => v == v.roundToDouble() ? _miles(v) : v.toStringAsFixed(1).replaceAll('.', ',');
double? _num(String t) {
  final d = t.replaceAll(RegExp(r'[^\d]'), '');
  return d.isEmpty ? null : double.tryParse(d);
}

/// Escribe los miles con punto mientras se teclea: 39900 → 39.900.
class _Miles extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    final d = nuevo.text.replaceAll(RegExp(r'[^\d]'), '');
    final t = d.isEmpty ? '' : _miles(double.parse(d));
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/// Lo que devuelve la pantalla al confirmar.
class RecepcionHecha {
  final Map<String, dynamic> resultado;
  final Recepcion recepcion;
  final bool etiquetasNuevos;
  final bool etiquetasPrecios;
  final bool pdf;
  const RecepcionHecha(this.resultado, this.recepcion,
      {required this.etiquetasNuevos, required this.etiquetasPrecios, required this.pdf});
}

class RecibirPasosPc extends StatefulWidget {
  /// `GET compras/<id>/` (detalles, reparto de la orden, factura).
  final Map<String, dynamic> orden;

  /// `GET compras/<id>/revisar/`.
  final Map<String, dynamic> revision;
  final List<CuentaBancaria> cuentas;
  final bool cajaAbierta;
  final DateTime hoy;

  /// POST recibir/ con el cuerpo: (resultado, error).
  final Future<(Map<String, dynamic>?, String?)> Function(Map<String, dynamic> cuerpo) onConfirmar;

  /// La comparación con la factura PDF guardada con la orden (si tiene).
  final Future<Map<String, dynamic>?> Function()? onCompararFactura;

  const RecibirPasosPc({super.key, required this.orden, required this.revision, required this.cuentas,
      required this.cajaAbierta, required this.hoy, required this.onConfirmar, this.onCompararFactura});

  @override
  State<RecibirPasosPc> createState() => _RecibirPasosPcState();
}

class _RecibirPasosPcState extends State<RecibirPasosPc> {
  late final Recepcion _rc = Recepcion(widget.orden, widget.revision);
  Paso _paso = Paso.llego;
  Paso _alcanzado = Paso.llego;
  final Map<String, TextEditingController> _c = {};
  final _buscar = TextEditingController();
  String _q = '';

  FiltroPrecio _filtroPrecio = FiltroPrecio.todos;
  String _filtroDestino = 'todos';
  String _filtroFinal = 'todos';

  Map<String, dynamic> _pago = const {};
  bool _etqNuevos = true;
  bool _etqPrecios = false;
  bool _pdf = true;
  bool _guardando = false;
  String? _error;
  String? _avisoFactura;
  bool _leyendoFactura = false;

  @override
  void initState() {
    super.initState();
    // Si hay productos sin precio, Precios abre mostrando esos.
    if (_rc.llegaron.any(sinPrecio)) _filtroPrecio = FiltroPrecio.sinPrecio;
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _buscar.dispose();
    super.dispose();
  }

  TextEditingController _ctl(String k, String v) => _c.putIfAbsent(k, () => TextEditingController(text: v));

  /// Después de cambios que no escribió la persona (botones de %, todo a…).
  void _refrescar(VoidCallback f) {
    setState(() {
      f();
      for (final c in _c.values) {
        c.dispose();
      }
      _c.clear();
    });
  }

  bool _coincide(LineaPaso p) {
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return true;
    return p.nombre.toLowerCase().contains(q) || p.r.nombre.toLowerCase().contains(q) ||
        p.codigoProveedor.toLowerCase().contains(q) ||
        '${p.producto?['codigo_barras'] ?? ''}'.contains(q);
  }

  void _ir(Paso p) {
    setState(() {
      _paso = p;
      if (p.index > _alcanzado.index) _alcanzado = p;
      _error = null;
      _q = '';
      _buscar.clear();
    });
  }

  void _siguiente() {
    final e = errorDe(_rc, _paso);
    if (e != null) {
      setState(() => _error = e);
      return;
    }
    if (_paso == Paso.confirmar) {
      _confirmar();
    } else {
      _ir(Paso.values[_paso.index + 1]);
    }
  }

  Future<void> _confirmar() async {
    final mal = primerPasoConError(_rc);
    if (mal != null) {
      _ir(mal);
      setState(() => _error = errorDe(_rc, mal));
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final (r, e) = await widget.onConfirmar(cuerpoPasos(_rc, pago: _pago));
    if (!mounted) return;
    if (r == null) {
      setState(() {
        _guardando = false;
        _error = e ?? 'No se pudo recibir la orden.';
      });
      return;
    }
    Navigator.of(context).pop(RecepcionHecha(r, _rc,
        etiquetasNuevos: _etqNuevos, etiquetasPrecios: _etqPrecios, pdf: _pdf));
  }

  Future<void> _compararFactura() async {
    setState(() => _leyendoFactura = true);
    final comp = await widget.onCompararFactura!();
    if (!mounted) return;
    _refrescar(() {
      _leyendoFactura = false;
      if (comp == null || comp['leida'] != true) {
        _avisoFactura = 'No se pudo leer la factura: revisa los productos a mano.';
        return;
      }
      final res = aplicarFactura(_rc.orden, [for (final p in _rc.lineas) p.r], comp);
      for (final p in _rc.lineas) {
        if (p.r.reparto.isEmpty && p.r.llego) p.r.reparto = {claveBodega: p.r.cantidad};
      }
      _avisoFactura = res.diferencias.isEmpty
          ? 'La factura dice lo mismo que la orden (${res.iguales} productos).'
          : 'La factura tiene ${res.diferencias.length} diferencias: ya quedaron puestas abajo.';
    });
  }

  // ════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Column(children: [
            _cabecera(),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
                child: switch (_paso) {
                  Paso.llego => _pasoLlego(),
                  Paso.productos => _pasoProductos(),
                  Paso.precios => _pasoPrecios(),
                  Paso.destino => _pasoDestino(),
                  Paso.confirmar => _pasoConfirmar(),
                },
              ),
            ),
            _pie(),
          ]),
        ),
      );

  // ── Cabecera con los pasos ─────────────────────────────────
  Widget _cabecera() {
    final o = widget.orden;
    final sub = [
      '${_rc.lineas.length} productos',
      _rc.aCredito
          ? 'a crédito${o['fecha_vencimiento'] != null ? ', vence ${_fecha('${o['fecha_vencimiento']}')}' : ''}'
          : 'de contado',
    ].join(' · ');
    return Container(
      color: _blanco,
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      child: Row(children: [
        OutlinedButton(
          key: const Key('rp_volver'),
          onPressed: () => Navigator.of(context).maybePop(),
          style: OutlinedButton.styleFrom(foregroundColor: _gris, side: const BorderSide(color: _borde),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: Text('← Órdenes', style: cf(size: 13, w: FontWeight.w700, color: _gris)),
        ),
        const SizedBox(width: 16),
        Flexible(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Recibir ${o['numero_orden'] ?? ''} · ${o['proveedor_nombre'] ?? (widget.revision['proveedor'] as Map?)?['nombre'] ?? ''}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: cf(size: 19, w: FontWeight.w800, color: _tinta)),
            Text(_paso == Paso.confirmar ? 'Revisa todo. Hasta que no confirmes, no cambia nada en el inventario.' : sub,
                style: cf(size: 13, color: _gris)),
          ]),
        ),
        const SizedBox(width: 16),
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final p in Paso.values) ...[
            if (p != Paso.llego) Container(width: 16, height: 2, color: const Color(0xFFD5DAE1)),
            _chipPaso(p),
          ],
        ]),
      ]),
    );
  }

  String _fecha(String iso) {
    final f = DateTime.tryParse(iso)?.toLocal();
    if (f == null) return iso;
    const m = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
    return '${f.day} ${m[f.month - 1]} ${f.year}';
  }

  Widget _chipPaso(Paso p) {
    final aqui = p == _paso;
    final hecho = !aqui && p.index <= _alcanzado.index && errorDe(_rc, p) == null && p.index < _alcanzado.index;
    final puede = p.index <= _alcanzado.index;
    final (fondo, borde, texto, circ, circTxt) = aqui
        ? (_verde, _verde, _blanco, _blanco, _verde)
        : hecho
            ? (_verdeFondo, _verdeBorde, _verde, _verde, _blanco)
            : (_blanco, _borde, _gris, const Color(0xFFEEF1F5), _gris);
    return InkWell(
      key: Key('rp_paso_${p.name}'),
      borderRadius: BorderRadius.circular(99),
      onTap: puede && !aqui ? () => _ir(p) : null,
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 5, 11, 5),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(99), border: Border.all(color: borde)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 22, height: 22, alignment: Alignment.center,
            decoration: BoxDecoration(color: circ, shape: BoxShape.circle),
            child: hecho
                ? Icon(Icons.check_rounded, size: 15, color: circTxt)
                : Text('${p.index + 1}', style: cf(size: 11.5, w: FontWeight.w800, color: circTxt)),
          ),
          const SizedBox(width: 7),
          Text(nombresPaso[p]!, style: cf(size: 13, w: FontWeight.w700, color: texto)),
        ]),
      ),
    );
  }

  // ── Pie oscuro con los números y el botón ──────────────────
  Widget _pie() {
    final t = totales(_rc.llegaron.map((p) => p.r).toList());
    final err = errorDe(_rc, _paso);
    final numeros = <(String, String, Color)>[
      ...switch (_paso) {
        Paso.llego => [
            ('Llegan', '${_unid(t.unidades)} u.', _blanco),
            ('Pagas', pesosCO(t.pagas), _blanco),
          ],
        Paso.productos => [
            ('Ya los tienes', '${_rc.llegaron.where((p) => !p.esNuevo && p.decidido).length}', _blanco),
            ('Códigos nuevos', '${codigosNuevos(_rc)}', _blanco),
          ],
        Paso.precios => [
            ('Pagas', pesosCO(t.pagas), _blanco),
            ('Si vendes todo', pesosCO(t.vendes), _blanco),
            ('Ganas', '${pesosCO(t.ganas)} · ${t.pct.round()} %', _menta),
          ],
        Paso.destino => [
            ('Llegaron', '${_unid(t.unidades)} u.', _blanco),
            ('Repartidas', '${_unid(t.unidades - sinRepartir(_rc))} u.', _blanco),
            if (sinRepartir(_rc) > 0) ('Sin repartir', '${_unid(sinRepartir(_rc))} u.', _ambarBorde),
          ],
        Paso.confirmar => [
            ('Entran', '${_unid(t.unidades)} u.', _blanco),
            ('Pagas', pesosCO(t.pagas), _blanco),
            ('Ganas si vendes todo', pesosCO(t.ganas), _menta),
            ('Códigos nuevos', '${codigosNuevos(_rc)}', _blanco),
          ],
      },
    ];
    final textoBoton = _paso == Paso.confirmar
        ? 'Confirmar recepción'
        : err != null
            ? _corto(err)
            : 'Siguiente: ${nombresPaso[Paso.values[_paso.index + 1]]}';
    return Container(
      color: _oscuro,
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      child: Row(children: [
        for (final (k, v, col) in numeros) ...[
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(k.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w700, color: _oscuroTexto, ls: .6)),
            Text(v, style: cf(size: 18, w: FontWeight.w800, color: col)),
          ]),
          const SizedBox(width: 28),
        ],
        const Spacer(),
        if (_error != null)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Text(_error!, key: const Key('rp_error'), maxLines: 2, overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right, style: cf(size: 13, w: FontWeight.w700, color: _ambarBorde)),
            ),
          ),
        if (_paso != Paso.llego)
          TextButton(
            key: const Key('rp_atras'),
            onPressed: _guardando ? null : () => _ir(Paso.values[_paso.index - 1]),
            child: Text('← ${nombresPaso[Paso.values[_paso.index - 1]]}',
                style: cf(size: 13, w: FontWeight.w600, color: const Color(0xFFD1FAE5))),
          ),
        const SizedBox(width: 10),
        FilledButton(
          key: const Key('rp_siguiente'),
          onPressed: _guardando || (err != null && _paso != Paso.confirmar) ? null : _siguiente,
          style: FilledButton.styleFrom(
            backgroundColor: _menta, foregroundColor: const Color(0xFF00382A),
            disabledBackgroundColor: const Color(0xFF0F6B4E), disabledForegroundColor: _oscuroTexto,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _guardando
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFF00382A)))
              : Text(textoBoton, style: cf(size: 15, w: FontWeight.w800,
                  color: err != null && _paso != Paso.confirmar ? _oscuroTexto : const Color(0xFF00382A))),
        ),
      ]),
    );
  }

  /// «Faltan 16 precios.» → «Faltan 16 precios»; los largos, cortos.
  String _corto(String e) {
    final t = e.endsWith('.') ? e.substring(0, e.length - 1) : e;
    if (t.startsWith('Falta decidir')) return 'Falta 1 por decidir';
    if (t.contains(': faltan') || t.contains(': sobran')) return 'Revisa el reparto';
    return t.length > 34 ? 'Falta algo en este paso' : t;
  }

  // ════════════════════════════════════════════════════════════
  // Piezas comunes

  Widget _dosColumnas(List<Widget> izquierda, Widget derecha) => LayoutBuilder(builder: (_, c) {
        final ancho = c.maxWidth < 1100 ? 250.0 : 300.0;
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: ancho,
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final w in izquierda) ...[w, const SizedBox(height: 14)],
              ]),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(child: derecha),
        ]);
      });

  Widget _caja({required String titulo, required List<Widget> hijos, Color fondo = _blanco, Color borde = _borde,
          Color tituloColor = _gris, Key? key}) =>
      Container(
        key: key,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(14), border: Border.all(color: borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titulo.toUpperCase(), style: cf(size: 11, w: FontWeight.w800, color: tituloColor, ls: .6)),
          const SizedBox(height: 10),
          ...hijos,
        ]),
      );

  Widget _filtro(String texto, int n, Color punto, bool sel, VoidCallback onTap, {Key? key, Color? fondoN, Color? tintaN}) =>
      InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: sel ? (punto == _ambarPunto ? _ambarSuave : _verdeFondo) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: sel ? (punto == _ambarPunto ? _ambarBorde : _verdeBorde) : Colors.transparent),
          ),
          child: Row(children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(color: punto, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(child: Text(texto, style: cf(size: 13, w: FontWeight.w700, color: _tinta))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(color: fondoN ?? const Color(0xFFEEF1F5), borderRadius: BorderRadius.circular(99)),
              child: Text('$n', style: cf(size: 12.5, w: FontWeight.w800, color: tintaN ?? _gris)),
            ),
          ]),
        ),
      );

  Widget _btn(String texto, VoidCallback? onTap, {Key? key, Color fondo = _blanco, Color borde = _borde, Color tinta = _tinta}) =>
      OutlinedButton(
        key: key,
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: fondo, foregroundColor: tinta, side: BorderSide(color: borde),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
        child: Text(texto, textAlign: TextAlign.center, style: cf(size: 13, w: FontWeight.w700, color: tinta)),
      );

  /// La tarjeta blanca de la derecha: título, buscador y la lista que se desliza.
  Widget _lista({required String titulo, required String sub, required List<String> columnas,
      required List<int> flex, required int n, required Widget Function(int) fila, double minAncho = 860,
      List<Color?>? coloresCol, Widget? arriba, String? vacio}) {
    return Container(
      decoration: BoxDecoration(color: _blanco, borderRadius: BorderRadius.circular(14), border: Border.all(color: _borde)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: [
            Text(titulo, style: cf(size: 15, w: FontWeight.w800, color: _tinta)),
            const SizedBox(width: 10),
            Text(sub, style: cf(size: 13, color: _gris)),
            const Spacer(),
            SizedBox(
              width: 260, height: 38,
              child: TextField(
                key: const Key('rp_buscar'),
                controller: _buscar,
                onChanged: (v) => setState(() => _q = v),
                style: cf(size: 13),
                decoration: InputDecoration(
                  hintText: 'Buscar producto o código…', hintStyle: cf(size: 13, color: _gris3),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _gris3),
                  isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _borde)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: const BorderSide(color: _borde)),
                ),
              ),
            ),
          ]),
        ),
        ?arriba,
        const Divider(height: 1, color: _borde),
        Expanded(
          child: LayoutBuilder(builder: (_, c) {
            final ancho = c.maxWidth < minAncho ? minAncho : c.maxWidth;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: ancho,
                child: Column(children: [
                  Container(
                    color: _suave,
                    padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
                    child: Row(children: [
                      for (var i = 0; i < columnas.length; i++) ...[
                        if (i > 0) const SizedBox(width: 14),
                        Expanded(
                          flex: flex[i],
                          child: Text(columnas[i].toUpperCase(),
                              textAlign: columnas[i].startsWith(' ') ? TextAlign.right : TextAlign.left,
                              style: cf(size: 11, w: FontWeight.w800, color: coloresCol?[i] ?? _gris, ls: .5)),
                        ),
                      ],
                    ]),
                  ),
                  const Divider(height: 1, color: _borde),
                  Expanded(
                    child: n == 0
                        ? Center(child: Padding(
                            padding: const EdgeInsets.all(30),
                            child: Text(vacio ?? 'No hay productos aquí.', style: cf(size: 14, color: _gris2))))
                        : ListView.builder(
                            itemCount: n,
                            itemBuilder: (_, i) => fila(i),
                          ),
                  ),
                ]),
              ),
            );
          }),
        ),
      ]),
    );
  }

  Widget _filaBase({required List<int> flex, required List<Widget> celdas, Color fondo = _blanco, Color? marca, Key? key}) =>
      Container(
        key: key,
        decoration: BoxDecoration(
          color: fondo,
          border: Border(
            bottom: const BorderSide(color: _linea),
            left: BorderSide(color: marca ?? Colors.transparent, width: 3),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(13, 10, 16, 10),
        child: Row(children: [
          for (var i = 0; i < celdas.length; i++) ...[
            if (i > 0) const SizedBox(width: 14),
            Expanded(flex: flex[i], child: celdas[i]),
          ],
        ]),
      );

  Widget _producto(LineaPaso p, {String? debajo, bool chip = true}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(p.esNuevo ? p.nombre : (p.producto?['nombre'] ?? p.nombre).toString(),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 14, w: FontWeight.w700, color: _tinta)),
          const SizedBox(height: 3),
          Row(children: [
            if (chip) ...[
              _chip(p.esNuevo ? 'Nuevo' : 'Ya lo tienes', p.esNuevo ? _azulFondo : _verdeFondo, p.esNuevo ? _azul : _verde),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(debajo ?? '${_unid(p.r.cantidad)} unidades',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12, color: _gris2)),
            ),
          ]),
        ],
      );

  Widget _chip(String t, Color fondo, Color tinta) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: cf(size: 11, w: FontWeight.w700, color: tinta)),
      );

  Widget _campoPesos(String k, double valor, ValueChanged<double?> onCambio,
          {String hint = '', Color borde = _verdeBorde, Color fondo = _blanco, Color? hintColor}) =>
      SizedBox(
        height: 40,
        child: TextField(
          key: Key(k),
          controller: _ctl(k, valor > 0 ? _miles(valor) : ''),
          inputFormatters: [_Miles()],
          keyboardType: TextInputType.number,
          onChanged: (t) => setState(() => onCambio(_num(t))),
          style: cf(size: 15, w: FontWeight.w800, color: _tinta),
          decoration: InputDecoration(
            prefixText: '\$ ', prefixStyle: cf(size: 14, w: FontWeight.w700, color: _gris2),
            hintText: hint, hintStyle: cf(size: 13, w: FontWeight.w600, color: hintColor ?? _gris3),
            filled: true, fillColor: fondo, isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: borde, width: 1.5)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _verde, width: 2)),
          ),
        ),
      );

  Widget _barra(double frac, Color color) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(
          value: frac.clamp(0, 1).toDouble(), minHeight: 6,
          backgroundColor: _linea, valueColor: AlwaysStoppedAnimation(color),
        ),
      );

  // ════════════════════════════════════════════════════════════
  // ① Lo que llegó

  Widget _pasoLlego() {
    final lista = _rc.lineas.where(_coincide).toList();
    final distintos = _rc.lineas.where((p) => etiquetaDiferencia(p.r) != null).length;
    final falt = faltantes(_rc);
    const flex = [14, 5, 7, 7, 12];
    return _dosColumnas([
      _caja(titulo: 'Cómo llegó', hijos: [
        _numeroGrande('${_rc.lineas.length - distintos}', 'llegaron como en la orden', _verde),
        const SizedBox(height: 8),
        _numeroGrande('$distintos', 'con algo distinto', distintos > 0 ? _ambar : _gris),
        const SizedBox(height: 12),
        _btn('Todo llegó como en la orden', () => _refrescar(() {
              for (final p in _rc.lineas) {
                _cambiarCant(p, p.r.pendiente);
                p.r.costo = p.r.costoOrden;
                p.r.noLlega = false;
              }
              _avisoFactura = null;
            }), key: const Key('rp_todo_igual')),
      ]),
      if (widget.onCompararFactura != null && widget.orden['factura'] != null)
        _caja(titulo: 'Factura del proveedor', hijos: [
          Text('${(widget.orden['factura'] as Map)['nombre'] ?? 'factura.pdf'}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 13, w: FontWeight.w700)),
          const SizedBox(height: 8),
          _btn(_leyendoFactura ? 'Leyendo…' : 'Comparar con la factura', _leyendoFactura ? null : _compararFactura,
              key: const Key('rp_comparar'), borde: _verdeBorde, tinta: _verde),
          if (_avisoFactura != null) ...[
            const SizedBox(height: 8),
            Text(_avisoFactura!, style: cf(size: 12.5, color: _gris, h: 1.4)),
          ],
        ]),
      if (falt.isNotEmpty)
        _caja(
          titulo: 'Llegaron incompletos',
          fondo: _ambarSuave, borde: _ambarBorde, tituloColor: _ambar,
          hijos: [
            Text('A ${falt.length == 1 ? '1 producto le faltan' : '${falt.length} productos les faltan'} unidades. '
                'Dile a cada uno si lo que falta llega después o ya no llega.',
                style: cf(size: 12.5, color: _ambar, h: 1.45)),
            const SizedBox(height: 8),
            Text('Si ya no llega, la orden se cierra y le debes solo lo que llegó.',
                style: cf(size: 12, color: _ambar, h: 1.4)),
          ],
        ),
    ], _lista(
      titulo: 'Lo que llegó',
      sub: 'Cambia solo lo que llegó distinto',
      columnas: const ['Producto', ' Pediste', 'Llegaron', 'Costo (cada uno)', 'Qué pasó'],
      flex: flex,
      n: lista.length,
      fila: (i) {
        final p = lista[i];
        final dif = etiquetaDiferencia(p.r);
        final falta = p.r.cantidad < p.r.pendiente;
        return _filaBase(
          key: Key('rp_llego_${p.id}'),
          flex: flex,
          fondo: falta ? _ambarSuave : _blanco,
          marca: dif != null ? _ambarPunto : null,
          celdas: [
            _producto(p, chip: false, debajo: p.codigoProveedor.isEmpty ? null : 'Proveedor: ${p.codigoProveedor}'),
            Text(_unid(p.r.pendiente), textAlign: TextAlign.right, style: cf(size: 15, w: FontWeight.w800)),
            _contador('rp_cant_${p.id}', p.r.cantidad, (v) {
              _cambiarCant(p, v);
            }),
            _campoPesos('rp_costo_${p.id}', p.r.costo, (v) => p.r.costo = v ?? 0,
                borde: p.r.costo != p.r.costoOrden ? _ambarBorde : _borde),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(dif ?? '✓ Igual que la orden',
                  style: cf(size: 13, w: FontWeight.w700, color: dif == null ? _verde : _ambar)),
              if (falta && p.r.cantidad >= 0) ...[
                const SizedBox(height: 6),
                Wrap(spacing: 6, children: [
                  _opcion('Llega después', !p.r.noLlega, () => setState(() => p.r.noLlega = false),
                      key: Key('rp_despues_${p.id}')),
                  _opcion('Ya no llega', p.r.noLlega, () => setState(() => p.r.noLlega = true),
                      key: Key('rp_nollega_${p.id}')),
                ]),
              ],
            ]),
          ],
        );
      },
    ));
  }

  void _cambiarCant(LineaPaso p, double v) {
    final antes = Map<String, double>.from(p.r.reparto);
    cambiarCantidad(_rc.orden, p.r, v);
    // La orden no dice a dónde va: lo de antes se ajusta, o todo a la bodega.
    if (p.r.reparto.isEmpty && p.r.llego) {
      p.r.reparto = antes.length == 1 ? {antes.keys.first: p.r.cantidad} : {claveBodega: p.r.cantidad};
    }
    for (final k in _c.keys.where((k) => k.startsWith('rp_dest_${p.id}_')).toList()) {
      _c.remove(k)?.dispose();
    }
  }

  Widget _numeroGrande(String n, String texto, Color color) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(n, style: cf(size: 24, w: FontWeight.w800, color: color)),
        const SizedBox(width: 8),
        Expanded(child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(texto, style: cf(size: 13, color: _gris)),
        )),
      ]);

  Widget _opcion(String t, bool sel, VoidCallback onTap, {Key? key}) => InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: sel ? _verde : _blanco,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: sel ? _verde : _borde),
          ),
          child: Text(t, style: cf(size: 12, w: FontWeight.w700, color: sel ? _blanco : _gris)),
        ),
      );

  /// − [n] + que ocupa toda la celda.
  Widget _contador(String k, double valor, ValueChanged<double> onCambio,
      {Color borde = _borde, Color fondo = _blanco, Color botones = const Color(0xFFF4F6FA), Color tinta = _gris,
      double? tope}) {
    final c = _ctl(k, _unid(valor));
    void poner(double v) {
      final x = v < 0 ? 0.0 : (tope != null && v > tope ? tope : v);
      setState(() => onCambio(x));
      final t = _unid(x);
      if (c.text != t) c.text = t;
    }
    Widget boton(String s, VoidCallback f, String kk) => InkWell(
          key: Key(kk),
          onTap: f,
          child: Container(width: 32, alignment: Alignment.center, color: botones,
              child: Text(s, style: cf(size: 16, w: FontWeight.w800, color: tinta))),
        );
    return Container(
      height: 38,
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10), border: Border.all(color: borde, width: 1.5)),
      clipBehavior: Clip.antiAlias,
      child: Row(children: [
        boton('−', () => poner(valor - 1), '${k}_menos'),
        Expanded(
          child: TextField(
            key: Key(k),
            controller: c,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
            onChanged: (t) {
              final v = _num(t) ?? 0;
              final x = tope != null && v > tope ? tope : v;
              setState(() => onCambio(x));
              // Si se pasó de lo que llegó, el recuadro muestra lo que quedó.
              if (x != v) {
                final s = _unid(x);
                c.value = TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
              }
            },
            onSubmitted: (_) => poner(_num(c.text) ?? 0),
            style: cf(size: 15, w: FontWeight.w800, color: _tinta),
            decoration: const InputDecoration(border: InputBorder.none, isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 9)),
          ),
        ),
        boton('+', () => poner(valor + 1), '${k}_mas'),
      ]),
    );
  }

  // ════════════════════════════════════════════════════════════
  // ② Productos: ¿es el mismo o es otro?

  Widget _pasoProductos() {
    final c = conteoBarrido(_rc);
    final llegaron = _rc.llegaron.where(_coincide).toList();
    final parecidos = llegaron.where((p) => p.estado == 'parecido').toList();
    final nuevos = llegaron.where((p) => p.esNuevo).toList();
    final tienes = llegaron.where((p) => p.estado == 'tienes').toList();
    final faltan = porDecidir(_rc);
    return _dosColumnas([
      _caja(titulo: 'Leí ${_rc.llegaron.length} productos', hijos: [
        _numeroGrande('${c.tienes}', 'ya los tienes: se suman', _verde),
        const SizedBox(height: 6),
        _numeroGrande('${c.parecidos}', 'se parecen a uno tuyo', _morado),
        const SizedBox(height: 6),
        _numeroGrande('${c.nuevos}', 'son nuevos', _azul),
        const Divider(height: 22, color: _linea),
        Text(codigosNuevos(_rc) == 1 ? '1 código propio nuevo' : '${codigosNuevos(_rc)} códigos propios nuevos',
            key: const Key('rp_codigos_nuevos'), style: cf(size: 14, w: FontWeight.w800, color: _tinta)),
        const SizedBox(height: 3),
        Text('Se crean al confirmar, uno por producto nuevo.', style: cf(size: 12, color: _gris2)),
      ]),
      if (faltan > 0)
        _caja(
          titulo: 'Falta decidir',
          fondo: _ambarSuave, borde: _ambarBorde, tituloColor: _ambar,
          hijos: [
            Text(faltan == 1 ? '1 producto se parece a uno tuyo: dime si es el mismo o es otro.'
                : '$faltan productos se parecen a uno tuyo: dime si es el mismo o es otro.',
                style: cf(size: 12.5, color: _ambar, h: 1.45)),
          ],
        ),
      _caja(titulo: 'La libreta del proveedor', hijos: [
        Text('Lo que decidas aquí queda guardado con el código del proveedor. '
            'La próxima factura lo reconoce sola.',
            style: cf(size: 12.5, color: _gris, h: 1.45)),
      ]),
    ], Container(
      decoration: BoxDecoration(color: _blanco, borderRadius: BorderRadius.circular(14), border: Border.all(color: _borde)),
      clipBehavior: Clip.antiAlias,
      child: ListView(padding: const EdgeInsets.all(18), children: [
        if (parecidos.isNotEmpty) ...[
          _tituloSeccion('Se parecen a uno tuyo: ¿es el mismo?', '${parecidos.length}'),
          for (final p in parecidos) _tarjetaParecido(p),
          const SizedBox(height: 18),
        ],
        _tituloSeccion('Nuevos: nombre y categoría', '${nuevos.length}'),
        if (nuevos.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('No hay productos nuevos en esta orden.', style: cf(size: 13, color: _gris2)),
          ),
        for (final p in nuevos) _filaNuevo(p),
        const SizedBox(height: 18),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: const Key('rp_ya_tienes'),
            tilePadding: EdgeInsets.zero,
            title: Text('Ya los tienes (${tienes.length})', style: cf(size: 15, w: FontWeight.w800, color: _tinta)),
            subtitle: Text('Se suman a tu producto. Si uno no es el mismo, cámbialo.', style: cf(size: 12, color: _gris2)),
            children: [for (final p in tienes) _filaTienes(p)],
          ),
        ),
      ]),
    ));
  }

  Widget _tituloSeccion(String t, String n) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Text(t, style: cf(size: 15, w: FontWeight.w800, color: _tinta)),
          const SizedBox(width: 8),
          Text(n, style: cf(size: 13, color: _gris)),
        ]),
      );

  Widget _tarjetaParecido(LineaPaso p) {
    final elegido = p.unirA?['id'] ?? (p.parecidos.isNotEmpty ? p.parecidos.first['id'] : null);
    final decidido = p.decidido;
    return Container(
      key: Key('rp_parecido_${p.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: decidido ? _blanco : _ambarSuave,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: decidido ? _borde : _ambarBorde),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 5,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('EN LA FACTURA', style: cf(size: 10.5, w: FontWeight.w800, color: _gris2, ls: .5)),
              const SizedBox(height: 3),
              Text(p.r.nombre, style: cf(size: 14, w: FontWeight.w700)),
              Text([
                if (p.codigoProveedor.isNotEmpty) 'Código ${p.codigoProveedor}',
                '${_unid(p.r.cantidad)} u. a ${pesosCO(p.r.costo)}',
              ].join(' · '), style: cf(size: 12, color: _gris2)),
            ]),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Icon(Icons.arrow_forward_rounded, color: _gris3, size: 20),
          ),
          Expanded(
            flex: 7,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('SE PARECE A ESTE TUYO', style: cf(size: 10.5, w: FontWeight.w800, color: _gris2, ls: .5)),
              const SizedBox(height: 3),
              for (final c in p.parecidos)
                InkWell(
                  key: Key('rp_cand_${p.id}_${c['id']}'),
                  onTap: () => setState(() {
                    if (p.eleccion == Eleccion.unir) {
                      unir(p, c);
                      _c.remove('rp_venta_${p.id}')?.dispose();
                      _c.remove('rp_may_${p.id}')?.dispose();
                    } else {
                      p.unirA = c;
                    }
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Icon(elegido == c['id'] ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                          size: 18, color: elegido == c['id'] ? _verde : _gris3),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text.rich(TextSpan(children: [
                          TextSpan(text: '${c['nombre']}', style: cf(size: 13.5, w: FontWeight.w700)),
                          TextSpan(
                              text: '  ${c['codigo_barras'] ?? ''} · ${pesosCO(numDe(c['precio_venta']))} · '
                                  'hay ${_unid(_total(c))}',
                              style: cf(size: 12, color: _gris2)),
                        ])),
                      ),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          if (decidido)
            Text(p.eleccion == Eleccion.unir ? '✓ Es el mismo: se suma a ese' : '✓ Es otro: se crea nuevo',
                style: cf(size: 13, w: FontWeight.w800, color: _verde)),
          const Spacer(),
          _botonDecision('Es el mismo: unir', p.eleccion == Eleccion.unir, () => setState(() {
                unir(p, p.parecidos.firstWhere((c) => c['id'] == elegido, orElse: () => p.parecidos.first));
                _c.remove('rp_venta_${p.id}')?.dispose();
                _c.remove('rp_may_${p.id}')?.dispose();
              }), key: Key('rp_unir_${p.id}')),
          const SizedBox(width: 8),
          _botonDecision('Es otro: nuevo', p.eleccion == Eleccion.nuevo, () => setState(() {
                crearNuevo(p);
                _c.remove('rp_venta_${p.id}')?.dispose();
                _c.remove('rp_may_${p.id}')?.dispose();
              }), key: Key('rp_nuevo_${p.id}')),
        ]),
      ]),
    );
  }

  double _total(Map c) => ((c['existencias'] as Map?) ?? const {}).values.fold(0.0, (a, v) => a + numDe(v));

  Widget _botonDecision(String t, bool sel, VoidCallback onTap, {Key? key}) => sel
      ? FilledButton(
          key: key, onPressed: onTap,
          style: FilledButton.styleFrom(backgroundColor: _verde,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: Text(t, style: cf(size: 13, w: FontWeight.w800, color: _blanco)),
        )
      : OutlinedButton(
          key: key, onPressed: onTap,
          style: OutlinedButton.styleFrom(side: const BorderSide(color: _borde),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: Text(t, style: cf(size: 13, w: FontWeight.w700, color: _tinta)),
        );

  Widget _filaNuevo(LineaPaso p) {
    final sug = p.sugerida;
    final cats = _rc.categorias;
    final usaNueva = p.categoriaNueva != null;
    return Container(
      key: Key('rp_filanuevo_${p.id}'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _linea))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          flex: 6,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              height: 40,
              child: TextField(
                key: Key('rp_nombre_${p.id}'),
                controller: _ctl('rp_nombre_${p.id}', p.nombre),
                onChanged: (t) => setState(() => p.nombre = t),
                textCapitalization: TextCapitalization.characters,
                style: cf(size: 14, w: FontWeight.w700),
                decoration: _deco('Nombre del producto'),
              ),
            ),
            const SizedBox(height: 4),
            Text([
              if (p.codigoProveedor.isNotEmpty) 'Proveedor: ${p.codigoProveedor}',
              '${_unid(p.r.cantidad)} u.',
              'se crea con código propio al confirmar',
            ].join(' · '), style: cf(size: 12, color: _gris2)),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          flex: 5,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              height: 40,
              child: usaNueva
                  ? TextField(
                      key: Key('rp_catnueva_${p.id}'),
                      controller: _ctl('rp_catnueva_${p.id}', p.categoriaNueva ?? ''),
                      onChanged: (t) => setState(() => p.categoriaNueva = t),
                      style: cf(size: 13.5, w: FontWeight.w600),
                      decoration: _deco('Nombre de la categoría nueva').copyWith(
                        suffixIcon: IconButton(
                          tooltip: 'Elegir una que ya existe',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() => p.categoriaNueva = null),
                        ),
                      ),
                    )
                  : DropdownButtonFormField<int>(
                      key: Key('rp_cat_${p.id}'),
                      initialValue: cats.any((c) => c['id'] == p.categoriaId) ? p.categoriaId : null,
                      isExpanded: true,
                      hint: Text('Elige la categoría', style: cf(size: 13.5, color: _gris3)),
                      decoration: _deco(''),
                      items: [
                        for (final c in cats)
                          DropdownMenuItem(value: c['id'] as int, child: Text('${c['nombre']}', style: cf(size: 13.5))),
                        DropdownMenuItem(value: -1,
                            child: Text('+ Categoría nueva…', style: cf(size: 13.5, w: FontWeight.w700, color: _verde))),
                      ],
                      onChanged: (v) => setState(() {
                        if (v == -1) {
                          p.categoriaNueva = '';
                        } else {
                          p.categoriaId = v;
                        }
                      }),
                    ),
            ),
            const SizedBox(height: 4),
            if (sug != null && p.categoriaId == sug['id'] && !usaNueva)
              Text('✓ ${sug['razon']}', style: cf(size: 12, color: _verde))
            else if (sug == null && p.categoriaId == null && !usaNueva)
              Text('No encontré parecidos: elígela tú', style: cf(size: 12, w: FontWeight.w600, color: _ambar)),
          ]),
        ),
        if (p.estado == 'parecido') ...[
          const SizedBox(width: 10),
          TextButton(
            key: Key('rp_volver_parecido_${p.id}'),
            onPressed: () => setState(() => p.eleccion = Eleccion.pendiente),
            child: Text('¿Era el mismo?', style: cf(size: 12.5, w: FontWeight.w700, color: _verde)),
          ),
        ],
      ]),
    );
  }

  InputDecoration _deco(String hint) => InputDecoration(
        hintText: hint, hintStyle: cf(size: 13, color: _gris3),
        isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _verdeBorde, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _verde, width: 2)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  Widget _filaTienes(LineaPaso p) => Container(
        key: Key('rp_tienes_${p.id}'),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: _linea))),
        child: Row(children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '${p.producto?['nombre'] ?? p.nombre}', style: cf(size: 13.5, w: FontWeight.w700)),
              TextSpan(text: '  ${p.producto?['codigo_barras'] ?? ''}', style: cf(size: 12, color: _gris2)),
              if (p.r.nombre != '${p.producto?['nombre']}')
                TextSpan(text: '  · en la factura: ${p.r.nombre}', style: cf(size: 12, color: _gris2)),
            ])),
          ),
          if (p.porLibreta) ...[
            _chip('Por la libreta', _verdeFondo, _verde),
            const SizedBox(width: 8),
          ],
          Text('+${_unid(p.r.cantidad)} u.', style: cf(size: 13, w: FontWeight.w800, color: _verde)),
          const SizedBox(width: 8),
          TextButton(
            key: Key('rp_noes_${p.id}'),
            onPressed: () => setState(() => crearNuevo(p)),
            child: Text('No es este', style: cf(size: 12.5, w: FontWeight.w700, color: _gris)),
          ),
        ]),
      );

  // ════════════════════════════════════════════════════════════
  // ③ Precios

  Widget _pasoPrecios() {
    final todos = _rc.llegaron.toList();
    final lista = todos.where((p) => cumpleFiltroPrecio(p, _filtroPrecio) && _coincide(p)).toList()
      ..sort((a, b) => _orden(a).compareTo(_orden(b)));
    final conPrecio = todos.where((p) => !sinPrecio(p)).length;
    final may = _rc.mayoreo;
    final flex = may ? const [13, 6, 9, 14, 8] : const [15, 6, 10, 16];
    final nSin = todos.where(sinPrecio).length;
    final titulo = switch (_filtroPrecio) {
      FiltroPrecio.sinPrecio => 'Sin precio',
      FiltroPrecio.pierdes => 'Pierdes plata',
      FiltroPrecio.subio => 'Subió el costo',
      FiltroPrecio.todos => 'Todos',
    };
    return _dosColumnas([
      _caja(titulo: 'Mostrar', hijos: [
        _filtro('Sin precio', nSin, _ambarPunto, _filtroPrecio == FiltroPrecio.sinPrecio,
            () => setState(() => _filtroPrecio = FiltroPrecio.sinPrecio),
            key: const Key('rp_f_sinprecio'), fondoN: _ambarFondo, tintaN: _ambar),
        _filtro('Pierdes plata', todos.where(pierdes).length, _rojoBarra, _filtroPrecio == FiltroPrecio.pierdes,
            () => setState(() => _filtroPrecio = FiltroPrecio.pierdes),
            key: const Key('rp_f_pierdes'), fondoN: const Color(0xFFFEE2E2), tintaN: _rojo),
        _filtro('Subió el costo', todos.where(subioCosto).length, const Color(0xFF0284C7),
            _filtroPrecio == FiltroPrecio.subio, () => setState(() => _filtroPrecio = FiltroPrecio.subio),
            key: const Key('rp_f_subio')),
        _filtro('Todos', todos.length, _gris3, _filtroPrecio == FiltroPrecio.todos,
            () => setState(() => _filtroPrecio = FiltroPrecio.todos), key: const Key('rp_f_todos')),
      ]),
      _caja(titulo: 'Poner precio rápido', hijos: [
        Text(nSin == 0 ? 'Todos tienen precio. Cambia los que quieras a mano.'
            : 'A los $nSin que no tienen precio, para ganar:', style: cf(size: 13, color: _gris, h: 1.4)),
        const SizedBox(height: 8),
        Row(children: [
          for (final pct in const [30, 50, 80, 100]) ...[
            if (pct != 30) const SizedBox(width: 6),
            Expanded(child: _btn('$pct %', nSin == 0 ? null : () => _refrescar(() => gananciaASinPrecio(_rc, pct.toDouble())),
                key: Key('rp_pct_$pct'))),
          ],
        ]),
        const SizedBox(height: 6),
        Text('Después puedes cambiar cualquiera a mano.', style: cf(size: 12, color: _gris2)),
      ]),
      if (may)
        _caja(
          key: const Key('rp_caja_mayor'),
          titulo: 'Por mayor', fondo: _azulSuave, borde: _azulBorde, tituloColor: _azul,
          hijos: [
            Text.rich(TextSpan(style: cf(size: 13, h: 1.45), children: [
              const TextSpan(text: 'Tu empresa vende por mayor'),
              if (_rc.mayoreoDesde != null) ...[
                const TextSpan(text: ' desde '),
                TextSpan(text: '${_rc.mayoreoDesde} unidades', style: cf(size: 13, w: FontWeight.w800)),
              ],
              const TextSpan(text: '. Si lo dejas vacío, ese producto no tiene precio por mayor.'),
            ])),
            const SizedBox(height: 8),
            _btn('Poner 15 % menos que el normal', () => _refrescar(() => mayoreoMenos(_rc, 15)),
                key: const Key('rp_mayor15'), borde: _azulBorde, tinta: _azul),
          ],
        ),
      _caja(titulo: 'Cómo vas', hijos: [
        Row(children: [
          Expanded(child: Text('Con precio', style: cf(size: 13, color: _gris))),
          Text('$conPrecio de ${todos.length}', style: cf(size: 13, w: FontWeight.w800)),
        ]),
        const SizedBox(height: 8),
        _barra(todos.isEmpty ? 1 : conPrecio / todos.length, _verdeBarra),
        const SizedBox(height: 8),
        Text('El precio queda en el producto para todas las tiendas. Los que ya tienes traen su precio de hoy.',
            style: cf(size: 12, color: _gris2, h: 1.4)),
      ]),
    ], _lista(
      titulo: titulo,
      sub: '${lista.length} productos',
      columnas: ['Producto', ' Te cuesta', 'Lo vendes a', 'Ganas por cada uno', if (may) 'Por mayor'],
      coloresCol: [null, null, null, null, if (may) _azul],
      flex: flex,
      n: lista.length,
      vacio: _filtroPrecio == FiltroPrecio.sinPrecio ? '✓ Todos tienen precio.' : null,
      fila: (i) => _filaPrecio(lista[i], flex, may),
    ));
  }

  int _orden(LineaPaso p) => sinPrecio(p) ? 0 : pierdes(p) ? 1 : subioCosto(p) ? 2 : 3;

  Widget _filaPrecio(LineaPaso p, List<int> flex, bool may) {
    final r = p.r;
    final falta = sinPrecio(p);
    final pierde = pierdes(p);
    final sug = sugerenciaPrecio(p);
    final ganas = r.venta - r.costo;
    final pct = margen(r.costo, r.venta);
    final antes = p.costoHoy > 0
        ? (r.costo == p.costoHoy ? 'Igual que antes' : 'antes ${pesosCO(p.costoHoy)}')
        : '';
    return _filaBase(
      key: Key('rp_precio_${p.id}'),
      flex: flex,
      fondo: falta ? _ambarSuave : pierde ? _rojoFondo : _blanco,
      marca: falta ? _ambarPunto : pierde ? _rojoBarra : null,
      celdas: [
        _producto(p),
        Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          Text(pesosCO(r.costo), style: cf(size: 14, w: FontWeight.w800)),
          if (antes.isNotEmpty)
            Text(antes, style: cf(size: 12, color: subioCosto(p) ? _ambar : _gris2)),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          _campoPesos('rp_venta_${p.id}', r.venta, (v) => r.venta = v ?? 0,
              hint: 'Escribe el precio', hintColor: const Color(0xFFB45309),
              borde: falta ? _ambarBorde : pierde ? _rojoBorde : _verdeBorde,
              fondo: falta ? _ambarFondo : _blanco),
          const SizedBox(height: 3),
          Text(falta ? 'Falta el precio' : pierde ? 'Más barato que lo que te cuesta'
              : (p.ventaHoy > 0 && r.venta == p.ventaHoy ? 'Precio de hoy' : p.ventaHoy > 0 ? 'Hoy: ${pesosCO(p.ventaHoy)}' : ''),
              style: cf(size: 12, color: falta ? _ambar : pierde ? _rojo : _gris2)),
        ]),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(falta ? '—' : pierde ? 'Pierdes ${pesosCO(-ganas)}' : '${pesosCO(ganas)} · ${pct.round()} %',
                  style: cf(size: 13.5, w: FontWeight.w800, color: falta ? _gris3 : pierde ? _rojo : _verde)),
              const SizedBox(height: 5),
              _barra(falta ? 0 : pierde ? .08 : (pct / 200), pierde ? _rojoBarra : _verdeBarra),
            ]),
          ),
          if (sug != null) ...[
            const SizedBox(width: 10),
            InkWell(
              key: Key('rp_usar_${p.id}'),
              onTap: () => setState(() {
                r.venta = sug.$2;
                _c['rp_venta_${p.id}']?.text = _miles(sug.$2);
              }),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(color: _verdeFondo, borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _verdeBorde)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('Usar ${pesosCO(sug.$2)}', style: cf(size: 12, w: FontWeight.w800, color: _verde)),
                  Text('ganas como antes', style: cf(size: 11.5, color: _verde)),
                ]),
              ),
            ),
          ],
        ]),
        if (may)
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            _campoPesos('rp_may_${p.id}', r.mayoreo ?? 0, (v) => r.mayoreo = v, hint: 'Opcional',
                borde: (r.mayoreo ?? 0) > r.venta && r.venta > 0 ? _rojoBorde : _borde),
            const SizedBox(height: 3),
            Text((r.mayoreo ?? 0) > r.venta && r.venta > 0 ? 'Más alto que el normal'
                : (r.mayoreo ?? 0) > 0 && _rc.mayoreoDesde != null ? 'Desde ${_rc.mayoreoDesde} unidades' : '',
                style: cf(size: 12, color: (r.mayoreo ?? 0) > r.venta && r.venta > 0 ? _rojo : _gris2)),
          ]),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════
  // ④ A dónde va

  Color _colorDestino(Destino d, int i) => d.bodega ? _bodBarra : _coloresTienda[i % _coloresTienda.length];

  Widget _pasoDestino() {
    final dest = _rc.destinos;
    final todos = _rc.llegaron.toList();
    final lista = todos.where((p) {
      final ok = switch (_filtroDestino) {
        'falta' => p.r.repartido != p.r.cantidad,
        'nuevos' => p.esNuevo,
        _ => true,
      };
      return ok && _coincide(p);
    }).toList()
      ..sort((a, b) => (a.r.repartido == a.r.cantidad ? 1 : 0).compareTo(b.r.repartido == b.r.cantidad ? 1 : 0));
    final tot = totalesPorDestino(todos.map((p) => p.r).toList());
    final sin = sinRepartir(_rc);
    final flex = [12, 4, for (final _ in dest) 6, 9];
    return _dosColumnas([
      _caja(titulo: 'Cómo va quedando', hijos: [
        for (var i = 0; i < dest.length; i++) ...[
          _lugar(dest[i], _colorDestino(dest[i], i), tot[dest[i].clave] ?? 0,
              todos.where((p) => (p.r.reparto[dest[i].clave] ?? 0) > 0).length),
          const SizedBox(height: 8),
        ],
        if (sin > 0)
          Container(
            key: const Key('rp_sin_repartir'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _ambarSuave, borderRadius: BorderRadius.circular(10), border: Border.all(color: _ambarBorde)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Sin repartir', style: cf(size: 13, w: FontWeight.w800, color: _ambar)),
              Text('${_unid(sin)} u.', style: cf(size: 20, w: FontWeight.w800, color: _ambar)),
            ]),
          ),
      ]),
      _caja(titulo: 'Mostrar', hijos: [
        _filtro('Falta repartir', todos.where((p) => p.r.repartido != p.r.cantidad).length, _ambarPunto,
            _filtroDestino == 'falta', () => setState(() => _filtroDestino = 'falta'),
            key: const Key('rp_fd_falta'), fondoN: _ambarFondo, tintaN: _ambar),
        _filtro('Nuevos', todos.where((p) => p.esNuevo).length, const Color(0xFF0284C7), _filtroDestino == 'nuevos',
            () => setState(() => _filtroDestino = 'nuevos'), key: const Key('rp_fd_nuevos')),
        _filtro('Todos', todos.length, _gris3, _filtroDestino == 'todos',
            () => setState(() => _filtroDestino = 'todos'), key: const Key('rp_fd_todos')),
      ]),
      _caja(titulo: 'Repartir todo de una vez', hijos: [
        _btn('Todo a la bodega', () => _refrescar(() => todoA(_rc, claveBodega)),
            key: const Key('rp_todo_bodega'), fondo: _bodFondo, borde: _bodBorde, tinta: _bod),
        for (final d in dest.where((d) => !d.bodega)) ...[
          const SizedBox(height: 6),
          _btn('Todo a ${d.nombre}', () => _refrescar(() => todoA(_rc, d.clave)), key: Key('rp_todo_${d.clave}')),
        ],
        if (dest.where((d) => !d.bodega).length > 1) ...[
          const SizedBox(height: 6),
          _btn('Mitad y mitad entre las tiendas', () => _refrescar(() => mitadEntreTiendas(_rc)),
              key: const Key('rp_mitad')),
        ],
        const SizedBox(height: 8),
        Text('Lo que va a la bodega queda listo para mandarlo después desde Inventario → Bodega.',
            style: cf(size: 12, color: _gris2, h: 1.4)),
      ]),
    ], _lista(
      titulo: switch (_filtroDestino) { 'falta' => 'Falta repartir', 'nuevos' => 'Nuevos', _ => 'Todos' },
      sub: '${lista.length} productos',
      columnas: ['Producto', ' Llegaron', for (final d in dest) d.nombre, 'Cómo queda'],
      coloresCol: [null, null, for (var i = 0; i < dest.length; i++) dest[i].bodega ? _bod : _verde, null],
      flex: flex,
      minAncho: 520.0 + dest.length * 150,
      n: lista.length,
      vacio: _filtroDestino == 'falta' ? '✓ Todo está repartido.' : null,
      fila: (i) => _filaDestino(lista[i], dest, flex),
    ));
  }

  Widget _lugar(Destino d, Color color, double unidades, int productos) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: d.bodega ? _bodFondo : _blanco,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: d.bodega ? _bodBorde : _borde),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 7),
            Expanded(child: Text(d.nombre, style: cf(size: 13, w: FontWeight.w800, color: d.bodega ? _bod : _tinta))),
          ]),
          const SizedBox(height: 2),
          Text('${_unid(unidades)} u.', style: cf(size: 20, w: FontWeight.w800, color: _tinta)),
          Text(d.bodega ? 'en $productos productos · se manda después' : 'en $productos productos',
              style: cf(size: 12, color: _gris)),
        ]),
      );

  String _hoy(LineaPaso p, List<Destino> dest) {
    if (p.producto == null) return 'Producto nuevo';
    final ex = p.existencias;
    final partes = <String>[];
    for (final d in dest) {
      final k = d.bodega ? _rc.idBodega : d.clave;
      final n = k == null ? 0.0 : (ex[k] ?? 0);
      partes.add('${d.bodega ? 'Bodega' : d.nombre.replaceFirst('Tienda ', '')} ${_unid(n)}');
    }
    return 'Hoy: ${partes.join(' · ')}';
  }

  Widget _filaDestino(LineaPaso p, List<Destino> dest, List<int> flex) {
    final r = p.r;
    final falta = r.cantidad - r.repartido;
    final ok = falta == 0;
    return _filaBase(
      key: Key('rp_destino_${p.id}'),
      flex: flex,
      fondo: ok ? _blanco : _ambarSuave,
      marca: ok ? null : _ambarPunto,
      celdas: [
        _producto(p, chip: false, debajo: _hoy(p, dest)),
        Text(_unid(r.cantidad), textAlign: TextAlign.right, style: cf(size: 15, w: FontWeight.w800)),
        for (final d in dest)
          _contador('rp_dest_${p.id}_${d.clave}', r.reparto[d.clave] ?? 0, (v) => ponerEn(p, d.clave, v),
              tope: (r.reparto[d.clave] ?? 0) + (falta > 0 ? falta : 0),
              borde: d.bodega ? _bodBorde : _borde, fondo: d.bodega ? _bodFondo : _blanco,
              botones: d.bodega ? const Color(0xFFFFEDD5) : const Color(0xFFF4F6FA), tinta: d.bodega ? _bod : _gris),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 8,
              child: Row(children: [
                for (var i = 0; i < dest.length; i++)
                  if ((r.reparto[dest[i].clave] ?? 0) > 0)
                    Expanded(flex: ((r.reparto[dest[i].clave]! / (r.cantidad == 0 ? 1 : r.cantidad)) * 1000).round(),
                        child: Container(color: _colorDestino(dest[i], i))),
                if (falta > 0)
                  Expanded(flex: ((falta / (r.cantidad == 0 ? 1 : r.cantidad)) * 1000).round(),
                      child: Container(color: _linea)),
              ]),
            ),
          ),
          const SizedBox(height: 5),
          Row(children: [
            Flexible(
              child: Text(
                ok ? ((r.reparto[claveBodega] ?? 0) == r.cantidad ? '✓ Todo a bodega' : '✓ Repartido')
                    : (textoReparto(r) ?? ''),
                style: cf(size: 12.5, w: FontWeight.w700, color: ok ? _verde : _ambar),
              ),
            ),
            if (falta > 0) ...[
              const SizedBox(width: 8),
              InkWell(
                key: Key('rp_resto_${p.id}'),
                onTap: () => setState(() {
                  restoABodega(p);
                  _c['rp_dest_${p.id}_$claveBodega']?.text = _unid(r.reparto[claveBodega] ?? 0);
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: _bodFondo, borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: _bodBorde)),
                  child: Text('El resto a bodega', style: cf(size: 12, w: FontWeight.w800, color: _bod)),
                ),
              ),
            ],
          ]),
        ]),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════
  // ⑤ Confirmar

  Widget _pasoConfirmar() {
    final todos = _rc.lineas;
    final llegaron = _rc.llegaron.toList();
    final nuevos = llegaron.where((p) => p.esNuevo).toList();
    final unidos = llegaron.where((p) => p.estado == 'parecido' && p.eleccion == Eleccion.unir).length;
    final cambian = llegaron.where(cambiaPrecio).toList();
    final incompletos = todos.where((p) => p.r.cantidad < p.r.pendiente).toList();
    final t = totales(llegaron.map((p) => p.r).toList());
    final tot = totalesPorDestino(llegaron.map((p) => p.r).toList());
    final dest = _rc.destinos;
    final unidTienda = [for (final p in nuevos) for (final d in dest.where((d) => !d.bodega)) p.r.reparto[d.clave] ?? 0]
        .fold(0.0, (a, b) => a + b);
    final faltaUnid = incompletos.fold(0.0, (a, p) => a + p.r.falta);
    final lista = todos.where((p) {
      final ok = switch (_filtroFinal) {
        'nuevos' => p.r.llego && p.esNuevo,
        'unidos' => p.r.llego && p.estado == 'parecido' && p.eleccion == Eleccion.unir,
        'precio' => p.r.llego && cambiaPrecio(p),
        'incompletos' => p.r.cantidad < p.r.pendiente,
        _ => true,
      };
      return ok && _coincide(p);
    }).toList();
    final may = _rc.mayoreo;
    final flex = [10, 12, 4, 4, 5, if (may) 4, for (final _ in dest) 4];

    Widget punto(IconData ic, Color c, List<InlineSpan> s) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(ic, size: 17, color: c),
            const SizedBox(width: 10),
            Expanded(child: Text.rich(TextSpan(style: cf(size: 13, h: 1.4), children: s))),
          ]),
        );
    TextSpan b(String s) => TextSpan(text: s, style: cf(size: 13, w: FontWeight.w800, h: 1.4));
    TextSpan g(String s) => TextSpan(text: s, style: cf(size: 12, color: _gris2, h: 1.4));

    return _dosColumnas([
      _caja(titulo: 'Al confirmar pasa esto', hijos: [
        if (nuevos.isNotEmpty)
          punto(Icons.add_circle_outline_rounded, _azul, [
            const TextSpan(text: 'Se crean '), b(nuevos.length == 1 ? '1 código propio' : '${nuevos.length} códigos propios'),
            g('\nLos números salen al terminar, en las etiquetas'),
          ]),
        punto(Icons.inventory_2_outlined, _verde, [
          const TextSpan(text: 'Suben las existencias de '), b(llegaron.length == 1 ? '1 producto' : '${llegaron.length} productos'),
          g('\n${_unid(t.unidades)} unidades en ${tot.keys.length} ${tot.keys.length == 1 ? 'lugar' : 'lugares'}'),
        ]),
        if (cambian.isNotEmpty)
          punto(Icons.sell_outlined, _ambar, [
            const TextSpan(text: 'Cambia el precio de '), b(cambian.length == 1 ? '1 producto' : '${cambian.length} productos'),
            const TextSpan(text: ' que ya tenías'),
          ]),
        punto(Icons.menu_book_outlined, _gris, [
          const TextSpan(text: 'La libreta guarda '),
          b('${llegaron.where((p) => p.codigoProveedor.isNotEmpty).length} códigos'),
          TextSpan(text: ' de ${(widget.revision['proveedor'] as Map?)?['nombre'] ?? 'este proveedor'}'),
          g('\nLa próxima factura los reconoce sola'),
        ]),
        if (_rc.aCredito)
          punto(Icons.schedule_rounded, _rojo, [
            const TextSpan(text: 'Le debes '), b(pesosCO(t.pagas)),
            g(widget.orden['fecha_vencimiento'] != null
                ? '\nVence el ${_fecha('${widget.orden['fecha_vencimiento']}')}: queda en Cuentas por pagar'
                : '\nQueda en Cuentas por pagar'),
          ])
        else
          punto(Icons.payments_outlined, _rojo, [
            const TextSpan(text: 'Pagas '), b(pesosCO(t.pagas)), const TextSpan(text: ' ahora'),
            g('\nQueda en Gastos como Proveedor'),
          ]),
      ]),
      if (incompletos.isNotEmpty)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: _ambarSuave, borderRadius: BorderRadius.circular(14), border: Border.all(color: _ambarBorde)),
          child: Text.rich(TextSpan(style: cf(size: 13, color: _ambar, h: 1.45), children: [
            TextSpan(text: incompletos.length == 1
                    ? 'Faltó 1 producto (${_unid(faltaUnid)} unidades). '
                    : 'Faltaron ${incompletos.length} productos (${_unid(faltaUnid)} unidades). ',
                style: cf(size: 13, w: FontWeight.w800, color: _ambar)),
            TextSpan(text: [
              if (incompletos.any((p) => !p.r.noLlega))
                incompletos.where((p) => !p.r.noLlega).length == 1
                    ? '1 llega después: la orden queda abierta para recibirlo.'
                    : '${incompletos.where((p) => !p.r.noLlega).length} llegan después: la orden queda abierta para recibirlos.',
              if (incompletos.any((p) => p.r.noLlega))
                incompletos.where((p) => p.r.noLlega).length == 1
                    ? '1 ya no llega: no se cobra.'
                    : '${incompletos.where((p) => p.r.noLlega).length} ya no llegan: no se cobran.',
            ].join(' ')),
          ])),
        ),
      if (!_rc.aCredito)
        _caja(key: const Key('rp_caja_pago'), titulo: '¿Cómo pagas?', hijos: [
          FormaPago(
            cuentas: widget.cuentas, cajaAbierta: widget.cajaAbierta, hoy: widget.hoy,
            inicial: _pago.isEmpty ? null : _pago,
            onCambio: (m) => setState(() => _pago = m),
          ),
        ]),
      _caja(titulo: 'Después de confirmar', hijos: [
        _casilla('rp_etq_nuevos', _etqNuevos, (v) => setState(() => _etqNuevos = v),
            'Imprimir etiquetas de los ${nuevos.length} nuevos',
            'Una por unidad que va a tienda: ${_unid(unidTienda)}'),
        if (cambian.isNotEmpty)
          _casilla('rp_etq_precios', _etqPrecios, (v) => setState(() => _etqPrecios = v),
              'También las de precios que cambiaron', cambian.length == 1 ? '1 producto' : '${cambian.length} productos'),
        _casilla('rp_pdf', _pdf, (v) => setState(() => _pdf = v), 'Guardar el PDF de la recepción',
            'Con lo que llegó y a dónde fue'),
      ]),
    ], Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (final (paso, tit, grande, det) in [
          (Paso.llego, 'Llegó', '${_unid(t.unidades)} de ${_unid(todos.fold(0.0, (a, p) => a + p.r.pendiente))}',
              '${todos.length - incompletos.length} completos${incompletos.isEmpty ? '' : ' · ${incompletos.length} incompletos'}'),
          (Paso.productos, 'Productos', '${nuevos.length} nuevos',
              '${llegaron.where((p) => p.estado == 'tienes').length} se suman · $unidos se unen'),
          (Paso.precios, 'Precios', 'Ganas ${t.pct.round()} %',
              '${cambian.length} cambian · ${llegaron.any(pierdes) ? '${llegaron.where(pierdes).length} a pérdida' : 'ninguno a pérdida'}'),
          (Paso.destino, 'A dónde va', '${tot.keys.length} ${tot.keys.length == 1 ? 'lugar' : 'lugares'}',
              [for (final d in dest) if ((tot[d.clave] ?? 0) > 0) '${d.bodega ? 'Bodega' : d.nombre.replaceFirst('Tienda ', '')} ${_unid(tot[d.clave]!)}'].join(' · ')),
        ]) ...[
          if (paso != Paso.llego) const SizedBox(width: 10),
          Expanded(child: _mini(paso, tit, grande, det)),
        ],
        const SizedBox(width: 10),
        Expanded(child: _mini(null, 'Pago', _rc.aCredito ? 'A crédito' : 'De contado',
            _rc.aCredito && widget.orden['fecha_vencimiento'] != null
                ? 'Vence ${_fecha('${widget.orden['fecha_vencimiento']}')}' : pesosCO(t.pagas))),
      ]),
      const SizedBox(height: 14),
      Expanded(
        child: _lista(
          titulo: 'Producto por producto',
          sub: '',
          arriba: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Wrap(spacing: 8, runSpacing: 6, children: [
              _chipFiltro('todos', 'Todos', todos.length),
              _chipFiltro('nuevos', 'Nuevos', nuevos.length, _azulFondo, _azul),
              _chipFiltro('unidos', 'Unidos', unidos, _moradoFondo, _morado),
              _chipFiltro('precio', 'Cambia el precio', cambian.length, _ambarFondo, _ambar),
              _chipFiltro('incompletos', 'Llegaron incompletos', incompletos.length, const Color(0xFFFEE2E2), _rojo),
            ]),
          ),
          columnas: ['Producto', 'Qué pasa', ' Llegaron', ' Costo', ' Precio', if (may) ' Por mayor',
              for (final d in dest) ' ${d.bodega ? 'Bodega' : d.nombre.replaceFirst('Tienda ', '')}'],
          coloresCol: [null, null, null, null, null, if (may) _azul,
              for (var i = 0; i < dest.length; i++) dest[i].bodega ? _bod : _verde],
          flex: flex,
          minAncho: 760.0 + dest.length * 70,
          n: lista.length,
          fila: (i) => _filaFinal(lista[i], flex, may, dest),
        ),
      ),
    ]));
  }

  Widget _casilla(String k, bool v, ValueChanged<bool> f, String t, String sub) => InkWell(
        key: Key(k),
        onTap: () => f(!v),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 22, height: 22,
                child: Checkbox(value: v, onChanged: (x) => f(x ?? false), activeColor: _verde)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: cf(size: 13, w: FontWeight.w800)),
              Text(sub, style: cf(size: 12, color: _gris)),
            ])),
          ]),
        ),
      );

  Widget _mini(Paso? paso, String titulo, String grande, String detalle) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: _blanco, borderRadius: BorderRadius.circular(12), border: Border.all(color: _borde)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(titulo.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w800, color: _gris, ls: .5)),
            const Spacer(),
            if (paso != null)
              InkWell(
                key: Key('rp_cambiar_${paso.name}'),
                onTap: () => _ir(paso),
                child: Text('Cambiar', style: cf(size: 12, w: FontWeight.w700, color: _verde)),
              ),
          ]),
          const SizedBox(height: 3),
          Text(grande, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 17, w: FontWeight.w800, color: _tinta)),
          Text(detalle, maxLines: 2, overflow: TextOverflow.ellipsis, style: cf(size: 12, color: _gris, h: 1.35)),
        ]),
      );

  Widget _chipFiltro(String k, String t, int n, [Color? fondoN, Color? tintaN]) {
    final sel = _filtroFinal == k;
    return InkWell(
      key: Key('rp_ff_$k'),
      onTap: () => setState(() => _filtroFinal = k),
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        decoration: BoxDecoration(
          color: sel ? _verde : _blanco,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: sel ? _verde : _borde),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(t, style: cf(size: 12.5, w: FontWeight.w700, color: sel ? _blanco : _tinta)),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(color: sel ? _blanco : (fondoN ?? const Color(0xFFEEF1F5)),
                borderRadius: BorderRadius.circular(99)),
            child: Text('$n', style: cf(size: 11.5, w: FontWeight.w800, color: sel ? _verde : (tintaN ?? _gris))),
          ),
        ]),
      ),
    );
  }

  Widget _filaFinal(LineaPaso p, List<int> flex, bool may, List<Destino> dest) {
    final r = p.r;
    final (que, qf, qt, det) = !r.llego
        ? ('No llegó', const Color(0xFFFEE2E2), _rojo, r.noLlega ? 'Ya no llega' : 'Llega después')
        : p.esNuevo
            ? ('Nuevo', _azulFondo, _azul, '${_rc.nombreCategoria(p)} · código al confirmar')
            : p.estado == 'parecido'
                ? ('Se une', _moradoFondo, _morado, 'Con «${p.producto?['nombre']}» (${p.producto?['codigo_barras'] ?? ''})')
                : ('Se suma', _verdeFondo, _verde,
                    'Tenías ${_unid(_total(p.producto ?? const {}))} → quedan ${_unid(_total(p.producto ?? const {}) + r.cantidad)}');
    final incompleto = r.cantidad < r.pendiente;
    Widget num(String a, String b, {Color c = _tinta, Color bc = _gris2}) => Column(
          crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min,
          children: [
            Text(a, style: cf(size: 13.5, w: FontWeight.w800, color: c)),
            if (b.isNotEmpty) Text(b, style: cf(size: 12, color: bc)),
          ],
        );
    return _filaBase(
      key: Key('rp_final_${p.id}'),
      flex: flex,
      fondo: incompleto ? _rojoFondo : _blanco,
      celdas: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(p.esNuevo ? p.nombre : '${p.producto?['nombre'] ?? p.nombre}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 13.5, w: FontWeight.w700)),
          if (p.codigoProveedor.isNotEmpty) Text('Proveedor: ${p.codigoProveedor}', style: cf(size: 12, color: _gris2)),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          _chip(que, qf, qt),
          const SizedBox(height: 3),
          Text(det, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12, color: _gris)),
        ]),
        num(_unid(r.cantidad), incompleto ? 'pediste ${_unid(r.pendiente)}' : '', bc: _rojo),
        num(pesosCO(r.costo), r.costo != r.costoOrden ? 'orden ${pesosCO(r.costoOrden)}' : ''),
        num(r.llego ? pesosCO(r.venta) : '—', cambiaPrecio(p) ? 'antes ${pesosCO(p.ventaHoy)}' : '',
            c: cambiaPrecio(p) ? _ambar : _tinta),
        if (may) num((r.mayoreo ?? 0) > 0 && r.llego ? pesosCO(r.mayoreo!) : '—', '',
            c: (r.mayoreo ?? 0) > 0 ? _tinta : _gris3),
        for (final d in dest)
          num((r.reparto[d.clave] ?? 0) > 0 ? _unid(r.reparto[d.clave]!) : '—', '',
              c: (r.reparto[d.clave] ?? 0) > 0 ? (d.bodega ? _bod : _tinta) : _gris3),
      ],
    );
  }
}
