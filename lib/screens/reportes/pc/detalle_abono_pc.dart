// Detalle de un abono a un separado en Reportes (computador): de quién, cómo
// va el separado, todos sus abonos y cómo sale el recibo; reimprimir, PDF y
// WhatsApp.

import 'package:flutter/material.dart';

import '../../../models/separado.dart';
import '../../../widgets/tablero_pc.dart';
import '../../clientes/widgets/cliente_contacto.dart' show abrirWhatsAppNumero;
import '../../clientes/widgets/recibo_abono.dart' show antesDelAbono;
import 'comun_reportes_pc.dart';
import 'datos_reporte.dart' show separadoDe;
import 'detalle_venta_pc.dart' show pedirCelular;

String _s(dynamic v) => v?.toString().trim() ?? '';
double _n(dynamic v) => v == null ? 0 : (double.tryParse(v.toString()) ?? 0);

String _medio(String m) => switch (m) {
      'tarjeta' => 'Tarjeta',
      'transferencia' => 'Transferencia',
      _ => 'Efectivo',
    };

/// El abono (del separado) que corresponde a la fila de Reportes.
AbonoSeparado? abonoDe(Separado? s, Map<String, dynamic> fila) {
  if (s == null) return null;
  final id = int.tryParse(_s(fila['id']));
  for (final a in s.abonos) {
    if (a.id == id) return a;
  }
  return null;
}

/// El mensaje de WhatsApp del abono.
/// [pagado]: lo abonado hasta este abono, incluido.
String textoWhatsAppAbono(Separado s, double monto, DateTime fecha, {required double pagado}) {
  final falta = (s.total - pagado).clamp(0.0, double.infinity);
  final nombre = s.clienteNombre.trim().split(' ').first;
  final b = StringBuffer()
    ..writeln('Hola $nombre, recibimos tu abono de ${pesosT(monto)} a tu separado SEP-${s.id}'
        ' el ${fecha.day} ${mesesR[fecha.month]}.')
    ..writeln('Ya llevas ${pesosT(pagado)} de ${pesosT(s.total)}.');
  b.writeln(falta < 1 ? '¡Ya pagaste todo! Puedes pasar a recogerlo.' : 'Te falta ${pesosT(falta)}.');
  if (s.tiendaNombre.isNotEmpty) b.writeln(s.tiendaNombre);
  return b.toString().trim();
}

class DetalleAbonoPc extends StatelessWidget {
  /// La fila del abono tal como llega en Reportes.
  final Map<String, dynamic> fila;
  final Separado? separado;
  final VoidCallback? onReimprimir;
  final VoidCallback? onPdf;
  final Future<void> Function(String tel, String mensaje)? whatsapp;
  const DetalleAbonoPc({
    super.key,
    required this.fila,
    required this.separado,
    this.onReimprimir,
    this.onPdf,
    this.whatsapp,
  });

  double get _monto => _n(fila['monto']);
  String get _metodo => _s(fila['metodo_pago']).isEmpty ? 'efectivo' : _s(fila['metodo_pago']);
  DateTime get _fecha => DateTime.tryParse(_s(fila['created_at']))?.toLocal() ?? DateTime.now();

  Future<void> _whatsapp(BuildContext context) async {
    final s = separado;
    if (s == null) return;
    var tel = _s(s.clienteTelefono);
    if (tel.isEmpty) {
      tel = await pedirCelular(context, s.clienteNombre) ?? '';
      if (tel.isEmpty || !context.mounted) return;
    }
    final a = abonoDe(s, fila);
    final pagado = a == null ? s.abonoAcumulado : antesDelAbono(s, a).abonoAcumulado + _monto;
    final msg = textoWhatsAppAbono(s, _monto, _fecha, pagado: pagado);
    if (whatsapp != null) return whatsapp!(tel, msg);
    await abrirWhatsAppNumero(context, tel, s.clienteNombre, mensaje: msg);
  }

  @override
  Widget build(BuildContext context) {
    final s = separado;
    final sep = separadoDe(fila);
    final cuenta = _s(fila['cuenta_nombre']);
    final (icMedio, fondoMedio) = iconoMedio(_metodo, cuenta: cuenta);
    final total = s?.total ?? 0;
    final abonado = s?.abonoAcumulado ?? 0;
    final falta = s?.saldoPendiente ?? 0;
    final pct = total > 0 ? (abonado / total).clamp(0.0, 1.0) : 0.0;
    final pagado = s != null && falta < 1;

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
              const IconoPropio('sep_abono', tam: 46, radio: 13, sombra: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Abono a un separado', style: fT(19, FontWeight.w800, TPc.tinta)),
                  Text.rich(TextSpan(children: [
                    TextSpan(
                        text: 'SEP-$sep',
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
                Text('ESTE ABONO', style: fEtiqueta(TPc.tintaSuave)),
                Text(pesosT(_monto), key: const Key('rep_abono_monto'), style: fT(28, FontWeight.w800, TPc.verde, alto: 1.1)),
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
                          child: Text(_iniciales(s?.clienteNombre ?? _s(fila['cliente_nombre'])),
                              style: fT(16, FontWeight.w800, const Color(0xFF9D174D))),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(s?.clienteNombre ?? _s(fila['cliente_nombre']),
                                style: fT(16, FontWeight.w800, TPc.tinta)),
                            if (s != null)
                              Text(
                                  'Separó el ${s.createdAt.toLocal().day} ${mesesR[s.createdAt.toLocal().month]}'
                                  ' · ${s.detalles.length} ${s.detalles.length == 1 ? 'producto' : 'productos'}',
                                  style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                          ]),
                        ),
                        if (s != null)
                          pagado
                              ? const PastillaR('Pagado completo', punto: TPc.verdeVivo)
                              : PastillaR('Le falta ${pesosT(falta)}',
                                  tinta: RC.ambarTinta, fondo: TPc.ambarSuave, punto: TPc.ambarVivo),
                      ]),
                      const SizedBox(height: 14),
                      Row(children: [
                        Expanded(
                            child: DatoR(icMedio, 'CÓMO PAGÓ',
                                _metodo == 'efectivo' || cuenta.isEmpty ? _medio(_metodo) : '${_medio(_metodo)} · $cuenta',
                                fondoIcono: fondoMedio)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: DatoR('sep_tiempo', 'CUÁNDO', '${_fecha.day} ${mesesR[_fecha.month]} · ${horaR(_fecha)}',
                                fondoIcono: TPc.azulFondo)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: DatoR('sep_personas', 'ATENDIÓ',
                                _s(fila['empleado_nombre']).isEmpty ? '—' : _s(fila['empleado_nombre']),
                                fondoIcono: TPc.ambarFondo)),
                      ]),
                      if (s == null) ...[
                        const SizedBox(height: 14),
                        Text('No se pudo cargar el separado. Revisa la conexión.',
                            style: fT(13, FontWeight.w600, TPc.rojo)),
                      ] else ...[
                        const SizedBox(height: 14),
                        seccionR('CÓMO VA EL SEPARADO',
                            derecha: '${(pct * 100).round()}% pagado', colorDerecha: TPc.verde),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                              value: pct, minHeight: 8, backgroundColor: TPc.fondo, color: TPc.verdeVivo),
                        ),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(child: _caja3('cierre_venta', 'VALE', pesosT(total), const Color(0xFFF7FEFA), TPc.borde, TPc.tinta)),
                          const SizedBox(width: 8),
                          Expanded(child: _caja3('sep_abono', 'HA PAGADO', pesosT(abonado), TPc.filaSuave, TPc.bordeFuerte, TPc.verde)),
                          const SizedBox(width: 8),
                          Expanded(child: _caja3('sep_monedas', 'LE FALTA', pesosT(falta), TPc.ambarFondo, TPc.ambarBorde, RC.ambarTinta)),
                        ]),
                        const SizedBox(height: 14),
                        seccionR('TODOS SUS ABONOS'),
                        const SizedBox(height: 6),
                        ..._abonos(s),
                      ],
                    ]),
                  ),
                  const SizedBox(width: 18),
                  SizedBox(width: 380, child: _derecha(context)),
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

  List<Widget> _abonos(Separado s) {
    final orden = [...s.abonos]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final este = int.tryParse(_s(fila['id']));
    return [
      for (var i = 0; i < orden.length; i++)
        Builder(builder: (_) {
          final a = orden[i];
          final esEste = a.id == este;
          final (ic, fondo) = iconoMedio(a.metodoPago, cuenta: a.cuentaNombre ?? '');
          final f = a.createdAt.toLocal();
          final como = i == 0
              ? 'al separar · ${_medio(a.metodoPago).toLowerCase()}'
              : (a.cuentaNombre?.isNotEmpty == true ? a.cuentaNombre! : _medio(a.metodoPago).toLowerCase());
          return Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: esEste ? TPc.filaSuave : Colors.white,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: esEste ? TPc.verdeClaro : TPc.fondo, width: esEste ? 1.5 : 1),
            ),
            child: Row(children: [
              IconoPropio(ic, tam: 28, fondo: fondo, sombra: false, radio: 8),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${f.day} ${mesesR[f.month]}', style: fT(13, FontWeight.w700, TPc.tinta)),
                  TextSpan(text: ' · $como', style: fT(13, FontWeight.w500, TPc.tintaSuave)),
                ]), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              if (esEste) ...[
                const PastillaR('este'),
                const SizedBox(width: 8),
              ],
              Text(pesosT(a.monto), style: fT(14, FontWeight.w800, TPc.tinta)),
            ]),
          );
        }),
    ];
  }

  Widget _derecha(BuildContext context) {
    final s = separado;
    final a = abonoDe(s, fila);
    final antes = (s != null && a != null) ? antesDelAbono(s, a) : null;
    final pagadoDespues = antes == null ? (s?.abonoAcumulado ?? 0) : antes.abonoAcumulado + _monto;
    final saldo = s == null ? 0.0 : (s.total - pagadoDespues).clamp(0.0, double.infinity);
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
    final linea = Text('- ' * 26, maxLines: 1, overflow: TextOverflow.clip, style: mono.copyWith(color: TPc.tintaTenue));
    final f = _fecha;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const IconoPropio('cierre_recibo', tam: 20, fondo: Colors.transparent, sombra: false),
        const SizedBox(width: 7),
        Expanded(child: Text('ASÍ SALE EL RECIBO', style: fEtiqueta(TPc.tintaSuave))),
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
              Text((s?.tiendaNombre ?? '').toUpperCase(), textAlign: TextAlign.center, style: mono.copyWith(fontWeight: FontWeight.w700)),
              Text('RECIBO DE ABONO', textAlign: TextAlign.center, style: mono),
              linea,
              l('Separado:', 'SEP-${separadoDe(fila)}', true),
              l('Fecha:', '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year} ${horaR(f)}'),
              l('Cliente:', (s?.clienteNombre ?? _s(fila['cliente_nombre'])).toUpperCase()),
              linea,
              l('ESTE ABONO (${_medio(_metodo).toLowerCase()})', pesosT(_monto), true),
              linea,
              if (s != null) ...[
                l('Total separado:', pesosT(s.total)),
                l('Abonado:', pesosT(pagadoDespues)),
                l('SALDO:', pesosT(saldo), true),
                const SizedBox(height: 4),
                Text(saldo < 1 ? '¡PAGADO! YA PUEDE RECOGER' : 'GRACIAS POR TU ABONO',
                    textAlign: TextAlign.center, style: mono.copyWith(fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          flex: 5,
          child: BotonR('Reimprimir',
              icono: 'cierre_imprimir',
              clave: const Key('rep_abono_reimprimir'),
              onTap: s == null || a == null ? null : onReimprimir),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: BotonR('PDF', icono: 'cierre_recibo', lleno: false, clave: const Key('rep_abono_pdf'),
              onTap: s == null ? null : onPdf),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 5,
          child: BotonR('WhatsApp',
              icono: 'cierre_mensaje',
              lleno: false,
              clave: const Key('rep_abono_whatsapp'),
              onTap: s == null ? null : () => _whatsapp(context)),
        ),
      ]),
    ]);
  }
}
