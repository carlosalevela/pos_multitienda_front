// Detalle de una venta en Reportes (computador): quién, qué llevó, cómo
// pagó y el total; reimprimir la copia o enviarla por WhatsApp.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../widgets/tablero_pc.dart';
import '../../clientes/widgets/cliente_contacto.dart' show abrirWhatsAppNumero;
import '../widgets/reporte_detalle_dialog.dart' show reimprimirVentaReporte;
import 'comun_reportes_pc.dart';
import 'datos_reporte.dart';

double _n(dynamic v) => v == null ? 0 : (double.tryParse(v.toString()) ?? 0);
String _s(dynamic v) => v?.toString().trim() ?? '';

/// Abre el detalle de una venta ya cargada (con detalles y pagos).
Future<void> mostrarDetalleVentaPc(BuildContext context, Map<String, dynamic> detalle,
    {Future<void> Function(BuildContext, Map<String, dynamic>)? imprimir,
    Future<void> Function(String tel, String mensaje)? whatsapp}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x8C0F1A14),
    builder: (_) => DetalleVentaPc(detalle: detalle, imprimir: imprimir, whatsapp: whatsapp),
  );
}

/// El mensaje de WhatsApp con el recibo de la venta.
String textoWhatsAppVenta(Map<String, dynamic> v, {String tienda = ''}) {
  final b = StringBuffer();
  final c = _s(v['cliente_nombre']);
  final nombre = c.isEmpty || c.toLowerCase() == 'consumidor final' ? '' : ' ${c.split(' ').first}';
  final t = tienda.isNotEmpty ? tienda : _s(v['tienda_nombre']);
  b.writeln('Hola$nombre, gracias por tu compra${t.isEmpty ? '' : ' en $t'}.');
  final f = DateTime.tryParse(_s(v['created_at']))?.toLocal();
  b.writeln('Venta #${_s(v['numero_factura'])}${f == null ? '' : ' · ${f.day}/${f.month}/${f.year} ${horaR(f)}'}');
  b.writeln();
  for (final it in (v['detalles'] as List? ?? const []).whereType<Map>()) {
    final cant = _n(it['cantidad']);
    final ct = cant == cant.roundToDouble() ? '${cant.toInt()}' : '$cant';
    b.writeln('$ct x ${_s(it['producto_nombre'])}  ${pesosT(_n(it['subtotal']))}');
  }
  b.writeln();
  final desc = _n(v['descuento_total']);
  if (desc > 0) b.writeln('Descuento: −${pesosT(desc)}');
  b.writeln('Total: ${pesosT(_n(v['total']))}');
  final mov = ReporteDia.armar(ventas: [v]).movimientos.first;
  b.writeln('Pago: ${mov.pagoTitulo}${mov.pagoSub.isEmpty ? '' : ' (${mov.pagoSub})'}');
  final vuelto = _n(v['vuelto']);
  if (vuelto > 0) b.writeln('Vuelta: ${pesosT(vuelto)}');
  return b.toString().trim();
}

/// Pide el celular cuando el cliente no tiene uno guardado.
Future<String?> pedirCelular(BuildContext context, String nombre) {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text('¿A qué celular lo enviamos?', style: fT(17, FontWeight.w800, TPc.tinta)),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$nombre no tiene celular guardado. Escríbelo para abrir WhatsApp.',
              style: fT(13, FontWeight.w500, TPc.tintaSuave, alto: 1.4)),
          const SizedBox(height: 12),
          TextField(
            key: const Key('rep_celular'),
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))],
            style: fT(15, FontWeight.w600, TPc.tinta),
            decoration: InputDecoration(
              hintText: '300 123 4567',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
          key: const Key('rep_celular_ok'),
          style: FilledButton.styleFrom(backgroundColor: TPc.verde),
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: const Text('Abrir WhatsApp'),
        ),
      ],
    ),
  );
}

class DetalleVentaPc extends StatelessWidget {
  final Map<String, dynamic> detalle;
  final Future<void> Function(BuildContext, Map<String, dynamic>)? imprimir;
  final Future<void> Function(String tel, String mensaje)? whatsapp;
  const DetalleVentaPc({super.key, required this.detalle, this.imprimir, this.whatsapp});

  Map<String, dynamic> get v => detalle;

  Future<void> _whatsapp(BuildContext context) async {
    var tel = _s(v['cliente_telefono']);
    final nombre = _s(v['cliente_nombre']).isEmpty ? 'El cliente' : _s(v['cliente_nombre']);
    if (tel.isEmpty) {
      tel = await pedirCelular(context, nombre) ?? '';
      if (tel.isEmpty || !context.mounted) return;
    }
    final msg = textoWhatsAppVenta(v);
    if (whatsapp != null) return whatsapp!(tel, msg);
    await abrirWhatsAppNumero(context, tel, nombre, mensaje: msg);
  }

  @override
  Widget build(BuildContext context) {
    final mov = ReporteDia.armar(ventas: [v]).movimientos.first;
    final anulada = mov.tipo == TipoMov.anulada;
    final bono = mov.tipo == TipoMov.bono;
    final fecha = DateTime.tryParse(_s(v['created_at']))?.toLocal();
    final items = (v['detalles'] as List? ?? const []).whereType<Map>().toList();
    final unidades = items.fold(0.0, (s, i) => s + _n(i['cantidad']));
    final subtotal = _n(v['subtotal']);
    final desc = _n(v['descuento_total']);
    final total = _n(v['total']);
    final recibido = _n(v['monto_recibido']);
    final vuelto = _n(v['vuelto']);
    final hayEfectivo = mov.medio == 'efectivo' || partesVenta(v).any((p) => p.$1 == 'efectivo');
    final tienda = _s(v['tienda_nombre']);

    final notaTotal = desc > 0
        ? '${pesosT(subtotal)} en productos − ${pesosT(desc)} de descuento'
        : bono
            ? 'Compra de un bono de regalo'
            : '${items.length} ${items.length == 1 ? 'producto' : 'productos'} · sin descuento';

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 640),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Cabeza
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            decoration: const BoxDecoration(
              color: TPc.filaSuave,
              border: Border(bottom: BorderSide(color: TPc.borde)),
            ),
            child: Row(children: [
              const IconoPropio('cierre_recibo', tam: 46, radio: 13, sombra: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_s(v['numero_factura']),
                      style: const TextStyle(
                          fontFamily: 'monospace',
                          fontFamilyFallback: ['Consolas', 'Courier New'],
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: TPc.tinta)),
                  if (fecha != null)
                    Text('${diaLargo(fecha)} · ${horaR(fecha)}', style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                ]),
              ),
              anulada
                  ? const PastillaR('Anulada', tinta: TPc.rojo, fondo: TPc.rojoSuave, punto: TPc.rojoVivo)
                  : const PastillaR('Completada', punto: TPc.verdeVivo),
              const SizedBox(width: 10),
              CerrarR(onTap: () => Navigator.pop(context)),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(flex: 5, child: DatoR('sep_personas', 'CLIENTE', mov.quien, fondoIcono: RC.rosaFondo)),
                  const SizedBox(width: 8),
                  Expanded(
                      flex: 4,
                      child: DatoR('cierre_listo', 'VENDIÓ',
                          _s(v['empleado_nombre']).isEmpty ? '—' : _s(v['empleado_nombre']))),
                  const SizedBox(width: 8),
                  Expanded(
                      flex: 4,
                      child: DatoR('caja', 'TIENDA', tienda.isEmpty ? '—' : tienda, fondoIcono: TPc.ambarFondo)),
                ]),
                const SizedBox(height: 12),
                if (!bono) ...[
                  seccionR('QUÉ LLEVÓ',
                      derecha: '${items.length} ${items.length == 1 ? 'producto' : 'productos'}'
                          '${unidades > items.length ? ' · ${unidades.toInt()} unidades' : ''}'),
                  for (final it in items) _producto(it),
                  const SizedBox(height: 12),
                ],
                seccionR('CÓMO PAGÓ'),
                const SizedBox(height: 8),
                ..._pagos(mov),
                if (hayEfectivo && recibido > 0 && !anulada) ...[
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _mini('Le pagaron', pesosT(recibido), TPc.tinta)),
                    const SizedBox(width: 8),
                    Expanded(child: _mini('Vuelta', pesosT(vuelto), TPc.verde)),
                  ]),
                ],
                if (anulada && _s(v['observaciones']).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Motivo: ${_s(v['observaciones'])}', style: fT(12.5, FontWeight.w600, TPc.rojo)),
                ],
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: anulada ? TPc.tintaTenue : TPc.verde,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(anulada ? 'Total (anulada)' : 'Total', style: fT(15, FontWeight.w800, Colors.white)),
                        Text(notaTotal, style: fT(12, FontWeight.w500, Colors.white.withValues(alpha: .85))),
                      ]),
                    ),
                    Text(pesosT(total), key: const Key('rep_det_total'), style: fT(26, FontWeight.w800, Colors.white)),
                  ]),
                ),
              ]),
            ),
          ),
          if (!anulada)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              child: Row(children: [
                Expanded(
                  flex: 10,
                  child: BotonR('Enviar por WhatsApp',
                      icono: 'cierre_mensaje',
                      lleno: false,
                      clave: const Key('rep_det_whatsapp'),
                      onTap: () => _whatsapp(context)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 12,
                  child: BotonR('Reimprimir (copia)',
                      icono: 'cierre_imprimir',
                      clave: const Key('rep_det_reimprimir'),
                      onTap: () => imprimir != null
                          ? imprimir!(context, v)
                          : reimprimirVentaReporte(context, v, antes: Navigator.of(context).pop)),
                ),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _producto(Map it) {
    final cant = _n(it['cantidad']);
    final ct = cant == cant.roundToDouble() ? '${cant.toInt()}' : '$cant';
    final desc = _n(it['descuento']);
    final cat = _s(it['categoria_nombre']);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: TPc.fondo))),
      child: Row(children: [
        const IconoPropio('sep_producto', tam: 36, fondo: TPc.filaSuave, sombra: false, radio: 10),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_s(it['producto_nombre']), style: fT(14, FontWeight.w700, TPc.tinta)),
            Text.rich(TextSpan(children: [
              TextSpan(
                  text: '${cat.isEmpty ? '' : '$cat · '}$ct × ${pesosT(_n(it['precio_unitario']))}',
                  style: fT(12, FontWeight.w500, TPc.tintaSuave)),
              if (desc > 0)
                TextSpan(text: ' · desc. −${pesosT(desc)}', style: fT(12, FontWeight.w700, TPc.ambar)),
            ])),
          ]),
        ),
        Text(pesosT(_n(it['subtotal'])), style: fT(14.5, FontWeight.w800, TPc.tinta)),
      ]),
    );
  }

  List<Widget> _pagos(Movimiento mov) {
    final cuenta = _s(v['cuenta_destino_nombre']);
    final bi = v['bono_info'] is Map ? v['bono_info'] as Map : null;
    Widget fila(String medio, String titulo, String sub, double monto) {
      final (ic, fondo) = iconoMedio(medio, cuenta: cuenta);
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Row(children: [
          IconoPropio(ic, tam: 36, fondo: fondo, sombra: false, radio: 10),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: fT(14, FontWeight.w700, TPc.tinta)),
              if (sub.isNotEmpty) Text(sub, style: fT(12, FontWeight.w500, TPc.tintaSuave)),
            ]),
          ),
          Text(pesosT(monto), style: fT(14.5, FontWeight.w800, TPc.tinta)),
        ]),
      );
    }

    if (mov.tipo == TipoMov.anulada) {
      return [fila('anulada', 'Anulada', mov.pagoSub, _n(v['total']))];
    }
    return [
      for (final (m, c, monto) in partesVenta(v))
        switch (m) {
          'bono' => fila(
              'bono',
              'Bono ${_s(bi?['codigo'])}'.trim(),
              bi == null ? 'Pagó con bono' : 'le quedan ${pesosT(_n(bi['saldo_despues']))}',
              monto),
          'efectivo' => fila('efectivo', 'Efectivo', 'entró al cajón', monto),
          'tarjeta' => fila('tarjeta', 'Tarjeta', c.isEmpty ? 'Datáfono' : c, monto),
          'transferencia' => fila('transferencia', 'Transferencia', c.isEmpty ? '' : 'a $c', monto),
          'credito' => fila('credito', 'Fiado', 'queda debiendo', monto),
          _ => fila(m, m, '', monto),
        },
    ];
  }

  Widget _mini(String k, String valor, Color tinta) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF7FEFA),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: TPc.borde),
        ),
        child: Row(children: [
          Expanded(child: Text(k, style: fT(12.5, FontWeight.w500, TPc.tintaSuave))),
          Text(valor, style: fT(12.5, FontWeight.w800, tinta)),
        ]),
      );
}
