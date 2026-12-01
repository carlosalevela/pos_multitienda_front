// lib/services/documento_service.dart
//
// 1. Guarda PDFs localmente en Documents/POS_{tienda}/{tipo}/{año}/{mes}/
// 2. Los sube al backend en segundo plano para que admin/superadmin los vea
// 3. Si la subida falla (sin internet, servidor caído) la deja pendiente y la
//    reintenta después: antes ese documento nunca llegaba al servidor.

import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_client.dart';

enum TipoDocumento { venta, separado, abono, cierre, devolucion, reporte, inventario, compra, recepcion, formato, cotizacion }

class DocumentoService {
  DocumentoService._();
  static final DocumentoService instance = DocumentoService._();

  String _tiendaNombre = 'POS';
  int?   _tiendaId;

  /// Llamar al hacer login o al cargar la tienda activa.
  void setTienda(String nombre, {int? id}) {
    _tiendaNombre = _sanitizar(nombre.isEmpty ? 'POS' : nombre);
    _tiendaId     = id;
    _crearEstructura();
    reintentarPendientes();
  }

  /// Cuántos documentos están guardados aquí pero aún no llegan al servidor.
  final pendientes = ValueNotifier<int>(0);
  static const _clavePendientes = 'documentos_pendientes';
  bool _reintentando = false;

  Future<void> _crearEstructura() async {
    try {
      for (final tipo in TipoDocumento.values) {
        final dir = await _carpeta(tipo);
        if (!dir.existsSync()) await dir.create(recursive: true);
      }
    } catch (_) {}
  }

  // ── Guardar (local + subida al backend) ───────────────────

  Future<File> guardarVenta({required List<int> bytes, required String numeroFactura}) =>
      _guardar(bytes: bytes, tipo: TipoDocumento.venta, nombre: 'venta_$numeroFactura');

  Future<File> guardarSeparado({required List<int> bytes, required String numeroSeparado}) =>
      _guardar(bytes: bytes, tipo: TipoDocumento.separado, nombre: 'separado_$numeroSeparado');

  Future<File> guardarAbono({required List<int> bytes, required String referencia}) =>
      _guardar(bytes: bytes, tipo: TipoDocumento.abono, nombre: 'abono_$referencia');

  Future<File> guardarCierre({required List<int> bytes, required String referencia}) =>
      // La referencia ya puede traer "cierre_" (salía "cierre_cierre_78…").
      _guardar(bytes: bytes, tipo: TipoDocumento.cierre,
          nombre: referencia.startsWith('cierre_') ? referencia : 'cierre_$referencia');

  Future<File> guardarDevolucion({required List<int> bytes, required String referencia}) =>
      _guardar(bytes: bytes, tipo: TipoDocumento.devolucion, nombre: 'devolucion_$referencia');

  Future<File> guardarReporte({required List<int> bytes, required String nombre}) =>
      _guardar(bytes: bytes, tipo: TipoDocumento.reporte, nombre: 'reporte_$nombre');

  Future<File> guardarInventario({required List<int> bytes, required String nombre}) =>
      _guardar(bytes: bytes, tipo: TipoDocumento.inventario, nombre: 'inventario_$nombre');

  Future<File> guardarOrdenCompra({required List<int> bytes, required String numeroOrden}) =>
      _guardar(bytes: bytes, tipo: TipoDocumento.compra, nombre: 'OC_$numeroOrden');

  Future<File> guardarRecepcion({required List<int> bytes, required String numeroOrden}) =>
      _guardar(bytes: bytes, tipo: TipoDocumento.recepcion, nombre: 'recepcion_$numeroOrden');

  Future<File> guardarFormato({required List<int> bytes, required String referencia}) =>
      _guardar(bytes: bytes, tipo: TipoDocumento.formato, nombre: 'formato_$referencia');

  Future<File> guardarCotizacion({required List<int> bytes, required String numero}) =>
      _guardar(bytes: bytes, tipo: TipoDocumento.cotizacion, nombre: 'cotizacion_$numero');

  /// Copia en este teléfono de un documento que ya está en el servidor
  /// ("Guardar aquí"): no se vuelve a subir.
  Future<File> guardarSoloAqui({required List<int> bytes, required String tipo, required String nombre}) async {
    final t = TipoDocumento.values.firstWhere((x) => _tipoStr(x) == tipo, orElse: () => TipoDocumento.reporte);
    final dir = await _carpetaMes(t, DateTime.now());
    final limpio = _sanitizar(nombre.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), ''));
    final file = File('${dir.path}${Platform.pathSeparator}$limpio.pdf');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  // ── Listar local ───────────────────────────────────────────

  Future<List<File>> listar(TipoDocumento tipo) async {
    try {
      final dir = await _carpeta(tipo);
      if (!dir.existsSync()) return [];
      return dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.pdf'))
          .toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    } catch (_) {
      return [];
    }
  }

  Future<String> rutaRaiz() async {
    final docs = await getApplicationDocumentsDirectory();
    return '${docs.path}${Platform.pathSeparator}POS_$_tiendaNombre';
  }

  // ── Internos ────────────────────────────────────────────────

  Future<File> _guardar({
    required List<int>     bytes,
    required TipoDocumento tipo,
    required String        nombre,
  }) async {
    // 1. Guardar local
    final dir      = await _carpetaMes(tipo, DateTime.now());
    final fileName = '${_sanitizar(nombre)}.pdf';
    final file     = File('${dir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);

    // 2. Subir al backend en segundo plano (no bloquea UI)
    _subirOEncolar(ruta: file.path, bytes: bytes, tipo: _tipoStr(tipo), nombre: fileName);

    return file;
  }

  Future<void> _subirOEncolar({required String ruta, required List<int> bytes,
      required String tipo, required String nombre}) async {
    final tienda = _tiendaId;
    if (tienda == null) return;
    final r = await _subir(bytes: bytes, tipo: tipo, nombre: nombre, tienda: tienda);
    if (r == _Subida.reintentar) {
      await _encolar({'ruta': ruta, 'tipo': tipo, 'nombre': nombre, 'tienda': tienda});
    } else if (r == _Subida.ok && pendientes.value > 0) {
      reintentarPendientes();
    }
  }

  /// ok: quedó en el servidor. rechazada: el servidor dijo que no (no sirve
  /// reintentar). reintentar: sin conexión o error del servidor.
  Future<_Subida> _subir({required List<int> bytes, required String tipo,
      required String nombre, required int tienda}) async {
    try {
      final formData = FormData.fromMap({
        'tienda_id': tienda,
        'tipo':      tipo,
        'nombre':    nombre,
        'archivo':   MultipartFile.fromBytes(bytes, filename: nombre),
      });
      await ApiClient.instance.post('/documentos/subir/', data: formData);
      return _Subida.ok;
    } on DioException catch (e) {
      final c = e.response?.statusCode;
      if (c != null && c >= 400 && c < 500 && c != 401 && c != 408 && c != 429) {
        debugPrint('Documento rechazado ($c): $nombre ${e.response?.data}');
        return _Subida.rechazada;
      }
      return _Subida.reintentar;
    } catch (_) {
      return _Subida.reintentar;
    }
  }

  Future<List<Map<String, dynamic>>> _leerPendientes() async {
    try {
      final p = await SharedPreferences.getInstance();
      final l = jsonDecode(p.getString(_clavePendientes) ?? '[]') as List;
      return [for (final x in l) Map<String, dynamic>.from(x as Map)];
    } catch (_) {
      return [];
    }
  }

  Future<void> _escribirPendientes(List<Map<String, dynamic>> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_clavePendientes, jsonEncode(l));
    pendientes.value = l.length;
  }

  Future<void> _encolar(Map<String, dynamic> item) async {
    final l = await _leerPendientes();
    l.removeWhere((x) => x['ruta'] == item['ruta']);
    l.add(item);
    // Tope para que la lista no crezca sin fin si nunca hay conexión.
    await _escribirPendientes(l.length > 300 ? l.sublist(l.length - 300) : l);
  }

  /// Vuelve a subir lo que quedó pendiente. Se llama al entrar, después de
  /// una subida que sí funciona y desde Documentos ("Subir ahora").
  /// Devuelve cuántos quedan pendientes.
  Future<int> reintentarPendientes() async {
    if (_reintentando) return pendientes.value;
    _reintentando = true;
    try {
      final quedan = <Map<String, dynamic>>[];
      for (final x in await _leerPendientes()) {
        final f = File('${x['ruta']}');
        if (!f.existsSync()) continue;   // lo borraron: ya no hay qué subir
        final r = await _subir(bytes: await f.readAsBytes(), tipo: '${x['tipo']}',
            nombre: '${x['nombre']}', tienda: (x['tienda'] as num).toInt());
        if (r == _Subida.reintentar) quedan.add(x);
      }
      await _escribirPendientes(quedan);
      return quedan.length;
    } catch (_) {
      return pendientes.value;
    } finally {
      _reintentando = false;
    }
  }

  Future<Directory> _carpetaMes(TipoDocumento tipo, DateTime fecha) async {
    final base = await _carpeta(tipo);
    final sep  = Platform.pathSeparator;
    final mes  = Directory('${base.path}$sep${fecha.year}$sep${fecha.month.toString().padLeft(2, '0')}');
    await mes.create(recursive: true);
    return mes;
  }

  Future<Directory> _carpeta(TipoDocumento tipo) async {
    final docs = await getApplicationDocumentsDirectory();
    // Separador del sistema: con la barra de Windows fija, en Android todo
    // quedaba en una sola carpeta con barras dentro del nombre.
    final sep  = Platform.pathSeparator;
    return Directory('${docs.path}${sep}POS_$_tiendaNombre$sep${_nombreCarpeta(tipo)}');
  }

  String _nombreCarpeta(TipoDocumento tipo) => switch (tipo) {
    TipoDocumento.venta      => 'ventas',
    TipoDocumento.separado   => 'separados',
    TipoDocumento.abono      => 'abonos',
    TipoDocumento.cierre     => 'cierres',
    TipoDocumento.devolucion => 'devoluciones',
    TipoDocumento.reporte    => 'reportes',
    TipoDocumento.inventario => 'inventarios',
    TipoDocumento.compra     => 'compras',
    TipoDocumento.recepcion  => 'recepciones',
    TipoDocumento.formato    => 'formatos',
    TipoDocumento.cotizacion => 'cotizaciones',
  };

  String _tipoStr(TipoDocumento tipo) => switch (tipo) {
    TipoDocumento.venta      => 'venta',
    TipoDocumento.separado   => 'separado',
    TipoDocumento.abono      => 'abono',
    TipoDocumento.cierre     => 'cierre',
    TipoDocumento.devolucion => 'devolucion',
    TipoDocumento.reporte    => 'reporte',
    TipoDocumento.inventario => 'inventario',
    TipoDocumento.compra     => 'compra',
    TipoDocumento.recepcion  => 'recepcion',
    TipoDocumento.formato    => 'formato',
    TipoDocumento.cotizacion => 'cotizacion',
  };

  String _sanitizar(String s) =>
      s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
}

enum _Subida { ok, rechazada, reintentar }
