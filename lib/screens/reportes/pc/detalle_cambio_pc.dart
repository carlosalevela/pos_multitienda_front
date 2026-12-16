// Detalle de un cambio o una devolución (DEV-…) en Reportes (computador),
// con el mismo diseño del detalle de abono: de quién, cómo quedó la plata,
// qué devolvió y qué se llevó; a la derecha cómo sale el comprobante y
// reimprimir, PDF y WhatsApp.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/devolucion_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/config_provider.dart';
import '../../../services/devolucion_print_service.dart';
import '../../../services/recibo_pdf_service.dart';
import '../../../widgets/tablero_pc.dart';
import '../../clientes/widgets/cliente_contacto.dart' show abrirWhatsAppNumero;
import 'comun_reportes_pc.dart';
import 'detalle_venta_pc.dart' show pedirCelular;

double _n(dynamic v) => v == null ? 0 : (double.tryParse(v.toString()) ?? 0);
String _s(dynamic v) => v?.toString().trim() ?? '';

String _medio(String m) => switch (m) {
      'tarjeta' => 'Tarjeta',
      'transferencia' => 'Transferencia',
      'credito' => 'Fiado',
      'bono' => 'Bono',
      _ => 'Efectivo',
    };

String _cant(double c) => c == c.roundToDouble() ? '${c.toInt()}' : '$c';

typedef _Accion = Future<void> Function(BuildContext, Map<String, dynamic>);

/// Abre el detalle de una devolución tal como llega de /devoluciones/lista/.
Future<void> mostrarDetalleCambioPc(BuildContext context, Map<String, dynamic> dev,
    {_Accion? imprimir, _Accion? pdf, Future<void> Function(String tel, String mensaje)? whatsapp}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x8C0F1A14),
    builder: (_) => DetalleCambioPc(dev: dev, imprimir: imprimir, pdf: pdf, whatsapp: whatsapp),
  );
}

/// Qué pasó con la plata en un cambio o devolución.
class _Plata {
  final String etiqueta; // ej. PAGÓ LA DIFERENCIA
  final String valor; // ej. +$12.500
  final Color tinta;
  final String medio; // efectivo, transferencia, bono…
  final String como; // texto de «CÓMO PAGÓ»
  const _Plata(this.etiqueta, this.valor, this.tinta, this.medio, this.como);
}

/// Los productos que devolvió y los que se llevó (cambios viejos: uno solo).
List<Map> devueltosDe(Map d) => (d['detalles'] as List? ?? const []).whereType<Map>().toList();
List<Map> llevadosDe(Map d) {
  final r = (d['reemplazos'] as List? ?? const []).whereType<Map>().toList();
  if (r.isNotEmpty || _s(d['producto_reemplazo_nombre']).isEmpty) return r;
  return [
    {
      'producto_nombre': d['producto_reemplazo_nombre'],
      'cantidad': d['cantidad_reemplazo'],
      'precio_unitario': d['precio_reemplazo'],
      'subtotal': d['subtotal_reemplazo'] ?? d['total_reemplazo'],
    }
  ];
}

/// El mensaje de WhatsApp del cambio o la devolución.
String textoWhatsAppCambio(Map<String, dynamic> d) {
  final esDev = _s(d['tipo']) == 'devolucion';
  final c = _s(d['cliente_nombre']);
  final nombre = c.isEmpty || c.toLowerCase() == 'consumidor final' ? '' : ' ${c.split(' ').first}';
  final f = DateTime.tryParse(_s(d['created_at']))?.toLocal();
  final tienda = _s(d['tienda_nombre']);
  final ref = _s(d['venta_numero']);
  final b = StringBuffer()
    ..writeln('Hola$nombre, este es el comprobante de tu ${esDev ? 'devolución' : 'cambio'} DEV-${_s(d['id'])}'
        '${tienda.isEmpty ? '' : ' en $tienda'}${f == null ? '' : ' (${f.day} ${mesesR[f.month]})'}.')
    ..writeln(ref.isEmpty ? '' : 'De la compra $ref')
    ..writeln();
  b.writeln(esDev ? 'Devolviste:' : 'Entregaste:');
  for (final it in devueltosDe(d)) {
    b.writeln('${_cant(_n(it['cantidad']))} x ${_s(it['producto_nombre'])}  ${pesosT(_n(it['subtotal']))}');
  }
  final llevo = llevadosDe(d);
  if (!esDev && llevo.isNotEmpty) {
    b.writeln('Te llevaste:');
    for (final it in llevo) {
      b.writeln('${_cant(_n(it['cantidad']))} x ${_s(it['producto_nombre'])}  ${pesosT(_n(it['subtotal']))}');
    }
  }
  b.writeln();
  final p = plataDe(d);
  b.writeln('${p.etiqueta[0]}${p.etiqueta.substring(1).toLowerCase()}: ${p.valor} (${p.como.toLowerCase()})');
  final cod = _s(d['bono_favor_codigo']);
  if (cod.isNotEmpty) b.writeln('Tu bono: $cod');
  return b.toString().replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// Lo que dice arriba a la derecha y en «CÓMO PAGÓ».
_Plata plataDe(Map d) {
  final cuenta = _s(d['cuenta_destino_nombre']);
  if (_s(d['tipo']) == 'devolucion') {
    final total = _n(d['total_devuelto']);
    final aBono = _n(d['a_bono']);
    final credito = _n(d['abonado_credito']);
    final plata = (total - aBono - credito).clamp(0, double.infinity).toDouble();
    if (plata > 0) {
      final m = _s(d['metodo_devolucion']);
      return _Plata('LE DEVOLVIMOS', '−${pesosT(plata)}', TPc.rojo, m.isEmpty ? 'efectivo' : m, _medio(m));
    }
    if (aBono > 0) {
      final cod = _s(d['bono_favor_codigo']);
      return _Plata('QUEDÓ EN UN BONO', pesosT(aBono), TPc.verde, 'bono', cod.isEmpty ? 'Saldo a favor' : 'Bono $cod');
    }
    return _Plata('ABONÓ A SU DEUDA', pesosT(credito), TPc.verde, 'credito', 'A lo que debía');
  }
  final dif = _n(d['diferencia']);
  final m = _s(d['metodo_pago_diferencia']);
  final medio = m.isEmpty ? 'efectivo' : m;
  final como = medio == 'efectivo' || cuenta.isEmpty ? _medio(medio) : '${_medio(medio)} · $cuenta';
  return switch (_s(d['tipo_diferencia'])) {
    'cobrar' => _Plata('PAGÓ LA DIFERENCIA', '+${pesosT(dif)}', TPc.verde, medio, como),
    'devolver' => _Plata('LE DEVOLVIMOS', '−${pesosT(dif)}', TPc.rojo, medio, _medio(medio)),
    _ => const _Plata('MISMO VALOR', r'$0', TPc.tintaSuave, 'cambio', 'Sin plata'),
  };
}

class DetalleCambioPc extends StatelessWidget {
  final Map<String, dynamic> dev;
  final _Accion? imprimir;
  final _Accion? pdf;
  final Future<void> Function(String tel, String mensaje)? whatsapp;
  const DetalleCambioPc({super.key, required this.dev, this.imprimir, this.pdf, this.whatsapp});

  Map<String, dynamic> get d => dev;
  bool get _esDev => _s(d['tipo']) == 'devolucion';
  DateTime get _fecha => DateTime.tryParse(_s(d['created_at']))?.toLocal() ?? DateTime.now();
  String get _cliente => _s(d['cliente_nombre']).isEmpty ? 'Consumidor final' : _s(d['cliente_nombre']);

  Future<void> _reimprimir(BuildContext context) async {
    if (imprimir != null) return imprimir!(context, d);
    await DevolucionPrintService.imprimir(context, DevolucionModel.fromJson(d), esCopia: true);
  }

  Future<void> _pdf(BuildContext context) async {
    if (pdf != null) return pdf!(context, d);
    final auth = context.read<AuthProvider>();
    final config = context.read<ConfigProvider>();
    try {
      await ReciboPdfService.imprimirComprobanteDevolucion(
        dev: DevolucionModel.fromJson(d),
        empresaNombre: auth.empresaNombre,
        nit: config.nit,
        direccion: config.direccion,
        telefono: config.telefono,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('No se pudo hacer el PDF: $e'),
        backgroundColor: const Color(0xFFBA1A1A),
      ));
    }
  }

  Future<void> _whatsapp(BuildContext context) async {
    var tel = _s(d['cliente_telefono']);
    if (tel.isEmpty) {
      tel = await pedirCelular(context, _cliente) ?? '';
      if (tel.isEmpty || !context.mounted) return;
    }
    final msg = textoWhatsAppCambio(d);
    if (whatsapp != null) return whatsapp!(tel, msg);
    await abrirWhatsAppNumero(context, tel, _cliente, mensaje: msg);
  }

  @override
  Widget build(BuildContext context) {
    final p = plataDe(d);
    final (icMedio, fondoMedio) = iconoMedio(p.medio, cuenta: _s(d['cuenta_destino_nombre']));
    final devueltos = devueltosDe(d);
    final llevados = llevadosDe(d);
    final totalDev = _n(d['total_devuelto']);
    final totalLlevo = llevados.fold(0.0, (s, r) => s + _n(r['subtotal']));
    final ref = _s(d['venta_numero']);
    final motivo = switch (_s(d['motivo_cambio'])) {
      'gusto' => 'por gusto',
      'averia' || 'producto_danado' => 'por avería',
      _ => '',
    };
    final atendio = _s(d['empleado_nombre']);
    final recibido = _n(d['monto_recibido']);
    final vuelta = _n(d['cambio_entregado']);

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 620),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            decoration: const BoxDecoration(color: TPc.filaSuave, border: Border(bottom: BorderSide(color: TPc.borde))),
            child: Row(children: [
              const IconoPropio('devoluciones', tam: 46, radio: 13, sombra: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_esDev ? 'Devolución' : 'Cambio de producto', style: fT(19, FontWeight.w800, TPc.tinta)),
                  Text.rich(TextSpan(children: [
                    TextSpan(
                        text: 'DEV-${_s(d['id'])}',
                        style: const TextStyle(
                            fontFamily: 'monospace',
                            fontFamilyFallback: ['Consolas', 'Courier New'],
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                            color: TPc.tinta)),
                    TextSpan(
                        text: ' · ${diaLargo(_fecha)} · ${horaR(_fecha)}',
                        style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                  ])),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(p.etiqueta, style: fEtiqueta(TPc.tintaSuave)),
                Text(p.valor, key: const Key('rep_cambio_valor'), style: fT(28, FontWeight.w800, p.tinta, alto: 1.1)),
              ]),
              const SizedBox(width: 14),
              CerrarR(onTap: () => Navigator.pop(context)),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(color: RC.rosaFondo, shape: BoxShape.circle),
                          child: Text(_iniciales(_cliente), style: fT(16, FontWeight.w800, const Color(0xFF9D174D))),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(_cliente, style: fT(16, FontWeight.w800, TPc.tinta)),
                            Text(
                                [
                                  if (ref.isNotEmpty) 'De la compra $ref',
                                  if (motivo.isNotEmpty) 'cambió $motivo',
                                ].join(' · '),
                                style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                          ]),
                        ),
                        _esDev
                            ? const PastillaR('Devolución', tinta: TPc.rojo, fondo: TPc.rojoSuave, punto: TPc.rojoVivo)
                            : const PastillaR('Cambio', punto: TPc.verdeVivo),
                      ]),
                      const SizedBox(height: 14),
                      Row(children: [
                        Expanded(child: DatoR(icMedio, _esDev ? 'CÓMO SALIÓ' : 'CÓMO PAGÓ', p.como, fondoIcono: fondoMedio)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: DatoR('sep_tiempo', 'CUÁNDO', '${_fecha.day} ${mesesR[_fecha.month]} · ${horaR(_fecha)}',
                                fondoIcono: TPc.azulFondo)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: DatoR('sep_personas', 'ATENDIÓ', atendio.isEmpty ? '—' : atendio,
                                fondoIcono: TPc.ambarFondo)),
                      ]),
                      const SizedBox(height: 14),
                      seccionR('CÓMO QUEDÓ'),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                            child: _caja3('devoluciones', 'DEVOLVIÓ', pesosT(totalDev), TPc.ambarFondo, TPc.ambarBorde,
                                RC.ambarTinta)),
                        if (_esDev) ...[
                          for (final (ic, k, v, fondo, borde, tinta) in [
                            ('cierre_efectivo', 'EN PLATA',
                                (totalDev - _n(d['a_bono']) - _n(d['abonado_credito'])).clamp(0, double.infinity).toDouble(),
                                const Color(0xFFF7FEFA), TPc.borde, TPc.rojo),
                            ('bonos', 'EN BONO', _n(d['a_bono']), TPc.filaSuave, TPc.bordeFuerte, TPc.verde),
                            ('sep_cobrar', 'A SU DEUDA', _n(d['abonado_credito']), TPc.filaSuave, TPc.bordeFuerte, TPc.verde),
                          ].where((c) => c.$3 > 0)) ...[
                            const SizedBox(width: 8),
                            Expanded(child: _caja3(ic, k, pesosT(v), fondo, borde, tinta)),
                          ],
                        ] else ...[
                          const SizedBox(width: 8),
                          Expanded(
                              child: _caja3('sep_producto', 'SE LLEVÓ', pesosT(totalLlevo), const Color(0xFFF7FEFA), TPc.borde,
                                  TPc.tinta)),
                          const SizedBox(width: 8),
                          Expanded(
                              child: _caja3('cierre_cambio', 'DIFERENCIA', p.valor, TPc.filaSuave, TPc.bordeFuerte, p.tinta)),
                        ],
                      ]),
                      if (!_esDev && p.medio == 'efectivo' && recibido > 0) ...[
                        const SizedBox(height: 6),
                        Text('Le pagaron ${pesosT(recibido)} · vuelta ${pesosT(vuelta)}',
                            key: const Key('rep_cambio_vuelta'), style: fT(12.5, FontWeight.w600, TPc.tintaSuave)),
                      ],
                      const SizedBox(height: 14),
                      seccionR('LO QUE DEVOLVIÓ', derecha: pesosT(totalDev)),
                      const SizedBox(height: 6),
                      for (final it in devueltos) _producto(it, devuelto: true),
                      if (devueltos.isEmpty) _vacio('No hay productos registrados'),
                      if (!_esDev) ...[
                        const SizedBox(height: 8),
                        seccionR('SE LLEVÓ A CAMBIO', derecha: pesosT(totalLlevo)),
                        const SizedBox(height: 6),
                        for (final it in llevados) _producto(it),
                        if (llevados.isEmpty) _vacio('No se llevó nada'),
                      ],
                      ..._notas(),
                    ]),
                  ),
                  const SizedBox(width: 18),
                  SizedBox(width: 380, child: _derecha(context, devueltos, llevados)),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  String _iniciales(String n) {
    final p = n.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    return (p.first[0] + (p.length > 1 ? p[1][0] : '')).toUpperCase();
  }

  Widget _caja3(String ic, String k, String v, Color fondo, Color borde, Color tinta) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12), border: Border.all(color: borde)),
        child: Row(children: [
          IconoPropio(ic, tam: 32, radio: 9, sombra: false),
          const SizedBox(width: 9),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(k, style: fEtiqueta(TPc.tintaSuave)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(v, style: fT(16, FontWeight.w800, tinta)),
              ),
            ]),
          ),
        ]),
      );

  Widget _producto(Map it, {bool devuelto = false}) {
    final averia = devuelto && (it['a_averias'] == true || _s(it['motivo']) == 'danado');
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: TPc.fondo),
      ),
      child: Row(children: [
        IconoPropio(devuelto ? 'devoluciones' : 'sep_producto',
            tam: 28, fondo: devuelto ? TPc.ambarFondo : TPc.filaSuave, sombra: false, radio: 8),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: _s(it['producto_nombre']), style: fT(13, FontWeight.w700, TPc.tinta)),
            TextSpan(
                text: ' · ${_cant(_n(it['cantidad']))} × ${pesosT(_n(it['precio_unitario']))}',
                style: fT(13, FontWeight.w500, TPc.tintaSuave)),
          ]), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        if (averia) ...[
          const PastillaR('a averías', tinta: RC.ambarTinta, fondo: TPc.ambarSuave),
          const SizedBox(width: 8),
        ],
        Text(pesosT(_n(it['subtotal'])), style: fT(14, FontWeight.w800, TPc.tinta)),
      ]),
    );
  }

  Widget _vacio(String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(t, style: fT(12.5, FontWeight.w500, TPc.tintaTenue)),
      );

  List<Widget> _notas() {
    final notas = <String>[
      if (_s(d['motivo_plata']).isNotEmpty) 'Por qué salió plata: ${_s(d['motivo_plata'])}',
      if (_s(d['autorizado_por_nombre']).isNotEmpty) 'Lo autorizó ${_s(d['autorizado_por_nombre'])}',
      if (_s(d['observaciones']).isNotEmpty) 'Nota: ${_s(d['observaciones'])}',
    ];
    if (notas.isEmpty) return const [];
    return [
      const SizedBox(height: 6),
      for (final n in notas) Text(n, style: fT(12.5, FontWeight.w500, TPc.tintaSuave, alto: 1.4)),
    ];
  }

  /// Cómo sale el comprobante (igual que el impreso) y los botones.
  Widget _derecha(BuildContext context, List<Map> devueltos, List<Map> llevados) {
    final mono = TextStyle(
        fontFamily: 'monospace',
        fontFamilyFallback: const ['Consolas', 'Courier New'],
        fontSize: 11,
        height: 1.45,
        color: TPc.tinta);
    Widget l(String a, [String b = '', bool neg = false]) => Row(children: [
          Expanded(child: Text(a, style: mono.copyWith(fontWeight: neg ? FontWeight.w700 : FontWeight.w500))),
          Text(b, style: mono.copyWith(fontWeight: neg ? FontWeight.w700 : FontWeight.w500)),
        ]);
    Text t(String s, {bool neg = false, bool centro = false}) => Text(s,
        textAlign: centro ? TextAlign.center : TextAlign.left,
        style: mono.copyWith(fontWeight: neg ? FontWeight.w700 : FontWeight.w500));
    final linea = Text('- ' * 26, maxLines: 1, overflow: TextOverflow.clip, style: mono.copyWith(color: TPc.tintaTenue));
    final f = _fecha;
    final ref = _s(d['venta_numero']);
    final tdif = _s(d['tipo_diferencia']);
    final dif = _n(d['diferencia']);
    final aBono = _n(d['a_bono']);
    final credito = _n(d['abonado_credito']);
    final plata = (_n(d['total_devuelto']) - aBono - credito).clamp(0, double.infinity).toDouble();
    final cod = _s(d['bono_favor_codigo']);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const IconoPropio('cierre_recibo', tam: 20, fondo: Colors.transparent, sombra: false),
        const SizedBox(width: 7),
        Expanded(child: Text('ASÍ SALE EL COMPROBANTE', style: fEtiqueta(TPc.tintaSuave))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: TPc.borde)),
          child: Text('80 mm', style: fT(11.5, FontWeight.w700, TPc.tintaSuave)),
        ),
      ]),
      const SizedBox(height: 10),
      Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: TPc.borde),
            boxShadow: const [BoxShadow(color: Color(0x0F064E3B), blurRadius: 14, offset: Offset(0, 4))],
          ),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_s(d['tienda_nombre']).isNotEmpty) t(_s(d['tienda_nombre']).toUpperCase(), neg: true, centro: true),
              t(_esDev ? 'COMPROBANTE DE DEVOLUCION' : 'COMPROBANTE DE CAMBIO', centro: true),
              linea,
              l('Comprobante:', 'DEV-${_s(d['id'])}', true),
              if (ref.isNotEmpty) l(ref.startsWith('SEP') ? 'Separado:' : 'Fact. orig.:', ref),
              l('Fecha:', '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year} ${horaR(f)}'),
              linea,
              t(_esDev ? 'PRODUCTOS DEVUELTOS' : 'PRODUCTOS RECIBIDOS', neg: true),
              for (final it in devueltos)
                l('${_cant(_n(it['cantidad']))} x ${_s(it['producto_nombre'])}', pesosT(_n(it['subtotal']))),
              if (!_esDev) ...[
                linea,
                t('PRODUCTOS ENTREGADOS', neg: true),
                for (final it in llevados)
                  l('${_cant(_n(it['cantidad']))} x ${_s(it['producto_nombre'])}', pesosT(_n(it['subtotal']))),
              ],
              linea,
              if (_esDev && plata > 0) ...[
                l('Se le devolvio:', pesosT(plata), true),
                l('Metodo:', _medio(_s(d['metodo_devolucion']))),
              ],
              if (credito > 0) l('Abonado a su deuda:', pesosT(credito)),
              if (aBono > 0) ...[
                l('Saldo a favor (bono):', pesosT(aBono), true),
                if (cod.isNotEmpty) t('Bono $cod', neg: true),
              ],
              if (!_esDev && dif > 0 && (tdif == 'cobrar' || tdif == 'devolver')) ...[
                l(tdif == 'cobrar' ? 'Cobrado al cliente:' : 'Devuelto al cliente:', pesosT(dif), true),
                l('Metodo pago:', _medio(_s(d['metodo_pago_diferencia']))),
              ],
              linea,
              l(_esDev ? 'TOTAL DEVUELTO' : 'VALOR RECONOCIDO', pesosT(_n(d['total_devuelto'])), true),
              const SizedBox(height: 6),
              t('||| DEV-${_s(d['id'])} |||', centro: true),
              t('**** COPIA DE COMPROBANTE ****', neg: true, centro: true),
              t(_esDev ? 'Devolucion procesada exitosamente' : 'Gracias por elegirnos!', neg: true, centro: true),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          flex: 5,
          child: BotonR('Reimprimir',
              icono: 'cierre_imprimir', clave: const Key('rep_cambio_reimprimir'), onTap: () => _reimprimir(context)),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: BotonR('PDF',
              icono: 'cierre_recibo', lleno: false, clave: const Key('rep_cambio_pdf'), onTap: () => _pdf(context)),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 5,
          child: BotonR('WhatsApp',
              icono: 'cierre_mensaje',
              lleno: false,
              clave: const Key('rep_cambio_whatsapp'),
              onTap: () => _whatsapp(context)),
        ),
      ]),
    ]);
  }
}
