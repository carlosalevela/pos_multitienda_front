// Bono de otra tienda (una sin el sistema) en el computador. El cliente ya lo
// pagó allá: aquí no se cobra, solo se pasa al sistema para que lo gaste.
//   1. ¿De qué tienda viene? (las ya usadas, o escribir otra)
//   2. Lo que dice el papel: valor que le queda, número y vencimiento.
//   3. ¿De quién es?
//   Derecha: cómo queda, que en el cierre no suma nada, y quién autoriza.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bono.dart';
import '../../../models/cliente.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/bono_service.dart';
import '../../../services/devoluciones_service.dart';
import '../../../widgets/tablero_pc.dart';
import '../../clientes/pc/cliente_nuevo_pc.dart';
import 'comun_bonos_pc.dart';

class OtraTiendaPc extends StatefulWidget {
  final BonoService servicio;
  final VoidCallback onVolver;

  /// [usarYa]: «Registrar y usarlo ya en una compra».
  final void Function(Bono bono, Cliente? cliente, bool usarYa) onCreado;

  /// El resumen del mes (para «Registrados este mes»).
  final Map<String, dynamic>? resumen;
  final Future<List<Cliente>> Function(String q)? buscarClientes;

  /// Para las pruebas: las reglas de quién autoriza sin el servidor.
  final Future<ReglasDevolucion> Function(int tiendaId)? reglas;
  const OtraTiendaPc({
    super.key,
    required this.servicio,
    required this.onVolver,
    required this.onCreado,
    this.resumen,
    this.buscarClientes,
    this.reglas,
  });

  @override
  State<OtraTiendaPc> createState() => _OtraTiendaPcState();
}

class _OtraTiendaPcState extends State<OtraTiendaPc> {
  final _valorCtrl = TextEditingController();
  final _papelCtrl = TextEditingController();
  final _tiendaCtrl = TextEditingController();
  final _claveCtrl = TextEditingController();
  List<({String tienda, int cantidad, String? ultima})> _tiendas = [];
  String? _tienda;
  bool _escribirTienda = false;
  DateTime? _vence;
  Cliente? _cliente;
  ReglasDevolucion? _reglas;
  int? _autorizaId;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargar());
  }

  Future<void> _cargar() async {
    final tiendaId = context.read<AuthProvider>().tiendaId;
    final t = await widget.servicio.otrasTiendas();
    final r = await (widget.reglas ?? DevolucionesService().reglas)(tiendaId);
    if (!mounted) return;
    setState(() {
      _tiendas = t;
      _tienda = t.isNotEmpty ? t.first.tienda : null;
      _escribirTienda = t.isEmpty;
      _reglas = r;
      if (r.autorizadores.length == 1) _autorizaId = r.autorizadores.first.id;
    });
  }

  @override
  void dispose() {
    _valorCtrl.dispose();
    _papelCtrl.dispose();
    _tiendaCtrl.dispose();
    _claveCtrl.dispose();
    super.dispose();
  }

  double get _valor => leerPesosB(_valorCtrl.text);
  String get _tiendaElegida => _escribirTienda ? _tiendaCtrl.text.trim() : (_tienda ?? '');
  bool get _yoAutorizo => _reglas?.yoAutorizo ?? false;

  String _hace(String? iso) {
    final d = fechaBono(iso ?? '');
    if (d == null) return '';
    final h = DateTime.now();
    final n = DateTime(h.year, h.month, h.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (n <= 0) return 'hoy';
    if (n == 1) return 'ayer';
    if (n < 14) return 'hace $n días';
    if (n < 60) return 'hace ${(n / 7).round()} semanas';
    return 'hace ${(n / 30).round()} meses';
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _vence ?? DateTime(hoy.year + 1, hoy.month, hoy.day),
      firstDate: hoy,
      lastDate: DateTime(hoy.year + 5),
      helpText: 'Fecha en que vence el bono',
    );
    if (d != null && mounted) setState(() => _vence = d);
  }

  Future<void> _clienteNuevo() async {
    final r = await ClienteNuevoPc.mostrar(context, tiendaId: context.read<AuthProvider>().tiendaId);
    if (r != null && mounted) setState(() => _cliente = r.cliente);
  }

  Future<void> _registrar({required bool usarYa}) async {
    String? falta;
    if (_tiendaElegida.length < 2) {
      falta = 'Escribe de qué tienda viene el bono.';
    } else if (_valor <= 0) {
      falta = 'Escribe cuánto le queda al bono.';
    } else if (!_yoAutorizo && _autorizaId == null) {
      falta = 'Elige quién autoriza.';
    } else if (!_yoAutorizo && _claveCtrl.text.isEmpty) {
      falta = 'Falta la clave de quien autoriza.';
    }
    if (falta != null) {
      setState(() => _error = falta);
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final v = _vence;
    final r = await widget.servicio.registrarOtraTienda(
      tiendaId: context.read<AuthProvider>().tiendaId,
      valor: _valor,
      tiendaExterna: _tiendaElegida,
      papelNumero: _papelCtrl.text,
      fechaVencimiento: v == null ? null : '${v.year}-${v.month.toString().padLeft(2, '0')}-${v.day.toString().padLeft(2, '0')}',
      clienteId: _cliente?.id,
      autorizaId: _yoAutorizo ? null : _autorizaId,
      autorizaPassword: _yoAutorizo ? '' : _claveCtrl.text,
    );
    if (!mounted) return;
    if (r['success'] != true) {
      setState(() {
        _guardando = false;
        _error = '${r['error'] ?? 'No se pudo registrar el bono'}';
        _claveCtrl.clear();
      });
      return;
    }
    final b = r['data'] as Bono;
    avisoB(context, 'Bono ${b.codigo} de ${pesosT(b.valorOriginal)} registrado. No suma a la caja.');
    widget.onCreado(b, _cliente, usarYa);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final ancho3 = c.maxWidth < 1250 ? 340.0 : 400.0;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _columnaTienda()),
          const SizedBox(width: 16),
          Expanded(child: _columnaPapel()),
          const SizedBox(width: 16),
          SizedBox(width: ancho3, child: _columnaQueda()),
        ],
      );
    },
  );

  // ── 1. Tienda ─────────────────────────────────────────────────

  Widget _columnaTienda() {
    final mes = ((widget.resumen?['otra_tienda'] as List?) ?? []).cast<Map>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CabezaB(titulo: 'Bono de otra tienda', onVolver: widget.onVolver),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: BC.azulSuave,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: BC.azulBorde),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, size: 18, color: BC.azulTinta),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: fT(13, FontWeight.w500, BC.azulTinta, alto: 1.45),
                    children: [
                      const TextSpan(text: 'El cliente trae un bono que compró en una tienda '),
                      TextSpan(text: 'sin el sistema', style: fT(13, FontWeight.w800, BC.azulTinta)),
                      const TextSpan(text: '. Aquí no se cobra nada: solo se pasa al sistema para que lo pueda gastar.'),
                    ],
                  ),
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
                const PasoB('1', '¿De qué tienda viene?', color: BC.azulOscuro),
                const SizedBox(height: 8),
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, c) {
                      final reservado = _escribirTienda ? 50.0 : 54.0;
                      final caben = ((c.maxHeight - reservado) / 62).floor().clamp(0, _tiendas.length);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final t in _tiendas.take(caben)) ...[
                            OpcionB(
                              clave: Key('tienda_${t.tienda}'),
                              titulo: t.tienda,
                              nota: 'La última vez: ${_hace(t.ultima)} · ${t.cantidad} ${t.cantidad == 1 ? 'bono' : 'bonos'}',
                              sel: !_escribirTienda && _tienda == t.tienda,
                              color: BC.azulVivo,
                              fondoSel: BC.azulSuave,
                              onTap: () => setState(() {
                                _tienda = t.tienda;
                                _escribirTienda = false;
                                _error = null;
                              }),
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (_escribirTienda)
                            CampoB(
                              key: const Key('otra_tienda_nombre'),
                              ctrl: _tiendaCtrl,
                              hint: 'Nombre de la tienda (ej. Consentida Centro)',
                              alto: 46,
                              foco: BC.azulVivo,
                              resaltado: true,
                              onChanged: (_) => setState(() => _error = null),
                            )
                          else
                            _botonPunteado('+ Escribir otra tienda', BC.azulOscuro, const Color(0xFF7DD3FC), () {
                              setState(() => _escribirTienda = true);
                            }, 'otra_escribir'),
                        ],
                      );
                    },
                  ),
                ),
                if (mes.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(color: BC.azulSuave, borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Registrados este mes · para cobrar entre tiendas', style: fT(12.5, FontWeight.w800, BC.azulTinta)),
                        for (final m in mes.take(3))
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: DatoB('${m['tienda']} · ${m['cantidad']}', pesosT((m['total'] as num?) ?? 0), letra: 12.5),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _botonPunteado(String t, Color color, Color borde, VoidCallback onTap, String clave) => SizedBox(
    height: 46,
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borde, width: 1.5),
      ),
      child: InkWell(
        key: Key(clave),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Center(child: Text(t, style: fT(14, FontWeight.w700, color))),
      ),
    ),
  );

  // ── 2 y 3. El papel y el cliente ──────────────────────────────

  Widget _columnaPapel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CajaB(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PasoB('2', '¿Qué dice el bono de papel?', color: BC.azulOscuro),
            const SizedBox(height: 10),
            const EtiquetaB('VALOR QUE LE QUEDA'),
            const SizedBox(height: 5),
            CampoB(
              key: const Key('otra_valor'),
              ctrl: _valorCtrl,
              hint: '0',
              alto: 54,
              letra: 26,
              peso: FontWeight.w800,
              numeros: true,
              foco: BC.azulVivo,
              resaltado: true,
              prefijo: Padding(
                padding: const EdgeInsets.only(left: 14, right: 4),
                child: Text(r'$', style: fT(26, FontWeight.w800, TPc.tintaTenue)),
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const EtiquetaB('NÚMERO DEL PAPEL'),
                      const SizedBox(height: 5),
                      CampoB(
                        key: const Key('otra_papel'),
                        ctrl: _papelCtrl,
                        hint: 'Ej. 0158',
                        alto: 44,
                        letra: 16,
                        peso: FontWeight.w700,
                        mono: true,
                        foco: BC.azulVivo,
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const EtiquetaB('VENCE'),
                      const SizedBox(height: 5),
                      SizedBox(
                        height: 44,
                        child: Material(
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                            side: const BorderSide(color: TPc.borde, width: 1.5),
                          ),
                          child: InkWell(
                            key: const Key('otra_vence'),
                            borderRadius: BorderRadius.circular(11),
                            onTap: _elegirFecha,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _vence == null
                                          ? 'En 1 año'
                                          : '${_vence!.day.toString().padLeft(2, '0')}/${_vence!.month.toString().padLeft(2, '0')}/${_vence!.year}',
                                      style: fT(15, FontWeight.w600, _vence == null ? TPc.tintaTenue : TPc.tinta),
                                    ),
                                  ),
                                  const Icon(Icons.calendar_today_rounded, size: 16, color: TPc.tintaTenue),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              decoration: BoxDecoration(
                color: TPc.ambarFondo,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: TPc.ambarBorde),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 16, color: BC.ambarTinta),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Con el número, el sistema avisa si el mismo papel se registra dos veces. Recoge el papel y guárdalo con el cierre.',
                      style: fT(12.5, FontWeight.w500, BC.ambarTinta, alto: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Expanded(
        child: CajaB(
          child: LayoutBuilder(
            builder: (_, c) {
              final caben = ((c.maxHeight - 26 - 48 - 52 - 22) / 52).floor().clamp(1, 6);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PasoB('3', '¿De quién es?', color: BC.azulOscuro),
                  const SizedBox(height: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      child: BuscaClienteB(
                        elegido: _cliente,
                        maximo: caben,
                        conPortador: false,
                        buscar: widget.buscarClientes,
                        onElegir: (c) => setState(() => _cliente = c),
                      ),
                    ),
                  ),
                  _botonPunteado(
                    '+ Cliente nuevo (nombre y celular)',
                    TPc.verde,
                    TPc.bordeFuerte,
                    _clienteNuevo,
                    'otra_cliente_nuevo',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Sin cliente queda al portador: lo gasta quien traiga el código.',
                    style: fT(12, FontWeight.w500, TPc.tintaSuave),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ],
  );

  // ── Derecha: así queda y autoriza ─────────────────────────────

  Widget _columnaQueda() {
    final tienda = _tiendaElegida.isEmpty ? 'Elige la tienda' : _tiendaElegida;
    final valor = pesosT(_valor);
    final papel = _papelCtrl.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          decoration: BoxDecoration(color: BC.azulOscuro, borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text('DE OTRA TIENDA', style: fT(11.5, FontWeight.w800, Colors.white.withValues(alpha: .9), espacio: 1.4)),
                  const SizedBox(width: 8),
                  const Spacer(),
                  Flexible(
                    flex: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: BC.azulTinta, borderRadius: BorderRadius.circular(99)),
                      child: Text(
                        tienda,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fT(12, FontWeight.w700, Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(valor, key: const Key('otra_preview_valor'), style: fT(38, FontWeight.w800, Colors.white, espacio: -1)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PARA', style: fT(11, FontWeight.w600, Colors.white.withValues(alpha: .85))),
                        Text(
                          _cliente?.nombreCompleto ?? 'Al portador',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: fT(14.5, FontWeight.w700, Colors.white),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('PAPEL N.º', style: fT(11, FontWeight.w600, Colors.white.withValues(alpha: .85))),
                      Text(papel.isEmpty ? '—' : papel, style: fT(14.5, FontWeight.w700, Colors.white)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CajaB(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Cómo queda en tu cierre', style: fT(14, FontWeight.w800, TPc.tinta)),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final (i, t) in const ['Ventas', 'Datáfono', 'Efectivo'].indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(color: BC.filaSel, borderRadius: BorderRadius.circular(10)),
                        child: Column(
                          children: [
                            Text(t, style: fT(11, FontWeight.w500, TPc.tintaSuave)),
                            Text(r'$0', style: fT(13.5, FontWeight.w800, TPc.tinta)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  style: fT(12.5, FontWeight.w500, TPc.tintaSuave, alto: 1.4),
                  children: [
                    const TextSpan(text: 'No suma nada. Queda en Bonos como '),
                    TextSpan(text: 'de otra tienda $valor', style: fT(12.5, FontWeight.w800, BC.azulOscuro)),
                    const TextSpan(text: '. Cuando lo gaste, solo cuenta como plata lo que pague de más.'),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: CajaB(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_reglas == null)
                  Text('Cargando quién autoriza…', style: fT(12.5, FontWeight.w500, TPc.tintaSuave))
                else if (_yoAutorizo)
                  Row(
                    children: [
                      const Icon(Icons.verified_user_rounded, size: 18, color: TPc.verde),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Lo autorizas tú (${context.read<AuthProvider>().nombre}).',
                          style: fT(13, FontWeight.w600, TPc.tinta),
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [const EtiquetaB('AUTORIZA'), const SizedBox(height: 4), _selectorAutoriza()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 120,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const EtiquetaB('SU CLAVE'),
                            const SizedBox(height: 4),
                            CampoB(
                              key: const Key('otra_clave'),
                              ctrl: _claveCtrl,
                              oculto: true,
                              alto: 40,
                              letra: 16,
                              peso: FontWeight.w700,
                              foco: BC.azulVivo,
                              onChanged: (_) => setState(() => _error = null),
                              onSubmitted: (_) => _registrar(usarYa: false),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                if (_reglas != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Quien autoriza confirma que vio el bono de papel y que el valor es el que le queda.',
                    style: fT(12, FontWeight.w500, TPc.tintaSuave, alto: 1.4),
                  ),
                ],
                const Spacer(),
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: TPc.rojoFondo,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: TPc.rojoBorde),
                    ),
                    child: Text(_error!, key: const Key('otra_error'), style: fT(12.5, FontWeight.w600, TPc.rojo)),
                  ),
                  const SizedBox(height: 8),
                ],
                BotonB(
                  _valor > 0 ? 'Registrar bono de $valor' : 'Registrar bono',
                  clave: const Key('otra_registrar'),
                  color: BC.azulOscuro,
                  cargando: _guardando,
                  onTap: () => _registrar(usarYa: false),
                ),
                const SizedBox(height: 8),
                BotonBordeB(
                  'Registrar y usarlo ya en una compra',
                  clave: const Key('otra_usar_ya'),
                  alto: 40,
                  color: BC.azulOscuro,
                  borde: BC.azulBorde,
                  onTap: _guardando ? null : () => _registrar(usarYa: true),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _selectorAutoriza() {
    final lista = _reglas?.autorizadores ?? const <Autorizador>[];
    if (lista.isEmpty) {
      return Text('No hay supervisora ni administradora para autorizar.', style: fT(12.5, FontWeight.w600, TPc.rojo));
    }
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: TPc.borde, width: 1.5),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          key: const Key('otra_autoriza'),
          value: _autorizaId,
          isExpanded: true,
          hint: Text('Elige', style: fT(13.5, FontWeight.w600, TPc.tintaTenue)),
          style: fT(13.5, FontWeight.w700, TPc.tinta),
          items: [
            for (final a in lista)
              DropdownMenuItem(
                value: a.id,
                child: Text('${a.nombre} · ${a.rolTexto}', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() {
            _autorizaId = v;
            _error = null;
          }),
        ),
      ),
    );
  }
}
