// Bonos en el computador (diseño aprobado el 16 dic 2026), en tres columnas
// que llenan el alto sin bajar:
//   • Izquierda: buscar un bono por código (muestra cuánto le queda), Vender
//     bono, Bono de otra tienda y «Hoy en esta caja».
//   • Centro: la lista con filtros (por usar, todos, usados, vencidos) y por
//     origen (vendido aquí, saldo a favor, otra tienda).
//   • Derecha: lo que hay por usar (por origen), vendidos y usados del mes y
//     los que vencen en 30 días.
// Vender, Bono de otra tienda y el detalle se abren en la misma pantalla.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bono.dart';
import '../../../models/cliente.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/config_provider.dart';
import '../../../services/bono_service.dart';
import '../../../widgets/tablero_pc.dart';
import 'comun_bonos_pc.dart';
import 'detalle_bono_pc.dart';
import 'otra_tienda_pc.dart';
import 'vender_bono_pc.dart';

/// Qué se ve en la pantalla de Bonos del computador.
enum VistaBonos { lista, vender, otra, detalle }

class BonosEscritorio extends StatefulWidget {
  final BonoService? servicio;

  /// Para ir a la caja con el bono listo («Registrar y usarlo ya»).
  final void Function(Bono bono, Cliente? cliente)? onUsarEnCompra;

  /// Para las pruebas: con qué vista abrir.
  final VistaBonos vistaInicial;
  final String? codigoInicial;

  /// Para las pruebas: buscar clientes sin el servidor.
  final Future<List<Cliente>> Function(String q)? buscarClientes;
  const BonosEscritorio({
    super.key,
    this.servicio,
    this.onUsarEnCompra,
    this.vistaInicial = VistaBonos.lista,
    this.codigoInicial,
    this.buscarClientes,
  });

  @override
  State<BonosEscritorio> createState() => _BonosEscritorioState();
}

class _BonosEscritorioState extends State<BonosEscritorio> {
  late final BonoService _svc = widget.servicio ?? BonoService();
  late VistaBonos _vista = widget.vistaInicial;
  late String? _codigo = widget.codigoInicial;

  final _buscarCtrl = TextEditingController();
  Bono? _buscado;
  bool _buscando = false;
  String _q = '';

  String _filtro = 'activo';
  String _origen = '';
  List<Bono> _bonos = [];
  bool _cargando = true;
  String? _error;
  Map<String, dynamic>? _resumen;
  List<Bono> _vencen = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      final config = context.read<ConfigProvider>();
      if (config.cuentas.isEmpty) config.recargarCuentas(auth.tiendaId);
      _recargar();
    });
  }

  @override
  void dispose() {
    _buscarCtrl.dispose();
    super.dispose();
  }

  /// El admin y el superadmin ven los bonos de todas sus tiendas; los demás,
  /// los de la suya.
  int? get _tiendaFiltro {
    final auth = context.read<AuthProvider>();
    return (auth.esAdmin || auth.esSuperadmin) ? null : auth.tiendaId;
  }

  Future<void> _recargar() async {
    await Future.wait([_cargarLista(), _cargarResumen()]);
  }

  Future<void> _cargarLista() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final r = await _svc.listarBonos(
      tiendaId: _tiendaFiltro,
      estado: _filtro,
      origen: _origen,
      q: _q,
      orden: _filtro == 'por_vencer' ? 'vence' : null,
    );
    if (!mounted) return;
    setState(() {
      _cargando = false;
      if (r['success'] == true) {
        _bonos = r['data'] as List<Bono>;
      } else {
        _bonos = [];
        _error = '${r['error'] ?? 'No se pudieron cargar los bonos'}';
      }
    });
  }

  Future<void> _cargarResumen() async {
    final auth = context.read<AuthProvider>();
    final hoy = DateTime.now();
    String iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    Map<String, dynamic>? res;
    try {
      res = await _svc.resumen(
        tiendaId: _tiendaFiltro,
        desde: iso(DateTime(hoy.year, hoy.month, 1)),
        hasta: iso(hoy),
        hoyTiendaId: auth.tiendaId,
      );
    } catch (_) {
      res = null;
    }
    final v = await _svc.listarBonos(tiendaId: _tiendaFiltro, estado: 'por_vencer', orden: 'vence');
    if (!mounted) return;
    setState(() {
      _resumen = res;
      _vencen = v['success'] == true ? v['data'] as List<Bono> : [];
    });
  }

  Future<void> _buscar() async {
    final t = _buscarCtrl.text.trim();
    if (t.isEmpty) {
      setState(() {
        _buscado = null;
        _q = '';
      });
      _cargarLista();
      return;
    }
    setState(() => _buscando = true);
    final r = await _svc.validarBono(t);
    if (!mounted) return;
    setState(() => _buscando = false);
    if (r['success'] == true) {
      setState(() {
        _buscado = r['data'] as Bono;
        _q = '';
      });
    } else {
      // No es un código: se busca en la lista por cliente o factura.
      setState(() {
        _buscado = null;
        _q = t;
        _filtro = '';
      });
      _cargarLista();
    }
  }

  void _abrir(VistaBonos v, {String? codigo}) => setState(() {
    _vista = v;
    _codigo = codigo;
  });

  void _volver({bool recargar = false}) {
    setState(() => _vista = VistaBonos.lista);
    if (recargar) _recargar();
  }

  @override
  Widget build(BuildContext context) {
    final cuerpo = switch (_vista) {
      VistaBonos.vender => VenderBonoPc(
        servicio: _svc,
        buscarClientes: widget.buscarClientes,
        onVolver: () => _volver(),
        onCreado: (b) {
          _recargar();
          _abrir(VistaBonos.detalle, codigo: b.codigo);
        },
      ),
      VistaBonos.otra => OtraTiendaPc(
        servicio: _svc,
        buscarClientes: widget.buscarClientes,
        resumen: _resumen,
        onVolver: () => _volver(),
        onCreado: (b, cliente, usarYa) {
          _recargar();
          if (usarYa && widget.onUsarEnCompra != null) {
            widget.onUsarEnCompra!(b, cliente);
          } else {
            _abrir(VistaBonos.detalle, codigo: b.codigo);
          }
        },
      ),
      VistaBonos.detalle => DetalleBonoPc(
        key: ValueKey(_codigo),
        codigo: _codigo ?? '',
        servicio: _svc,
        onVolver: ({bool recargar = false}) => _volver(recargar: recargar),
      ),
      VistaBonos.lista => _lista(),
    };
    return ColoredBox(
      color: TPc.fondo,
      child: Padding(padding: const EdgeInsets.fromLTRB(22, 16, 22, 16), child: cuerpo),
    );
  }

  // ── Lista (tres columnas) ─────────────────────────────────────

  Widget _lista() => LayoutBuilder(
    builder: (_, c) {
      // En pantallas chicas el resumen de la derecha no cabe: la lista
      // es lo primero.
      final sinDerecha = c.maxWidth < 1200;
      final angosto = c.maxWidth < 1400;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: sinDerecha ? 280 : (angosto ? 300 : 340), child: _izquierda()),
          const SizedBox(width: 16),
          Expanded(child: _centro()),
          if (!sinDerecha) ...[const SizedBox(width: 16), SizedBox(width: angosto ? 260 : 300, child: _derecha())],
        ],
      );
    },
  );

  Widget _izquierda() {
    final b = _buscado;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CajaB(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Bonos de regalo', style: fT(20, FontWeight.w800, TPc.tinta)),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [BoxShadow(color: TPc.borde, spreadRadius: 4)],
                ),
                child: CampoB(
                  key: const Key('bono_buscar'),
                  ctrl: _buscarCtrl,
                  hint: 'Código del bono, cliente o factura',
                  alto: 48,
                  letra: 15,
                  peso: FontWeight.w700,
                  mono: true,
                  resaltado: true,
                  prefijo: _buscando
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: TPc.verde),
                          ),
                        )
                      : const Icon(Icons.search_rounded, size: 19, color: TPc.verde),
                  onSubmitted: (_) => _buscar(),
                  onChanged: (t) {
                    if (t.trim().isEmpty && (_buscado != null || _q.isNotEmpty)) _buscar();
                  },
                ),
              ),
              const SizedBox(height: 10),
              if (b != null) _tarjetaBuscado(b) else _pistaBuscar(),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _accion(
          clave: 'bono_ir_vender',
          icono: Icons.add_rounded,
          fondoIcono: TPc.verde,
          borde: TPc.bordeFuerte,
          titulo: 'Vender bono',
          nota: 'El cliente paga ahora en esta caja',
          onTap: () => _abrir(VistaBonos.vender),
        ),
        const SizedBox(height: 10),
        _accion(
          clave: 'bono_ir_otra',
          icono: Icons.storefront_rounded,
          fondoIcono: BC.azulOscuro,
          borde: BC.azulBorde,
          titulo: 'Bono de otra tienda',
          nota: 'Ya lo pagó allá: aquí no se cobra',
          onTap: () => _abrir(VistaBonos.otra),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: LayoutBuilder(builder: (_, c) => _hoy(nota: c.maxHeight >= 200)),
        ),
      ],
    );
  }

  Widget _pistaBuscar() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: BC.filaSel, borderRadius: BorderRadius.circular(12)),
    child: Row(
      children: [
        const Icon(Icons.qr_code_scanner_rounded, size: 22, color: TPc.verde),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Escanea o escribe el código y oprime Enter para ver cuánto le queda.',
            style: fT(12.5, FontWeight.w500, TPc.tintaSuave, alto: 1.35),
          ),
        ),
      ],
    ),
  );

  Widget _tarjetaBuscado(Bono b) {
    final o = OrigenBono.de(b);
    final v = venceDe(b);
    final usable = b.estadoReal == 'activo' || b.estadoReal == 'por_vencer';
    return Material(
      color: usable ? TPc.verde : TPc.tintaSuave,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: const Key('bono_buscado'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _abrir(VistaBonos.detalle, codigo: b.codigo),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      nombreCliente(b),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fT(12, FontWeight.w700, Colors.white.withValues(alpha: .9)),
                    ),
                  ),
                  Text(
                    usable ? v.texto : (b.estadoReal == 'vencido' ? 'Vencido' : v.texto),
                    style: fT(12, FontWeight.w700, Colors.white.withValues(alpha: .9)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(pesosT(b.saldo), style: fT(30, FontWeight.w800, Colors.white)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'le quedan de ${pesosT(b.valorOriginal)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fT(13, FontWeight.w500, Colors.white.withValues(alpha: .85)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              BarraSaldo(
                b.valorOriginal > 0 ? b.saldo / b.valorOriginal : 0,
                color: TPc.verdeClaro,
                fondo: BC.verdeOscuro,
                alto: 6,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: Text('Ver qué ha pasado con él →', style: fT(12.5, FontWeight.w700, Colors.white))),
                  if (o != OrigenBono.aqui) Text(o.texto, style: fT(11.5, FontWeight.w700, Colors.white.withValues(alpha: .85))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _accion({
    required String clave,
    required IconData icono,
    required Color fondoIcono,
    required Color borde,
    required String titulo,
    required String nota,
    required VoidCallback onTap,
  }) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: borde, width: 1.5),
    ),
    child: InkWell(
      key: Key(clave),
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: fondoIcono, borderRadius: BorderRadius.circular(11)),
              child: Icon(icono, size: 22, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: fT(15, FontWeight.w800, TPc.tinta)),
                  Text(nota, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: TPc.tintaTenue),
          ],
        ),
      ),
    ),
  );

  Widget _hoy({bool nota = true}) {
    final h = _resumen?['hoy'] as Map?;
    double n(Map? m, String k) => ((m?[k] as num?) ?? 0).toDouble();
    final vend = h?['vendidos'] as Map?;
    final otra = h?['otra_tienda'] as Map?;
    final usados = h?['usados'] as Map?;
    final medios = ((vend?['por_medio'] as Map?) ?? {}).keys.map((k) => k == 'tarjeta' ? 'datáfono' : '$k').join(', ');
    final facturas = ((usados?['facturas'] as List?) ?? []).join(', ');
    Widget fila(String a, String b, String valor, Color color, String clave) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: a, style: fT(13, FontWeight.w700, TPc.tinta)),
                  if (b.isNotEmpty) TextSpan(text: ' · $b', style: fT(13, FontWeight.w500, TPc.tintaSuave)),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(valor, key: Key(clave), style: fT(13, FontWeight.w800, color)),
        ],
      ),
    );
    return CajaB(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Hoy en esta caja', style: fT(14.5, FontWeight.w800, TPc.tinta))),
              Text(hoyTexto(), style: fT(12, FontWeight.w500, TPc.tintaSuave)),
            ],
          ),
          const SizedBox(height: 10),
          if (h == null)
            Text(
              _resumen == null ? 'Cargando…' : 'Sin datos del día de esta tienda.',
              style: fT(12.5, FontWeight.w500, TPc.tintaSuave),
            )
          else ...[
            fila('Vendiste ${(n(vend, 'cantidad')).round()}', medios, '+${pesosT(n(vend, 'total'))}', TPc.verde, 'hoy_vendidos'),
            fila(
              'De otra tienda ${(n(otra, 'cantidad')).round()}',
              'sin cobro',
              pesosT(n(otra, 'total')),
              BC.azulOscuro,
              'hoy_otra',
            ),
            fila('Usados ${(n(usados, 'cantidad')).round()}', facturas, pesosT(n(usados, 'total')), TPc.tinta, 'hoy_usados'),
          ],
          const Spacer(),
          if (nota)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: BC.filaSel, borderRadius: BorderRadius.circular(10)),
              child: Text.rich(
                TextSpan(
                  style: fT(12, FontWeight.w500, TPc.tintaSuave, alto: 1.4),
                  children: [
                    const TextSpan(text: 'En el cierre solo es plata lo '),
                    TextSpan(text: 'vendido', style: fT(12, FontWeight.w800, TPc.tinta)),
                    const TextSpan(text: '. Lo de otra tienda y lo usado no suma a ventas.'),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Centro: filtros y lista ───────────────────────────────────

  int _cuenta(String k) => ((_resumen?['estados'] as Map?)?[k] as num?)?.toInt() ?? 0;

  Widget _centro() => LayoutBuilder(builder: (_, c) => _centroDe(c.maxWidth));

  Widget _centroDe(double ancho) {
    final angosto = ancho < 780;
    final hayEstados = _resumen?['estados'] is Map;
    final filtros = [
      ('activo', 'Por usar', _cuenta('activo')),
      ('', 'Todos', _cuenta('activo') + _cuenta('redimido') + _cuenta('vencido') + _cuenta('cancelado')),
      ('redimido', 'Usados', _cuenta('redimido')),
      ('vencido', 'Vencidos', _cuenta('vencido')),
    ];
    const origenes = [OrigenBono.aqui, OrigenBono.favor, OrigenBono.otra];
    // Código, origen (0 = no cabe: va como puntico junto al cliente), le
    // queda y vence.
    final anchos = angosto ? (104.0, 0.0, 132.0, 104.0) : (118.0, 112.0, 160.0, 122.0);
    final pastillas = [
      for (final f in filtros)
        _pastilla(
          clave: 'filtro_${f.$1.isEmpty ? 'todos' : f.$1}',
          texto: f.$2,
          cuenta: hayEstados ? '${f.$3}' : null,
          sel: _filtro == f.$1 && _q.isEmpty,
          onTap: () {
            setState(() {
              _filtro = f.$1;
              _q = '';
              _buscarCtrl.clear();
              _buscado = null;
            });
            _cargarLista();
          },
        ),
      if (_filtro == 'por_vencer') _pastilla(clave: 'filtro_por_vencer', texto: 'Vencen pronto', sel: true, onTap: () {}),
    ];
    final porOrigen = [for (final o in origenes) _pastillaOrigen(o, angosto)];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: TPc.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: TPc.borde)),
            ),
            child: ancho >= 720
                ? Row(
                    children: [
                      for (final p in pastillas) ...[p, const SizedBox(width: 6)],
                      const Spacer(),
                      Container(width: 1, height: 22, color: TPc.borde),
                      const SizedBox(width: 8),
                      for (final (i, p) in porOrigen.indexed) ...[if (i > 0) const SizedBox(width: 6), p],
                    ],
                  )
                : Wrap(spacing: 6, runSpacing: 6, children: [...pastillas, ...porOrigen]),
          ),
          if (_q.isNotEmpty)
            Container(
              color: TPc.ambarFondo,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              child: Row(
                children: [
                  Expanded(child: Text('Buscando «$_q» en todos los bonos', style: fT(12.5, FontWeight.w600, BC.ambarTinta))),
                  InkWell(
                    onTap: () {
                      _buscarCtrl.clear();
                      setState(() {
                        _q = '';
                        _filtro = 'activo';
                      });
                      _cargarLista();
                    },
                    child: Text('Quitar', style: fT(12.5, FontWeight.w800, BC.ambarTinta)),
                  ),
                ],
              ),
            ),
          Container(
            color: BC.filaSel,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: anchos.$1,
                  child: Text('CÓDIGO', style: _cab),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text('CLIENTE · ÚLTIMO MOVIMIENTO', style: _cab, maxLines: 1)),
                const SizedBox(width: 12),
                if (anchos.$2 > 0) ...[
                  SizedBox(
                    width: anchos.$2,
                    child: Text('ORIGEN', style: _cab),
                  ),
                  const SizedBox(width: 12),
                ],
                SizedBox(
                  width: anchos.$3,
                  child: Text('LE QUEDA', style: _cab),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: anchos.$4,
                  child: Text('VENCE', style: _cab, textAlign: TextAlign.right),
                ),
              ],
            ),
          ),
          Expanded(child: _filas(anchos)),
        ],
      ),
    );
  }

  TextStyle get _cab => fT(11, FontWeight.w800, TPc.tintaSuave, espacio: .5);

  Widget _filas((double, double, double, double) anchos) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator(color: TPc.verde));
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: fT(13.5, FontWeight.w600, TPc.rojo)),
            const SizedBox(height: 10),
            BotonBordeB('Intentar otra vez', onTap: _cargarLista),
          ],
        ),
      );
    }
    if (_bonos.isEmpty) {
      final que = switch (_filtro) {
        'activo' => 'No hay bonos por usar',
        'redimido' => 'No hay bonos usados',
        'vencido' => 'No hay bonos vencidos',
        'por_vencer' => 'Ningún bono vence en 30 días',
        _ => 'No hay bonos',
      };
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.card_giftcard_rounded, size: 40, color: TPc.bordeFuerte),
            const SizedBox(height: 8),
            Text(_origen.isEmpty ? que : '$que con ese origen', style: fT(14, FontWeight.w700, TPc.tintaSuave)),
          ],
        ),
      );
    }
    return ListView.builder(itemCount: _bonos.length, itemExtent: 54, itemBuilder: (_, i) => _fila(_bonos[i], anchos));
  }

  Widget _fila(Bono b, (double, double, double, double) anchos) {
    final o = OrigenBono.de(b);
    final v = venceDe(b);
    final sel = _buscado?.codigo == b.codigo;
    return Material(
      color: sel ? BC.filaSel : Colors.white,
      child: InkWell(
        key: Key('fila_${b.codigo}'),
        onTap: () => _abrir(VistaBonos.detalle, codigo: b.codigo),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: TPc.fondo)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: anchos.$1,
                child: Text(b.codigo, maxLines: 1, style: fT(13, FontWeight.w700, TPc.tinta).copyWith(fontFamily: 'monospace')),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (anchos.$2 == 0) ...[
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: o.color, borderRadius: BorderRadius.circular(3)),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            nombreCliente(b),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: fT(13.5, FontWeight.w700, TPc.tinta),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      ultimoMovimiento(b),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fT(12, FontWeight.w500, TPc.tintaSuave),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (anchos.$2 > 0) ...[
                SizedBox(
                  width: anchos.$2,
                  child: Align(alignment: Alignment.centerLeft, child: ChipOrigen(o)),
                ),
                const SizedBox(width: 12),
              ],
              SizedBox(
                width: anchos.$3,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: pesosT(b.saldo), style: fT(14, FontWeight.w800, TPc.tinta)),
                          TextSpan(text: ' de ${pesosT(b.valorOriginal)}', style: fT(12, FontWeight.w500, TPc.tintaSuave)),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    BarraSaldo(b.valorOriginal > 0 ? b.saldo / b.valorOriginal : 0, color: o.color),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: anchos.$4,
                child: Text(
                  v.texto,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fT(12.5, FontWeight.w700, v.color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pastilla({
    required String clave,
    required String texto,
    String? cuenta,
    required bool sel,
    required VoidCallback onTap,
  }) => Material(
    color: sel ? TPc.verde : Colors.white,
    shape: StadiumBorder(side: BorderSide(color: sel ? TPc.verde : TPc.borde, width: 1.5)),
    child: InkWell(
      key: Key(clave),
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Center(
          widthFactor: 1,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: texto, style: fT(12.5, FontWeight.w700, sel ? Colors.white : TPc.tinta)),
                if (cuenta != null)
                  TextSpan(
                    text: ' $cuenta',
                    style: fT(12.5, FontWeight.w600, (sel ? Colors.white : TPc.tinta).withValues(alpha: .7)),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _pastillaOrigen(OrigenBono o, bool angosto) {
    final sel = _origen == o.clave;
    final texto = switch (o.clave) {
      'aqui' => 'Aquí',
      'favor' => 'A favor',
      _ => 'Otra tienda',
    };
    return Material(
      color: sel ? BC.filaSel : Colors.white,
      shape: StadiumBorder(side: BorderSide(color: sel ? TPc.verdeVivo : TPc.borde, width: 1.5)),
      child: InkWell(
        key: Key('origen_${o.clave}'),
        customBorder: const StadiumBorder(),
        onTap: () {
          setState(() => _origen = sel ? '' : o.clave);
          _cargarLista();
        },
        child: Container(
          height: 32,
          padding: EdgeInsets.symmetric(horizontal: angosto ? 8 : 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: o.color, borderRadius: BorderRadius.circular(3)),
              ),
              const SizedBox(width: 6),
              Text(texto, style: fT(12.5, FontWeight.w700, TPc.tinta)),
            ],
          ),
        ),
      ),
    );
  }

  // ── Derecha: resumen ──────────────────────────────────────────

  Widget _derecha() {
    final r = _resumen;
    double n(dynamic m, String k) => ((m is Map ? m[k] : null) as num? ?? 0).toDouble();
    final porUsar = r?['por_usar'];
    final po = r?['por_origen'] as Map?;
    final aqui = n(po?['aqui'], 'total'), favor = n(po?['favor'], 'total'), otra = n(po?['otra'], 'total');
    final mes = _mesCorto(DateTime.now().month).toUpperCase();
    final porVencer = r?['por_vencer'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CajaB(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('POR USAR', style: fT(11.5, FontWeight.w800, TPc.tintaSuave, espacio: .5)),
              Text(
                r == null ? '—' : pesosT(n(porUsar, 'total')),
                key: const Key('por_usar_total'),
                style: fT(28, FontWeight.w800, TPc.tinta),
              ),
              Text(
                '${n(porUsar, 'cantidad').round()} bonos que los clientes pueden gastar',
                style: fT(12.5, FontWeight.w500, TPc.tintaSuave),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: SizedBox(
                  height: 8,
                  child: aqui + favor + otra <= 0
                      ? Container(color: TPc.fondo)
                      : Row(
                          children: [
                            for (final (v, c) in [(aqui, TPc.verdeVivo), (favor, TPc.ambarVivo), (otra, BC.azulVivo)])
                              if (v > 0)
                                Expanded(
                                  flex: (v * 1000 / (aqui + favor + otra)).round().clamp(1, 1000),
                                  child: Container(margin: const EdgeInsets.symmetric(horizontal: 1), color: c),
                                ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 8),
              _leyenda(TPc.verdeVivo, 'Vendidos aquí', aqui),
              _leyenda(TPc.ambarVivo, 'Saldo a favor', favor),
              _leyenda(BC.azulVivo, 'De otra tienda', otra),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _mini(
                'VENDIDOS · $mes',
                pesosT(n(r?['vendidos'], 'total')),
                '${n(r?['vendidos'], 'cantidad').round()} bonos',
                TPc.verde,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _mini(
                'USADOS · $mes',
                pesosT(n(r?['usados'], 'total')),
                '${n(r?['usados'], 'cantidad').round()} compras',
                TPc.tinta,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: CajaB(
            fondo: TPc.ambarFondo,
            borde: TPc.ambarBorde,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Vencen en 30 días · ${pesosT(n(porVencer, 'total'))}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fT(14, FontWeight.w800, BC.ambarTinta),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: _vencen.isEmpty
                      ? Text('Ningún bono vence en los próximos 30 días.', style: fT(12.5, FontWeight.w500, BC.ambarTinta))
                      : LayoutBuilder(
                          builder: (_, c) {
                            final caben = ((c.maxHeight + 6) / 52).floor().clamp(0, _vencen.length);
                            return Column(
                              children: [
                                for (final b in _vencen.take(caben))
                                  Padding(padding: const EdgeInsets.only(bottom: 6), child: _filaVence(b)),
                              ],
                            );
                          },
                        ),
                ),
                if (_vencen.isNotEmpty)
                  BotonBordeB(
                    'Ver ${_vencen.length == 1 ? 'el que vence' : 'los ${_vencen.length} que vencen'} en la lista',
                    clave: const Key('ver_vencen'),
                    alto: 36,
                    color: BC.ambarTinta,
                    borde: TPc.ambarBorde,
                    onTap: () {
                      setState(() {
                        _filtro = 'por_vencer';
                        _q = '';
                      });
                      _cargarLista();
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _filaVence(Bono b) {
    final d = diasParaVencer(b) ?? 0;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _abrir(VistaBonos.detalle, codigo: b.codigo),
        child: SizedBox(
          height: 46,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nombreCliente(b),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fT(12.5, FontWeight.w700, TPc.tinta),
                      ),
                      Text(enDias(d), style: fT(12, FontWeight.w600, BC.ambarTinta)),
                    ],
                  ),
                ),
                Text(pesosT(b.saldo), style: fT(12.5, FontWeight.w800, TPc.tinta)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _leyenda(Color c, String t, double v) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(t, style: fT(12.5, FontWeight.w500, TPc.tintaSuave))),
        Text(pesosT(v), style: fT(12.5, FontWeight.w800, TPc.tinta)),
      ],
    ),
  );

  Widget _mini(String t, String v, String nota, Color color) => CajaB(
    radio: 14,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(11, FontWeight.w800, TPc.tintaSuave)),
        Text(_resumen == null ? '—' : v, maxLines: 1, style: fT(18, FontWeight.w800, color)),
        Text(nota, style: fT(11.5, FontWeight.w500, TPc.tintaSuave)),
      ],
    ),
  );

  static String _mesCorto(int m) =>
      const ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'][m];
}
