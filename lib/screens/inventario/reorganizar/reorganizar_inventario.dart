// lib/screens/inventario/reorganizar/reorganizar_inventario.dart
//
// Reorganizar inventario con la plantilla de Excel. Solo admin y superadmin.
//
// Regla del almacén: un producto = mismo tipo + mismo diseño + mismo precio.
// ① Se descarga la plantilla de la tienda (productos como están hoy).
// ② Se llena en la tienda: diseños y cuántos hay, agotados, productos nuevos.
// ③ Se sube: primero se ve lo que va a cambiar y, si está bien, se guarda.
// Al final sale la lista de productos que necesitan etiqueta nueva.
//
// La pantalla no habla con el servidor directamente (todo entra por
// funciones), así se prueba sin servidor.

import 'package:flutter/material.dart';

import '../../clientes/widgets/cliente_contacto.dart' show pesosCO;
import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import '../widgets/inventario_movil.dart' show TiendaMovil;
import '../../etiquetas/imprimir_rollo.dart' show imprimirEtiquetasRollo;
import 'corregir_aqui.dart';
import 'etiquetas_por_imprimir.dart';

export 'corregir_aqui.dart' show CorregirAqui;

typedef ArchivoElegido = ({List<int> bytes, String nombre});

String _und(num n) => undReorg(n);

String undReorg(num n) => n % 1 == 0 ? n.toStringAsFixed(0) : n.toStringAsFixed(1);

/// Pantalla «Reorganizar inventario»: dos pestañas (corregir aquí, con la
/// lista; o con la plantilla de Excel) y las etiquetas por imprimir.
class ReorganizarInventarioScreen extends StatefulWidget {
  final List<TiendaMovil> tiendas;
  final int tiendaInicial;
  final Future<Map<String, dynamic>> Function(int tienda) descargar;
  /// [unir]: {fila de «Productos nuevos»: id del producto} de los que son uno que ya existe.
  final Future<Map<String, dynamic>> Function(int tienda, List<int> bytes, String nombre, bool aplicar,
      Map<String, int> unir) subir;
  final Future<ArchivoElegido?> Function() elegirArchivo;
  final Future<String> Function(List<int> bytes, String nombre) guardarArchivo;
  /// GET reorganizar/ → {'success', 'data' | 'error'}
  final Future<Map<String, dynamic>> Function() cargar;
  /// POST `reorganizar/<ruta>/` → {'success', 'data' | 'error'}
  final Future<Map<String, dynamic>> Function(String ruta, Map<String, dynamic> cuerpo) accion;
  /// Pestaña con que abre: 0 corregir aquí, 1 plantilla.
  final int pestana;
  /// Imprime las etiquetas nuevas en el rollo. Devuelve null o el error.
  final ImprimirEtiquetas imprimir;
  /// Texto de la impresora y el rollo guardados.
  final Future<String> Function() rollo;

  const ReorganizarInventarioScreen({
    super.key,
    required this.tiendas,
    required this.tiendaInicial,
    required this.descargar,
    required this.subir,
    required this.elegirArchivo,
    required this.guardarArchivo,
    required this.cargar,
    required this.accion,
    this.pestana = 0,
    this.imprimir = imprimirEtiquetasRollo,
    this.rollo = rolloGuardadoTexto,
  });

  @override
  State<ReorganizarInventarioScreen> createState() => _ReorganizarInventarioScreenState();
}

class _ReorganizarInventarioScreenState extends State<ReorganizarInventarioScreen> {
  late int _pestana = widget.pestana;
  /// Lo que cambió de código en esta sesión: hay que ponerle etiqueta nueva.
  final List<Map<String, dynamic>> _etiquetas = [];

  void _sumarEtiquetas(List<Map<String, dynamic>> l) {
    if (l.isEmpty) return;
    setState(() {
      for (final e in l) {
        _etiquetas.removeWhere((x) => x['id'] == e['id']);
        _etiquetas.add(e);
      }
    });
  }


  /// Ids que ya se mandaron a imprimir.
  Set<Object?> _impresas = {};

  num get _pendientes => _etiquetas
      .where((x) => !_impresas.contains(x['id']))
      .fold<num>(0, (a, x) => a + ((x['cantidad'] as num?) ?? 0));

  void _verEtiquetas() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        constraints: const BoxConstraints(maxWidth: 720),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (ctx) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .85),
          child: SafeArea(child: EtiquetasPorImprimir(
            etiquetas: List.of(_etiquetas),
            tiendas: widget.tiendas,
            tienda: widget.tiendaInicial,
            imprimir: widget.imprimir,
            rollo: widget.rollo,
            impresas: _impresas,
            onImpresas: (s) => setState(() => _impresas = s),
          )),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: CM.fondo,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          foregroundColor: CM.oscuro,
          titleSpacing: 0,
          title: Text('Reorganizar inventario', style: cf(size: 17, w: FontWeight.w800, color: CM.oscuro)),
          actions: [
            if (_etiquetas.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: ActionChip(
                  key: const Key('etiquetas_por_imprimir'),
                  avatar: const Icon(Icons.sell_outlined, size: 16, color: CM.morado),
                  label: Text(_pendientes > 0
                      ? 'Etiquetas por imprimir · ${_und(_pendientes)}'
                      : 'Etiquetas impresas ✓',
                      style: cf(size: 12.5, w: FontWeight.w800, color: CM.morado)),
                  backgroundColor: const Color(0xFFF5F3FF),
                  side: const BorderSide(color: Color(0xFFDDD6FE)),
                  onPressed: _verEtiquetas,
                ),
              ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(children: [
                _tab(0, Icons.checklist_rounded, 'Corregir aquí'),
                const SizedBox(width: 8),
                _tab(1, Icons.table_view_rounded, 'Con plantilla de Excel'),
              ]),
            ),
          ),
        ),
        body: SafeArea(
          child: IndexedStack(index: _pestana, children: [
            CorregirAqui(cargar: widget.cargar, accion: widget.accion, onEtiquetas: _sumarEtiquetas),
            PlantillaReorganizar(
              tiendas: widget.tiendas,
              tiendaInicial: widget.tiendaInicial,
              descargar: widget.descargar,
              subir: widget.subir,
              elegirArchivo: widget.elegirArchivo,
              guardarArchivo: widget.guardarArchivo,
              onEtiquetas: _sumarEtiquetas,
            ),
          ]),
        ),
      );

  Widget _tab(int i, IconData icono, String texto) {
    final on = _pestana == i;
    return Material(
      color: on ? CM.verdeOs : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: Key('pestana_$i'),
        borderRadius: BorderRadius.circular(20),
        onTap: () => setState(() => _pestana = i),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? CM.verdeOs : CM.borde2, width: 1.5)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icono, size: 16, color: on ? Colors.white : CM.verdeOs),
            const SizedBox(width: 6),
            Text(texto, style: cf(size: 13, w: FontWeight.w800, color: on ? Colors.white : CM.oscuro)),
          ]),
        ),
      ),
    );
  }
}

/// Pestaña «Con plantilla de Excel».
class PlantillaReorganizar extends StatefulWidget {
  final List<TiendaMovil> tiendas;
  final int tiendaInicial;
  /// {'success', 'bytes' | 'error'}
  final Future<Map<String, dynamic>> Function(int tienda) descargar;
  /// {'success', 'data' (la revisión), 'error'}. [unir]: {fila: id del producto}.
  final Future<Map<String, dynamic>> Function(int tienda, List<int> bytes, String nombre, bool aplicar,
      Map<String, int> unir) subir;
  final Future<ArchivoElegido?> Function() elegirArchivo;
  /// Guarda el Excel descargado; devuelve dónde quedó.
  final Future<String> Function(List<int> bytes, String nombre) guardarArchivo;
  final void Function(List<Map<String, dynamic>> etiquetas) onEtiquetas;

  const PlantillaReorganizar({
    super.key,
    required this.tiendas,
    required this.tiendaInicial,
    required this.descargar,
    required this.subir,
    required this.elegirArchivo,
    required this.guardarArchivo,
    required this.onEtiquetas,
  });

  @override
  State<PlantillaReorganizar> createState() => _PlantillaReorganizarState();
}

class _PlantillaReorganizarState extends State<PlantillaReorganizar> {
  late int _tienda = widget.tiendaInicial;
  bool _descargando = false, _revisando = false, _guardando = false, _guardado = false;
  ArchivoElegido? _archivo;
  Map<String, dynamic>? _rev;
  String? _error;

  /// Nuevos que se parecen a uno que ya existe: fila → id del producto
  /// (es ese: se suma) o null (es otro: se crea). Sin la fila = falta decidir.
  final Map<int, int?> _decision = {};

  String get _nombreTienda =>
      widget.tiendas.where((t) => t.id == _tienda).firstOrNull?.nombre ?? 'la tienda';

  void _aviso(String t, {bool error = false}) {
    final m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(SnackBar(content: Text(t), backgroundColor: error ? CM.rojo : CM.verdeOs,
        behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 4)));
  }

  void _cambiarTienda(int id) {
    if (id == _tienda) return;
    setState(() {
      _tienda = id;
      _archivo = null;
      _rev = null;
      _error = null;
      _guardado = false;
      _decision.clear();
    });
  }

  Future<void> _descargar() async {
    setState(() => _descargando = true);
    final r = await widget.descargar(_tienda);
    if (!mounted) return;
    if (r['success'] != true) {
      setState(() => _descargando = false);
      return _aviso('${r['error'] ?? 'No se pudo descargar la plantilla'}', error: true);
    }
    final nombre = 'plantilla_inventario_${_nombreTienda.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}.xlsx';
    try {
      final ruta = await widget.guardarArchivo(r['bytes'] as List<int>, nombre);
      if (mounted) _aviso('Plantilla guardada: $ruta');
    } catch (_) {
      if (mounted) _aviso('No se pudo guardar el archivo.', error: true);
    }
    if (mounted) setState(() => _descargando = false);
  }

  Future<void> _subir() async {
    final f = await widget.elegirArchivo();
    if (f == null || !mounted) return;
    setState(() {
      _archivo = f;
      _guardado = false;
      _decision.clear();
    });
    await _revisar(aplicar: false);
  }

  Future<void> _revisar({required bool aplicar}) async {
    final f = _archivo;
    if (f == null) return;
    setState(() {
      if (aplicar) {
        _guardando = true;
      } else {
        _revisando = true;
        _rev = null;
      }
      _error = null;
    });
    final unir = <String, int>{
      if (aplicar)
        for (final e in _decision.entries)
          if (e.value != null) '${e.key}': e.value!,
    };
    final r = await widget.subir(_tienda, f.bytes, f.nombre, aplicar, unir);
    if (!mounted) return;
    setState(() {
      _revisando = false;
      _guardando = false;
      final data = r['data'];
      if (data is Map) _rev = Map<String, dynamic>.from(data);
      if (r['success'] == true) {
        _guardado = aplicar && _rev?['guardado'] == true;
      } else if (data is! Map) {
        _error = '${r['error'] ?? 'No se pudo revisar la plantilla'}';
      }
    });
    if (_guardado) {
      _aviso('Listo: se guardaron los cambios en $_nombreTienda.');
      widget.onEtiquetas([for (final e in (_rev?['etiquetas'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)]);
    }
  }

  List<Map<String, dynamic>> get _nuevosRev =>
      [for (final e in (_rev?['nuevos'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];

  int _filaExcel(Map<String, dynamic> x) => (x['fila'] as num?)?.toInt() ?? -1;
  bool _tieneParecidos(Map<String, dynamic> x) => (x['parecidos'] as List? ?? const []).isNotEmpty;

  /// Cuántos nuevos se parecen a otro y todavía no se dijo si es el mismo.
  int get _porDecidir => _guardado ? 0 : _nuevosRev.where((x) => _tieneParecidos(x) && !_decision.containsKey(_filaExcel(x))).length;

  /// Cuántos nuevos se van a sumar a uno que ya existe.
  int get _unidos => _decision.values.where((v) => v != null).length;

  Future<void> _confirmarGuardar() async {
    final t = Map<String, dynamic>.from(_rev?['totales'] as Map? ?? {});
    int n(String k) {
      final v = (t[k] as num?)?.toInt() ?? 0;
      return k == 'nuevos' || k == 'codigos_nuevos' ? v - _unidos : v;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('¿Guardar los cambios en $_nombreTienda?', style: cf(size: 16, w: FontWeight.w800)),
        content: Text(
          [
            if (n('separados') > 0) '• ${n('separados')} productos se separan en ${n('disenos')} diseños.',
            if (n('codigos_nuevos') > 0) '• ${n('codigos_nuevos')} productos quedan con código nuevo: hay que ponerles etiqueta.',
            if (n('encontrados') > 0) '• ${n('encontrados')} agotados vuelven a tener unidades.',
            if (n('baja') > 0) '• ${n('baja')} productos se dan de baja.',
            if (n('nuevos') > 0) '• Se crean ${n('nuevos')} productos nuevos.',
            if (_unidos > 0) '• $_unidos ${_unidos == 1 ? 'producto de la hoja nueva es uno' : 'productos de la hoja nueva son'} que ya tienes: se suman a ese.',
            '',
            'Las unidades quedan como las contaron. No se puede deshacer con un botón.',
          ].join('\n'),
          style: cf(size: 13, color: CM.gris, h: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text('Revisar otra vez', style: cf(size: 13, w: FontWeight.w700, color: CM.gris))),
          FilledButton(
            key: const Key('confirmar_guardar'),
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: CM.verdeOs),
            child: Text('Sí, guardar', style: cf(size: 13, w: FontWeight.w800, color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true) await _revisar(aplicar: true);
  }

  // ══════════════════════════════════════════════════════════
  // ARMAR
  // ══════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final pie = _pie();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: LayoutBuilder(builder: (_, c) => c.maxWidth >= 900 ? _computador() : _celular())),
      ?pie,
    ]);
  }

  Widget _computador() => Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 360, child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: _pasos(),
          )),
          const SizedBox(width: 22),
          Expanded(child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: _resultado(),
          )),
        ]),
      );

  Widget _celular() => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _pasos(),
          const SizedBox(height: 14),
          _resultado(),
        ]),
      );

  // ── Pasos ────────────────────────────────────────────────

  Widget _pasos() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(color: CM.verde.withValues(alpha: .08), borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CM.borde2)),
          child: Text.rich(TextSpan(style: cf(size: 12.5, color: CM.oscuro, h: 1.4), children: [
            TextSpan(text: 'La regla: ', style: cf(size: 12.5, w: FontWeight.w800, color: CM.oscuro)),
            const TextSpan(text: 'un producto = mismo tipo + mismo diseño + mismo precio. '
                '4 collares iguales de \$24.900 son 1 producto; otro collar de \$24.900 con otro diseño es otro, con su propio código.'),
          ])),
        ),
        if (widget.tiendas.length > 1) ...[
          const SizedBox(height: 12),
          Text('TIENDA', style: cf(size: 11, w: FontWeight.w800, color: CM.gris2, ls: .6)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in widget.tiendas)
              if (t.id != null)
                ChoiceChip(
                  label: Text(t.nombre, style: cf(size: 12.5, w: FontWeight.w700,
                      color: t.id == _tienda ? Colors.white : CM.oscuro)),
                  selected: t.id == _tienda,
                  showCheckmark: false,
                  selectedColor: CM.verdeOs,
                  backgroundColor: Colors.white,
                  side: BorderSide(color: t.id == _tienda ? CM.verdeOs : CM.borde2),
                  onSelected: (_) => _cambiarTienda(t.id!),
                ),
          ]),
        ],
        const SizedBox(height: 12),
        _paso(1, 'Descarga la plantilla',
            'Sale con los productos de $_nombreTienda como están hoy: los que tienen unidades, los agotados y una hoja para productos nuevos.',
            boton: _boton(
              key: const Key('descargar'),
              icono: Icons.download_rounded,
              texto: _descargando ? 'Descargando…' : 'Descargar plantilla',
              onTap: _descargando ? null : _descargar,
              lleno: _rev == null,
            )),
        const SizedBox(height: 10),
        _paso(2, 'Llénala en la tienda', null, lista: const [
          'Una fila amarilla por cada diseño, con cuántos hay.',
          'Si todos son iguales, una sola fila con toda la cantidad.',
          'En «Agotados», si sí hay, cuántos encontraste.',
          'Lo que no llenes queda igual, con su código de hoy.',
        ]),
        const SizedBox(height: 10),
        _paso(3, 'Súbela y revisa', 'Antes de guardar ves lo que va a cambiar.',
            boton: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _boton(
                key: const Key('subir'),
                icono: Icons.upload_file_rounded,
                texto: _archivo == null ? 'Subir plantilla llena' : 'Subir otra',
                onTap: _revisando || _guardando ? null : _subir,
                lleno: _rev == null && _archivo == null,
              ),
              if (_archivo != null) ...[
                const SizedBox(height: 6),
                Row(children: [
                  const Icon(Icons.description_outlined, size: 16, color: CM.verdeOs),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_archivo!.nombre, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: cf(size: 12, w: FontWeight.w600, color: CM.gris))),
                ]),
              ],
            ])),
      ]);

  Widget _paso(int n, String titulo, String? texto, {Widget? boton, List<String> lista = const []}) => Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: CM.borde, width: 1.5)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 26, height: 26, alignment: Alignment.center,
            decoration: const BoxDecoration(color: CM.verdeOs, shape: BoxShape.circle),
            child: Text('$n', style: cf(size: 13, w: FontWeight.w800, color: Colors.white)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(titulo, style: cf(size: 14, w: FontWeight.w800)),
            if (texto != null) ...[
              const SizedBox(height: 2),
              Text(texto, style: cf(size: 12, color: CM.gris2, h: 1.35)),
            ],
            for (final l in lista)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text('•  $l', style: cf(size: 12, color: CM.gris, h: 1.35)),
              ),
            if (boton != null) ...[const SizedBox(height: 10), boton],
          ])),
        ]),
      );

  Widget _boton({required Key key, required IconData icono, required String texto, VoidCallback? onTap,
          bool lleno = true}) =>
      lleno
          ? FilledButton.icon(
              key: key,
              onPressed: onTap,
              icon: Icon(icono, size: 18),
              label: Text(texto, style: cf(size: 13.5, w: FontWeight.w800, color: Colors.white)),
              style: FilledButton.styleFrom(backgroundColor: CM.verdeOs,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            )
          : OutlinedButton.icon(
              key: key,
              onPressed: onTap,
              icon: Icon(icono, size: 18, color: CM.verdeOs),
              label: Text(texto, style: cf(size: 13.5, w: FontWeight.w800, color: CM.verdeOs)),
              style: OutlinedButton.styleFrom(side: const BorderSide(color: CM.borde2, width: 1.5),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            );

  // ── Resultado ────────────────────────────────────────────

  Widget _resultado() {
    if (_revisando) {
      return _caja(child: Row(children: [
        const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: CM.verdeOs)),
        const SizedBox(width: 12),
        Text('Revisando la plantilla…', style: cf(size: 14, w: FontWeight.w700)),
      ]));
    }
    if (_error != null) {
      return _caja(
        color: const Color(0xFFFDECEF), borde: const Color(0xFFFBCFD8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.error_outline_rounded, color: CM.rojo),
          const SizedBox(width: 10),
          Expanded(child: Text(_error!, style: cf(size: 13.5, w: FontWeight.w700, color: CM.rojo, h: 1.4))),
        ]),
      );
    }
    final r = _rev;
    if (r == null) {
      return _caja(child: Column(children: [
        const SizedBox(height: 18),
        const Icon(Icons.fact_check_outlined, size: 40, color: CM.borde2),
        const SizedBox(height: 10),
        Text('Cuando subas la plantilla llena, aquí ves lo que va a cambiar antes de guardar.',
            textAlign: TextAlign.center, style: cf(size: 13.5, color: CM.gris2, h: 1.4)),
        const SizedBox(height: 18),
      ]));
    }
    final errores = [for (final e in (r['errores'] as List? ?? const [])) '$e'];
    final avisos = [for (final e in (r['avisos'] as List? ?? const [])) '$e'];
    List<Map<String, dynamic>> l(String k) =>
        [for (final e in (r[k] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
    final separar = l('separar'), encontrados = l('encontrados'), baja = l('baja'), pedir = l('pedir'),
        nuevos = l('nuevos'), etiquetas = l('etiquetas');
    final nada = separar.isEmpty && encontrados.isEmpty && baja.isEmpty && nuevos.isEmpty && pedir.isEmpty;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_guardado) ...[
        _caja(
          color: const Color(0xFFECFDF5), borde: CM.borde2,
          child: Row(children: [
            const Icon(Icons.check_circle_rounded, color: CM.verdeOs),
            const SizedBox(width: 10),
            Expanded(child: Text('Listo: se guardaron los cambios en $_nombreTienda.',
                style: cf(size: 14, w: FontWeight.w800, color: CM.oscuro))),
          ]),
        ),
        const SizedBox(height: 10),
      ],
      if (_guardado && etiquetas.isNotEmpty) ...[
        _etiquetas(etiquetas),
        const SizedBox(height: 10),
      ],
      _totales(r),
      if (errores.isNotEmpty) ...[
        const SizedBox(height: 10),
        _lista(
          key: const Key('errores'),
          titulo: 'Corrige esto en el Excel y vuelve a subirla (${errores.length})',
          icono: Icons.error_outline_rounded, color: CM.rojo,
          fondo: const Color(0xFFFDECEF), borde: const Color(0xFFFBCFD8), items: errores,
        ),
      ],
      if (avisos.isNotEmpty) ...[
        const SizedBox(height: 10),
        _lista(
          titulo: 'Para que sepas (${avisos.length})',
          icono: Icons.info_outline_rounded, color: CM.ambar,
          fondo: const Color(0xFFFFF7ED), borde: const Color(0xFFFED7AA), items: avisos,
        ),
      ],
      if (nada && errores.isEmpty) ...[
        const SizedBox(height: 10),
        _caja(child: Text('La plantilla está vacía: no llenaron nada, así que no cambia nada.',
            style: cf(size: 13.5, color: CM.gris))),
      ],
      if (separar.isNotEmpty) ...[
        const SizedBox(height: 10),
        _Plegable(
          key: const Key('sec_separar'),
          titulo: 'Separar por diseño', conteo: separar.length, icono: Icons.call_split_rounded,
          abierto: true,
          hijos: [for (final x in separar) _separado(x)],
        ),
      ],
      if (encontrados.isNotEmpty) ...[
        const SizedBox(height: 10),
        _Plegable(
          titulo: 'Agotados que sí había', conteo: encontrados.length, icono: Icons.inventory_2_outlined,
          hijos: [for (final x in encontrados) _fila(x, '${_und(x['cantidad'] as num)} und')],
        ),
      ],
      if (nuevos.isNotEmpty) ...[
        const SizedBox(height: 10),
        _Plegable(
          key: const Key('sec_nuevos'),
          titulo: 'Productos nuevos', conteo: nuevos.length, icono: Icons.add_box_outlined,
          abierto: nuevos.any(_tieneParecidos),
          hijos: [
            if (_porDecidir > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                    '$_porDecidir ${_porDecidir == 1 ? 'se parece' : 'se parecen'} a productos que ya tienes. '
                    'Dinos si es el mismo (se suman las unidades a ese, con su código) o es otro (se crea nuevo).',
                    style: cf(size: 12.5, color: CM.ambar, h: 1.4)),
              ),
            for (final x in nuevos) _tieneParecidos(x) && !_guardado ? _nuevoParecido(x) : _nuevo(x),
          ],
        ),
      ],
      if (baja.isNotEmpty) ...[
        const SizedBox(height: 10),
        _Plegable(
          titulo: 'Se dan de baja (ya no se venden)', conteo: baja.length, icono: Icons.block_rounded,
          hijos: [for (final x in baja) _fila(x, 'de baja')],
        ),
      ],
      if (pedir.isNotEmpty) ...[
        const SizedBox(height: 10),
        _Plegable(
          titulo: 'Para volver a pedir (no cambia nada)', conteo: pedir.length, icono: Icons.shopping_cart_outlined,
          hijos: [for (final x in pedir) _fila(x, '')],
        ),
      ],
    ]);
  }

  Widget _caja({required Widget child, Color color = Colors.white, Color borde = CM.borde}) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borde, width: 1.5)),
        child: child,
      );

  Widget _totales(Map<String, dynamic> r) {
    final t = Map<String, dynamic>.from(r['totales'] as Map? ?? {});
    final unidos = _guardado ? 0 : _unidos;
    int n(String k) {
      final v = (t[k] as num?)?.toInt() ?? 0;
      return k == 'nuevos' || k == 'codigos_nuevos' ? v - unidos : v;
    }
    final chips = <(String, Color)>[
      if (n('separados') > 0) ('${n('separados')} productos → ${n('disenos')} diseños', CM.verdeOs),
      if (n('codigos_nuevos') > 0) ('${n('codigos_nuevos')} con código nuevo', CM.morado),
      if (n('con_diferencia') > 0) ('${n('con_diferencia')} no cuadran con el sistema', CM.ambar),
      if (n('encontrados') > 0) ('${n('encontrados')} agotados sí había', CM.turq),
      if (n('nuevos') > 0) ('${n('nuevos')} productos nuevos', CM.verdeOs),
      if (unidos > 0) ('$unidos se suman a uno que ya tienes', CM.turq),
      if (n('baja') > 0) ('${n('baja')} de baja', CM.rojo),
      if (n('pedir') > 0) ('${n('pedir')} para pedir', CM.gris),
    ];
    return _caja(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(_guardado ? 'Lo que se guardó' : 'Lo que va a cambiar en $_nombreTienda',
          style: cf(size: 15, w: FontWeight.w800)),
      if (chips.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (texto, color) in chips)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: color.withValues(alpha: .09), borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withValues(alpha: .35))),
              child: Text(texto, style: cf(size: 12, w: FontWeight.w800, color: color)),
            ),
        ]),
      ],
    ]));
  }

  Widget _lista({Key? key, required String titulo, required IconData icono, required Color color,
          required Color fondo, required Color borde, required List<String> items}) =>
      _Plegable(
        key: key,
        titulo: titulo, icono: icono, color: color, fondo: fondo, borde: borde,
        abierto: items.length <= 4 || color == CM.rojo,
        hijos: [
          for (final e in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('•  $e', style: cf(size: 12.5, color: CM.tinta, h: 1.4)),
            ),
        ],
      );

  Widget _diferencia(num d) {
    final (texto, color) = d == 0
        ? ('Cuadra', CM.verdeOs)
        : d > 0 ? ('Sobran ${_und(d)}', CM.ambar) : ('Faltan ${_und(-d)}', CM.rojo);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(8)),
      child: Text(texto, style: cf(size: 11.5, w: FontWeight.w800, color: color)),
    );
  }

  Widget _separado(Map<String, dynamic> x) {
    final disenos = [for (final d in (x['disenos'] as List)) Map<String, dynamic>.from(d as Map)];
    final cod = '${x['codigo'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
          Text('${x['nombre']}', style: cf(size: 14, w: FontWeight.w800)),
          Text([if (cod.isNotEmpty) 'código $cod', pesosCO((x['precio'] as num).toDouble())].join(' · '),
              style: cf(size: 12, color: CM.gris2)),
          _diferencia(x['diferencia'] as num),
        ]),
        const SizedBox(height: 2),
        Text('El sistema decía ${_und(x['habia'] as num)}; contaron ${_und(x['contado'] as num)}.',
            style: cf(size: 12, color: CM.gris)),
        if (x['convierte'] != true)
          Text('Tiene unidades en otra tienda: allá queda igual; aquí queda en 0 y los diseños salen nuevos.',
              style: cf(size: 11.5, color: CM.ambar, w: FontWeight.w600)),
        const SizedBox(height: 6),
        for (final d in disenos) _diseno(d),
      ]),
    );
  }

  Widget _diseno(Map<String, dynamic> d) {
    final nuevo = d['codigo_nuevo'] == true;
    final cod = '${d['codigo'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(Icons.subdirectory_arrow_right_rounded, size: 18, color: CM.borde2),
        ),
        const SizedBox(width: 4),
        Expanded(child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 3, children: [
          Text('${d['nombre']}', style: cf(size: 13, w: FontWeight.w700)),
          Text('${_und(d['cantidad'] as num)} und · ${pesosCO((d['precio'] as num).toDouble())}',
              style: cf(size: 12, color: CM.gris)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
                color: (nuevo ? CM.morado : CM.verdeOs).withValues(alpha: .09), borderRadius: BorderRadius.circular(6)),
            child: Text(
              nuevo ? (cod.isEmpty ? 'código nuevo' : 'código nuevo $cod') : 'se queda con $cod',
              style: cf(size: 11, w: FontWeight.w800, color: nuevo ? CM.morado : CM.verdeOs),
            ),
          ),
        ])),
      ]),
    );
  }

  Widget _fila(Map<String, dynamic> x, String der) {
    final cod = '${x['codigo'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        Expanded(child: Text.rich(TextSpan(children: [
          TextSpan(text: '${x['nombre']}', style: cf(size: 13, w: FontWeight.w700)),
          TextSpan(text: '  ${[if (cod.isNotEmpty) cod, pesosCO((x['precio'] as num).toDouble())].join(' · ')}',
              style: cf(size: 12, color: CM.gris2)),
        ]))),
        if (der.isNotEmpty) Text(der, style: cf(size: 12.5, w: FontWeight.w800, color: CM.oscuro)),
      ]),
    );
  }

  Widget _nuevo(Map<String, dynamic> x) {
    final cod = '${x['codigo'] ?? ''}';
    final costo = (x['costo'] as num?)?.toDouble() ?? 0;
    final precio = (x['precio'] as num).toDouble();
    final gan = costo > 0 ? ((precio - costo) / costo * 100).round() : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        Expanded(child: Text.rich(TextSpan(children: [
          TextSpan(text: '${x['nombre']}', style: cf(size: 13, w: FontWeight.w700)),
          TextSpan(
            text: '  ${[
              if ('${x['categoria'] ?? ''}'.isNotEmpty) '${x['categoria']}',
              pesosCO(precio),
              if (gan != null) 'gana $gan %',
              if (x['unido_a'] is Map) 'se sumó a ${(x['unido_a'] as Map)['nombre']}'
              else cod.isEmpty ? 'código nuevo' : 'código $cod',
            ].join(' · ')}',
            style: cf(size: 12, color: CM.gris2),
          ),
        ]))),
        Text('${_und(x['cantidad'] as num)} und', style: cf(size: 12.5, w: FontWeight.w800, color: CM.oscuro)),
      ]),
    );
  }

  /// Un nuevo que se parece a uno que ya existe: «Es este» o «Es otro».
  Widget _nuevoParecido(Map<String, dynamic> x) {
    final fila = _filaExcel(x);
    final decidido = _decision.containsKey(fila);
    final elegido = _decision[fila];
    final precio = (x['precio'] as num).toDouble();
    final parecidos = [for (final p in (x['parecidos'] as List)) Map<String, dynamic>.from(p as Map)];
    Widget opcion(String texto, String detalle, bool sel, VoidCallback onTap, Key key) => InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(
              color: sel ? const Color(0xFFECFDF5) : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: sel ? CM.verdeOs : CM.borde, width: 1.5),
            ),
            child: Row(children: [
              Icon(sel ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  size: 18, color: sel ? CM.verdeOs : CM.gris2),
              const SizedBox(width: 8),
              Expanded(child: Text.rich(TextSpan(children: [
                TextSpan(text: texto, style: cf(size: 13, w: FontWeight.w700)),
                TextSpan(text: '  $detalle', style: cf(size: 12, color: CM.gris2)),
              ]))),
            ]),
          ),
        );
    return Container(
      key: Key('nuevo_parecido_$fila'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: decidido ? Colors.white : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: decidido ? CM.borde : const Color(0xFFFCD34D), width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text.rich(TextSpan(children: [
            TextSpan(text: '${x['nombre']}', style: cf(size: 13.5, w: FontWeight.w800)),
            TextSpan(text: '  ${pesosCO(precio)} · ${_und(x['cantidad'] as num)} und',
                style: cf(size: 12, color: CM.gris2)),
          ]))),
          if (!decidido) Text('¿Ya lo tienes?', style: cf(size: 12, w: FontWeight.w800, color: CM.ambar)),
        ]),
        for (final p in parecidos)
          opcion(
            'Es este: ${p['nombre']}',
            [
              pesosCO((p['precio'] as num).toDouble()),
              if ('${p['codigo'] ?? ''}'.isNotEmpty) 'código ${p['codigo']}',
              '${_und(p['en_tienda'] as num)} und aquí',
              if ((p['en_otras'] as num) > 0) '${_und(p['en_otras'] as num)} en otras',
              if ((p['precio'] as num).toDouble() != precio) 'se queda con su precio',
            ].join(' · '),
            elegido == p['id'],
            () => setState(() => _decision[fila] = p['id'] as int),
            Key('unir_${fila}_${p['id']}'),
          ),
        opcion('Es otro: crear nuevo', 'con código nuevo', decidido && elegido == null,
            () => setState(() => _decision[fila] = null), Key('crear_$fila')),
      ]),
    );
  }

  Widget _etiquetas(List<Map<String, dynamic>> l) {
    final total = l.fold<num>(0, (a, x) => a + (x['cantidad'] as num));
    return _Plegable(
      key: const Key('sec_etiquetas'),
      titulo: 'Ponles etiqueta nueva: ${l.length} productos, ${_und(total)} etiquetas',
      icono: Icons.sell_outlined, color: CM.morado,
      fondo: const Color(0xFFF5F3FF), borde: const Color(0xFFDDD6FE),
      abierto: true,
      hijos: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('Sin la etiqueta nueva, al escanear la vieja sale otro producto. Imprímelas con el botón «Etiquetas por imprimir» de arriba.',
              style: cf(size: 12, color: CM.gris, h: 1.35)),
        ),
        for (final x in l)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Expanded(child: Text('${x['nombre']}', style: cf(size: 13, w: FontWeight.w700))),
              Text('${x['codigo']}', style: cf(size: 12.5, w: FontWeight.w800, color: CM.morado)),
              const SizedBox(width: 12),
              SizedBox(width: 70, child: Text(pesosCO((x['precio'] as num).toDouble()), textAlign: TextAlign.right,
                  style: cf(size: 12, color: CM.gris))),
              SizedBox(width: 60, child: Text('×${_und(x['cantidad'] as num)}', textAlign: TextAlign.right,
                  style: cf(size: 12.5, w: FontWeight.w800))),
            ]),
          ),
      ],
    );
  }

  // ── Pie: guardar ─────────────────────────────────────────

  Widget? _pie() {
    final r = _rev;
    if (r == null || _guardado) return null;
    final puede = r['puede_guardar'] == true;
    final errores = (r['errores'] as List? ?? const []).length;
    final falta = _porDecidir;
    final motivo = errores > 0
        ? 'Hay $errores ${errores == 1 ? 'error' : 'errores'}: corrígelos en el Excel y vuelve a subirla.'
        : !puede
            ? 'No hay cambios para guardar.'
            : falta > 0
                ? 'Falta decidir $falta ${falta == 1 ? 'producto que se parece' : 'productos que se parecen'} a otro (en «Productos nuevos»).'
                : 'Revisa la lista y guarda.';
    return Container(
      decoration: const BoxDecoration(color: CM.oscuro),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
      child: SafeArea(
        top: false,
        child: Row(children: [
          Expanded(child: Text(motivo, key: const Key('motivo_pie'), style: cf(size: 13, w: FontWeight.w600,
              color: errores > 0 ? const Color(0xFFFECDD3) : falta > 0 ? const Color(0xFFFDE68A) : Colors.white))),
          const SizedBox(width: 12),
          FilledButton.icon(
            key: const Key('guardar'),
            onPressed: puede && falta == 0 && !_guardando ? _confirmarGuardar : null,
            icon: _guardando
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_rounded, size: 18),
            label: Text(_guardando ? 'Guardando…' : 'Guardar cambios',
                style: cf(size: 14, w: FontWeight.w800, color: Colors.white)),
            style: FilledButton.styleFrom(
              backgroundColor: CM.verde,
              disabledBackgroundColor: Colors.white24,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Sección que se abre y se cierra, con el título y cuántos hay.
class _Plegable extends StatefulWidget {
  final String titulo;
  final int? conteo;
  final IconData icono;
  final Color color, fondo, borde;
  final bool abierto;
  final List<Widget> hijos;
  const _Plegable({
    super.key,
    required this.titulo,
    required this.icono,
    required this.hijos,
    this.conteo,
    this.color = CM.verdeOs,
    this.fondo = Colors.white,
    this.borde = CM.borde,
    this.abierto = false,
  });

  @override
  State<_Plegable> createState() => _PlegableState();
}

class _PlegableState extends State<_Plegable> {
  late bool _abierto = widget.abierto;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: widget.fondo, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: widget.borde, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _abierto = !_abierto),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
              child: Row(children: [
                Icon(widget.icono, size: 19, color: widget.color),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  widget.conteo == null ? widget.titulo : '${widget.titulo} (${widget.conteo})',
                  style: cf(size: 14, w: FontWeight.w800, color: widget.color == CM.verdeOs ? CM.tinta : widget.color),
                )),
                Icon(_abierto ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: CM.gris2),
              ]),
            ),
          ),
          if (_abierto)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.hijos),
            ),
        ]),
      );
}
