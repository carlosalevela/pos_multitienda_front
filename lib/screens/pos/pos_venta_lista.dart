// lib/screens/pos/pos_venta_lista.dart
//
// Paso ③ «Venta lista»: el cambio en grande, el recibo (imprimir o WhatsApp)
// y «Nueva venta». En el computador, a la derecha, la vista del recibo.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/item_carrito.dart';
import 'pos_estilo.dart';

/// Lo que quedó de la venta para mostrar el cambio y el recibo
/// (el carrito ya se vació al cobrar).
class VentaHecha {
  final List<ItemCarrito> items;
  final String numeroFactura;
  final String metodoPago;
  /// El método como lo tenía el carrito (lo que esperan los recibos).
  final String metodoRecibo;
  final double total;
  final double descuento;
  final double recibido;
  final double vuelto;
  final double montoEfectivo;
  final double montoOtro;
  final double montoBono;
  final double faltanteBono;
  final String cuentaNombre;
  final DateTime fecha;
  final String clienteNombre;
  final String clienteTelefono;
  final String tienda;
  final String cajero;
  final String nit;
  final String direccion;
  final String telefono;
  final String mensajePie;
  final Map<String, dynamic>? venta;

  const VentaHecha({
    required this.items,
    required this.numeroFactura,
    required this.metodoPago,
    required this.metodoRecibo,
    required this.total,
    required this.descuento,
    required this.recibido,
    required this.vuelto,
    required this.fecha,
    this.montoEfectivo = 0,
    this.montoOtro = 0,
    this.montoBono = 0,
    this.faltanteBono = 0,
    this.cuentaNombre = '',
    this.clienteNombre = '',
    this.clienteTelefono = '',
    this.tienda = '',
    this.cajero = '',
    this.nit = '',
    this.direccion = '',
    this.telefono = '',
    this.mensajePie = '',
    this.venta,
  });

  double get subtotal => items.fold(0, (s, i) => s + i.subtotal);
  int get productos => items.length;

  /// Hubo efectivo de por medio (sirve para mostrar el cambio).
  bool get conEfectivo =>
      metodoPago == 'efectivo' || metodoPago == 'bono_efectivo';

  String get metodoTexto => textoMetodo(metodoPago, otro: cuentaNombre);

  String get hora {
    final h = fecha.hour % 12 == 0 ? 12 : fecha.hour % 12;
    final m = fecha.minute.toString().padLeft(2, '0');
    return '$h:$m ${fecha.hour < 12 ? 'a. m.' : 'p. m.'}';
  }

  String get fechaCorta =>
      '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';

  /// El recibo como texto, para mandarlo por WhatsApp.
  String textoWhatsApp() {
    final b = StringBuffer();
    final nombre = clienteNombre.trim().isEmpty ? '' : ' ${clienteNombre.trim()}';
    b.writeln('Hola$nombre, gracias por tu compra${tienda.isEmpty ? '' : ' en $tienda'}.');
    b.writeln('Venta #$numeroFactura · $fechaCorta $hora');
    b.writeln();
    for (final it in items) {
      b.writeln('${it.cantidad} x ${it.producto.nombre}  ${pesos(it.subtotal)}'
          '${it.aplicaMayoreo ? ' (por mayor)' : ''}');
    }
    b.writeln();
    if (descuento > 0) b.writeln('Descuento: −${pesos(descuento)}');
    b.writeln('Total: ${pesos(total)}');
    b.writeln('Pago: $metodoTexto');
    if (conEfectivo && vuelto > 0) b.writeln('Cambio: ${pesos(vuelto)}');
    if (mensajePie.trim().isNotEmpty) {
      b.writeln();
      b.writeln(mensajePie.trim());
    }
    return b.toString().trim();
  }
}

String textoMetodo(String m, {String otro = ''}) {
  final cuenta = otro.isEmpty ? '' : ' · $otro';
  switch (m) {
    case 'efectivo':              return 'Efectivo';
    case 'transferencia':         return 'Transferencia$cuenta';
    case 'tarjeta':               return 'Tarjeta$cuenta';
    case 'mixto':                 return 'Efectivo y otra forma$cuenta';
    case 'credito':               return 'Fiado';
    case 'bono':                  return 'Bono';
    case 'bono_efectivo':         return 'Bono y efectivo';
    case 'bono_tarjeta':          return 'Bono y tarjeta';
    case 'bono_transferencia':    return 'Bono y transferencia';
    default:                      return m;
  }
}

// ══════════════════════════════════════════════════════════
// Pantalla
// ══════════════════════════════════════════════════════════

class PosVentaLista extends StatefulWidget {
  final VentaHecha venta;
  final bool movil;
  /// Imprime el recibo; devuelve el error o null si salió bien.
  final Future<String?> Function() onImprimir;
  final void Function(String telefono) onWhatsApp;
  final VoidCallback onNuevaVenta;

  const PosVentaLista({super.key, required this.venta, required this.movil,
      required this.onImprimir, required this.onWhatsApp, required this.onNuevaVenta});

  @override
  State<PosVentaLista> createState() => _PosVentaListaState();
}

class _PosVentaListaState extends State<PosVentaLista> {
  bool _impreso = false;
  bool _imprimiendo = false;
  String? _errorImprimir;
  bool _waAbierto = false;
  bool _enviado = false;
  bool _reciboAbierto = false;
  late final TextEditingController _telCtrl;

  @override
  void initState() {
    super.initState();
    _telCtrl = TextEditingController(text: _soloDigitos(widget.venta.clienteTelefono));
  }

  @override
  void dispose() {
    _telCtrl.dispose();
    super.dispose();
  }

  static String _soloDigitos(String s) {
    var d = s.replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('57') && d.length == 12) d = d.substring(2);
    return d;
  }

  Future<void> _imprimir() async {
    if (_imprimiendo) return;
    setState(() { _imprimiendo = true; _errorImprimir = null; });
    final err = await widget.onImprimir();
    if (!mounted) return;
    setState(() {
      _imprimiendo = false;
      _impreso = err == null;
      _errorImprimir = err;
    });
  }

  void _enviar() {
    final d = _soloDigitos(_telCtrl.text);
    if (d.length < 10) return;
    widget.onWhatsApp(d);
    setState(() => _enviado = true);
  }

  @override
  Widget build(BuildContext context) {
    final teclas = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): widget.onNuevaVenta,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): widget.onNuevaVenta,
        const SingleActivator(LogicalKeyboardKey.f2): widget.onNuevaVenta,
      },
      child: widget.movil ? _movil() : _pc(),
    );
    return Focus(autofocus: true, child: teclas);
  }

  // ── Piezas ───────────────────────────────────────────────

  Widget _encabezado(double tam) {
    final v = widget.venta;
    return Row(children: [
      Container(
        width: tam, height: tam,
        decoration: const BoxDecoration(color: PosC.verde, shape: BoxShape.circle),
        child: Icon(Icons.check_rounded, color: Colors.white, size: tam * .58),
      ),
      SizedBox(width: tam * .27),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Venta guardada', style: posT(tam * .42, w: FontWeight.w800)),
          Text('Venta #${v.numeroFactura} · ${v.metodoTexto} · ${v.hora}',
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: posT(widget.movil ? 12.5 : 14, c: PosC.textoSuave)),
        ]),
      ),
    ]);
  }

  Widget _bandaCambio({required bool grande}) {
    final v = widget.venta;
    final hayCambio = v.conEfectivo && v.vuelto > 0;
    Widget chip(String t) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(999)),
          child: Text(t, style: posT(grande ? 13 : 12, w: FontWeight.w700, c: Colors.white)),
        );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: grande ? 20 : 16),
      decoration: BoxDecoration(color: PosC.verdeOscuro, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(hayCambio ? 'Devuelve al cliente' : v.conEfectivo ? 'Pagó exacto' : 'Total cobrado',
            style: posT(grande ? 15 : 13, w: FontWeight.w700, c: Colors.white.withValues(alpha: .85))),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(pesos(hayCambio ? v.vuelto : v.conEfectivo ? 0 : v.total),
              style: posT(grande ? 60 : 44, w: FontWeight.w800, c: Colors.white, alto: 1.1, espaciado: -1.5)),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (v.conEfectivo) chip('Total ${pesos(v.total)}'),
          if (v.conEfectivo) chip('Recibió ${pesos(v.recibido)}'),
          if (!v.conEfectivo) chip(v.metodoTexto),
        ]),
      ]),
    );
  }

  Widget _botonRecibo({required String texto, required IconData icono, required bool activo,
      required VoidCallback onTap, required Key key, bool cargando = false}) {
    return PosToque(
      key: key,
      etiqueta: texto,
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: activo ? PosC.verdeSuave : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: activo ? PosC.verde : PosC.borde, width: 1.5),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          cargando
              ? const SizedBox(width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: PosC.verdeOscuro))
              : Icon(icono, size: 20, color: PosC.verdeOscuro),
          const SizedBox(width: 8),
          Flexible(child: Text(texto, overflow: TextOverflow.ellipsis,
              style: posT(14.5, w: FontWeight.w800, c: PosC.verdeOscuro))),
        ]),
      ),
    );
  }

  Widget _recibo() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('¿Le das el recibo?', style: posT(widget.movil ? 14 : 15, w: FontWeight.w800)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: _botonRecibo(
              key: const Key('venta_imprimir'),
              texto: _imprimiendo ? 'Imprimiendo…' : _impreso ? 'Recibo impreso ✓' : 'Imprimir',
              icono: Icons.print_rounded, activo: _impreso, cargando: _imprimiendo,
              onTap: _imprimir,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _botonRecibo(
              key: const Key('venta_whatsapp'),
              texto: 'WhatsApp', icono: Icons.chat_rounded, activo: _waAbierto,
              onTap: () => setState(() => _waAbierto = !_waAbierto),
            ),
          ),
        ]),
        if (_errorImprimir != null) ...[
          const SizedBox(height: 8),
          Text(_errorImprimir!, key: const Key('venta_error_imprimir'),
              style: posT(13, w: FontWeight.w600, c: PosC.error)),
        ],
        if (_waAbierto) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                key: const Key('venta_tel'),
                controller: _telCtrl,
                autofocus: _telCtrl.text.isEmpty,
                keyboardType: TextInputType.phone,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                onChanged: (_) => setState(() => _enviado = false),
                onSubmitted: (_) => _enviar(),
                style: posT(16, w: FontWeight.w600),
                decoration: InputDecoration(
                  prefixText: '+57  ',
                  prefixStyle: posT(15, w: FontWeight.w700, c: PosC.textoSuave),
                  hintText: 'Celular del cliente',
                  hintStyle: posT(15, c: PosC.textoSuave),
                  filled: true, fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: PosC.verde, width: 2)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: PosC.verdeOscuro, width: 2)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 52,
              child: FilledButton(
                key: const Key('venta_enviar'),
                onPressed: _soloDigitos(_telCtrl.text).length < 10 ? null : _enviar,
                style: FilledButton.styleFrom(
                  backgroundColor: PosC.verdeOscuro,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(_enviado ? 'Enviado ✓' : 'Enviar', style: posT(14, w: FontWeight.w800, c: Colors.white)),
              ),
            ),
          ]),
        ],
      ]);

  Widget _botonNueva() => SizedBox(
        height: 60,
        width: double.infinity,
        child: FilledButton.icon(
          key: const Key('venta_nueva'),
          onPressed: widget.onNuevaVenta,
          icon: const Icon(Icons.add_rounded, size: 22),
          label: Text(widget.movil ? 'Nueva venta' : 'Nueva venta  (Enter)',
              style: posT(17, w: FontWeight.w800, c: Colors.white)),
          style: FilledButton.styleFrom(
            backgroundColor: PosC.verdeOscuro,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      );

  // ── Computador: dos columnas ─────────────────────────────

  Widget _pc() => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(40),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _encabezado(56),
                  const SizedBox(height: 22),
                  _bandaCambio(grande: true),
                  const SizedBox(height: 26),
                  _recibo(),
                  const SizedBox(height: 30),
                  _botonNueva(),
                ]),
              ),
            ),
          ),
        ),
        Container(
          width: 520,
          color: PosC.sup1,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Row(children: [
                const Icon(Icons.receipt_long_rounded, size: 18, color: PosC.textoSub),
                const SizedBox(width: 8),
                Text('Así sale el recibo', style: posT(14, w: FontWeight.w800, c: PosC.textoSub)),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Center(child: ReciboVistaPrevia(venta: widget.venta)),
              ),
            ),
          ]),
        ),
      ]);

  // ── Celular: una columna, recibo plegable ────────────────

  Widget _movil() => Column(children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 14),
            children: [
              _encabezado(48),
              const SizedBox(height: 14),
              _bandaCambio(grande: false),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: PosC.sup3),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  PosToque(
                    key: const Key('venta_ver_recibo'),
                    onTap: () => setState(() => _reciboAbierto = !_reciboAbierto),
                    child: SizedBox(
                      height: 54,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(children: [
                          const Icon(Icons.receipt_long_rounded, size: 18, color: PosC.textoSub),
                          const SizedBox(width: 10),
                          Expanded(child: Text('Ver el recibo', style: posT(14.5, w: FontWeight.w800))),
                          Text('${widget.venta.productos} productos', style: posT(12.5, c: PosC.textoSuave)),
                          const SizedBox(width: 6),
                          Icon(_reciboAbierto ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                              color: PosC.textoSub),
                        ]),
                      ),
                    ),
                  ),
                  if (_reciboAbierto)
                    Container(
                      width: double.infinity,
                      color: PosC.sup1,
                      padding: const EdgeInsets.all(14),
                      child: Center(child: ReciboVistaPrevia(venta: widget.venta, ancho: 300)),
                    ),
                ]),
              ),
              const SizedBox(height: 16),
              _recibo(),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: PosC.sup3)),
          ),
          child: SafeArea(top: false, child: _botonNueva()),
        ),
      ]);
}

// ══════════════════════════════════════════════════════════
// Vista del recibo (papel de 80 mm)
// ══════════════════════════════════════════════════════════

class ReciboVistaPrevia extends StatelessWidget {
  final VentaHecha venta;
  final double ancho;
  const ReciboVistaPrevia({super.key, required this.venta, this.ancho = 340});

  @override
  Widget build(BuildContext context) {
    final v = venta;
    TextStyle m([double s = 12, FontWeight w = FontWeight.w400, Color c = PosC.texto]) =>
        GoogleFonts.ibmPlexMono(fontSize: s, fontWeight: w, color: c, height: 1.5);
    Widget fila(String a, String b, {TextStyle? estilo}) => Row(children: [
          Expanded(child: Text(a, maxLines: 1, overflow: TextOverflow.ellipsis, style: estilo ?? m())),
          const SizedBox(width: 8),
          Text(b, style: estilo ?? m()),
        ]);
    Widget corte() => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: LayoutBuilder(builder: (_, c) {
            final n = (c.maxWidth / 6).floor();
            return Text('-' * n, maxLines: 1, overflow: TextOverflow.clip, style: m(12, FontWeight.w400, PosC.borde));
          }),
        );
    final contacto = [v.direccion, v.telefono].where((s) => s.trim().isNotEmpty).join(' · ');

    return Container(
      key: const Key('recibo_vista'),
      width: ancho,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .08), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(v.tienda.toUpperCase(), textAlign: TextAlign.center, style: m(14, FontWeight.w600)),
        if (v.nit.trim().isNotEmpty)
          Text('NIT ${v.nit}', textAlign: TextAlign.center, style: m(12, FontWeight.w400, PosC.textoSub)),
        if (contacto.isNotEmpty)
          Text(contacto, textAlign: TextAlign.center, style: m(12, FontWeight.w400, PosC.textoSub)),
        corte(),
        fila('Venta #${v.numeroFactura}', v.fechaCorta),
        Text('Cajero: ${v.cajero}', style: m()),
        if (v.clienteNombre.trim().isNotEmpty) Text('Cliente: ${v.clienteNombre}', style: m()),
        corte(),
        for (final it in v.items) ...[
          fila('${it.cantidad} ${it.producto.nombre}', pesos(it.subtotal)),
          if (it.aplicaMayoreo)
            Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Text('por mayor ${pesos(it.precioUnitario)} c/u',
                  style: m(11.5, FontWeight.w400, PosC.textoSub)),
            )
          else if (it.cantidad > 1)
            Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Text('${pesos(it.precioUnitario)} c/u', style: m(11.5, FontWeight.w400, PosC.textoSub)),
            ),
        ],
        corte(),
        if (v.descuento > 0) ...[
          fila('Subtotal', pesos(v.subtotal)),
          fila('Descuento', '−${pesos(v.descuento)}'),
        ],
        fila('TOTAL', pesos(v.total), estilo: m(14, FontWeight.w600)),
        ..._pagos(v, fila),
        if (v.mensajePie.trim().isNotEmpty) ...[
          corte(),
          Text(v.mensajePie.trim(), textAlign: TextAlign.center, style: m(11.5, FontWeight.w400, PosC.textoSub)),
        ],
        const SizedBox(height: 10),
        Text('#${v.numeroFactura}', textAlign: TextAlign.center, style: m(13, FontWeight.w600).copyWith(letterSpacing: 2)),
      ]),
    );
  }

  List<Widget> _pagos(VentaHecha v, Widget Function(String, String, {TextStyle? estilo}) fila) {
    switch (v.metodoPago) {
      case 'efectivo':
        return [fila('Efectivo', pesos(v.recibido)), fila('Cambio', pesos(v.vuelto))];
      case 'mixto':
        return [fila('Efectivo', pesos(v.montoEfectivo)),
                fila(v.cuentaNombre.isEmpty ? 'Otra forma' : v.cuentaNombre, pesos(v.montoOtro))];
      case 'credito':
        return [fila('Fiado', pesos(v.total))];
      case 'bono':
        return [fila('Bono', pesos(v.total))];
      default:
        if (v.metodoPago.startsWith('bono_')) {
          return [
            fila('Bono', pesos(v.montoBono)),
            fila(textoMetodo(v.metodoPago.substring(5)), pesos(v.faltanteBono)),
            if (v.metodoPago == 'bono_efectivo' && v.vuelto > 0) fila('Cambio', pesos(v.vuelto)),
          ];
        }
        return [fila(v.metodoTexto, pesos(v.total))];
    }
  }
}
