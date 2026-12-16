// Un bono en el computador, en tres columnas:
//   1. Cuánto le queda, cuándo vence y sus datos (de dónde salió, quién lo
//      vendió o registró, con qué se pagó).
//   2. Qué ha pasado con él: se vendió (o se registró), cada compra en que se
//      usó, si se canceló y cuándo vence.
//   3. El recibo, imprimirlo otra vez, copiar el código, mandarlo por
//      WhatsApp y cancelarlo (solo administradora, con motivo).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../models/bono.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/bono_service.dart';
import '../../../services/metodo_pago_texto.dart';
import '../../../widgets/tablero_pc.dart';
import '../../clientes/widgets/cliente_contacto.dart' show abrirWhatsAppNumero;
import '../imprimir_bono.dart';
import 'comun_bonos_pc.dart';

class DetalleBonoPc extends StatefulWidget {
  final String codigo;
  final BonoService servicio;
  final void Function({bool recargar}) onVolver;
  const DetalleBonoPc({super.key, required this.codigo, required this.servicio, required this.onVolver});

  @override
  State<DetalleBonoPc> createState() => _DetalleBonoPcState();
}

class _DetalleBonoPcState extends State<DetalleBonoPc> {
  Bono? _bono;
  String? _error;
  bool _imprimiendo = false;
  bool _cambio = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final r = await widget.servicio.detalleBono(widget.codigo);
    if (!mounted) return;
    setState(() {
      if (r['success'] == true) {
        _bono = r['data'] as Bono;
        _error = null;
      } else {
        _error = '${r['error'] ?? 'No se pudo abrir el bono'}';
      }
    });
  }

  bool get _usable => _bono != null && (_bono!.estadoReal == 'activo' || _bono!.estadoReal == 'por_vencer');

  Color _colorTarjeta(Bono b) {
    if (!_usable) return TPc.tintaSuave;
    if (b.esOtraTienda) return BC.azulOscuro;
    if (b.esSaldoFavor) return TPc.ambar;
    return TPc.verde;
  }

  @override
  Widget build(BuildContext context) {
    final b = _bono;
    if (b == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CabezaB(
            titulo: widget.codigo,
            mono: true,
            onVolver: () => widget.onVolver(recargar: _cambio),
          ),
          Expanded(
            child: Center(
              child: _error == null
                  ? const CircularProgressIndicator(color: TPc.verde)
                  : Text(_error!, style: fT(14, FontWeight.w600, TPc.rojo)),
            ),
          ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (_, c) {
        final angosto = c.maxWidth < 1250;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: angosto ? 340 : 400, child: _columnaBono(b)),
            const SizedBox(width: 16),
            Expanded(child: _historia(b)),
            const SizedBox(width: 16),
            SizedBox(width: angosto ? 300 : 340, child: _acciones(b)),
          ],
        );
      },
    );
  }

  // ── 1. El bono ────────────────────────────────────────────────

  Widget _columnaBono(Bono b) {
    final o = OrigenBono.de(b);
    final usado = b.usado;
    final n = diasParaVencer(b);
    final vence = switch (b.estadoReal) {
      'redimido' => 'usado todo',
      'cancelado' => 'cancelado',
      'vencido' => 'vencido',
      _ => n != null && n <= 30 ? 'vence ${enDias(n)}' : 'vence ${fechaCortaB(b.fechaVencimiento, anio: true)}',
    };
    final pronto = _usable && n != null && n <= 30;
    final usos = b.numUsos > 0 ? b.numUsos : b.usos.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CabezaB(
          titulo: b.codigo,
          mono: true,
          onVolver: () => widget.onVolver(recargar: _cambio),
          extra: ChipOrigen(o),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          decoration: BoxDecoration(color: _colorTarjeta(b), borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('LE QUEDA', style: fT(11.5, FontWeight.w800, Colors.white.withValues(alpha: .9), espacio: 1.4)),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    pesosT(b.saldo),
                    key: const Key('detalle_saldo'),
                    style: fT(42, FontWeight.w800, Colors.white, espacio: -1),
                  ),
                  const SizedBox(width: 10),
                  Text('de ${pesosT(b.valorOriginal)}', style: fT(14, FontWeight.w500, Colors.white.withValues(alpha: .85))),
                ],
              ),
              const SizedBox(height: 8),
              BarraSaldo(
                b.valorOriginal > 0 ? b.saldo / b.valorOriginal : 0,
                color: Colors.white.withValues(alpha: .85),
                fondo: Colors.black.withValues(alpha: .18),
                alto: 8,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      usado <= 0 ? 'No lo ha usado' : 'Gastó ${pesosT(usado)} en $usos ${usos == 1 ? 'compra' : 'compras'}',
                      style: fT(13, FontWeight.w600, Colors.white.withValues(alpha: .9)),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: pronto ? TPc.ambarSuave : Colors.white.withValues(alpha: .2),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(vence, style: fT(12, FontWeight.w800, pronto ? BC.ambarTinta : Colors.white)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: CajaB(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Column(
              children: [
                for (final (i, d) in _datos(b).indexed)
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        border: i == 0 ? null : const Border(top: BorderSide(color: TPc.fondo)),
                      ),
                      alignment: Alignment.center,
                      child: DatoB(d.$1, d.$2),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<(String, String)> _datos(Bono b) {
    final creado = '${fechaCortaB(b.createdAt, anio: true)}, ${horaB(b.createdAt)}';
    final empresa = context.read<AuthProvider>().empresaNombre;
    final tienda = b.tiendaOrigenNombre ?? '';
    return [
      ('Cliente', nombreCliente(b)),
      if (b.esOtraTienda) ...[
        ('De dónde salió', 'De ${b.tiendaExterna.isEmpty ? 'otra tienda' : b.tiendaExterna}'),
        ('Papel N.º', b.papelNumero.isEmpty ? 'Sin número' : b.papelNumero),
        ('Se pagó con', 'Ya lo pagó allá (aquí no entró plata)'),
        ('Lo registró', b.creadoPorNombre ?? '—'),
        if ((b.autorizadoPorNombre ?? '').isNotEmpty && b.autorizadoPorNombre != b.creadoPorNombre)
          ('Lo autorizó', b.autorizadoPorNombre!),
      ] else if (b.esSaldoFavor) ...[
        (
          'De dónde salió',
          '${b.origen == 'separado' ? 'Separado cancelado' : 'Devolución o cambio'}${tienda.isEmpty ? '' : ' en $tienda'}',
        ),
        ('Se pagó con', 'Saldo a favor (no entró plata nueva)'),
        if ((b.creadoPorNombre ?? '').isNotEmpty) ('Lo hizo', b.creadoPorNombre!),
      ] else ...[
        ('De dónde salió', tienda.isEmpty ? 'Vendido aquí' : 'Vendido en $tienda'),
        ('Se pagó con', '${textoMetodoPago(b.metodoPago)}${(b.factura ?? '').isEmpty ? '' : ' · ${b.factura}'}'),
        ('Lo vendió', b.creadoPorNombre ?? '—'),
      ],
      (b.esOtraTienda ? 'Registrado' : 'Creado', creado),
      ('Vence', fechaCortaB(b.fechaVencimiento, anio: true)),
      if (b.estadoReal == 'cancelado')
        ('Cancelado', '${b.canceladoPorNombre ?? ''}${(b.motivoCancelacion ?? '').isEmpty ? '' : ' · ${b.motivoCancelacion}'}')
      else
        ('Se puede usar en', empresa.isEmpty ? 'Todas las tiendas' : 'Todas las tiendas $empresa'),
    ];
  }

  // ── 2. Qué ha pasado ──────────────────────────────────────────

  Widget _historia(Bono b) {
    final eventos = <_Evento>[];
    final metodo = textoMetodoPago(b.metodoPago).toLowerCase();
    final cuando = '${fechaCortaB(b.createdAt, anio: true)} · ${horaB(b.createdAt)}';
    if (b.esOtraTienda) {
      eventos.add(
        _Evento(
          '+',
          BC.azulSuave,
          BC.azulOscuro,
          'Se registró de otra tienda',
          '+${pesosT(b.valorOriginal)}',
          'Lo compró en ${b.tiendaExterna.isEmpty ? 'otra tienda' : b.tiendaExterna}${b.papelNumero.isEmpty ? '' : ' (papel ${b.papelNumero})'}. '
              'No entró plata a la caja.${(b.autorizadoPorNombre ?? '').isEmpty ? '' : ' Autorizó ${b.autorizadoPorNombre}.'}',
          '$cuando${(b.creadoPorNombre ?? '').isEmpty ? '' : ' · ${b.creadoPorNombre}'}',
        ),
      );
    } else if (b.esSaldoFavor) {
      eventos.add(
        _Evento(
          '+',
          TPc.ambarSuave,
          BC.ambarTinta,
          'Quedó a favor del cliente',
          '+${pesosT(b.valorOriginal)}',
          b.origen == 'separado'
              ? 'Lo que había abonado a un separado cancelado. No entró plata nueva.'
              : 'De una devolución o un cambio por algo más barato. No entró plata nueva.',
          '$cuando${(b.factura ?? '').isEmpty ? '' : ' · ${b.factura}'}',
        ),
      );
    } else {
      eventos.add(
        _Evento(
          '+',
          TPc.borde,
          TPc.verde,
          'Se vendió',
          '+${pesosT(b.valorOriginal)}',
          'Pagó con $metodo. Entró a la caja${(b.creadoPorNombre ?? '').isEmpty ? '' : ' de ${b.creadoPorNombre}'} como compra de bono, no como venta.',
          '$cuando${(b.factura ?? '').isEmpty ? '' : ' · ${b.factura}'}',
        ),
      );
    }
    for (final u in b.usos) {
      eventos.add(
        _Evento(
          '−',
          BC.filaSel,
          TPc.tinta,
          'Lo usó en una compra',
          '−${pesosT(u.montoUsado)}',
          'Le quedaron ${pesosT(u.saldoDespues)}.',
          '${fechaCortaB(u.createdAt, anio: true)} · ${horaB(u.createdAt)}'
              '${(u.factura ?? '').isEmpty ? '' : ' · ${u.factura}'}${(u.tiendaNombre ?? '').isEmpty ? '' : ' · ${u.tiendaNombre}'}',
        ),
      );
    }
    if (b.estadoReal == 'cancelado') {
      eventos.add(
        _Evento(
          '×',
          TPc.rojoFondo,
          TPc.rojo,
          'Se canceló',
          '',
          (b.motivoCancelacion ?? '').isEmpty ? 'Sin motivo.' : 'Motivo: ${b.motivoCancelacion}',
          '${fechaCortaB(b.canceladoAt ?? '', anio: true)}${(b.canceladoPorNombre ?? '').isEmpty ? '' : ' · ${b.canceladoPorNombre}'}',
        ),
      );
    } else if (b.estadoReal == 'redimido') {
      eventos.add(_Evento('✓', TPc.borde, TPc.verde, 'Se usó todo', r'$0', 'Ya no tiene saldo.', ''));
    } else {
      final n = diasParaVencer(b) ?? 999;
      final fecha = fechaCortaB(b.fechaVencimiento, anio: true);
      if (n < 0) {
        eventos.add(_Evento('!', TPc.rojoFondo, TPc.rojo, 'Venció', pesosT(b.saldo), 'Venció el $fecha con saldo sin usar.', ''));
      } else {
        eventos.add(
          _Evento(
            '!',
            n <= 30 ? TPc.ambarSuave : BC.filaSel,
            n <= 30 ? BC.ambarTinta : TPc.tintaSuave,
            n <= 30 ? 'Vence pronto' : 'Vence',
            pesosT(b.saldo),
            'Si no lo usa antes del $fecha, el saldo se pierde.',
            enDias(n),
          ),
        );
      }
    }

    Widget evento(_Evento e, bool ultimo) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 36,
          child: Column(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: e.fondo, shape: BoxShape.circle),
                child: Text(e.signo, style: fT(16, FontWeight.w800, e.tinta)),
              ),
              if (!ultimo) Expanded(child: Container(width: 2, color: TPc.borde)),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12, top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(child: Text(e.titulo, style: fT(15, FontWeight.w800, TPc.tinta))),
                    Text(e.monto, style: fT(16, FontWeight.w800, e.tinta)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(e.detalle, style: fT(13, FontWeight.w500, TPc.tintaSuave, alto: 1.35)),
                if (e.cuando.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(e.cuando, style: fT(12, FontWeight.w500, TPc.tintaTenue)),
                ],
              ],
            ),
          ),
        ),
      ],
    );

    return CajaB(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Qué ha pasado con este bono', style: fT(16, FontWeight.w800, TPc.tinta)),
          const SizedBox(height: 12),
          Expanded(
            // Pocos pasos: se reparten el alto. Muchos: se bajan con la rueda.
            child: eventos.length <= 4
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [for (final (i, e) in eventos.indexed) Expanded(child: evento(e, i == eventos.length - 1))],
                  )
                : ListView(
                    children: [for (final (i, e) in eventos.indexed) IntrinsicHeight(child: evento(e, i == eventos.length - 1))],
                  ),
          ),
          Padding(padding: const EdgeInsets.only(top: 8, bottom: 8), child: _cuentas(b)),
        ],
      ),
    );
  }

  /// Las cuentas del bono y cómo cuenta en el cierre.
  Widget _cuentas(Bono b) {
    final usos = b.numUsos > 0 ? b.numUsos : b.usos.length;
    final cierre = b.esOtraTienda
        ? 'No entró plata: ni al registrarlo ni al usarlo. En el cierre solo cuenta lo que el cliente pague de más.'
        : b.esSaldoFavor
        ? 'No entró plata nueva: era plata del cliente. Al usarlo solo cuenta lo que pague de más.'
        : 'La plata entró el día que se vendió (compra de bonos). Al usarlo no vuelve a sumar: solo lo que pague de más.';
    Widget celda(String t, String v, Color c, String clave) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(color: BC.filaSel, borderRadius: BorderRadius.circular(10)),
        child: Column(
          children: [
            Text(t, style: fT(11.5, FontWeight.w600, TPc.tintaSuave)),
            Text(v, key: Key(clave), style: fT(17, FontWeight.w800, c)),
          ],
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TPc.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              celda('Valor', pesosT(b.valorOriginal), TPc.tinta, 'cuentas_valor'),
              const SizedBox(width: 8),
              celda(usos == 1 ? 'Usado en 1 compra' : 'Usado en $usos compras', pesosT(b.usado), TPc.tinta, 'cuentas_usado'),
              const SizedBox(width: 8),
              celda('Le queda', pesosT(b.saldo), TPc.verde, 'cuentas_queda'),
            ],
          ),
          const SizedBox(height: 8),
          Text(cierre, style: fT(12.5, FontWeight.w500, TPc.tintaSuave, alto: 1.4)),
        ],
      ),
    );
  }

  // ── 3. Recibo y acciones ──────────────────────────────────────

  Widget _acciones(Bono b) {
    final auth = context.read<AuthProvider>();
    final puedeCancelar = (auth.esAdmin || auth.esSuperadmin) && b.estadoReal != 'cancelado' && b.saldo > 0;
    final mono = fT(11.5, FontWeight.w500, TPc.tinta, alto: 1.55).copyWith(fontFamily: 'monospace');
    final monoB = mono.copyWith(fontWeight: FontWeight.w700);
    Widget lin(String a, String v, {bool negrita = false}) => Row(
      children: [
        Text(a, style: mono),
        const Spacer(),
        Text(v, style: negrita ? monoB : mono),
      ],
    );
    final raya = Text(
      '-' * 32,
      maxLines: 1,
      overflow: TextOverflow.clip,
      style: mono.copyWith(color: TPc.tintaTenue),
    );
    final venceD = fechaBono(b.fechaVencimiento);
    final venceTxt = venceD == null
        ? ''
        : '${venceD.day.toString().padLeft(2, '0')}/${venceD.month.toString().padLeft(2, '0')}/${venceD.year}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: CajaB(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Recibo', style: fT(14, FontWeight.w800, TPc.tinta))),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: TPc.borde),
                      ),
                      child: Text('80 mm', style: fT(11, FontWeight.w700, TPc.tintaSuave)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Container(
                    clipBehavior: Clip.hardEdge,
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFFFD),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: TPc.fondo),
                    ),
                    child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(auth.tiendaNombre.toUpperCase(), textAlign: TextAlign.center, style: monoB),
                          Text('BONO DE REGALO', textAlign: TextAlign.center, style: mono),
                          raya,
                          lin('Código', b.codigo, negrita: true),
                          lin('Valor', pesosT(b.valorOriginal)),
                          lin('Le queda', pesosT(b.saldo), negrita: true),
                          lin('Vence', venceTxt),
                          raya,
                          Text('Preséntalo al pagar', textAlign: TextAlign.center, style: mono),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        BotonB(
          'Imprimir otra vez',
          clave: const Key('detalle_imprimir'),
          alto: 50,
          letra: 15,
          cargando: _imprimiendo,
          onTap: _usable
              ? () async {
                  setState(() => _imprimiendo = true);
                  await imprimirReciboBono(context, bono: b, valor: b.saldo);
                  if (mounted) setState(() => _imprimiendo = false);
                }
              : null,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: BotonBordeB(
                'Copiar código',
                clave: const Key('detalle_copiar'),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: b.codigo));
                  avisoB(context, 'Código ${b.codigo} copiado');
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: BotonBordeB(
                'Enviar por WhatsApp',
                clave: const Key('detalle_whatsapp'),
                onTap: b.clienteTelefono.isEmpty || !_usable
                    ? null
                    : () => abrirWhatsAppNumero(
                        context,
                        b.clienteTelefono,
                        nombreCliente(b),
                        mensaje:
                            'Hola ${nombreCliente(b).split(' ').first}, tu bono de regalo ${b.codigo} '
                            'tiene ${pesosT(b.saldo)} y vence el $venceTxt. Preséntalo al pagar en ${auth.tiendaNombre}.',
                      ),
              ),
            ),
          ],
        ),
        if (puedeCancelar) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: TPc.rojoFondo,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: TPc.rojoBorde),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Cancelar bono', style: fT(13, FontWeight.w800, BC.rojoTinta)),
                      Text('Pierde los ${pesosT(b.saldo)}. Pide el motivo.', style: fT(12, FontWeight.w500, BC.rojoTinta)),
                    ],
                  ),
                ),
                SizedBox(
                  width: 96,
                  child: BotonBordeB(
                    'Cancelar',
                    clave: const Key('detalle_cancelar'),
                    alto: 36,
                    color: TPc.rojo,
                    borde: TPc.rojoBorde,
                    onTap: () => _cancelar(b),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _cancelar(Bono b) async {
    final motivoCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text('¿Cancelar ${b.codigo}?', style: fT(17, FontWeight.w800, TPc.tinta)),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Le quedan ${pesosT(b.saldo)}. Al cancelarlo ya no se puede usar y queda quién y por qué.',
                  style: fT(13.5, FontWeight.w500, TPc.tintaSuave, alto: 1.4),
                ),
                const SizedBox(height: 12),
                CampoB(
                  key: const Key('cancelar_motivo'),
                  ctrl: motivoCtrl,
                  hint: 'Motivo (ej. se registró dos veces)',
                  foco: TPc.rojo,
                  onChanged: (_) => setD(() {}),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
            FilledButton(
              key: const Key('cancelar_si'),
              style: FilledButton.styleFrom(backgroundColor: TPc.rojo),
              onPressed: motivoCtrl.text.trim().length < 3 ? null : () => Navigator.pop(ctx, true),
              child: const Text('Sí, cancelar'),
            ),
          ],
        ),
      ),
    );
    final motivo = motivoCtrl.text.trim();
    motivoCtrl.dispose();
    if (ok != true || !mounted) return;
    final r = await widget.servicio.cancelarBono(b.codigo, motivo: motivo);
    if (!mounted) return;
    if (r['success'] == true) {
      avisoB(context, 'Bono ${b.codigo} cancelado');
      _cambio = true;
      _cargar();
    } else {
      avisoB(context, '${r['error'] ?? 'No se pudo cancelar'}', error: true);
    }
  }
}

class _Evento {
  final String signo;
  final Color fondo, tinta;
  final String titulo, monto, detalle, cuando;
  const _Evento(this.signo, this.fondo, this.tinta, this.titulo, this.monto, this.detalle, this.cuando);
}
