// lib/screens/pos/pos_venta_lista.dart
//
// Paso ③ «Venta lista»: el cambio en grande, el recibo (imprimir o WhatsApp)
// y «Nueva venta». En el computador, a la derecha, la vista del recibo.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/item_carrito.dart';
import '../../utils/categoria_visual.dart';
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
  /// Pago mixto: cómo se pagó [montoOtro] (transferencia o tarjeta).
  final String metodoOtro;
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
    this.metodoOtro = 'transferencia',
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
    _llevoScroll.dispose();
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
    // Enter y F2 («Nueva venta») los atiende PosScreen para toda la pantalla,
    // sin depender de dónde esté el foco.
    return widget.movil ? _movil() : _pc();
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

  // ── Computador: dos tarjetas a la misma altura ───────────

  static const _menta = Color(0xFFECFDF5);
  static const _mentaClara = Color(0xFFD1FAE5);
  static const _verde = Color(0xFF059669);
  static const _verdeMedio = Color(0xFF047857);
  static const _oscuro = Color(0xFF064E3B);
  static const _suave = Color(0xFF3F5249);
  static const _tenue = Color(0xFF6B7A73);

  /// Pantalla baja (zoom de Windows, barra de abajo…): todo más compacto.
  bool _c = false;
  final _llevoScroll = ScrollController();

  BoxDecoration get _tarjeta => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _mentaClara),
        boxShadow: const [BoxShadow(color: Color(0x0D064E3B), blurRadius: 20, offset: Offset(0, 6))],
      );

  Widget _tecla(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .18), borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: posT(11.5, w: FontWeight.w700, c: Colors.white)),
      );

  Widget _pasosPc() {
    Widget hecho(String t) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 26, height: 26,
            decoration: const BoxDecoration(color: _verde, shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
          ),
          const SizedBox(width: 8),
          Text(t, style: posT(14, w: FontWeight.w600, c: _suave)),
        ]);
    Widget raya() => Container(
        width: 44, height: 2, margin: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: PosC.borde, borderRadius: BorderRadius.circular(2)));
    return SizedBox(
      height: _c ? 36 : 44,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        hecho('Vender'),
        raya(),
        hecho('Cobrar'),
        raya(),
        Container(
          width: 26, height: 26,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: _oscuro, shape: BoxShape.circle),
          child: Text('3', style: posT(13, w: FontWeight.w800, c: Colors.white)),
        ),
        const SizedBox(width: 8),
        Text('Listo', style: posT(14, w: FontWeight.w800)),
      ]),
    );
  }

  Widget _chipPc(String emoji, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: PosC.sup1,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: _mentaClara),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(emoji, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 6),
          Flexible(child: Text(t, overflow: TextOverflow.ellipsis, style: posT(12.5, w: FontWeight.w600, c: _suave))),
        ]),
      );

  Widget _encabezadoPc() {
    final v = widget.venta;
    return Row(children: [
      Container(
        width: _c ? 40 : 46, height: _c ? 40 : 46,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(colors: [Color(0xFF34D399), _verde]),
          boxShadow: [BoxShadow(color: Color(0x4D059669), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Icon(Icons.check_rounded, color: Colors.white, size: _c ? 22 : 26),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('¡Venta guardada! 🎉', style: posT(_c ? 20 : 22, w: FontWeight.w800, c: _oscuro, alto: 1.1)),
          SizedBox(height: _c ? 4 : 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            _chipPc('🧾', 'Venta #${v.numeroFactura}'),
            _chipPc('🕔', v.hora),
            if (v.tienda.trim().isNotEmpty) _chipPc('🏪', v.tienda),
          ]),
        ]),
      ),
    ]);
  }

  Widget _bandaPc() {
    final v = widget.venta;
    final hayCambio = v.conEfectivo && v.vuelto > 0;
    final exacto = v.conEfectivo && !hayCambio;
    Widget chip(String t) => Container(
          padding: EdgeInsets.symmetric(horizontal: 13, vertical: _c ? 4 : 6),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(999)),
          child: Text(t, style: posT(13.5, w: FontWeight.w700, c: Colors.white)),
        );
    return Container(
      key: const Key('venta_banda'),
      padding: EdgeInsets.symmetric(horizontal: 22, vertical: _c ? 10 : 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [_verdeMedio, _oscuro]),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Color(0x38064E3B), blurRadius: 22, offset: Offset(0, 8))],
      ),
      child: Row(children: [
        Container(
          width: _c ? 44 : 52, height: _c ? 44 : 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(15)),
          child: Text(exacto ? '✅' : v.conEfectivo ? '💵' : '🧾', style: TextStyle(fontSize: _c ? 22 : 27)),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(hayCambio ? 'Devuelve al cliente' : exacto ? 'Venta de' : 'Total cobrado',
                style: posT(14, w: FontWeight.w700, c: const Color(0xFFA7F3D0))),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(pesos(hayCambio ? v.vuelto : v.total),
                  style: posT(_c ? 34 : 40, w: FontWeight.w800, c: Colors.white, alto: 1.05, espaciado: -1.2)),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        if (exacto)
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Container(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: _c ? 5 : 7),
              decoration: BoxDecoration(color: _mentaClara, borderRadius: BorderRadius.circular(999)),
              child: Text('🎯 Pagó exacto', style: posT(14, w: FontWeight.w800, c: _oscuro)),
            ),
            const SizedBox(height: 6),
            Text('No hay que devolver nada', style: posT(13, w: FontWeight.w600, c: const Color(0xFFA7F3D0))),
          ])
        else
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            chip('🧾 Total ${pesos(v.total)}'),
            const SizedBox(height: 6),
            chip(v.conEfectivo ? '🤝 Recibió ${pesos(v.recibido)}' : v.metodoTexto),
          ]),
      ]),
    );
  }

  static String _emojiMetodo(String m) {
    if (m.startsWith('bono')) return '🎁';
    switch (m) {
      case 'efectivo':      return '💵';
      case 'transferencia': return '📱';
      case 'tarjeta':       return '💳';
      case 'mixto':         return '🔀';
      case 'credito':       return '🤝';
    }
    return '💵';
  }

  Widget _miniPc(String emoji, String titulo, String valor, Color fondo) => Container(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: _c ? 7 : 10),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Container(
            width: _c ? 32 : 36, height: _c ? 32 : 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(11),
              boxShadow: const [BoxShadow(color: Color(0x14064E3B), blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Text(emoji, style: TextStyle(fontSize: _c ? 16 : 18)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: posT(12, c: _tenue)),
              const SizedBox(height: 2),
              Text(valor, maxLines: 1, overflow: TextOverflow.ellipsis, style: posT(14.5, w: FontWeight.w800)),
            ]),
          ),
        ]),
      );

  Widget _llevoPc() {
    final v = widget.venta;
    final unidades = v.items.fold<num>(0, (s, i) => s + i.cantidad);
    final u = unidades == unidades.roundToDouble() ? '${unidades.round()}' : '$unidades';
    return Container(
      key: const Key('venta_llevo'),
      padding: EdgeInsets.fromLTRB(18, _c ? 9 : 12, 18, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _mentaClara),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('🛍️ Lo que se llevó', style: posT(15, w: FontWeight.w800))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: _menta, borderRadius: BorderRadius.circular(999)),
            child: Text('📦 $u ${unidades == 1 ? 'unidad' : 'unidades'} · ${v.productos} ${v.productos == 1 ? 'producto' : 'productos'}',
                style: posT(12, w: FontWeight.w700, c: _verdeMedio)),
          ),
        ]),
        SizedBox(height: _c ? 4 : 8),
        // Mide lo que miden sus productos; si son muchos, se desplaza adentro.
        Flexible(
          child: Scrollbar(
            controller: _llevoScroll,
            thumbVisibility: true,
            child: ListView(
            controller: _llevoScroll,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              for (final it in v.items)
                Container(
                  key: ValueKey('venta_item_${it.producto.id}'),
                  padding: EdgeInsets.symmetric(vertical: _c ? 6 : 9),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: _menta))),
                  child: Row(children: [
                    Container(
                      width: _c ? 32 : 36, height: _c ? 32 : 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: tonoCategoria(it.producto.categoria).$1, borderRadius: BorderRadius.circular(11)),
                      child: Text(emojiCategoria(it.producto.categoria), style: TextStyle(fontSize: _c ? 16 : 18)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(it.producto.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: posT(14.5, w: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(it.aplicaMayoreo ? '${it.producto.categoria} · por mayor' : it.producto.categoria,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: posT(12.5, c: _tenue)),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: PosC.sup1, borderRadius: BorderRadius.circular(999)),
                      child: Text('${it.cantidad} × ${pesos(it.precioUnitario)}',
                          style: posT(12.5, w: FontWeight.w600, c: _suave)),
                    ),
                    SizedBox(
                      width: 104,
                      child: Text(pesos(it.subtotal), textAlign: TextAlign.right,
                          style: posT(15, w: FontWeight.w800)),
                    ),
                  ]),
                ),
            ],
          ),
          ),
        ),
      ]),
    );
  }

  Widget _botonPc({required Key key, required String emoji, required String texto,
      required bool activo, required VoidCallback onTap, bool cargando = false}) =>
      PosToque(
        key: key,
        etiqueta: texto,
        onTap: onTap,
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: activo ? _menta : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: activo ? _verde : PosC.borde, width: 1.5),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            cargando
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: _verdeMedio))
                : Text(emoji, style: const TextStyle(fontSize: 19)),
            const SizedBox(width: 10),
            Flexible(child: Text(texto, overflow: TextOverflow.ellipsis,
                style: posT(15, w: FontWeight.w800, c: _verdeMedio))),
          ]),
        ),
      );

  Widget _whatsappPc() => Row(children: [
        Expanded(
          child: TextField(
            key: const Key('venta_tel'),
            controller: _telCtrl,
            autofocus: _telCtrl.text.isEmpty,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
            onChanged: (_) => setState(() => _enviado = false),
            onSubmitted: (_) => _enviar(),
            style: posT(15, w: FontWeight.w600),
            decoration: InputDecoration(
              prefixText: '+57  ',
              prefixStyle: posT(14, w: FontWeight.w700, c: PosC.textoSuave),
              hintText: 'Celular del cliente',
              hintStyle: posT(14, c: PosC.textoSuave),
              isDense: true,
              filled: true, fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _verde, width: 2)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _oscuro, width: 2)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 48,
          child: FilledButton(
            key: const Key('venta_enviar'),
            onPressed: _soloDigitos(_telCtrl.text).length < 10 ? null : _enviar,
            style: FilledButton.styleFrom(
              backgroundColor: _oscuro,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(_enviado ? 'Enviado ✓' : 'Enviar', style: posT(14, w: FontWeight.w800, c: Colors.white)),
          ),
        ),
      ]);

  Widget _pc() => LayoutBuilder(builder: (_, medida) {
        _c = medida.maxHeight < 780;
        return _pcCuerpo();
      });

  Widget _pcCuerpo() {
    final v = widget.venta;
    final atendio = v.cajero.trim().split(' ').first;
    final izquierda = Container(
      padding: EdgeInsets.fromLTRB(26, _c ? 14 : 20, 26, _c ? 14 : 20),
      decoration: _tarjeta,
      // Todo va centrado: con pocos productos no queda un hueco abajo.
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _encabezadoPc(),
        SizedBox(height: _c ? 10 : 14),
        _bandaPc(),
        SizedBox(height: _c ? 10 : 14),
        Row(children: [
          Expanded(child: _miniPc('👤', 'Cliente',
              v.clienteNombre.trim().isEmpty ? 'Sin registrar' : v.clienteNombre.trim(), _menta)),
          const SizedBox(width: 10),
          Expanded(child: _miniPc(_emojiMetodo(v.metodoPago), 'Pagó con', v.metodoTexto, const Color(0xFFFFFBEB))),
          const SizedBox(width: 10),
          Expanded(child: _miniPc('🙋', 'La atendió', atendio.isEmpty ? '—' : atendio, const Color(0xFFF5F3FF))),
        ]),
        SizedBox(height: _c ? 10 : 14),
        Flexible(child: _llevoPc()),
        SizedBox(height: _c ? 10 : 14),
        PosToque(
          key: const Key('venta_nueva'),
          etiqueta: 'Nueva venta',
          onTap: widget.onNuevaVenta,
          child: Container(
            height: _c ? 48 : 52,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [_verdeMedio, _oscuro]),
              borderRadius: BorderRadius.circular(15),
              boxShadow: const [BoxShadow(color: Color(0x42064E3B), blurRadius: 20, offset: Offset(0, 8))],
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('🛒 Nueva venta', style: posT(17, w: FontWeight.w800, c: Colors.white)),
              const SizedBox(width: 10),
              _tecla('Enter'),
            ]),
          ),
        ),
      ]),
    );

    final derecha = Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
      decoration: _tarjeta,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('🧾 ¿Le das el recibo?', style: posT(15.5, w: FontWeight.w800))),
          Text('rollo de 80 mm', style: posT(12, c: _tenue)),
        ]),
        const SizedBox(height: 14),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [Color(0xFFF0FDF8), _menta]),
              borderRadius: BorderRadius.circular(16),
            ),
            clipBehavior: Clip.antiAlias,
            child: LayoutBuilder(builder: (_, c) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: max(0, c.maxHeight - 40)),
                    child: Center(child: ReciboVistaPrevia(venta: v, ancho: min(320, c.maxWidth - 32))),
                  ),
                )),
          ),
        ),
        const SizedBox(height: 14),
        _botonPc(
          key: const Key('venta_imprimir'),
          emoji: '🖨️',
          texto: _imprimiendo ? 'Imprimiendo…' : _impreso ? 'Recibo impreso ✓' : 'Imprimir',
          activo: _impreso, cargando: _imprimiendo,
          onTap: _imprimir,
        ),
        if (_errorImprimir != null) ...[
          const SizedBox(height: 6),
          Text(_errorImprimir!, key: const Key('venta_error_imprimir'),
              style: posT(13, w: FontWeight.w600, c: PosC.error)),
        ],
        const SizedBox(height: 10),
        _botonPc(
          key: const Key('venta_whatsapp'),
          emoji: '💬', texto: 'Enviar por WhatsApp', activo: _waAbierto,
          onTap: () => setState(() => _waAbierto = !_waAbierto),
        ),
        if (_waAbierto) ...[
          const SizedBox(height: 10),
          _whatsappPc(),
        ],
        const SizedBox(height: 12),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Se guarda solo: lo puedes volver a imprimir desde '),
            TextSpan(text: 'Reportes', style: posT(12.5, w: FontWeight.w700, c: _suave)),
          ]),
          textAlign: TextAlign.center,
          style: posT(12.5, c: _tenue),
        ),
      ]),
    );

    return Container(
      color: _menta,
      padding: EdgeInsets.fromLTRB(28, _c ? 8 : 14, 28, _c ? 10 : 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _pasosPc(),
        SizedBox(height: _c ? 8 : 14),
        Expanded(
          child: LayoutBuilder(builder: (_, c) {
            final anchoRecibo = c.maxWidth >= 1250 ? 420.0 : 370.0;
            return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: izquierda),
              const SizedBox(width: 18),
              SizedBox(width: anchoRecibo, child: derecha),
            ]);
          }),
        ),
      ]),
    );
  }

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
