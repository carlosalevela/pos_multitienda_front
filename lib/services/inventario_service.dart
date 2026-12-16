// lib/services/inventario_service.dart

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../core/api_client.dart';
import '../models/producto.dart';

class InventarioService {

  // ── Helper extractor de errores ────────────────────────
  String _extractError(DioException e, String fallback) {
    final data = e.response?.data;
    if (data == null) return fallback;
    if (data is Map) {
      if (data.containsKey('detail')) return data['detail'].toString();
      if (data.containsKey('error'))  return data['error'].toString();
      final msgs = data.values
          .expand((v) => v is List ? v : [v])
          .join(', ');
      return msgs.isNotEmpty ? msgs : fallback;
    }
    return fallback;
  }

  // ── Productos ──────────────────────────────────────────

  /// Devuelve {'success': bool, 'data': List<Producto>, 'error': String?}
  Future<Map<String, dynamic>> getProductos({
    String? q,
    int?    tiendaId,
    int?    categoriaId,
    String  activo = 'true',
    double? precioMin,
    double? precioMax,
    String? alerta,
  }) async {
    try {
      // El servidor entrega por páginas (100 por defecto). Antes se leía
      // solo la primera y, con más de 100 productos, el resto no aparecía
      // ni buscando. Se piden de a 500 y se siguen las páginas.
      final data = <dynamic>[];
      for (var pagina = 1; pagina <= 40; pagina++) {
        final response = await ApiClient.instance.get(
          '/productos/',
          queryParameters: {
            if (q != null && q.isNotEmpty) 'q': q,
            if (tiendaId    != null) 'tienda_id':  tiendaId.toString(),
            if (categoriaId != null) 'categoria':  categoriaId.toString(),
            if (precioMin   != null) 'precio_min': precioMin.toStringAsFixed(0),
            if (precioMax   != null) 'precio_max': precioMax.toStringAsFixed(0),
            if (alerta      != null) 'alerta':     alerta,
            'activo':    activo,
            'page_size': '500',
            'page':      pagina.toString(),
          },
        );
        final r = response.data;
        if (r is List) {
          data.addAll(r);
          break;
        }
        data.addAll((r['results'] as List?) ?? const []);
        if (r['next'] == null) break;
      }
      final productos = data.map((e) => Producto.fromJson(e)).toList();
      return {'success': true, 'data': productos};
    } on DioException catch (e) {
      debugPrint('❌ getProductos error: ${e.response?.data}');
      return {
        'success': false,
        'data': <Producto>[],
        'error': _extractError(e, 'Error al cargar productos'),
      };
    } catch (e) {
      debugPrint('❌ getProductos error: $e');
      return {
        'success': false,
        'data': <Producto>[],
        'error': 'Error inesperado al cargar productos',
      };
    }
  }

  Future<Map<String, dynamic>> crearProducto(
      Map<String, dynamic> data) async {
    try {
      // ✅ FIX: se eliminó ..remove('empresa') — el backend sí lo necesita
      final payload = Map<String, dynamic>.from(data);
      final response = await ApiClient.instance.post(
          '/productos/', data: payload);
      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al crear producto')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> editarProducto(
      int id, Map<String, dynamic> data) async {
    try {
      // ✅ FIX: se eliminó ..remove('empresa') — el backend sí lo necesita
      final payload = Map<String, dynamic>.from(data);
      final response = await ApiClient.instance.patch(
          '/productos/$id/', data: payload);
      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al editar producto')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> eliminarProducto(int id) async {
    try {
      final response = await ApiClient.instance.delete('/productos/$id/');
      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al desactivar producto')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> reactivarProducto(int id) async {
    try {
      final response = await ApiClient.instance.patch(
          '/productos/$id/reactivar/');
      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al reactivar producto')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  // ── Inventario ─────────────────────────────────────────

  /// Devuelve {'success': bool, 'data': List<Map<String,dynamic>>, 'error': String?}
  Future<Map<String, dynamic>> getInventario({
    int?    tiendaId,
    String? alerta,
    String  activo = 'true',
    String? q,
    int?    categoriaId,
    double? precioMin,
    double? precioMax,
    int?    productoId, // el stock de un producto en cada tienda
  }) async {
    try {
      final response = await ApiClient.instance.get(
        '/productos/inventario/',
        queryParameters: {
          if (tiendaId     != null) 'tienda_id':  tiendaId.toString(),
          if (productoId   != null) 'producto':   productoId.toString(),
          if (alerta       != null) 'alerta':      alerta,
          if (q != null && q.isNotEmpty) 'q':      q,
          if (categoriaId  != null) 'categoria':   categoriaId.toString(),
          if (precioMin    != null) 'precio_min':  precioMin.toStringAsFixed(0),
          if (precioMax    != null) 'precio_max':  precioMax.toStringAsFixed(0),
          'activo': activo,
        },
      );
      final List data = response.data is List
          ? response.data
          : response.data['results'] ?? [];
      return {'success': true, 'data': data.cast<Map<String, dynamic>>()};
    } on DioException catch (e) {
      debugPrint('❌ getInventario error: ${e.response?.data}');
      return {
        'success': false,
        'data': <Map<String, dynamic>>[],
        'error': _extractError(e, 'Error al cargar inventario'),
      };
    } catch (e) {
      debugPrint('❌ getInventario error: $e');
      return {
        'success': false,
        'data': <Map<String, dynamic>>[],
        'error': 'Error inesperado al cargar inventario',
      };
    }
  }

  // ── Búsqueda POS (para lector de barras y buscador rápido) ──

  /// Llama a /productos/buscar/?q=...&tienda_id=...
  /// El backend hace match exacto en codigo_barras y parcial en nombre.
  /// Retorna {'success': bool, 'data': List<Producto>, 'error': String?}
  Future<Map<String, dynamic>> buscarProductoPos({
    required String q,
    int? tiendaId,
  }) async {
    try {
      final response = await ApiClient.instance.get(
        '/productos/buscar/',
        queryParameters: {
          'q': q,
          if (tiendaId != null) 'tienda_id': tiendaId.toString(),
        },
      );
      final List data = response.data is List ? response.data : [];
      final productos = data.map((e) => Producto.fromJson(e)).toList();
      return {'success': true, 'data': productos};
    } on DioException catch (e) {
      return {
        'success': false,
        'data': <Producto>[],
        'error': _extractError(e, 'Error al buscar producto'),
      };
    } catch (e) {
      return {
        'success': false,
        'data': <Producto>[],
        'error': 'Error inesperado al buscar',
      };
    }
  }

  // ── Ajustar stock ──────────────────────────────────────

  Future<Map<String, dynamic>> ajustarStock({
    required int    productoId,
    required int    tiendaId,
    required double cantidad,
    required String tipo,       // "entrada" | "salida" | "ajuste"
    String?         observacion,
  }) async {
    try {
      final r = await ApiClient.instance.post(
        '/productos/$productoId/inventario/$tiendaId/ajustar/',
        data: {
          'tipo':     tipo,
          'cantidad': cantidad,
          if (observacion != null && observacion.isNotEmpty)
            'observacion': observacion,
        },
      );
      return {'success': true, 'data': r.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al ajustar stock')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  /// Mueve unidades de una tienda a otra (solo admin).
  Future<Map<String, dynamic>> transferirStock({
    required int    productoId,
    required int    origenId,
    required int    destinoId,
    required double cantidad,
    String          observacion = '',
  }) async {
    try {
      final r = await ApiClient.instance.post(
        '/productos/transferencias/',
        data: {
          'producto_id':       productoId,
          'tienda_origen_id':  origenId,
          'tienda_destino_id': destinoId,
          'cantidad':          cantidad,
          'observacion':       observacion,
        },
      );
      return {'success': true, 'data': r.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'No se pudo transferir')};
    } catch (e) {
      return {'success': false, 'error': 'No se pudo transferir'};
    }
  }

  // ── Categorías ─────────────────────────────────────────

  /// Devuelve {'success': bool, 'data': List<Map<String,dynamic>>, 'error': String?}
  Future<Map<String, dynamic>> getCategorias({int? tiendaId}) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/categorias/',
        queryParameters: {
          if (tiendaId != null) 'tienda_id': tiendaId.toString(),
        },
      );
      final List data = r.data is List ? r.data : r.data['results'] ?? [];
      return {'success': true, 'data': data.cast<Map<String, dynamic>>()};
    } on DioException catch (e) {
      debugPrint('❌ getCategorias error: ${e.response?.data}');
      return {
        'success': false,
        'data': <Map<String, dynamic>>[],
        'error': _extractError(e, 'Error al cargar categorías'),
      };
    } catch (e) {
      debugPrint('❌ getCategorias error: $e');
      return {
        'success': false,
        'data': <Map<String, dynamic>>[],
        'error': 'Error inesperado al cargar categorías',
      };
    }
  }

  // ── Importar productos batch (JSON) ───────────────────

  Future<Map<String, dynamic>> importarProductos({
    required List<Map<String, dynamic>> productos,
    required int  tiendaId,
    int? empresaId,
  }) async {
    try {
      final response = await ApiClient.instance.post(
        '/productos/importar/',
        data: {
          'tienda_id': tiendaId,
          if (empresaId != null) 'empresa': empresaId,
          'productos': productos,
        },
      );
      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {
        'success': false,
        'error': _extractError(e, 'Error al importar productos'),
      };
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  // ── Dashboard KPIs ─────────────────────────────────────

  Future<Map<String, dynamic>> getDashboard({
    int? tiendaId,
    int? empresaId,
  }) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/dashboard/',
        queryParameters: {
          if (tiendaId  != null) 'tienda_id': tiendaId.toString(),
          if (empresaId != null) 'empresa':   empresaId.toString(),
        },
      );
      return {'success': true, 'data': r.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al cargar dashboard')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  // ── Top productos ──────────────────────────────────────

  Future<Map<String, dynamic>> getTopProductos({
    int? tiendaId,
    int  limite = 5,
    String? fechaIni, // yyyy-MM-dd: solo lo vendido desde ese día
  }) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/top-productos/',
        queryParameters: {
          'limite': limite.toString(),
          if (tiendaId != null) 'tienda_id': tiendaId.toString(),
          'fecha_ini': ?fechaIni,
        },
      );
      final List data = r.data is List ? r.data : [];
      return {'success': true, 'data': data.cast<Map<String, dynamic>>()};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al cargar top productos')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  // ── Kardex por producto ────────────────────────────────

  Future<Map<String, dynamic>> getMovimientosProducto({
    required int productoId,
    required int tiendaId,
    int? limite,
  }) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/$productoId/inventario/$tiendaId/movimientos/',
        queryParameters: {
          if (limite != null) 'limite': limite.toString(),
        },
      );
      final List data = r.data is List ? r.data : r.data['results'] ?? [];
      return {'success': true, 'data': data.cast<Map<String, dynamic>>()};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al cargar kardex')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  // ── Movimientos recientes ──────────────────────────────

  Future<Map<String, dynamic>> getMovimientosRecientes({
    int? tiendaId,
    int  limite = 8,
  }) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/movimientos/recientes/',
        queryParameters: {
          'limite': limite.toString(),
          if (tiendaId != null) 'tienda_id': tiendaId.toString(),
        },
      );
      final List data = r.data is List ? r.data : [];
      return {'success': true, 'data': data.cast<Map<String, dynamic>>()};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al cargar movimientos')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  // ── Exportar inventario a Excel ───────────────────────

  /// Cuántos productos entrarían en el Excel con cada opción
  /// (`todos`, `bajo`, `agotado`), con los mismos filtros que la descarga.
  /// Cada opción trae `{productos, valor, averias}`, y `hojas` trae
  /// `{danos, ajustes, llegadas}`: los movimientos de esas hojas.
  Future<Map<String, dynamic>> contarExportacion({
    int?   tiendaId,
    String activo = 'true',
    int?   empresaId,
    int?   categoriaId,
  }) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/inventario/exportar/',
        queryParameters: {
          if (tiendaId    != null) 'tienda_id': tiendaId.toString(),
          if (empresaId   != null) 'empresa':   empresaId.toString(),
          if (categoriaId != null) 'categoria': categoriaId.toString(),
          'activo': activo,
          'conteo': '1',
        },
      );
      return {'success': true, 'data': Map<String, dynamic>.from(r.data as Map)};
    } on DioException catch (e) {
      return {
        'success': false,
        'error': _extractError(e, 'No se pudo contar los productos'),
      };
    } catch (e) {
      return {'success': false, 'error': 'No se pudo contar los productos'};
    }
  }

  Future<Map<String, dynamic>> exportarInventario({
    int?    tiendaId,
    String  activo = 'true',
    int?    empresaId,
    String? alerta,      // null | 'bajo' | 'agotado'
    int?    categoriaId,
    /// Hojas extra además de Inventario: 'averias', 'danos', 'ajustes', 'llegadas'.
    /// null = todas (como siempre).
    Set<String>? hojas,
  }) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/inventario/exportar/',
        queryParameters: {
          if (tiendaId    != null) 'tienda_id': tiendaId.toString(),
          if (empresaId   != null) 'empresa':   empresaId.toString(),
          if (alerta      != null) 'alerta':    alerta,
          if (categoriaId != null) 'categoria': categoriaId.toString(),
          if (hojas       != null) 'hojas':     hojas.join(','),
          'activo': activo,
        },
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      return {'success': true, 'bytes': r.data as List<int>};
    } on DioException catch (e) {
      return {
        'success': false,
        'error': _extractError(e, 'Error al exportar inventario'),
      };
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado al exportar'};
    }
  }

  // ── Cuadre de inventario contra ventas ─────────────────

  /// Cuadre de una tienda desde [desde] (AAAA-MM-DD; null = esta semana).
  /// Solo admin y superadmin.
  Future<Map<String, dynamic>> getCuadre({
    required int tiendaId,
    String? desde,
  }) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/inventario/cuadre/',
        queryParameters: {
          'tienda_id': tiendaId.toString(),
          if (desde != null) 'desde': desde,
        },
        options: Options(receiveTimeout: const Duration(seconds: 60)),
      );
      return {'success': true, 'data': Map<String, dynamic>.from(r.data as Map)};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'No se pudo hacer el cuadre')};
    } catch (e) {
      return {'success': false, 'error': 'No se pudo hacer el cuadre'};
    }
  }

  /// Excel del cuadre. [hojas]: 'stock', 'ventas', 'revisar' (el resumen
  /// va siempre).
  Future<Map<String, dynamic>> exportarCuadre({
    required int tiendaId,
    String? desde,
    Set<String>? hojas,
    bool soloDiferencias = false,
  }) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/inventario/cuadre/exportar/',
        queryParameters: {
          'tienda_id': tiendaId.toString(),
          if (desde != null) 'desde': desde,
          if (hojas != null) 'hojas': hojas.join(','),
          if (soloDiferencias) 'solo_diferencias': '1',
        },
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
      return {'success': true, 'bytes': r.data as List<int>};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'No se pudo exportar el cuadre')};
    } catch (e) {
      return {'success': false, 'error': 'No se pudo exportar el cuadre'};
    }
  }

  // ── Averías ────────────────────────────────────────────

  Future<Map<String, dynamic>> getAverias({int? tiendaId}) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/averias/',
        queryParameters: {
          if (tiendaId != null) 'tienda_id': tiendaId.toString(),
        },
      );
      final List data = r.data is List ? r.data : r.data['results'] ?? [];
      return {'success': true, 'data': data.cast<Map<String, dynamic>>()};
    } on DioException catch (e) {
      debugPrint('❌ getAverias error: ${e.response?.data}');
      return {
        'success': false,
        'data': <Map<String, dynamic>>[],
        'error': _extractError(e, 'Error al cargar averías'),
      };
    } catch (e) {
      return {'success': false, 'data': <Map<String, dynamic>>[], 'error': 'Error inesperado'};
    }
  }

  Future<Map<String, dynamic>> recuperarAveria({
    required int    productoId,
    required int    tiendaId,
    required String accion,     // "recuperar" | "descartar"
    required double cantidad,
  }) async {
    try {
      final r = await ApiClient.instance.post(
        '/productos/$productoId/inventario/$tiendaId/recuperar-averia/',
        data: {'accion': accion, 'cantidad': cantidad},
      );
      return {'success': true, 'data': r.data};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'Error al procesar avería')};
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  // ── Importar productos desde archivo Excel ─────────────

  Future<Map<String, dynamic>> importarProductosExcel({
    required List<int> fileBytes,
    required String    fileName,
    required int       tiendaId,
    int? empresaId,
  }) async {
    try {
      final formData = FormData.fromMap({
        'tienda_id': tiendaId.toString(),
        if (empresaId != null) 'empresa': empresaId.toString(),
        'archivo': MultipartFile.fromBytes(
          fileBytes,
          filename: fileName,
        ),
      });
      final response = await ApiClient.instance.post(
        '/productos/importar/',
        data: formData,
      );
      return {'success': true, 'data': response.data};
    } on DioException catch (e) {
      return {
        'success': false,
        'error': _extractError(e, 'Error al importar Excel'),
      };
    } catch (e) {
      return {'success': false, 'error': 'Error inesperado'};
    }
  }

  // ── Plantilla para reorganizar (separar por diseño) ────

  /// El Excel para llenar en la tienda. Solo admin.
  Future<Map<String, dynamic>> descargarPlantillaReorganizar(int tiendaId) async {
    try {
      final r = await ApiClient.instance.get(
        '/productos/plantilla-reorganizar/',
        queryParameters: {'tienda_id': tiendaId.toString()},
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
      return {'success': true, 'bytes': r.data as List<int>};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'No se pudo descargar la plantilla')};
    } catch (_) {
      return {'success': false, 'error': 'No se pudo descargar la plantilla'};
    }
  }

  /// Sube la plantilla llena. [aplicar] false = solo dice qué va a cambiar.
  /// Si la plantilla tiene errores, el servidor responde 400 con la misma
  /// revisión: se devuelve en 'data' para mostrarlos.
  Future<Map<String, dynamic>> subirPlantillaReorganizar({
    required int       tiendaId,
    required List<int> fileBytes,
    required String    fileName,
    required bool      aplicar,
    Map<String, int>   unir = const {},
  }) async {
    try {
      final r = await ApiClient.instance.post(
        '/productos/plantilla-reorganizar/',
        data: FormData.fromMap({
          'tienda_id': tiendaId.toString(),
          'aplicar':   aplicar ? '1' : '0',
          if (unir.isNotEmpty) 'unir': jsonEncode(unir),
          'archivo':   MultipartFile.fromBytes(fileBytes, filename: fileName),
        }),
        options: Options(receiveTimeout: const Duration(seconds: 120)),
      );
      return {'success': true, 'data': Map<String, dynamic>.from(r.data as Map)};
    } on DioException catch (e) {
      final d = e.response?.data;
      return {
        'success': false,
        'error': _extractError(e, 'No se pudo revisar la plantilla'),
        if (d is Map && d['errores'] is List) 'data': Map<String, dynamic>.from(d),
      };
    } catch (_) {
      return {'success': false, 'error': 'No se pudo revisar la plantilla'};
    }
  }

  // ── Reorganizar desde la app (solo admin) ──────────────

  /// Productos agrupados por código, con las unidades de cada tienda.
  Future<Map<String, dynamic>> cargarReorganizar() async {
    try {
      final r = await ApiClient.instance.get('/productos/reorganizar/',
          options: Options(receiveTimeout: const Duration(seconds: 60)));
      return {'success': true, 'data': Map<String, dynamic>.from(r.data as Map)};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'No se pudo cargar el inventario')};
    } catch (_) {
      return {'success': false, 'error': 'No se pudo cargar el inventario'};
    }
  }

  /// [ruta]: 'separar', 'codigo-propio', 'unir' o 'baja'.
  Future<Map<String, dynamic>> accionReorganizar(String ruta, Map<String, dynamic> cuerpo) async {
    try {
      final r = await ApiClient.instance.post('/productos/reorganizar/$ruta/', data: cuerpo);
      return {'success': true, 'data': Map<String, dynamic>.from(r.data as Map)};
    } on DioException catch (e) {
      return {'success': false, 'error': _extractError(e, 'No se pudo guardar')};
    } catch (_) {
      return {'success': false, 'error': 'No se pudo guardar'};
    }
  }
}
