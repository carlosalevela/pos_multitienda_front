// Vender un bono en el computador, en tres columnas:
//   1. ¿De cuánto es? (botones rápidos u otro valor) y ¿para quién?
//   2. ¿Cómo paga? Efectivo (recibes y vueltas) o transferencia/tarjeta (a
//      qué cuenta o datáfono entra).
//   3. Cómo queda el bono, el resumen y «Cobrar y crear bono».

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bono.dart';
import '../../../models/cliente.dart';
import '../../../models/cuenta_bancaria.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/caja_provider.dart';
import '../../../providers/config_provider.dart';
import '../../../services/bono_service.dart';
import '../../../widgets/tablero_pc.dart';
import '../imprimir_bono.dart';
import 'comun_bonos_pc.dart';

class VenderBonoPc extends StatefulWidget {
  final BonoService servicio;
  final VoidCallback onVolver;
  final ValueChanged<Bono> onCreado;
  final Future<List<Cliente>> Function(String q)? buscarClientes;
  const VenderBonoPc({super.key, required this.servicio, required this.onVolver, required this.onCreado, this.buscarClientes});

  @override
  State<VenderBonoPc> createState() => _VenderBonoPcState();
}

class _VenderBonoPcState extends State<VenderBonoPc> {
  static const _rapidos = [20000, 30000, 50000, 80000, 100000, 150000];

  final _otroCtrl = TextEditingController();
  final _recibeCtrl = TextEditingController();
  double _valor = 50000;
  Cliente? _cliente;
  String _metodo = 'efectivo';
  int? _cuentaId;
  bool _imprimir = true;
  bool _cobrando = false;
  String? _error;

  @override
  void dispose() {
    _otroCtrl.dispose();
    _recibeCtrl.dispose();
    super.dispose();
  }

  double get _recibe => leerPesosB(_recibeCtrl.text);
  double get _vueltas => _metodo == 'efectivo' && _recibe > _valor ? _recibe - _valor : 0;

  List<CuentaBancaria> _cuentas(BuildContext context) {
    final todas = context.watch<ConfigProvider>().cuentas.where((c) => c.activo);
    return _metodo == 'tarjeta'
        ? todas.where((c) => c.tipo == 'tarjeta').toList()
        : todas.where((c) => c.tipo != 'tarjeta').toList();
  }

  String get _metodoTexto => switch (_metodo) {
    'tarjeta' => 'Tarjeta',
    'transferencia' => 'Transferencia',
    _ => 'Efectivo',
  };

  String get _venceTexto {
    final v = DateTime.now().add(const Duration(days: 365));
    return fechaCortaB(v.toIso8601String(), anio: true);
  }

  Future<void> _cobrar(List<CuentaBancaria> cuentas) async {
    if (_valor <= 0) {
      setState(() => _error = 'Elige de cuánto es el bono.');
      return;
    }
    if (_metodo == 'efectivo' && _recibeCtrl.text.isNotEmpty && _recibe < _valor) {
      setState(() => _error = 'Recibes ${pesosT(_recibe)}: es menos que el bono (${pesosT(_valor)}).');
      return;
    }
    if (_metodo != 'efectivo' && cuentas.isNotEmpty && _cuentaId == null) {
      setState(
        () => _error = _metodo == 'tarjeta' ? 'Elige en qué datáfono pasó la tarjeta.' : 'Elige a qué cuenta entró la plata.',
      );
      return;
    }
    final auth = context.read<AuthProvider>();
    final sesion = context.read<CajaProvider>().sesionActiva?.id;
    final recibido = _metodo == 'efectivo' && _recibeCtrl.text.isNotEmpty ? _recibe : null;
    setState(() {
      _cobrando = true;
      _error = null;
    });
    final r = await widget.servicio.venderBono(
      empresaId: int.tryParse(auth.empresaId) ?? 0,
      tiendaId: auth.tiendaId,
      valor: _valor,
      metodoPago: _metodo,
      montoRecibido: recibido,
      sesionCajaId: sesion,
      clienteId: _cliente?.id,
      cuentaDestinoId: _metodo == 'efectivo' ? null : _cuentaId,
    );
    if (!mounted) return;
    if (r['success'] != true) {
      setState(() {
        _cobrando = false;
        _error = '${r['error'] ?? 'No se pudo crear el bono'}';
      });
      return;
    }
    final bono = r['data'] as Bono;
    final vuelta = (r['vuelta'] as double?) ?? 0;
    if (_imprimir) {
      for (var i = 0; i < 2; i++) {
        if (!mounted) break;
        await imprimirReciboBono(
          context,
          bono: bono,
          metodoPago: _metodo,
          numeroFactura: '${r['numeroFactura'] ?? ''}',
          montoRecibido: recibido ?? _valor,
          vuelta: vuelta,
        );
      }
    }
    if (!mounted) return;
    avisoB(
      context,
      vuelta > 0 ? 'Bono ${bono.codigo} creado. Dale ${pesosT(vuelta)} de vueltas.' : 'Bono ${bono.codigo} creado.',
    );
    widget.onCreado(bono);
  }

  @override
  Widget build(BuildContext context) {
    final cuentas = _metodo == 'efectivo' ? <CuentaBancaria>[] : _cuentas(context);
    return LayoutBuilder(
      builder: (_, c) {
        final ancho3 = c.maxWidth < 1250 ? 340.0 : 400.0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _columnaValor()),
            const SizedBox(width: 16),
            Expanded(child: _columnaPago(cuentas)),
            const SizedBox(width: 16),
            SizedBox(width: ancho3, child: _columnaQueda(cuentas)),
          ],
        );
      },
    );
  }

  // ── 1. Valor y cliente ────────────────────────────────────────

  Widget _columnaValor() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CabezaB(titulo: 'Vender un bono', onVolver: widget.onVolver),
      const SizedBox(height: 12),
      CajaB(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PasoB('1', '¿De cuánto es?'),
            const SizedBox(height: 10),
            for (var fila = 0; fila < 2; fila++) ...[
              Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _botonValor(_rapidos[fila * 3 + i])),
                  ],
                ],
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Text('Otro valor', style: fT(13, FontWeight.w600, TPc.tintaSuave)),
                const SizedBox(width: 10),
                Expanded(
                  child: CampoB(
                    key: const Key('vender_otro_valor'),
                    ctrl: _otroCtrl,
                    hint: r'$ 0',
                    numeros: true,
                    letra: 16,
                    peso: FontWeight.w700,
                    onChanged: (t) => setState(() {
                      final v = leerPesosB(t);
                      if (v > 0) _valor = v;
                      _error = null;
                    }),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Expanded(
        child: CajaB(
          child: LayoutBuilder(
            builder: (_, c) {
              final caben = ((c.maxHeight - 26 - 48) / 52).floor().clamp(2, 8);
              return SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const PasoB('2', '¿Para quién?', nota: 'sin cliente, es al portador'),
                    const SizedBox(height: 8),
                    BuscaClienteB(
                      elegido: _cliente,
                      maximo: caben - 1,
                      buscar: widget.buscarClientes,
                      onElegir: (c) => setState(() => _cliente = c),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ],
  );

  Widget _botonValor(int v) {
    final sel = _valor == v && _otroCtrl.text.isEmpty;
    return SizedBox(
      height: 52,
      child: Material(
        color: sel ? TPc.verde : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: sel ? TPc.verde : TPc.borde, width: 2),
        ),
        child: InkWell(
          key: Key('valor_$v'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() {
            _valor = v.toDouble();
            _otroCtrl.clear();
            _error = null;
          }),
          child: Center(child: Text(pesosT(v), style: fT(17, FontWeight.w800, sel ? Colors.white : TPc.tinta))),
        ),
      ),
    );
  }

  // ── 2. Cómo paga ──────────────────────────────────────────────

  Widget _columnaPago(List<CuentaBancaria> cuentas) {
    const metodos = [
      ('efectivo', 'Efectivo', 'Entra al cajón'),
      ('transferencia', 'Transferencia', 'Nequi, Daviplata o banco'),
      ('tarjeta', 'Tarjeta', 'En el datáfono'),
    ];
    return CajaB(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PasoB('3', '¿Cómo paga?'),
          const SizedBox(height: 10),
          for (final m in metodos) ...[
            OpcionB(
              clave: Key('metodo_${m.$1}'),
              titulo: m.$2,
              nota: m.$3,
              alto: 58,
              sel: _metodo == m.$1,
              onTap: () => setState(() {
                _metodo = m.$1;
                _error = null;
                final c = context.read<ConfigProvider>().cuentas.where(
                  (c) => c.activo && (m.$1 == 'tarjeta' ? c.tipo == 'tarjeta' : c.tipo != 'tarjeta'),
                );
                _cuentaId = c.length == 1 ? c.first.id : null;
              }),
            ),
            const SizedBox(height: 10),
          ],
          const LineaPunteada(color: TPc.borde),
          const SizedBox(height: 10),
          Expanded(child: _metodo == 'efectivo' ? _efectivo() : _conCuenta(cuentas)),
        ],
      ),
    );
  }

  Widget _efectivo() {
    final opciones = <double>{
      _valor,
      for (final m in [50000.0, 100000.0])
        if (_valor > 0) ((_valor / m).ceil() * m),
      if (_valor > 0) ((_valor / 100000).ceil() * 100000 + 100000),
    }.where((v) => v >= _valor).take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EtiquetaB('RECIBES'),
        const SizedBox(height: 5),
        CampoB(
          key: const Key('vender_recibe'),
          ctrl: _recibeCtrl,
          hint: pesosT(_valor).substring(1),
          alto: 50,
          letra: 22,
          peso: FontWeight.w800,
          numeros: true,
          resaltado: true,
          prefijo: Padding(
            padding: const EdgeInsets.only(left: 14, right: 4),
            child: Text(r'$', style: fT(22, FontWeight.w800, TPc.tintaTenue)),
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < opciones.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _billete(opciones[i], i == 0)),
            ],
          ],
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: TPc.ambarFondo,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: TPc.ambarBorde),
          ),
          child: Row(
            children: [
              Expanded(child: Text('Dale de vueltas', style: fT(14, FontWeight.w800, BC.ambarTinta))),
              Text(pesosT(_vueltas), key: const Key('vender_vueltas'), style: fT(28, FontWeight.w800, BC.ambarTinta)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _billete(double v, bool exacto) {
    final sel = _recibeCtrl.text.isNotEmpty && _recibe == v;
    return SizedBox(
      height: 40,
      child: Material(
        color: sel ? BC.filaSel : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: sel ? TPc.verdeVivo : TPc.borde, width: 1.5),
        ),
        child: InkWell(
          key: Key('billete_${v.round()}'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() {
            _recibeCtrl.text = pesosT(v).substring(1);
            _error = null;
          }),
          child: Center(child: Text(exacto ? 'Exacto' : pesosT(v), style: fT(14, FontWeight.w700, TPc.tinta))),
        ),
      ),
    );
  }

  Widget _conCuenta(List<CuentaBancaria> cuentas) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      EtiquetaB(_metodo == 'tarjeta' ? '¿EN QUÉ DATÁFONO?' : '¿A QUÉ CUENTA ENTRA?'),
      const SizedBox(height: 8),
      if (cuentas.isEmpty)
        Text(
          _metodo == 'tarjeta'
              ? 'No hay datáfonos creados. Se puede cobrar igual; créalos en Configuración › Cuentas.'
              : 'No hay cuentas creadas. Se puede cobrar igual; créalas en Configuración › Cuentas.',
          style: fT(12.5, FontWeight.w500, TPc.tintaSuave, alto: 1.4),
        )
      else
        Expanded(
          child: LayoutBuilder(
            builder: (_, c) {
              final caben = ((c.maxHeight + 8) / 62).floor().clamp(1, cuentas.length);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final cta in cuentas.take(caben)) ...[
                    OpcionB(
                      clave: Key('cuenta_${cta.id}'),
                      titulo: cta.nombre,
                      nota: cta.numero.isNotEmpty ? '${cta.tipoDisplay} · ${cta.numero}' : cta.tipoDisplay,
                      sel: _cuentaId == cta.id,
                      onTap: () => setState(() {
                        _cuentaId = cta.id;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ),
      if (cuentas.isEmpty) const Spacer(),
      Text(
        _metodo == 'tarjeta'
            ? 'Espera el comprobante aprobado antes de entregar el bono.'
            : 'Mira que la plata haya llegado antes de entregar el bono.',
        style: fT(12.5, FontWeight.w500, TPc.tintaSuave),
      ),
    ],
  );

  // ── 3. Así queda ──────────────────────────────────────────────

  Widget _columnaQueda(List<CuentaBancaria> cuentas) {
    final auth = context.read<AuthProvider>();
    final cuenta = cuentas.where((c) => c.id == _cuentaId).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(color: TPc.verde, borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'BONO DE REGALO',
                      style: fT(11.5, FontWeight.w800, Colors.white.withValues(alpha: .9), espacio: 1.4),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      auth.empresaNombre.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fT(11.5, FontWeight.w800, Colors.white.withValues(alpha: .9), espacio: 1.4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                pesosT(_valor),
                key: const Key('vender_preview_valor'),
                style: fT(42, FontWeight.w800, Colors.white, espacio: -1),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PARA', style: fT(11, FontWeight.w600, Colors.white.withValues(alpha: .8))),
                        Text(
                          _cliente?.nombreCompleto ?? 'Al portador',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: fT(15, FontWeight.w700, Colors.white),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('VENCE', style: fT(11, FontWeight.w600, Colors.white.withValues(alpha: .8))),
                      Text(_venceTexto, style: fT(15, FontWeight.w700, Colors.white)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 7),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: TPc.verdeClaro, width: 1.5),
                ),
                child: Text(
                  'BON-······ al cobrar',
                  style: fT(13, FontWeight.w600, Colors.white, espacio: 2).copyWith(fontFamily: 'monospace'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: CajaB(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DatoB('Bono', pesosT(_valor)),
                const SizedBox(height: 8),
                DatoB('Paga con', cuenta == null ? _metodoTexto : '$_metodoTexto · ${cuenta.nombre}'),
                const SizedBox(height: 8),
                const DatoB('En el cierre va en', 'Compra de bonos'),
                const SizedBox(height: 10),
                const LineaPunteada(color: TPc.borde),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(child: Text('Imprimir 2 copias (cliente y tienda)', style: fT(13.5, FontWeight.w600, TPc.tinta))),
                    Switch(
                      key: const Key('vender_imprimir'),
                      value: _imprimir,
                      activeThumbColor: Colors.white,
                      activeTrackColor: TPc.verdeVivo,
                      onChanged: (v) => setState(() => _imprimir = v),
                    ),
                  ],
                ),
                const Spacer(),
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: TPc.rojoFondo,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: TPc.rojoBorde),
                    ),
                    child: Text(_error!, key: const Key('vender_error'), style: fT(12.5, FontWeight.w600, TPc.rojo)),
                  ),
                  const SizedBox(height: 10),
                ],
                BotonB(
                  'Cobrar ${pesosT(_valor)} y crear bono',
                  clave: const Key('vender_cobrar'),
                  alto: 58,
                  letra: 17,
                  cargando: _cobrando,
                  onTap: _valor > 0 ? () => _cobrar(cuentas) : null,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
