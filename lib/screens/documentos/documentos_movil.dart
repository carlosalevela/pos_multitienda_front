// Documentos en el celular: los PDF guardados (recibos, separados, abonos,
// cambios, cierres, registros, compras, cotizaciones), con nombres claros,
// por día, buscador y filtros por tipo.
//   • "Todos los equipos": lo que quedó en el servidor (desde cualquier caja).
//   • "Este teléfono": lo guardado aquí (sirve sin internet).
// Cada fila se comparte con un toque (WhatsApp, correo…). Al abrirla se ven
// todas las páginas con zoom, y se puede compartir, imprimir o guardar aquí.
// Los errores dicen qué pasó (sin conexión, sesión vencida, servidor) en vez
// de un "no se pudo" para todo.

import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/api_client.dart';
import '../../services/documento_service.dart';
import '../clientes/widgets/clientes_movil.dart' show CM, cf;

// ── Nombres claros ────────────────────────────────────────────

/// "cierre_cierre_78_2026-11-21_TIENDA.pdf" → "Cierre de caja · turno #78".
String nombreDocumento(String tipo, String nombre) {
  final n = nombre.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
  String? g(String re) => RegExp(re, caseSensitive: false).firstMatch(n)?.group(1);
  switch (tipo) {
    case 'cierre':
      final t = g(r'(?:cierre_)+(\d+)');
      return t != null ? 'Cierre de caja · turno #$t' : 'Cierre de caja';
    case 'formato':
      final t = g(r'formato_(\d+)');
      return t != null ? 'Registro diario · turno #$t' : 'Registro diario';
    case 'venta':
      return 'Recibo ${g(r'venta_(.+)$') ?? n}';
    case 'separado':
      return 'Separado ${g(r'separado_(.+)$') ?? n}';
    case 'abono':
      final s = g(r'abono_(\d+)');
      return s != null ? 'Abono · separado SEP-$s' : 'Abono';
    case 'devolucion':
      return 'Cambio o devolución ${g(r'devolucion_(.+)$') ?? n}';
    case 'compra':
      return 'Orden de compra ${g(r'OC_(.+)$') ?? n}';
    case 'recepcion':
      return 'Recepción de compra ${g(r'recepcion_(.+)$') ?? n}';
    case 'cotizacion':
      return 'Cotización ${g(r'cotizacion_(.+)$') ?? n}';
    case 'reporte':
      return 'Reporte ${(g(r'reporte_(.+)$') ?? n).replaceAll('_', ' ')}';
    case 'inventario':
      return 'Inventario ${(g(r'inventario_(.+)$') ?? n).replaceAll('_', ' ')}';
    default:
      return n.replaceAll('_', ' ');
  }
}

/// Nombre corto (chips) y largo (hoja "Más") de cada tipo.
const tiposDocumento = <String, (String, String)>{
  'cierre': ('Cierres', 'Cierres de caja'),
  'venta': ('Ventas', 'Recibos de venta'),
  'separado': ('Separados', 'Separados'),
  'abono': ('Abonos', 'Abonos a separados'),
  'devolucion': ('Cambios', 'Cambios y devoluciones'),
  'formato': ('Registros', 'Registros diarios'),
  'cotizacion': ('Cotizaciones', 'Cotizaciones'),
  'compra': ('Compras', 'Órdenes de compra'),
  'recepcion': ('Recepciones', 'Recepciones de compra'),
  'reporte': ('Reportes', 'Reportes'),
  'inventario': ('Inventario', 'Inventarios'),
};

(Color, Color, IconData) estiloTipo(String t) => switch (t) {
      'cierre' => (const Color(0xFFECFDF5), CM.verdeOs, Icons.point_of_sale_rounded),
      'formato' => (const Color(0xFFE0F2FE), const Color(0xFF0369A1), Icons.table_chart_outlined),
      'venta' => (const Color(0xFFFEF3C7), CM.ambar, Icons.receipt_long_outlined),
      'separado' || 'abono' => (const Color(0xFFF3E8FF), const Color(0xFF7C3AED), Icons.schedule_rounded),
      'devolucion' => (const Color(0xFFFFE4E6), CM.rojo, Icons.swap_horiz_rounded),
      'compra' || 'recepcion' => (const Color(0xFFE0E7FF), const Color(0xFF4F46E5), Icons.local_shipping_outlined),
      'cotizacion' => (const Color(0xFFCCFBF1), CM.turq, Icons.request_quote_outlined),
      _ => (const Color(0xFFF1F5F9), CM.gris, Icons.description_outlined),
    };

String _tipoDeLocal(TipoDocumento t) => switch (t) {
      TipoDocumento.venta => 'venta',
      TipoDocumento.separado => 'separado',
      TipoDocumento.abono => 'abono',
      TipoDocumento.cierre => 'cierre',
      TipoDocumento.devolucion => 'devolucion',
      TipoDocumento.reporte => 'reporte',
      TipoDocumento.inventario => 'inventario',
      TipoDocumento.compra => 'compra',
      TipoDocumento.recepcion => 'recepcion',
      TipoDocumento.formato => 'formato',
      TipoDocumento.cotizacion => 'cotizacion',
    };

/// Un documento de la lista (del servidor o de este teléfono).
class DocItem {
  final String tipo, nombre, quien, tienda;
  final DateTime fecha;
  final int kb;
  final int? id;        // del servidor
  final File? archivo;  // de este teléfono
  const DocItem({required this.tipo, required this.nombre, required this.fecha, this.quien = '',
      this.tienda = '', this.kb = 0, this.id, this.archivo});

  String get titulo => nombreDocumento(tipo, nombre);
  String get clave => id != null ? 's$id' : 'l${archivo?.path}';
}

// ── Buscar ────────────────────────────────────────────────────

const _sinTilde = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n'};

/// Texto para comparar: minúsculas, sin tildes, sin "#" y sin ceros a la
/// izquierda en los números ("FAC-000038" = "fac-38", "turno #78" = "turno 78").
/// Devuelve también de qué posición del original salió cada letra, para
/// resaltar lo encontrado.
(String, List<int>) normalizar(String s) {
  final b = StringBuffer();
  final pos = <int>[];
  final low = s.toLowerCase();
  for (var i = 0; i < low.length; i++) {
    final c = low[i];
    if (c == '#') continue;
    final digito = RegExp(r'\d').hasMatch(c);
    final previoDigito = b.isNotEmpty && RegExp(r'\d').hasMatch(b.toString()[b.length - 1]);
    final sigueDigito = i + 1 < low.length && RegExp(r'\d').hasMatch(low[i + 1]);
    if (c == '0' && !previoDigito && sigueDigito) continue;  // cero a la izquierda
    if (!digito && c.trim().isEmpty && b.isNotEmpty && b.toString().endsWith(' ')) continue;
    b.write(_sinTilde[c] ?? (c.trim().isEmpty ? ' ' : c));
    pos.add(i);
  }
  return (b.toString(), pos);
}

bool coincide(DocItem d, String q) {
  final nq = normalizar(q.trim()).$1;
  if (nq.isEmpty) return true;
  return normalizar([d.titulo, d.quien, d.tienda, d.nombre].join(' ')).$1.contains(nq);
}

const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _meses = ['', 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
String _hora(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

/// Qué pasó, dicho para la persona.
String mensajeError(Object e) {
  if (e is DioException) {
    final c = e.response?.statusCode;
    if (c == null) {
      return switch (e.type) {
        DioExceptionType.connectionTimeout || DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout => 'El servidor tardó demasiado en responder.',
        _ => 'Sin conexión con el servidor.',
      };
    }
    if (c == 401) return 'La sesión venció. Vuelve a entrar.';
    if (c == 403) return 'No tienes permiso para ver este documento.';
    if (c == 404) return 'El documento ya no está en el servidor.';
    if (c >= 500) return 'El servidor tuvo un error ($c). Intenta en un momento.';
    return 'El servidor no lo aceptó ($c).';
  }
  if (e is FileSystemException) return 'No se pudo leer el archivo en este teléfono.';
  if (e is FormatException) return e.message;
  return 'No se pudo abrir el documento.';
}

/// Lista de documentos (el cajón del servidor manda de a 200).
const porPagina = 200;

class DocumentosMovil extends StatefulWidget {
  /// Para pruebas: la lista del teléfono sin tocar el disco.
  final Future<List<DocItem>> Function()? cargarLocal;
  const DocumentosMovil({super.key, this.cargarLocal});
  @override
  State<DocumentosMovil> createState() => _DocumentosMovilState();
}

class _DocumentosMovilState extends State<DocumentosMovil> {
  int _origen = 0;   // 0 = todos los equipos (servidor), 1 = este teléfono
  String? _tipo;
  String _q = '';
  final _buscador = TextEditingController();
  List<DocItem>? _servidor, _local;
  String? _errorServidor, _errorLocal;
  bool _hayMas = false, _cargandoMas = false;
  final _compartiendo = <String>{};
  int _turno = 0;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) _cargar();
    });
  }

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  Future<void> _cargar() => _origen == 0 ? _cargarServidor() : _cargarLocal();

  static List<DocItem> _deJson(dynamic data) {
    if (data is! List) throw const FormatException('El servidor respondió algo que no es la lista.');
    return [
      for (final j in data.whereType<Map>())
        DocItem(
          tipo: '${j['tipo']}', nombre: '${j['nombre']}',
          fecha: DateTime.tryParse('${j['fecha']}')?.toLocal() ?? DateTime.now(),
          quien: '${j['empleado_nombre'] ?? ''}'.replaceAll(RegExp(r'\s*\(.*\)$'), ''),
          tienda: '${j['tienda_nombre'] ?? ''}', kb: (j['size_kb'] as num?)?.toInt() ?? 0,
          id: (j['id'] as num?)?.toInt(),
        ),
    ];
  }

  Future<void> _cargarServidor() async {
    final t = ++_turno;
    setState(() { _errorServidor = null; _servidor = null; });
    try {
      final r = await ApiClient.instance.get('/documentos/');
      final l = _deJson(r.data);
      if (mounted && t == _turno) setState(() { _servidor = l; _hayMas = l.length >= porPagina; });
    } catch (e) {
      if (mounted && t == _turno) setState(() => _errorServidor = mensajeError(e));
    }
  }

  /// Los anteriores al último que se ve (antes solo se veían los 200 más nuevos).
  Future<void> _verMasAntiguos() async {
    final l = _servidor;
    if (l == null || l.isEmpty || _cargandoMas) return;
    setState(() => _cargandoMas = true);
    try {
      final r = await ApiClient.instance.get('/documentos/',
          queryParameters: {'antes': l.last.fecha.toUtc().toIso8601String()});
      final mas = _deJson(r.data);
      final ya = {for (final d in l) d.clave};
      if (mounted) {
        setState(() {
          _servidor = [...l, for (final d in mas) if (!ya.contains(d.clave)) d];
          _hayMas = mas.length >= porPagina;
        });
      }
    } catch (e) {
      if (mounted) _aviso(mensajeError(e), error: true);
    } finally {
      if (mounted) setState(() => _cargandoMas = false);
    }
  }

  Future<void> _cargarLocal() async {
    setState(() { _local = null; _errorLocal = null; });
    try {
      List<DocItem> l;
      if (widget.cargarLocal != null) {
        l = await widget.cargarLocal!();
      } else {
        final todos = await Future.wait(TipoDocumento.values.map((t) async {
          final out = <DocItem>[];
          for (final f in await DocumentoService.instance.listar(t)) {
            // Un archivo que se borra mientras se lee no tumba la lista.
            try {
              out.add(DocItem(tipo: _tipoDeLocal(t), nombre: f.uri.pathSegments.last,
                  fecha: f.lastModifiedSync(), kb: (f.lengthSync() / 1024).ceil(), archivo: f));
            } catch (_) {}
          }
          return out;
        }));
        l = todos.expand((x) => x).toList()..sort((a, b) => b.fecha.compareTo(a.fecha));
      }
      if (mounted) setState(() => _local = l);
    } catch (e) {
      // Antes un error aquí dejaba la ruedita girando para siempre.
      if (mounted) setState(() { _local = const []; _errorLocal = mensajeError(e); });
    }
  }

  void _aviso(String t, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(t, style: cf(size: 13, w: FontWeight.w600, color: Colors.white)),
        backgroundColor: error ? CM.rojo : CM.oscuro,
        behavior: SnackBarBehavior.floating,
      ));
  }

  Future<void> _compartir(DocItem d) async {
    if (_compartiendo.contains(d.clave)) return;
    setState(() => _compartiendo.add(d.clave));
    try {
      final b = await bytesDocumento(d);
      await Printing.sharePdf(bytes: b, filename: archivoDe(d));
    } catch (e) {
      if (mounted) _aviso(mensajeError(e), error: true);
    } finally {
      if (mounted) setState(() => _compartiendo.remove(d.clave));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = _origen == 0 ? _servidor : _local;
    final todos = lista ?? const <DocItem>[];
    final porTipo = <String, int>{};
    for (final d in todos) {
      porTipo[d.tipo] = (porTipo[d.tipo] ?? 0) + 1;
    }
    final ver = [for (final d in todos) if ((_tipo == null || d.tipo == _tipo) && coincide(d, _q)) d];
    final variasTiendas = todos.map((d) => d.tienda).where((t) => t.isNotEmpty).toSet().length > 1;
    // Los dos tipos con más documentos a la vista (con tres el último quedaba
    // cortado debajo de "Más" en un celular); el resto en "Más".
    final principales = (porTipo.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
        .take(2).map((e) => e.key).toList();
    if (_tipo != null && !principales.contains(_tipo)) principales.add(_tipo!);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(children: [
          _segmento(),
          const SizedBox(height: 9),
          _campoBuscar(),
          const SizedBox(height: 9),
          Row(children: [
            Expanded(child: SizedBox(
              height: 34,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                _chip(null, 'Todos', todos.length),
                for (final t in principales)
                  _chip(t, tiposDocumento[t]?.$1 ?? t, porTipo[t] ?? 0),
              ]),
            )),
            if (porTipo.length > 2) _botonMas(porTipo),
          ]),
        ]),
      ),
      Container(height: 1, color: CM.borde),
      if (_origen == 0) _avisoPendientes(),
      Expanded(child: ColoredBox(
        color: CM.fondo,
        child: RefreshIndicator(
          color: CM.verde,
          onRefresh: _cargar,
          child: _cuerpo(lista, ver, variasTiendas),
        ),
      )),
    ]);
  }

  /// Documentos de este equipo que aún no llegan al servidor (sin internet).
  Widget _avisoPendientes() => ValueListenableBuilder<int>(
        valueListenable: DocumentoService.instance.pendientes,
        builder: (_, n, _) {
          if (n == 0) return const SizedBox.shrink();
          return Container(
            color: const Color(0xFFFFFBEB),
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(children: [
              const Icon(Icons.cloud_upload_outlined, size: 18, color: CM.ambar),
              const SizedBox(width: 8),
              Expanded(child: Text(
                n == 1 ? '1 documento de este equipo aún no llega al servidor'
                    : '$n documentos de este equipo aún no llegan al servidor',
                style: cf(size: 12, w: FontWeight.w600, color: const Color(0xFF92400E)))),
              TextButton(
                onPressed: () async {
                  final quedan = await DocumentoService.instance.reintentarPendientes();
                  if (!mounted) return;
                  _aviso(quedan == 0 ? 'Listo, ya están en el servidor' : 'Siguen sin subir: revisa la conexión',
                      error: quedan > 0);
                  if (quedan == 0) _cargarServidor();
                },
                child: Text('Subir ahora', style: cf(size: 12.5, w: FontWeight.w800, color: CM.ambar)),
              ),
            ]),
          );
        },
      );

  Widget _cuerpo(List<DocItem>? lista, List<DocItem> ver, bool variasTiendas) {
    if (lista == null) {
      if (_origen == 0 && _errorServidor != null) {
        return _mensaje(Icons.cloud_off_rounded, _errorServidor!,
            'Los guardados en este equipo siguen en "Este teléfono".', boton: true);
      }
      return const Center(child: CircularProgressIndicator(color: CM.verde));
    }
    if (_origen == 1 && _errorLocal != null) {
      return _mensaje(Icons.folder_off_outlined, _errorLocal!, 'Revisa el permiso de archivos.', boton: true);
    }
    if (ver.isEmpty) {
      if (_q.trim().isNotEmpty) {
        return _mensaje(Icons.search_off_rounded, 'Nada con “${_q.trim()}”',
            _origen == 0 && _hayMas ? 'Puede estar entre los más antiguos: toca "Ver más antiguos" abajo de la lista sin buscar.'
                : 'Prueba con el número (FAC-38, SEP-24) o el turno.');
      }
      return _mensaje(Icons.folder_open_rounded, 'No hay documentos',
          _origen == 0 ? 'Los recibos, cierres y separados aparecen aquí al guardarse.'
              : 'Aquí quedan los documentos hechos desde este teléfono.');
    }
    final hijos = <Widget>[];
    if (_q.trim().isNotEmpty) {
      hijos.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: ver.length == 1 ? '1 documento' : '${ver.length} documentos',
              style: cf(size: 12, w: FontWeight.w800)),
          TextSpan(text: ' con “${_q.trim()}”', style: cf(size: 12, color: CM.gris)),
        ])),
      ));
    }
    final porDia = <DateTime, int>{};
    for (final d in ver) {
      final f = DateTime(d.fecha.year, d.fecha.month, d.fecha.day);
      porDia[f] = (porDia[f] ?? 0) + 1;
    }
    DateTime? dia;
    for (final d in ver) {
      final f = DateTime(d.fecha.year, d.fecha.month, d.fecha.day);
      if (f != dia) {
        dia = f;
        final hoy = DateTime.now();
        final esHoy = f == DateTime(hoy.year, hoy.month, hoy.day);
        final n = porDia[f]!;
        hijos.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Text(
              (esHoy ? 'HOY · ' : '') + '${_dias[f.weekday - 1]} ${f.day} de ${_meses[f.month]}'.toUpperCase(),
              style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs, ls: .6))),
            Text(n == 1 ? '1 documento' : '$n documentos', style: cf(size: 11, color: CM.gris2)),
          ]),
        ));
      }
      hijos.add(Padding(padding: const EdgeInsets.only(bottom: 6), child: _fila(d, variasTiendas)));
    }
    if (_origen == 0 && _hayMas && _q.trim().isEmpty && _tipo == null) {
      hijos.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: OutlinedButton(
          onPressed: _cargandoMas ? null : _verMasAntiguos,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            side: const BorderSide(color: CM.borde2, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _cargandoMas
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: CM.verde))
              : Text('Ver más antiguos', style: cf(size: 13, w: FontWeight.w700, color: CM.verdeOs)),
        ),
      ));
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      children: hijos,
    );
  }

  /// El título con lo buscado resaltado.
  Widget _titulo(DocItem d) {
    final estilo = cf(size: 13, w: FontWeight.w700);
    final q = normalizar(_q.trim()).$1;
    if (q.isEmpty) return Text(d.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: estilo);
    final (n, pos) = normalizar(d.titulo);
    final i = n.indexOf(q);
    if (i < 0) return Text(d.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: estilo);
    final a = pos[i], b = pos[i + q.length - 1] + 1;
    return Text.rich(TextSpan(style: estilo, children: [
      TextSpan(text: d.titulo.substring(0, a)),
      TextSpan(text: d.titulo.substring(a, b),
          style: estilo.copyWith(backgroundColor: const Color(0xFFFEF08A))),
      TextSpan(text: d.titulo.substring(b)),
    ]), maxLines: 1, overflow: TextOverflow.ellipsis);
  }

  Widget _fila(DocItem d, bool variasTiendas) {
    final (fondo, color, icono) = estiloTipo(d.tipo);
    final ocupado = _compartiendo.contains(d.clave);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => abrirDocumentoMovil(context, d),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 7, 7, 7),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CM.borde, width: 1.5)),
          child: Row(children: [
            Container(
              width: 38, height: 38, alignment: Alignment.center,
              decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10)),
              child: Icon(icono, size: 19, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _titulo(d),
              Text([
                if (d.quien.isNotEmpty) d.quien,
                if (variasTiendas && d.tienda.isNotEmpty) d.tienda,
                _hora(d.fecha),
              ].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 11, color: CM.gris2)),
            ])),
            const SizedBox(width: 6),
            SizedBox(
              width: 44, height: 44,
              child: Material(
                color: const Color(0xFFECFDF5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: CM.borde2)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: ocupado ? null : () => _compartir(d),
                  child: Tooltip(
                    message: 'Compartir ${d.titulo}',
                    child: Center(child: ocupado
                        ? const SizedBox(width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: CM.verdeOs))
                        : const Icon(Icons.ios_share_rounded, size: 19, color: CM.verdeOs)),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _segmento() => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          for (final (i, t) in ['Todos los equipos', 'Este teléfono'].indexed)
            Expanded(child: GestureDetector(
              onTap: () {
                setState(() { _origen = i; _tipo = null; });
                if ((i == 0 ? _servidor : _local) == null) _cargar();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: i == _origen ? CM.verde : Colors.transparent,
                    borderRadius: BorderRadius.circular(9)),
                child: Text(t, style: cf(size: 12, w: FontWeight.w700, color: i == _origen ? Colors.white : CM.verdeOs)),
              ),
            )),
        ]),
      );

  Widget _campoBuscar() => TextField(
        controller: _buscador,
        onChanged: (v) => setState(() => _q = v),
        textInputAction: TextInputAction.search,
        style: cf(size: 13.5),
        decoration: InputDecoration(
          hintText: 'Buscar: FAC-38, SEP-24, turno 70…',
          hintStyle: cf(size: 13, color: CM.gris2),
          prefixIcon: const Icon(Icons.search_rounded, size: 19, color: CM.gris2),
          suffixIcon: _q.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Borrar búsqueda',
                  icon: const Icon(Icons.close_rounded, size: 18, color: CM.gris2),
                  onPressed: () {
                    _buscador.clear();
                    setState(() => _q = '');
                  },
                ),
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: CM.borde, width: 1.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: CM.verde, width: 1.6)),
        ),
      );

  Widget _chip(String? tipo, String t, int n) {
    final on = _tipo == tipo;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => setState(() => _tipo = tipo),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? CM.verde : Colors.white, borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? CM.verde : CM.borde, width: 1.3)),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: t, style: cf(size: 11.5, w: FontWeight.w700, color: on ? Colors.white : const Color(0xFF334155))),
            TextSpan(text: '  $n', style: cf(size: 11, color: on ? const Color(0xD9FFFFFF) : CM.gris2)),
          ])),
        ),
      ),
    );
  }

  Widget _botonMas(Map<String, int> porTipo) => Padding(
        padding: const EdgeInsets.only(left: 2),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _hojaTipos(porTipo),
          child: Container(
            height: 34,
            padding: const EdgeInsets.fromLTRB(11, 0, 7, 0),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: CM.borde, width: 1.3)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Más', style: cf(size: 11.5, w: FontWeight.w700, color: const Color(0xFF334155))),
              const Icon(Icons.expand_more_rounded, size: 18, color: Color(0xFF334155)),
            ]),
          ),
        ),
      );

  Future<void> _hojaTipos(Map<String, int> porTipo) async {
    final total = porTipo.values.fold(0, (a, b) => a + b);
    Widget opcion(String? tipo, String t, int n) {
      final on = _tipo == tipo;
      final vacio = n == 0;
      final (fondo, color, icono) = estiloTipo(tipo ?? '');
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Opacity(
          opacity: vacio ? .5 : 1,
          child: Material(
            color: on ? const Color(0xFFECFDF5) : (vacio ? CM.fondo : Colors.white),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: on ? CM.verde : CM.borde, width: on ? 1.6 : 1.5)),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: vacio ? null : () {
                setState(() => _tipo = tipo);
                Navigator.pop(context);
              },
              child: SizedBox(
                height: 50,
                child: Row(children: [
                  const SizedBox(width: 12),
                  if (tipo != null) ...[
                    Container(width: 30, height: 30, alignment: Alignment.center,
                        decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(8)),
                        child: Icon(icono, size: 16, color: color)),
                    const SizedBox(width: 12),
                  ],
                  Expanded(child: Text(t, style: cf(size: 14, w: on ? FontWeight.w800 : FontWeight.w600,
                      color: on ? CM.oscuro : CM.tinta))),
                  Text('$n', style: cf(size: 13, w: FontWeight.w700, color: on ? CM.oscuro : CM.gris)),
                  const SizedBox(width: 14),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => SafeArea(child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .85),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
          Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: CM.borde2, borderRadius: BorderRadius.circular(2)))),
          Text('Ver solo…', style: cf(size: 16, w: FontWeight.w800)),
          Text('Tipos con documentos guardados', style: cf(size: 12, color: CM.gris)),
          const SizedBox(height: 10),
          opcion(null, 'Todos', total),
          for (final e in tiposDocumento.entries) opcion(e.key, e.value.$2, porTipo[e.key] ?? 0),
        ]),
      )),
    );
  }

  Widget _mensaje(IconData i, String t, String s, {bool boton = false}) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 26),
        children: [
          Icon(i, size: 40, color: CM.borde2),
          const SizedBox(height: 10),
          Text(t, textAlign: TextAlign.center, style: cf(size: 15, w: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(s, textAlign: TextAlign.center, style: cf(size: 12.5, color: CM.gris)),
          if (boton) ...[
            const SizedBox(height: 14),
            Center(child: FilledButton.icon(
              onPressed: _cargar,
              style: FilledButton.styleFrom(backgroundColor: CM.verde),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text('Reintentar', style: cf(size: 13, w: FontWeight.w700, color: Colors.white)),
            )),
          ],
        ],
      );
}

// ── Abrir un documento ────────────────────────────────────────

/// Para pruebas: los bytes sin servidor ni disco.
Future<Uint8List> Function(DocItem)? bytesDePrueba;

/// El PDF de un documento. Si lo que llega no es un PDF (archivo cortado, una
/// página de error) lo dice, en vez de mostrar una vista en blanco.
Future<Uint8List> bytesDocumento(DocItem d) async {
  Uint8List b;
  if (bytesDePrueba != null) {
    b = await bytesDePrueba!(d);
  } else if (d.archivo != null) {
    b = await d.archivo!.readAsBytes();
  } else {
    final r = await ApiClient.instance.get('/documentos/${d.id}/pdf/',
        options: Options(responseType: ResponseType.bytes));
    b = Uint8List.fromList(r.data as List<int>);
  }
  if (b.length < 5 || String.fromCharCodes(b.sublist(0, 4)) != '%PDF') {
    throw const FormatException('El archivo está dañado: no es un PDF.');
  }
  return b;
}

/// "Cierre de caja · turno #78" → "Cierre_de_caja_turno_78.pdf".
String archivoDe(DocItem d) =>
    '${d.titulo.replaceAll(RegExp(r'[\\/:*?"<>|#·]'), '').trim().replaceAll(RegExp(r'\s+'), '_')}.pdf';

Future<void> abrirDocumentoMovil(BuildContext context, DocItem d) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => HojaDocumento(doc: d),
    );

/// Páginas del PDF ya dibujadas y su tamaño en milímetros.
class _Paginas {
  final List<Uint8List> imagenes;
  final double anchoMm;
  const _Paginas(this.imagenes, this.anchoMm);
}

class HojaDocumento extends StatefulWidget {
  final DocItem doc;
  const HojaDocumento({super.key, required this.doc});
  @override
  State<HojaDocumento> createState() => _HojaDocumentoState();
}

class _HojaDocumentoState extends State<HojaDocumento> {
  static const _dpi = 110.0;
  static const _maxPaginas = 30;
  Uint8List? _bytes;
  _Paginas? _paginas;
  String? _error;
  int _pagina = 0;
  final _zoom = TransformationController();
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _abrir();
  }

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  Future<void> _abrir() async {
    setState(() { _error = null; _bytes = null; _paginas = null; });
    try {
      final b = await bytesDocumento(widget.doc);
      if (!mounted) return;
      setState(() => _bytes = b);
      final imgs = <Uint8List>[];
      double ancho = 0;
      await for (final p in Printing.raster(b, dpi: _dpi)) {
        if (ancho == 0) ancho = p.width / _dpi * 25.4;
        imgs.add(await p.toPng());
        if (imgs.length >= _maxPaginas) break;
      }
      if (imgs.isEmpty) throw const FormatException('El PDF no tiene páginas.');
      if (mounted) setState(() => _paginas = _Paginas(imgs, ancho));
    } catch (e) {
      if (mounted) setState(() => _error = mensajeError(e));
    }
  }

  void _escala(double f) {
    final actual = _zoom.value.getMaxScaleOnAxis();
    final nueva = (actual * f).clamp(1.0, 4.0);
    _zoom.value = Matrix4.identity()..scaleByDouble(nueva, nueva, 1, 1);
  }

  Future<void> _guardarAqui() async {
    final b = _bytes;
    if (b == null) return;
    setState(() => _guardando = true);
    try {
      await DocumentoService.instance.guardarSoloAqui(bytes: b, tipo: widget.doc.tipo, nombre: widget.doc.nombre);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Guardado en este teléfono', style: cf(size: 13, w: FontWeight.w600, color: Colors.white)),
          backgroundColor: CM.oscuro, behavior: SnackBarBehavior.floating));
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo guardar en este teléfono.');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  String get _formato {
    final mm = _paginas?.anchoMm ?? 0;
    if (mm == 0) return '';
    return mm < 100 ? 'Recibo ${mm.round()} mm' : 'Hoja carta';
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.doc;
    final f = d.fecha;
    final (fondo, color, icono) = estiloTipo(d.tipo);
    final n = _paginas?.imagenes.length ?? 0;
    final listo = _bytes != null && _error == null;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .92),
      child: SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(color: CM.borde2, borderRadius: BorderRadius.circular(2)))),
          Row(children: [
            Container(width: 40, height: 40, alignment: Alignment.center,
                decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(11)),
                child: Icon(icono, size: 20, color: color)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.titulo, maxLines: 2, overflow: TextOverflow.ellipsis, style: cf(size: 16, w: FontWeight.w800)),
              Text([
                '${_dias[f.weekday - 1][0].toUpperCase()}${_dias[f.weekday - 1].substring(1)} ${f.day} ${_meses[f.month].substring(0, 3)} · ${_hora(f)}',
                if (d.quien.isNotEmpty) d.quien,
              ].join(' · '), style: cf(size: 11.5, color: CM.gris)),
            ])),
            IconButton(
              tooltip: 'Cerrar',
              onPressed: () => Navigator.pop(context),
              style: IconButton.styleFrom(backgroundColor: const Color(0xFFECFDF5)),
              icon: const Icon(Icons.close_rounded, size: 18, color: CM.verdeOs),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (_formato.isNotEmpty) _dato('$_formato · ${n == 1 ? '1 página' : '$n páginas'}'),
            if (d.kb > 0) _dato('${d.kb} KB'),
            _dato(d.archivo != null ? 'En este teléfono' : 'Guardado en el servidor'),
          ]),
          const SizedBox(height: 10),
          Flexible(child: Container(
            constraints: const BoxConstraints(minHeight: 260),
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(16),
                border: Border.all(color: CM.borde, width: 1.5)),
            clipBehavior: Clip.antiAlias,
            child: _vista(),
          )),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: listo ? () => Printing.sharePdf(bytes: _bytes!, filename: archivoDe(d)) : null,
            style: FilledButton.styleFrom(
              backgroundColor: CM.verde, disabledBackgroundColor: CM.borde2,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.ios_share_rounded, size: 20, color: Colors.white),
            label: Text('Compartir · WhatsApp, correo…', style: cf(size: 15, w: FontWeight.w800, color: Colors.white)),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _accion(Icons.print_outlined, 'Imprimir', !listo ? null
                : () => Printing.layoutPdf(onLayout: (_) async => _bytes!, name: archivoDe(d)))),
            const SizedBox(width: 8),
            Expanded(child: d.archivo != null
                ? _accion(Icons.check_rounded, 'Ya está aquí', null)
                : _accion(Icons.download_rounded, _guardando ? 'Guardando…' : 'Guardar aquí',
                    !listo || _guardando ? null : _guardarAqui)),
          ]),
        ]),
      )),
    );
  }

  Widget _vista() {
    if (_error != null) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline_rounded, size: 34, color: CM.rojo),
          const SizedBox(height: 8),
          Text(_error!, textAlign: TextAlign.center, style: cf(size: 13.5, w: FontWeight.w700, color: CM.rojo)),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _abrir,
            icon: const Icon(Icons.refresh_rounded, size: 18, color: CM.verdeOs),
            label: Text('Reintentar', style: cf(size: 13, w: FontWeight.w700, color: CM.verdeOs)),
          ),
        ]),
      ));
    }
    final p = _paginas;
    if (p == null) return const Center(child: CircularProgressIndicator(color: CM.verde));
    return Stack(children: [
      PageView.builder(
        itemCount: p.imagenes.length,
        onPageChanged: (i) {
          _zoom.value = Matrix4.identity();
          setState(() => _pagina = i);
        },
        itemBuilder: (_, i) => InteractiveViewer(
          transformationController: i == _pagina ? _zoom : null,
          minScale: 1, maxScale: 4,
          child: Center(child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 54),
            child: Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4),
                  boxShadow: const [BoxShadow(color: Color(0x2E064E3B), blurRadius: 18, offset: Offset(0, 6))]),
              child: Image.memory(p.imagenes[i], fit: BoxFit.contain),
            ),
          )),
        ),
      ),
      Positioned(
        left: 12, bottom: 14,
        child: Text(p.imagenes.length > 1
            ? 'Página ${_pagina + 1} de ${p.imagenes.length} · desliza'
            : 'Pellizca para ampliar',
            style: cf(size: 11, w: FontWeight.w600, color: CM.verdeOs)),
      ),
      Positioned(
        right: 10, bottom: 10,
        child: Row(children: [
          _zoomBoton(Icons.remove_rounded, 'Alejar', () => _escala(1 / 1.5)),
          const SizedBox(width: 6),
          _zoomBoton(Icons.add_rounded, 'Acercar', () => _escala(1.5)),
        ]),
      ),
    ]);
  }

  Widget _zoomBoton(IconData i, String t, VoidCallback f) => SizedBox(
        width: 36, height: 36,
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: CM.borde2)),
          child: InkWell(borderRadius: BorderRadius.circular(10), onTap: f,
              child: Tooltip(message: t, child: Icon(i, size: 18, color: CM.verdeOs))),
        ),
      );

  Widget _dato(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(20),
            border: Border.all(color: CM.borde)),
        child: Text(t, style: cf(size: 11, w: FontWeight.w700, color: CM.verdeOs)),
      );

  Widget _accion(IconData i, String t, VoidCallback? f) => OutlinedButton.icon(
        onPressed: f,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          side: const BorderSide(color: CM.borde2, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        icon: Icon(i, size: 18, color: f == null ? CM.borde2 : CM.verdeOs),
        label: Text(t, style: cf(size: 13.5, w: FontWeight.w700, color: f == null ? CM.gris2 : CM.verdeOs)),
      );
}
