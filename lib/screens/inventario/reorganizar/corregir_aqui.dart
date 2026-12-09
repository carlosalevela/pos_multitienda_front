// lib/screens/inventario/reorganizar/corregir_aqui.dart
//
// Pestaña «Corregir aquí» de Reorganizar inventario: los productos
// agrupados por código, con las unidades de cada tienda, y lo que se puede
// hacer con cada uno:
//   • Separar por diseño (cuántos de cada diseño en cada tienda).
//   • Darle código propio (o a todos los del código, menos el que se lo queda).
//   • Unir duplicados (mismo nombre, código y precio).
//   • Dar de baja los que no tienen unidades en ninguna tienda.
// Lo que cambia de código va a «Etiquetas por imprimir».

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import 'reorganizar_inventario.dart' show undReorg;

enum FiltroReorg { repetidos, duplicados, sinExistencias, sinCodigo, propio }

enum OrdenReorg { productos, unidades, precio }

class CorregirAqui extends StatefulWidget {
  final Future<Map<String, dynamic>> Function() cargar;
  final Future<Map<String, dynamic>> Function(String ruta, Map<String, dynamic> cuerpo) accion;
  final void Function(List<Map<String, dynamic>> etiquetas) onEtiquetas;
  const CorregirAqui({super.key, required this.cargar, required this.accion, required this.onEtiquetas});

  @override
  State<CorregirAqui> createState() => _CorregirAquiState();
}

class _CorregirAquiState extends State<CorregirAqui> {
  Map<String, dynamic>? _datos;
  String? _error;
  bool _cargando = true, _trabajando = false;
  FiltroReorg _filtro = FiltroReorg.repetidos;
  OrdenReorg _orden = OrdenReorg.productos;
  final _buscar = TextEditingController();
  final Set<String> _abiertos = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final r = await widget.cargar();
    if (!mounted) return;
    setState(() {
      _cargando = false;
      if (r['success'] == true) {
        _datos = Map<String, dynamic>.from(r['data'] as Map);
      } else {
        _error = '${r['error'] ?? 'No se pudo cargar el inventario'}';
      }
    });
  }

  // ── Datos ────────────────────────────────────────────────

  List<Map<String, dynamic>> get _tiendas =>
      [for (final t in (_datos?['tiendas'] as List? ?? const [])) Map<String, dynamic>.from(t as Map)];

  String _tienda(String id) =>
      '${_tiendas.where((t) => '${t['id']}' == id).firstOrNull?['nombre'] ?? 'Tienda $id'}';

  List<Map<String, dynamic>> _productos(Map<String, dynamic> g) =>
      [for (final p in (g['productos'] as List)) Map<String, dynamic>.from(p as Map)];

  String _claveGrupo(Map<String, dynamic> g) {
    final c = '${g['codigo'] ?? ''}';
    return c.isEmpty ? 'sin_${_productos(g).first['id']}' : c;
  }

  /// Grupos que se ven con el filtro y la búsqueda; en «sin existencias» y
  /// «duplicados» solo los productos que lo son.
  List<Map<String, dynamic>> get _grupos {
    final q = _buscar.text.trim().toLowerCase();
    final out = <Map<String, dynamic>>[];
    for (final g0 in (_datos?['grupos'] as List? ?? const [])) {
      final g = Map<String, dynamic>.from(g0 as Map);
      var ps = _productos(g);
      final cod = '${g['codigo'] ?? ''}';
      final rep = g['repetido'] == true;
      switch (_filtro) {
        case FiltroReorg.repetidos:
          if (!rep) continue;
        case FiltroReorg.duplicados:
          if (!ps.any((p) => p['duplicado'] == true)) continue;
        case FiltroReorg.sinExistencias:
          ps = ps.where((p) => (p['total'] as num) <= 0).toList();
          if (ps.isEmpty) continue;
        case FiltroReorg.sinCodigo:
          if (cod.isNotEmpty) continue;
        case FiltroReorg.propio:
          if (cod.isEmpty || rep) continue;
      }
      if (q.isNotEmpty &&
          !cod.toLowerCase().contains(q) &&
          !ps.any((p) => '${p['nombre']}'.toLowerCase().contains(q))) {
        continue;
      }
      out.add({...g, 'productos': ps});
    }
    num unidades(Map<String, dynamic> g) => _productos(g).fold<num>(0, (a, p) => a + (p['total'] as num));
    num precio(Map<String, dynamic> g) => _productos(g).fold<num>(0, (a, p) => (p['precio'] as num) > a ? p['precio'] as num : a);
    out.sort((a, b) => switch (_orden) {
          OrdenReorg.productos => _productos(b).length.compareTo(_productos(a).length),
          OrdenReorg.unidades => unidades(b).compareTo(unidades(a)),
          OrdenReorg.precio => precio(b).compareTo(precio(a)),
        });
    return out;
  }

  // ── Acciones ─────────────────────────────────────────────

  void _aviso(String t, {bool error = false}) {
    final m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(SnackBar(content: Text(t), backgroundColor: error ? CM.rojo : CM.verdeOs,
        behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 4)));
  }

  Future<void> _hacer(String ruta, Map<String, dynamic> cuerpo, String listo) async {
    setState(() => _trabajando = true);
    final r = await widget.accion(ruta, cuerpo);
    if (!mounted) return;
    setState(() => _trabajando = false);
    if (r['success'] != true) return _aviso('${r['error'] ?? 'No se pudo guardar'}', error: true);
    final data = Map<String, dynamic>.from(r['data'] as Map? ?? {});
    final et = [for (final e in (data['etiquetas'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
    widget.onEtiquetas(et);
    _aviso(et.isEmpty ? listo : '$listo · ${et.length} a etiquetas por imprimir');
    await _cargar();
  }

  Future<bool> _confirmar(String titulo, String texto, String boton, {bool peligro = false}) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(titulo, style: cf(size: 16, w: FontWeight.w800)),
          content: Text(texto, style: cf(size: 13, color: CM.gris, h: 1.45)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: Text('Cancelar', style: cf(size: 13, w: FontWeight.w700, color: CM.gris))),
            FilledButton(
              key: const Key('confirmar'),
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: peligro ? CM.rojo : CM.verdeOs),
              child: Text(boton, style: cf(size: 13, w: FontWeight.w800, color: Colors.white)),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _codigoPropio(List<Map<String, dynamic>> ps, {Map<String, dynamic>? queda}) async {
    final unidades = ps.fold<num>(0, (a, p) => a + (p['total'] as num));
    final ok = await _confirmar(
      ps.length == 1 ? 'Código propio para ${ps.first['nombre']}' : 'Código propio a ${ps.length} productos',
      [
        if (queda != null) '${queda['nombre']} se queda con el código de hoy.',
        ps.length == 1 ? 'Va a recibir un código nuevo que no tiene nadie más.'
            : 'Los otros ${ps.length} reciben cada uno un código nuevo que no tiene nadie más.',
        if (unidades > 0) 'Hay que ponerles etiqueta nueva a ${undReorg(unidades)} unidades: van a «Etiquetas por imprimir».',
      ].join('\n\n'),
      'Darle código propio',
    );
    if (ok) await _hacer('codigo-propio', {'productos': [for (final p in ps) p['id']]}, 'Listo: código propio');
  }

  Future<void> _unir(Map<String, dynamic> p, List<Map<String, dynamic>> grupo) async {
    String n(Map<String, dynamic> x) => '${x['nombre']}'.trim().toUpperCase();
    final iguales = grupo.where((x) => n(x) == n(p) && x['precio'] == p['precio'] && x['duplicado'] == true).toList();
    if (iguales.length < 2) return;
    iguales.sort((a, b) => (b['total'] as num).compareTo(a['total'] as num));
    final conservar = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _VentanaUnir(productos: iguales, nombreTienda: _tienda),
    );
    if (conservar == null) return;
    await _hacer('unir', {
      'conservar': conservar['id'],
      'unir': [for (final x in iguales) if (x['id'] != conservar['id']) x['id']],
    }, 'Listo: quedó uno solo');
  }

  Future<void> _separar(Map<String, dynamic> p, Map<String, dynamic> g) async {
    final tiendas = _tiendas.where((t) => t['empresa_id'] == null || t['empresa_id'] == p['empresa']).toList();
    final cuerpo = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => VentanaSeparar(
        producto: p,
        tiendas: tiendas,
        codigo: '${g['codigo'] ?? ''}',
        seQuedaCodigo: g['repetido'] != true ? '${g['codigo'] ?? ''}'.isNotEmpty : p['se_queda_codigo'] == true,
      ),
    );
    if (cuerpo == null) return;
    await _hacer('separar', cuerpo, 'Listo: ${p['nombre']} quedó separado por diseño');
  }

  Future<void> _baja(List<Map<String, dynamic>> ps) async {
    final ok = await _confirmar(
      ps.length == 1 ? 'Dar de baja ${ps.first['nombre']}' : 'Dar de baja ${ps.length} productos',
      'No tienen unidades en ninguna tienda. Dejan de salir en la caja y en el inventario; '
          'sus ventas viejas siguen en los reportes.',
      'Dar de baja',
      peligro: true,
    );
    if (ok) await _hacer('baja', {'productos': [for (final p in ps) p['id']]}, 'Listo: dados de baja');
  }

  // ── Armar ────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_cargando && _datos == null) return const Center(child: CircularProgressIndicator(color: CM.verdeOs));
    if (_error != null && _datos == null) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline_rounded, color: CM.rojo, size: 36),
          const SizedBox(height: 10),
          Text(_error!, textAlign: TextAlign.center, style: cf(size: 14)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _cargar, child: const Text('Reintentar')),
        ]),
      ));
    }
    final grupos = _grupos;
    return LayoutBuilder(builder: (_, c) {
      final ancho = c.maxWidth >= 900;
      final pad = ancho ? 24.0 : 12.0;
      return Stack(children: [
        CustomScrollView(slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 14, pad, 8),
            sliver: SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _numeros(ancho),
              const SizedBox(height: 12),
              _barra(ancho),
            ])),
          ),
          if (grupos.isEmpty)
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.all(30),
              child: Text(_vacio, textAlign: TextAlign.center, style: cf(size: 14, color: CM.gris2)),
            ))
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
              sliver: SliverList.separated(
                itemCount: grupos.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _grupo(grupos[i], ancho),
              ),
            ),
        ]),
        if (_trabajando || (_cargando && _datos != null))
          const Positioned(left: 0, right: 0, top: 0, child: LinearProgressIndicator(color: CM.verdeOs, minHeight: 3)),
      ]);
    });
  }

  String get _vacio => switch (_filtro) {
        FiltroReorg.repetidos => 'No hay códigos repetidos. ¡Cada producto tiene su propio código!',
        FiltroReorg.duplicados => 'No hay productos duplicados.',
        FiltroReorg.sinExistencias => 'Todos los productos tienen unidades en alguna tienda.',
        FiltroReorg.sinCodigo => 'Todos los productos tienen código.',
        FiltroReorg.propio => 'Todavía ningún producto tiene código propio.',
      };

  Widget _numeros(bool ancho) {
    final n = Map<String, dynamic>.from(_datos?['numeros'] as Map? ?? {});
    int v(String k) => (n[k] as num?)?.toInt() ?? 0;
    final tarjetas = [
      (FiltroReorg.repetidos, 'Códigos repetidos', v('codigos_repetidos'),
          '${v('productos_en_repetidos')} productos comparten código', CM.rojo),
      (FiltroReorg.duplicados, 'Productos duplicados', v('duplicados'), 'mismo nombre, código y precio', CM.ambar),
      (FiltroReorg.sinExistencias, 'Sin existencias', v('sin_existencias'), 'en ninguna tienda', CM.gris),
      if (v('sin_codigo') > 0) (FiltroReorg.sinCodigo, 'Sin código', v('sin_codigo'), 'no se pueden escanear', CM.morado),
      (FiltroReorg.propio, 'Ya tienen código propio', v('codigo_propio'), 'no hay que hacer nada', CM.verdeOs),
    ];
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final (f, titulo, numero, sub, color) in tarjetas)
        SizedBox(
          width: ancho ? 210 : (MediaQuery.sizeOf(context).width - 32) / 2,
          child: Material(
            color: _filtro == f ? color.withValues(alpha: .1) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: Key('filtro_${f.name}'),
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _filtro = f),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _filtro == f ? color : CM.borde, width: _filtro == f ? 2 : 1.5)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: cf(size: 12, w: FontWeight.w700, color: CM.gris)),
                  Text('$numero', style: cf(size: 24, w: FontWeight.w800, color: color)),
                  Text(sub, maxLines: 2, style: cf(size: 11, color: CM.gris2)),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }

  Widget _barra(bool ancho) {
    final buscar = TextField(
      controller: _buscar,
      onChanged: (_) => setState(() {}),
      style: cf(size: 13.5),
      decoration: InputDecoration(
        isDense: true,
        hintText: 'Buscar por nombre o código',
        hintStyle: cf(size: 13, color: CM.gris2),
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CM.borde, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CM.verde, width: 1.6)),
      ),
    );
    final orden = Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text('Ordenar:', style: cf(size: 12, w: FontWeight.w700, color: CM.gris2)),
      for (final (o, t) in [
        (OrdenReorg.productos, 'Más productos por código'),
        (OrdenReorg.unidades, 'Más unidades'),
        (OrdenReorg.precio, 'Precio'),
      ])
        ChoiceChip(
          label: Text(t, style: cf(size: 12, w: FontWeight.w700, color: _orden == o ? Colors.white : CM.oscuro)),
          selected: _orden == o,
          showCheckmark: false,
          selectedColor: CM.verdeOs,
          backgroundColor: Colors.white,
          side: BorderSide(color: _orden == o ? CM.verdeOs : CM.borde2),
          visualDensity: VisualDensity.compact,
          onSelected: (_) => setState(() => _orden = o),
        ),
    ]);
    return ancho
        ? Row(children: [SizedBox(width: 340, child: buscar), const SizedBox(width: 16), Expanded(child: orden)])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [buscar, const SizedBox(height: 8), orden]);
  }

  Widget _grupo(Map<String, dynamic> g, bool ancho) {
    final ps = _productos(g);
    final cod = '${g['codigo'] ?? ''}';
    final rep = g['repetido'] == true;
    final clave = _claveGrupo(g);
    final abierto = _abiertos.contains(clave) || ps.length == 1;
    final precios = {for (final p in ps) (p['precio'] as num)};
    final dups = ps.where((p) => p['duplicado'] == true).length;
    final queda = ps.where((p) => p['se_queda_codigo'] == true).firstOrNull;
    final sinUnidades = ps.where((p) => (p['total'] as num) <= 0).toList();
    final etiquetaTag = rep
        ? ('${ps.length} productos con este código', CM.rojo)
        : cod.isEmpty ? ('Sin código', CM.morado) : ('Código propio', CM.verdeOs);
    return Container(
      key: Key('grupo_$clave'),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
          border: Border.all(color: rep ? const Color(0xFFFBCFD8) : CM.borde, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: ps.length == 1 ? null : () => setState(() => abierto ? _abiertos.remove(clave) : _abiertos.add(clave)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (ps.length > 1)
                Icon(abierto ? Icons.expand_more_rounded : Icons.chevron_right_rounded, color: CM.gris2),
              if (cod.isNotEmpty)
                Text(cod, style: cf(size: 14, w: FontWeight.w800, ls: .5)),
              Text(precios.length == 1 ? pesosCO(precios.first.toDouble())
                  : '${pesosCO(precios.reduce((a, b) => a < b ? a : b).toDouble())} a ${pesosCO(precios.reduce((a, b) => a > b ? a : b).toDouble())}',
                  style: cf(size: 13, w: FontWeight.w700, color: CM.gris)),
              _tag(etiquetaTag.$1, etiquetaTag.$2),
              if (dups > 0) _tag('$dups duplicado${dups == 1 ? '' : 's'}', CM.ambar),
              if (rep && ps.length > 1 && _filtro != FiltroReorg.sinExistencias)
                _accion('Código propio a todos menos uno', Icons.qr_code_2_rounded, () {
                  // Se lo queda el de más unidades (lo dice el servidor).
                  final deja = queda ?? ps.first;
                  _codigoPropio(ps.where((p) => p['id'] != deja['id']).toList(), queda: deja);
                }, key: Key('todos_$clave')),
              if (_filtro == FiltroReorg.sinExistencias && sinUnidades.length > 1)
                _accion('Dar de baja los ${sinUnidades.length}', Icons.block_rounded, () => _baja(sinUnidades),
                    color: CM.rojo),
            ]),
          ),
        ),
        if (abierto) ...[
          const Divider(height: 1, color: CM.borde),
          for (final p in ps) _producto(p, g, ps, ancho),
        ],
      ]),
    );
  }

  Widget _producto(Map<String, dynamic> p, Map<String, dynamic> g, List<Map<String, dynamic>> ps, bool ancho) {
    final rep = g['repetido'] == true;
    final sinCod = '${g['codigo'] ?? ''}'.isEmpty;
    final total = p['total'] as num;
    final stock = Map<String, dynamic>.from(p['stock'] as Map? ?? {});
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('${p['nombre']}', style: cf(size: 13.5, w: FontWeight.w800)),
        if (p['duplicado'] == true) _tag('igual a otro', CM.ambar),
        if (p['se_queda_codigo'] == true) _tag('se queda con el código', CM.verdeOs),
      ]),
      Text([pesosCO((p['precio'] as num).toDouble()), if ('${p['categoria'] ?? ''}'.isNotEmpty) '${p['categoria']}']
          .join(' · '), style: cf(size: 12, color: CM.gris2)),
      const SizedBox(height: 4),
      Wrap(spacing: 6, runSpacing: 4, children: [
        if (stock.isEmpty) _tag('sin existencias', CM.gris)
        else
          for (final e in stock.entries)
            Text('${_tienda(e.key)}: ${undReorg(e.value as num)}', style: cf(size: 11.5, w: FontWeight.w600, color: CM.gris)),
      ]),
    ]);
    final acciones = Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.end, children: [
      if (p['duplicado'] == true)
        _accion('Unir con el otro', Icons.merge_rounded, () => _unir(p, ps), key: Key('unir_${p['id']}')),
      _accion('Separar por diseño', Icons.call_split_rounded, () => _separar(p, g), key: Key('separar_${p['id']}')),
      if ((rep || sinCod) && p['se_queda_codigo'] != true)
        _accion('Darle código propio', Icons.qr_code_2_rounded, () => _codigoPropio([p]), key: Key('propio_${p['id']}')),
      if (total <= 0)
        _accion('Dar de baja', Icons.block_rounded, () => _baja([p]), color: CM.rojo, key: Key('baja_${p['id']}')),
    ]);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
      child: ancho
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: info),
              SizedBox(width: 80, child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${undReorg(total)} und', style: cf(size: 13.5, w: FontWeight.w800)),
                Text('en total', style: cf(size: 11, color: CM.gris2)),
              ])),
              const SizedBox(width: 12),
              SizedBox(width: 560, child: acciones),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: info),
                Text('${undReorg(total)} und', style: cf(size: 13.5, w: FontWeight.w800)),
              ]),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: acciones),
            ]),
    );
  }

  Widget _tag(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(20)),
        child: Text(t, style: cf(size: 11, w: FontWeight.w800, color: c)),
      );

  Widget _accion(String t, IconData i, VoidCallback onTap, {Color color = CM.verdeOs, Key? key}) => OutlinedButton.icon(
        key: key,
        onPressed: _trabajando ? null : onTap,
        icon: Icon(i, size: 16, color: color),
        label: Text(t, style: cf(size: 12, w: FontWeight.w800, color: color)),
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          side: BorderSide(color: color.withValues(alpha: .4), width: 1.3),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
}

// ══════════════════════════════════════════════════════════════
// Unir duplicados
// ══════════════════════════════════════════════════════════════

class _VentanaUnir extends StatefulWidget {
  final List<Map<String, dynamic>> productos;
  final String Function(String tiendaId) nombreTienda;
  const _VentanaUnir({required this.productos, required this.nombreTienda});

  @override
  State<_VentanaUnir> createState() => _VentanaUnirState();
}

class _VentanaUnirState extends State<_VentanaUnir> {
  late Map<String, dynamic> _conservar = widget.productos.first;

  @override
  Widget build(BuildContext context) {
    final p = widget.productos.first;
    final total = widget.productos.fold<num>(0, (a, x) => a + (x['total'] as num));
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text('Unir «${p['nombre']} ${pesosCO((p['precio'] as num).toDouble())}»',
          style: cf(size: 16, w: FontWeight.w800)),
      content: SizedBox(
        width: 460,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Son el mismo producto registrado ${widget.productos.length} veces. Queda uno solo con las '
              '${undReorg(total)} unidades. ¿Cuál se queda?',
              style: cf(size: 13, color: CM.gris, h: 1.4)),
          const SizedBox(height: 10),
          for (final x in widget.productos)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: _conservar == x ? const Color(0xFFECFDF5) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  key: Key('conservar_${x['id']}'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _conservar = x),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _conservar == x ? CM.verde : const Color(0xFFE2E8F0), width: 1.5)),
                    child: Row(children: [
                      Icon(_conservar == x ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                          size: 20, color: _conservar == x ? CM.verdeOs : const Color(0xFF94A3B8)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(
                        [
                          for (final e in Map<String, dynamic>.from(x['stock'] as Map? ?? {}).entries)
                            '${widget.nombreTienda(e.key)}: ${undReorg(e.value as num)}',
                        ].join(' · ').ifEmpty('sin unidades'),
                        style: cf(size: 12.5, w: FontWeight.w600),
                      )),
                      Text('#${x['id']}', style: cf(size: 11, color: CM.gris2)),
                    ]),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 4),
          Text('Los otros se dan de baja; sus ventas viejas siguen en los reportes.',
              style: cf(size: 11.5, color: CM.gris2)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context),
            child: Text('Cancelar', style: cf(size: 13, w: FontWeight.w700, color: CM.gris))),
        FilledButton(
          key: const Key('confirmar_unir'),
          onPressed: () => Navigator.pop(context, _conservar),
          style: FilledButton.styleFrom(backgroundColor: CM.verdeOs),
          child: Text('Unir', style: cf(size: 13, w: FontWeight.w800, color: Colors.white)),
        ),
      ],
    );
  }
}

extension on String {
  String ifEmpty(String otro) => isEmpty ? otro : this;
}

// ══════════════════════════════════════════════════════════════
// Separar por diseño
// ══════════════════════════════════════════════════════════════

class _FilaDiseno {
  final diseno = TextEditingController();
  final color = TextEditingController();
  final precio = TextEditingController();
  final Map<String, TextEditingController> cant = {};
  void dispose() {
    for (final c in [diseno, color, precio, ...cant.values]) {
      c.dispose();
    }
  }
}

/// Ventana para separar un producto por diseño: cuántos de cada diseño hay
/// en cada tienda. Devuelve el cuerpo para reorganizar/separar/.
class VentanaSeparar extends StatefulWidget {
  final Map<String, dynamic> producto;
  final List<Map<String, dynamic>> tiendas;
  final String codigo;
  /// Si el primer diseño conserva el código de hoy.
  final bool seQuedaCodigo;
  const VentanaSeparar({super.key, required this.producto, required this.tiendas, required this.codigo,
      required this.seQuedaCodigo});

  @override
  State<VentanaSeparar> createState() => _VentanaSepararState();
}

class _VentanaSepararState extends State<VentanaSeparar> {
  final List<_FilaDiseno> _filas = [];
  String? _error;

  Map<String, dynamic> get _stock => Map<String, dynamic>.from(widget.producto['stock'] as Map? ?? {});

  /// Primero las tiendas donde hay unidades; la bodega al final.
  late final List<Map<String, dynamic>> _tiendas = [...widget.tiendas]..sort((a, b) {
      final sa = (_stock['${a['id']}'] as num? ?? 0) > 0 ? 0 : 1, sb = (_stock['${b['id']}'] as num? ?? 0) > 0 ? 0 : 1;
      if (sa != sb) return sa.compareTo(sb);
      return (a['es_bodega'] == true ? 1 : 0).compareTo(b['es_bodega'] == true ? 1 : 0);
    });

  @override
  void initState() {
    super.initState();
    _agregar();
    _agregar();
  }

  @override
  void dispose() {
    for (final f in _filas) {
      f.dispose();
    }
    super.dispose();
  }

  void _agregar() => setState(() {
        final f = _FilaDiseno();
        for (final t in _tiendas) {
          f.cant['${t['id']}'] = TextEditingController();
        }
        _filas.add(f);
      });

  int _n(TextEditingController c) => int.tryParse(c.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;

  String _nombre(_FilaDiseno f) =>
      '${widget.producto['nombre']} ${f.diseno.text.trim()} ${f.color.text.trim()}'.split(RegExp(r'\s+')).join(' ').trim().toUpperCase();

  List<_FilaDiseno> get _llenas => _filas
      .where((f) => f.diseno.text.trim().isNotEmpty || f.color.text.trim().isNotEmpty || f.cant.values.any((c) => _n(c) > 0))
      .toList();

  void _listo() {
    final llenas = _llenas;
    if (llenas.isEmpty) return setState(() => _error = 'Escribe al menos un diseño.');
    final nombres = <String>{};
    for (final (i, f) in llenas.indexed) {
      if (llenas.length > 1 && f.diseno.text.trim().isEmpty && f.color.text.trim().isEmpty) {
        return setState(() => _error = 'Diseño ${i + 1}: escribe el diseño o el color para diferenciarlo.');
      }
      final precio = _n(f.precio);
      final clave = '${_nombre(f)}|${precio == 0 ? widget.producto['precio'] : precio}';
      if (!nombres.add(clave)) return setState(() => _error = 'Hay dos diseños iguales (${_nombre(f)}).');
    }
    Navigator.pop(context, {
      'producto': widget.producto['id'],
      'disenos': [
        for (final f in llenas)
          {
            'diseno': f.diseno.text.trim(),
            'color': f.color.text.trim(),
            if (_n(f.precio) > 0) 'precio': _n(f.precio),
            'cantidades': {for (final e in f.cant.entries) if (_n(e.value) > 0) e.key: _n(e.value)},
          },
      ],
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.producto;
    final ancho = MediaQuery.sizeOf(context).width;
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: EdgeInsets.symmetric(horizontal: ancho < 500 ? 10 : 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Separar «${p['nombre']} ${pesosCO((p['precio'] as num).toDouble())}» por diseño',
                style: cf(size: 17, w: FontWeight.w800)),
            const SizedBox(height: 3),
            Text('Escribe cada diseño distinto y cuántos hay en cada tienda. '
                '${widget.seQuedaCodigo ? 'El primero se queda con el producto y con el código ${widget.codigo}' : 'El primero se queda con el producto (y su historial)'}; '
                'los demás salen con su propio código.',
                style: cf(size: 12.5, color: CM.gris2, h: 1.35)),
            const SizedBox(height: 12),
            Flexible(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, f) in _filas.indexed) _fila(i, f, ancho >= 700),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('otro_diseno'),
                  onPressed: _agregar,
                  icon: const Icon(Icons.add_rounded, size: 18, color: CM.verdeOs),
                  label: Text('Otro diseño', style: cf(size: 13, w: FontWeight.w800, color: CM.verdeOs)),
                ),
              ),
            ]))),
            const SizedBox(height: 6),
            _cuadre(),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!, style: cf(size: 12.5, w: FontWeight.w700, color: CM.rojo)),
            ],
            const SizedBox(height: 10),
            Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
              TextButton(onPressed: () => Navigator.pop(context),
                  child: Text('Cancelar', style: cf(size: 13.5, w: FontWeight.w700, color: CM.gris))),
              FilledButton(
                key: const Key('separar_listo'),
                onPressed: _listo,
                style: FilledButton.styleFrom(backgroundColor: CM.verdeOs,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: Text('Separar y mandar a etiquetas', style: cf(size: 14, w: FontWeight.w800, color: Colors.white)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  InputDecoration _deco({String? hint}) => InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: cf(size: 12.5, color: const Color(0xFF94A3B8)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: CM.borde2, width: 1.4)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: CM.verde, width: 1.6)),
      );

  /// Un campo con su título arriba (hasta dos líneas).
  Widget _campo(double ancho, String titulo, Widget campo) => SizedBox(
        width: ancho,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(height: 28, child: Align(alignment: Alignment.bottomLeft, child: Text(
            titulo, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: cf(size: 10.5, w: FontWeight.w700, color: CM.gris, h: 1.15)))),
          const SizedBox(height: 3),
          campo,
        ]),
      );

  Widget _fila(int i, _FilaDiseno f, bool ancho) {
    final nombre = _nombre(f);
    final campos = [
      _campo(ancho ? 160 : double.infinity, 'Diseño', TextField(
        key: Key('diseno_$i'), controller: f.diseno, onChanged: (_) => setState(() {}),
        textCapitalization: TextCapitalization.characters, style: cf(size: 13.5, w: FontWeight.w600),
        decoration: _deco(hint: 'Ej. Perla corazón'),
      )),
      _campo(ancho ? 130 : double.infinity, 'Color / detalle', TextField(
        key: Key('color_$i'), controller: f.color, onChanged: (_) => setState(() {}),
        textCapitalization: TextCapitalization.characters, style: cf(size: 13.5),
        decoration: _deco(hint: 'Ej. Dorado'),
      )),
      // Los nombres de las tiendas son largos: van arriba, en dos líneas.
      for (final t in _tiendas)
        _campo(104, '${t['es_bodega'] == true ? 'Bodega' : t['nombre']}', TextField(
          key: Key('cant_${i}_${t['id']}'), controller: f.cant['${t['id']}'], onChanged: (_) => setState(() {}),
          keyboardType: TextInputType.number, style: cf(size: 13.5, w: FontWeight.w700),
          decoration: _deco(hint: '0'),
        )),
      _campo(100, 'Precio', TextField(
        key: Key('precio_$i'), controller: f.precio, onChanged: (_) => setState(() {}),
        keyboardType: TextInputType.number, style: cf(size: 13.5),
        decoration: _deco(hint: '${(widget.producto['precio'] as num).round()}'),
      )),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      decoration: BoxDecoration(color: i == 0 ? const Color(0xFFF0FDF4) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12), border: Border.all(color: CM.borde)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: campos),
        const SizedBox(height: 6),
        Text.rich(TextSpan(style: cf(size: 11.5, color: CM.gris2), children: [
          TextSpan(text: i == 0 ? 'Queda: ' : 'Nuevo: '),
          TextSpan(text: nombre, style: cf(size: 11.5, w: FontWeight.w800, color: CM.tinta)),
          TextSpan(text: i == 0 && widget.seQuedaCodigo ? '  · código ${widget.codigo}' : '  · código nuevo'),
        ])),
      ]),
    );
  }

  Widget _cuadre() {
    final partes = <Widget>[];
    var todo = true;
    for (final t in _tiendas) {
      final id = '${t['id']}';
      final habia = (_stock[id] as num?) ?? 0;
      final contado = _filas.fold<int>(0, (a, f) => a + _n(f.cant[id]!));
      if (habia == 0 && contado == 0) continue;
      if (contado != habia) todo = false;
      partes.add(Text.rich(TextSpan(style: cf(size: 12, color: CM.gris), children: [
        TextSpan(text: '${t['es_bodega'] == true ? 'Bodega' : t['nombre']}: contaste '),
        TextSpan(text: '$contado', style: cf(size: 12, w: FontWeight.w800, color: CM.tinta)),
        TextSpan(text: ' de ${undReorg(habia)}'),
      ])));
    }
    return Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      ...partes,
      Text(todo ? '✓ Cuadra' : 'Hay diferencia: queda lo que contaste',
          style: cf(size: 12, w: FontWeight.w800, color: todo ? CM.verdeOs : CM.ambar)),
    ]);
  }
}
