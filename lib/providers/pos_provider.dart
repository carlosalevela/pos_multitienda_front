// lib/providers/pos_provider.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/producto.dart';
import '../models/item_carrito.dart';
import '../services/inventario_service.dart';
import '../services/update_service.dart';
import '../services/venta_service.dart';

// ── Snapshot de un ticket parkado ─────────────────────────────
class TicketParkado {
  final List<ItemCarrito>  carrito;
  final String             metodoPago;
  final double             montoRecibido;
  final double             descuento;
  final int                numero;
  final double             mixtoEfectivo;
  final String             mixtoOtroMetodo;
  final Map<String, dynamic>? clienteSnap;
  final int                separadosCliente;

  const TicketParkado({
    required this.carrito,
    required this.metodoPago,
    required this.montoRecibido,
    required this.descuento,
    required this.numero,
    this.mixtoEfectivo    = 0,
    this.mixtoOtroMetodo  = 'transferencia',
    this.clienteSnap,
    this.separadosCliente = 0,
  });

  double get total => carrito.fold(0, (s, i) => s + i.subtotal);
  int    get items => carrito.fold(0, (s, i) => s + i.cantidad);

  Map<String, dynamic> toJson() => {
    'numero':           numero,
    'metodoPago':       metodoPago,
    'montoRecibido':    montoRecibido,
    'descuento':        descuento,
    'mixtoEfectivo':    mixtoEfectivo,
    'mixtoOtroMetodo':  mixtoOtroMetodo,
    'clienteSnap':      clienteSnap,
    'separadosCliente': separadosCliente,
    'items': carrito.map((i) => {
      'producto':            i.producto.toJson(),
      'cantidad':            i.cantidad,
      'descuento':           i.descuento,
      'precioPersonalizado': i.precioPersonalizado,
      'mayoreoManual':       i.mayoreoManual,
    }).toList(),
  };

  factory TicketParkado.fromJson(Map<String, dynamic> j) {
    final items = (j['items'] as List).map((e) {
      final item = ItemCarrito(
        producto:  Producto.fromJson(e['producto'] as Map<String, dynamic>),
        cantidad:  (e['cantidad'] as num).toInt(),
        descuento: (e['descuento'] as num).toDouble(),
        mayoreoManual: e['mayoreoManual'] == true,
      );
      if (e['precioPersonalizado'] != null) {
        item.precioPersonalizado = (e['precioPersonalizado'] as num).toDouble();
      }
      return item;
    }).toList();
    return TicketParkado(
      numero:           (j['numero'] as num).toInt(),
      metodoPago:       j['metodoPago'] as String,
      montoRecibido:    (j['montoRecibido'] as num).toDouble(),
      descuento:        (j['descuento'] as num).toDouble(),
      mixtoEfectivo:    (j['mixtoEfectivo'] as num?)?.toDouble()  ?? 0,
      mixtoOtroMetodo:  (j['mixtoOtroMetodo'] as String?) ?? 'transferencia',
      clienteSnap:      j['clienteSnap'] as Map<String, dynamic>?,
      separadosCliente: (j['separadosCliente'] as num?)?.toInt() ?? 0,
      carrito:          items,
    );
  }
}

class PosProvider extends ChangeNotifier {
  // Con productos en el carrito hay una venta en curso: la actualización no
  // interrumpe ni deja instalar (la app se cierra al instalar).
  @override
  void notifyListeners() {
    UpdateService.marcarOcupado('venta', _carrito.isNotEmpty);
    super.notifyListeners();
  }

  final InventarioService _inventarioService = InventarioService();
  final VentaService      _ventaService      = VentaService();

  // ── Estado ────────────────────────────────────────────
  List<Producto>             _resultados    = [];
  List<ItemCarrito>          _carrito       = [];
  List<Map<String, dynamic>> _ventas        = [];
  Map<String, dynamic>?      _ventaDetalle;

  bool   _buscando      = false;
  bool   _procesando    = false;
  bool   _cargandoVentas = false;
  String _errorMsg      = '';
  String _successMsg    = '';
  String _metodoPago    = 'efectivo';
  double _montoRecibido = 0;
  double _descuento     = 0;
  double _mixtoEfectivo    = 0;
  String _mixtoOtroMetodo  = 'transferencia';
  int?   _cuentaDestinoId;
  // Transferencia / tarjeta: el cajero revisó el comprobante o el datáfono
  // aprobó. La referencia es opcional y queda en las observaciones de la venta.
  bool   _pagoVerificado = false;
  String _referenciaPago = '';
  // El último producto que entró: va arriba en la lista con «Nuevo».
  int?   _ultimoProductoId;

  // ── Bono ──────────────────────────────────────────────
  String  _codigoBono        = '';
  Map<String, dynamic>? _bonoValidado;
  String? _bonoOtroMetodo;        // 'efectivo' | 'tarjeta' | 'transferencia' cuando hay faltante
  int?    _bonoOtroCuentaId;     // cuenta destino para bono+transferencia
  double  _bonoEfectivoRecibido = 0; // efectivo entregado cuando el faltante se paga en cash

  // ── Tickets parkados ──────────────────────────────────
  static const _kStorageKey = 'pos_tickets_parkados';
  final List<TicketParkado> _ticketsParkados = [];
  int  _contadorTickets = 1;
  int? _numeroActual;

  // ── Última venta (para recibo) ────────────────────────
  Map<String, dynamic>? _ultimaVenta;

  // ── Getters ───────────────────────────────────────────
  List<Producto>             get resultados        => _resultados;
  List<ItemCarrito>          get carrito           => _carrito;
  List<Map<String, dynamic>> get ventas            => _ventas;
  Map<String, dynamic>?      get ventaDetalle      => _ventaDetalle;
  bool                       get buscando          => _buscando;
  bool                       get procesando        => _procesando;
  bool                       get cargandoVentas    => _cargandoVentas;
  String                     get errorMsg          => _errorMsg;
  String                     get successMsg        => _successMsg;
  String                     get metodoPago        => _metodoPago;
  double                     get montoRecibido     => _montoRecibido;
  double                     get descuento         => _descuento;
  List<TicketParkado>        get ticketsParkados   => List.unmodifiable(_ticketsParkados);
  bool                       get hayTicketsParkados => _ticketsParkados.isNotEmpty;
  int                        get numTicketsParkados => _ticketsParkados.length;
  int?                       get numeroActual       => _numeroActual;
  Map<String, dynamic>?      get ultimaVenta        => _ultimaVenta;

  double get total             => _carrito.fold(0, (sum, item) => sum + item.subtotal);
  int    get unidades          => _carrito.fold(0, (sum, item) => sum + item.cantidad);
  /// Cuánto se ahorra el cliente por los productos al por mayor.
  double get ahorroMayoreo     => _carrito.fold(0, (sum, item) => sum + item.ahorroMayoreo);
  int    get lineasMayoreo     => _carrito.where((i) => i.aplicaMayoreo).length;
  bool   get pagoVerificado    => _pagoVerificado;
  String get referenciaPago    => _referenciaPago;
  int?   get ultimoProductoId  => _ultimoProductoId;
  double get totalConDescuento => (total - _descuento).clamp(0, double.infinity);
  double get vuelto            => (_montoRecibido - totalConDescuento).clamp(0, double.infinity);
  double get mixtoEfectivo     => _mixtoEfectivo;
  String get mixtoOtroMetodo   => _mixtoOtroMetodo;
  double get mixtoOtroMonto    => (totalConDescuento - _mixtoEfectivo).clamp(0, double.infinity);
  int?   get cuentaDestinoId   => _cuentaDestinoId;
  String get codigoBono        => _codigoBono;
  Map<String, dynamic>? get bonoValidado => _bonoValidado;
  double get bonoSaldo         => (_bonoValidado?['saldo'] as num?)?.toDouble() ?? 0;
  double get bonoMontoUsado    => _metodoPago == 'bono' && _bonoValidado != null
      ? bonoSaldo.clamp(0.0, totalConDescuento)
      : 0.0;
  double get bonoFaltante      => _metodoPago == 'bono' && _bonoValidado != null
      ? (totalConDescuento - bonoSaldo).clamp(0.0, double.infinity)
      : 0.0;
  String? get bonoOtroMetodo        => _bonoOtroMetodo;
  int?    get bonoOtroCuentaId      => _bonoOtroCuentaId;
  double  get bonoEfectivoRecibido  => _bonoEfectivoRecibido;
  double  get bonoVuelto            =>
      (_bonoOtroMetodo == 'efectivo' && _bonoEfectivoRecibido > 0)
          ? (_bonoEfectivoRecibido - bonoFaltante).clamp(0, double.infinity)
          : 0.0;

  // ── Setters ───────────────────────────────────────────

  void setBonoOtroMetodo(String? metodo) {
    _bonoOtroMetodo        = metodo;
    _bonoOtroCuentaId      = null;
    _bonoEfectivoRecibido  = 0;
    notifyListeners();
  }

  void setBonoOtroCuentaId(int? id) {
    _bonoOtroCuentaId = id;
    notifyListeners();
  }

  void setBonoEfectivoRecibido(double monto) {
    _bonoEfectivoRecibido = monto;
    notifyListeners();
  }

  void setPagoVerificado(bool v) {
    _pagoVerificado = v;
    notifyListeners();
  }

  void setReferenciaPago(String v) {
    _referenciaPago = v.trim();
  }

  void setMetodoPago(String metodo) {
    if (metodo != _metodoPago) {
      _pagoVerificado = false;
      _referenciaPago = '';
    }
    _metodoPago = metodo;
    if (metodo == 'mixto') _mixtoEfectivo = 0;
    if (metodo == 'efectivo' || metodo == 'credito') _cuentaDestinoId = null;
    if (metodo != 'bono') {
      _codigoBono       = '';
      _bonoValidado     = null;
      _bonoOtroMetodo   = null;
      _bonoOtroCuentaId = null;
    }
    notifyListeners();
  }

  void setCodigoBono(String codigo) {
    _codigoBono   = codigo;
    _bonoValidado = null;
    notifyListeners();
  }

  void setBonoValidado(Map<String, dynamic>? bono) {
    _bonoValidado          = bono;
    _bonoOtroMetodo        = null;
    _bonoOtroCuentaId      = null;
    _bonoEfectivoRecibido  = 0;
    notifyListeners();
  }

  void setCuentaDestino(int? id) {
    if (id != _cuentaDestinoId) _pagoVerificado = false;
    _cuentaDestinoId = id;
    notifyListeners();
  }

  void setMixtoEfectivo(double monto) {
    final nuevo = monto.clamp(0, totalConDescuento).toDouble();
    // Cambió lo que va por transferencia o tarjeta: hay que volver a revisar.
    if (nuevo != _mixtoEfectivo) _pagoVerificado = false;
    _mixtoEfectivo = nuevo;
    notifyListeners();
  }

  void setMixtoOtroMetodo(String metodo) {
    if (metodo != _mixtoOtroMetodo) {
      _cuentaDestinoId = null;
      _pagoVerificado  = false;
    }
    _mixtoOtroMetodo = metodo;
    notifyListeners();
  }

  void setMontoRecibido(double monto) {
    _montoRecibido = monto;
    notifyListeners();
  }

  void setDescuento(double valor) {
    _cambiarDescuento(valor.clamp(0, total).toDouble());
  }

  void setDescuentoPorcentaje(int pct) {
    _cambiarDescuento(total * pct.clamp(0, 100) / 100);
  }

  /// Si cambia el total, el comprobante o el datáfono revisado ya no sirve.
  void _cambiarDescuento(double nuevo) {
    if (nuevo != _descuento) _pagoVerificado = false;
    _descuento = nuevo;
    notifyListeners();
  }

  void setPrecioItem(int index, double nuevoPrecio) {
    if (index < 0 || index >= _carrito.length) return;
    _carrito[index].precioPersonalizado =
        (nuevoPrecio > 0) ? nuevoPrecio : null;
    notifyListeners();
  }

  // ── Búsqueda ──────────────────────────────────────────

  Future<void> buscarProductos(String query, int tiendaId) async {
    if (query.isEmpty) {
      _resultados = [];
      notifyListeners();
      return;
    }
    await cargarProductos(q: query, tiendaId: tiendaId);
  }

  /// Carga productos sin restricción de query vacío.
  /// Usado para browsing por categoría o carga inicial del POS.
  Future<void> cargarProductos({
    String? q,
    int?    tiendaId,
    int?    categoriaId,
  }) async {
    _buscando = true;
    notifyListeners();
    try {
      final result = await _inventarioService.getProductos(
        q:           q,
        tiendaId:    tiendaId,
        categoriaId: categoriaId,
      );

      if (result['success'] == true) {
        _resultados = result['data'] as List<Producto>;
      } else {
        _resultados = [];
        _errorMsg   = result['error'] ?? 'Error al cargar productos';
      }
    } catch (e) {
      _resultados = [];
      _errorMsg   = 'Error al cargar productos';
      debugPrint('❌ cargarProductos: $e');
    } finally {
      _buscando = false;
      notifyListeners();
    }
  }

  // ── Carrito ───────────────────────────────────────────

  // ✅ FIX: verifica stock al agregar
  void agregarAlCarrito(Producto producto) {
    final index    = _carrito.indexWhere((i) => i.producto.id == producto.id);
    final stockMax = producto.stockActual.toInt();

    if (index >= 0) {
      if (_carrito[index].cantidad >= stockMax) {
        _errorMsg = 'Stock máximo: $stockMax unidades';
        notifyListeners();
        return;
      }
      final item = _carrito.removeAt(index);
      final eraMayoreo = item.aplicaMayoreo;
      item.cantidad++;
      // Lo último que entra queda arriba en la lista.
      _carrito.add(item);
      if (!eraMayoreo && item.aplicaMayoreo) {
        _successMsg = '¡Precio mayoreo activado: \$${item.precioUnitario.toStringAsFixed(0)}/ud!';
      } else {
        _successMsg = '';
      }
    } else {
      _carrito.add(ItemCarrito(producto: producto));
      _successMsg = '';
    }
    _ultimoProductoId = producto.id;
    _errorMsg = '';
    notifyListeners();
  }

  // ✅ FIX: verifica stock al incrementar
  void incrementar(int index) {
    final item     = _carrito[index];
    final stockMax = item.producto.stockActual.toInt();
    if (item.cantidad >= stockMax) {
      _errorMsg = 'Stock máximo: $stockMax unidades';
      notifyListeners();
      return;
    }
    final eraMayoreo = item.aplicaMayoreo;
    item.cantidad++;
    if (!eraMayoreo && item.aplicaMayoreo) {
      _successMsg = '¡Precio mayoreo activado: \$${item.precioUnitario.toStringAsFixed(0)}/ud!';
    } else if (eraMayoreo && !item.aplicaMayoreo) {
      _successMsg = '';
    }
    _errorMsg = '';
    notifyListeners();
  }

  // ✅ FIX: ajusta descuento si el total baja al decrementar
  void decrementar(int index) {
    if (_carrito[index].cantidad > 1) {
      final eraMayoreo = _carrito[index].aplicaMayoreo;
      _carrito[index].cantidad--;
      if (eraMayoreo && !_carrito[index].aplicaMayoreo) {
        _successMsg = '';
      }
    } else {
      _carrito.removeAt(index);
    }
    _ajustarDescuento();
    notifyListeners();
  }

  /// Botón «MAYOR»: cobra ese producto al por mayor aunque no llegue al
  /// mínimo. Si ya llegó, es automático y no se puede quitar.
  void alternarMayoreo(int index) {
    if (index < 0 || index >= _carrito.length) return;
    final item = _carrito[index];
    if (!item.puedeMayoreo || item.mayoreoAutomatico) return;
    item.mayoreoManual = !item.mayoreoManual;
    _successMsg = '';
    _ajustarDescuento();
    notifyListeners();
  }

  // ✅ FIX: ajusta descuento si el total baja al eliminar
  void eliminarItem(int index) {
    _carrito.removeAt(index);
    _ajustarDescuento();
    notifyListeners();
  }

  void limpiarCarrito() {
    _carrito          = [];
    _montoRecibido    = 0;
    _metodoPago       = 'efectivo';
    _errorMsg         = '';
    _successMsg       = '';
    _descuento        = 0;
    _numeroActual     = null;
    _mixtoEfectivo    = 0;
    _mixtoOtroMetodo  = 'transferencia';
    _cuentaDestinoId  = null;
    _codigoBono       = '';
    _bonoValidado     = null;
    _bonoOtroMetodo        = null;
    _bonoOtroCuentaId      = null;
    _bonoEfectivoRecibido  = 0;
    _pagoVerificado        = false;
    _referenciaPago        = '';
    _ultimoProductoId      = null;
    notifyListeners();
  }

  // ── Tickets parkados ──────────────────────────────────

  /// Guarda el carrito actual como ticket parkado y limpia para uno nuevo.
  /// Solo parka si hay items en el carrito.
  bool parquearTicket({
    Map<String, dynamic>? clienteSnap,
    int separadosCliente = 0,
  }) {
    if (_carrito.isEmpty) return false;
    _ticketsParkados.add(TicketParkado(
      carrito:          List.from(_carrito),
      metodoPago:       _metodoPago,
      montoRecibido:    _montoRecibido,
      descuento:        _descuento,
      numero:           _numeroActual ?? _contadorTickets++,
      mixtoEfectivo:    _mixtoEfectivo,
      mixtoOtroMetodo:  _mixtoOtroMetodo,
      clienteSnap:      clienteSnap,
      separadosCliente: separadosCliente,
    ));
    _carrito         = [];
    _montoRecibido   = 0;
    _metodoPago      = 'efectivo';
    _descuento       = 0;
    _mixtoEfectivo   = 0;
    _mixtoOtroMetodo = 'transferencia';
    _errorMsg        = '';
    _successMsg      = '';
    _numeroActual    = null;
    _pagoVerificado  = false;
    _referenciaPago  = '';
    _ultimoProductoId = null;
    _guardarTickets();
    notifyListeners();
    return true;
  }

  /// Restaura un ticket parkado al carrito activo.
  /// Si el carrito activo tiene items, lo parka primero (conservando su número).
  /// Retorna el snapshot restaurado para que el caller pueda recuperar el cliente.
  TicketParkado? restaurarTicket(int index, {
    Map<String, dynamic>? clienteSnapActual,
    int separadosActual = 0,
  }) {
    if (index < 0 || index >= _ticketsParkados.length) return null;
    if (_carrito.isNotEmpty) {
      _ticketsParkados.add(TicketParkado(
        carrito:          List.from(_carrito),
        metodoPago:       _metodoPago,
        montoRecibido:    _montoRecibido,
        descuento:        _descuento,
        numero:           _numeroActual ?? _contadorTickets++,
        mixtoEfectivo:    _mixtoEfectivo,
        mixtoOtroMetodo:  _mixtoOtroMetodo,
        clienteSnap:      clienteSnapActual,
        separadosCliente: separadosActual,
      ));
    }
    final snap       = _ticketsParkados.removeAt(index);
    _carrito         = List.from(snap.carrito);
    _metodoPago      = snap.metodoPago;
    _montoRecibido   = snap.montoRecibido;
    _descuento       = snap.descuento;
    _mixtoEfectivo   = snap.mixtoEfectivo;
    _mixtoOtroMetodo = snap.mixtoOtroMetodo;
    _numeroActual    = snap.numero;
    _pagoVerificado  = false;
    _referenciaPago  = '';
    _ultimoProductoId = snap.carrito.isNotEmpty ? snap.carrito.last.producto.id : null;
    _errorMsg        = '';
    _successMsg      = '';
    _guardarTickets();
    notifyListeners();
    return snap;
  }

  /// Descarta un ticket parkado sin restaurarlo.
  void descartarTicketParkado(int index) {
    if (index < 0 || index >= _ticketsParkados.length) return;
    _ticketsParkados.removeAt(index);
    _guardarTickets();
    notifyListeners();
  }

  // ── Persistencia de tickets parkados ──────────────────

  /// Serializa y guarda todos los tickets parkados en disco.
  void _guardarTickets() {
    SharedPreferences.getInstance().then((prefs) {
      final payload = jsonEncode({
        'contador': _contadorTickets,
        'tickets':  _ticketsParkados.map((t) => t.toJson()).toList(),
      });
      prefs.setString(_kStorageKey, payload);
    });
  }

  /// Carga los tickets parkados que quedaron guardados en disco.
  /// Llamar una vez al iniciar la app (en main.dart o en el widget raíz).
  Future<void> cargarTicketsGuardados() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw   = prefs.getString(_kStorageKey);
      if (raw == null || raw.isEmpty) return;

      final data    = jsonDecode(raw) as Map<String, dynamic>;
      _contadorTickets = (data['contador'] as num?)?.toInt() ?? 1;

      final lista = (data['tickets'] as List?) ?? [];
      _ticketsParkados.clear();
      for (final item in lista) {
        try {
          _ticketsParkados.add(
            TicketParkado.fromJson(item as Map<String, dynamic>));
        } catch (_) {
          // Ticket corrupto — ignorar ese ticket en lugar de romper todo
        }
      }
      if (_ticketsParkados.isNotEmpty) notifyListeners();
    } catch (_) {
      // Si el storage está corrupto, empezar limpio
    }
  }

  /// Borra los tickets guardados (llamar al hacer logout o cambio de tienda).
  Future<void> limpiarTicketsGuardados() async {
    _ticketsParkados.clear();
    _contadorTickets = 1;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kStorageKey);
    notifyListeners();
  }

  // ── Helper privado ────────────────────────────────────

  // ✅ FIX: evita descuento mayor al total cuando se reducen ítems
  void _ajustarDescuento() {
    if (_descuento > total) _descuento = total;
  }

  // ── Cobrar ────────────────────────────────────────────

  Future<bool> cobrar(int tiendaId, {int? clienteId}) async {
    if (_procesando) return false;
    if (_carrito.isEmpty) {
      _errorMsg = 'El carrito está vacío';
      notifyListeners();
      return false;
    }
    if (_metodoPago == 'efectivo' && _montoRecibido < totalConDescuento) {
      _errorMsg = 'El monto recibido es menor al total';
      notifyListeners();
      return false;
    }
    if (_metodoPago == 'credito' && clienteId == null) {
      _errorMsg = 'Selecciona un cliente para venta a crédito';
      notifyListeners();
      return false;
    }
    if (_metodoPago == 'mixto') {
      if (_mixtoEfectivo <= 0) {
        _errorMsg = 'Ingresa el monto en efectivo para el pago mixto';
        notifyListeners();
        return false;
      }
      if (_mixtoEfectivo >= totalConDescuento) {
        _errorMsg = 'El efectivo debe ser menor al total (el resto va en $_mixtoOtroMetodo)';
        notifyListeners();
        return false;
      }
    }
    if (_metodoPago == 'bono') {
      if (_bonoValidado == null) {
        _errorMsg = 'Valida el código del bono antes de cobrar';
        notifyListeners();
        return false;
      }
      if ((_bonoValidado!['esta_vigente'] as bool? ?? false) == false) {
        _errorMsg = 'El bono no está vigente';
        notifyListeners();
        return false;
      }
      if (bonoFaltante > 0) {
        if (_bonoOtroMetodo == null) {
          _errorMsg = 'Selecciona cómo pagar el faltante de \$${bonoFaltante.toStringAsFixed(0)}';
          notifyListeners();
          return false;
        }
        if (_bonoOtroMetodo == 'efectivo' && _bonoEfectivoRecibido < bonoFaltante) {
          _errorMsg = 'El monto recibido en efectivo es menor al faltante';
          notifyListeners();
          return false;
        }
        if (_bonoOtroMetodo == 'transferencia' && _bonoOtroCuentaId == null) {
          _errorMsg = 'Selecciona la cuenta de destino para la transferencia';
          notifyListeners();
          return false;
        }
      }
    }

    _procesando = true;
    _errorMsg   = '';
    notifyListeners();
    try {
      final detalles = _carrito.map((item) => {
        'producto':        item.producto.id,
        'cantidad':        item.cantidad.toString(),
        'precio_unitario': item.precioUnitario.toString(),
        'descuento':       item.descuento.toString(),
        if (item.esMayoreoManual) 'mayoreo_manual': true,
      }).toList();

      // Determinar método de pago final y pagos para bono parcial
      final bool esBonoConFaltante = _metodoPago == 'bono' && bonoFaltante > 0 && _bonoOtroMetodo != null;
      final String metodoPagoFinal = esBonoConFaltante
          ? 'bono_$_bonoOtroMetodo'
          : _metodoPago;

      final List<Map<String, dynamic>> pagos;
      if (esBonoConFaltante) {
        pagos = [
          {'metodo': 'bono',           'monto': bonoMontoUsado},
          {'metodo': _bonoOtroMetodo!, 'monto': bonoFaltante},
        ];
      } else if (_metodoPago == 'mixto') {
        pagos = [
          {'metodo': 'efectivo',       'monto': _mixtoEfectivo},
          {'metodo': _mixtoOtroMetodo, 'monto': totalConDescuento - _mixtoEfectivo},
        ];
      } else {
        pagos = [];
      }

      final int? cuentaDestino = esBonoConFaltante && _bonoOtroMetodo == 'transferencia'
          ? _bonoOtroCuentaId
          : _cuentaDestinoId;

      final result = await _ventaService.crearVenta(
        tiendaId:        tiendaId,
        metodoPago:      metodoPagoFinal,
        montoRecibido:   _metodoPago == 'bono' ? bonoMontoUsado : _montoRecibido,
        descuento:       _descuento,
        clienteId:       clienteId,
        aCredito:        _metodoPago == 'credito',
        detalles:        detalles,
        pagos:           pagos,
        cuentaDestinoId: cuentaDestino,
        codigoBono:      _metodoPago == 'bono' ? _codigoBono : null,
        observaciones:   _referenciaPago.isNotEmpty
            ? 'Ref. del pago: $_referenciaPago' : null,
      );

      if (result['success'] == true) {
        final double vueltoReal = esBonoConFaltante && _bonoOtroMetodo == 'efectivo'
            ? bonoVuelto
            : vuelto;
        final msg = '✅ Venta registrada — Vuelto: \$${vueltoReal.toStringAsFixed(0)}';
        _ultimaVenta = result['data'] as Map<String, dynamic>?;
        limpiarCarrito();
        _successMsg = msg;
        notifyListeners();
        return true;
      }

      _errorMsg = result['error'] ?? 'Error desconocido';

      if (_errorMsg.toLowerCase().contains('stock')) {
        await _refrescarStockCarrito(tiendaId);
      }

      notifyListeners();
      return false;
    } catch (e) {
      _errorMsg = 'Error al procesar la venta';
      debugPrint('❌ cobrar: $e');
      notifyListeners();
      return false;
    } finally {
      _procesando = false;
      // Sin esto el botón Confirmar seguía girando tras un error.
      notifyListeners();
    }
  }

  Future<void> _refrescarStockCarrito(int tiendaId) async {
    if (_carrito.isEmpty) return;
    final result = await _inventarioService.getProductos(tiendaId: tiendaId);
    if (result['success'] != true) return;

    final Map<int, Producto> frescos = {
      for (final p in result['data'] as List<Producto>) p.id: p,
    };

    final nuevos = <ItemCarrito>[];
    for (final item in _carrito) {
      final fresco = frescos[item.producto.id] ?? item.producto;
      final stockDisp = fresco.stockActual.toInt();
      if (stockDisp <= 0) continue; // sin stock — sacar del carrito
      final nuevaCantidad = item.cantidad.clamp(1, stockDisp);
      nuevos.add(ItemCarrito(
        producto:           fresco,
        cantidad:           nuevaCantidad,
        descuento:          item.descuento,
        mayoreoManual:      item.mayoreoManual,
      )..precioPersonalizado = item.precioPersonalizado);
    }
    _carrito = nuevos;
    _ajustarDescuento();
  }

  // ── Listar ventas ─────────────────────────────────────

  // ✅ FIX: usa _cargandoVentas — no interfiere con _procesando de cobrar
  Future<void> cargarVentas({
    int?    tiendaId,
    String? fecha,
    int?    sesionId,
    int?    clienteId,
  }) async {
    _cargandoVentas = true;
    notifyListeners();
    try {
      _ventas = await _ventaService.listarVentas(
        tiendaId:  tiendaId,
        fecha:     fecha,
        sesionId:  sesionId,
        clienteId: clienteId,
      );
    } catch (e) {
      _ventas   = [];
      _errorMsg = 'Error al cargar ventas';
      debugPrint('❌ cargarVentas: $e');
    } finally {
      _cargandoVentas = false;
      notifyListeners();
    }
  }

  // ── Detalle venta ─────────────────────────────────────

  // ✅ FIX: usa _cargandoVentas
  Future<void> cargarVentaDetalle(int id) async {
    _cargandoVentas = true;
    _ventaDetalle   = null;
    notifyListeners();
    try {
      _ventaDetalle = await _ventaService.obtenerVenta(id);
    } catch (e) {
      _errorMsg = 'Error al cargar detalle de venta';
      debugPrint('❌ cargarVentaDetalle: $e');
    } finally {
      _cargandoVentas = false;
      notifyListeners();
    }
  }

  // ── Anular venta ──────────────────────────────────────

  Future<bool> anularVenta(int id) async {
    _procesando = true;
    _errorMsg   = '';
    notifyListeners();
    bool exito = false;
    try {
      final result = await _ventaService.anularVenta(id);

      if (result['success'] == true) {
        _successMsg = '✅ Venta anulada correctamente';
        _ventas     = _ventas.map((v) =>
            v['id'] == id ? {...v, 'estado': 'anulada'} : v
        ).toList();
        exito = true;
      } else {
        _errorMsg = result['error'] ?? 'Error al anular la venta';
      }
    } catch (e) {
      _errorMsg = 'Error al anular la venta';
      debugPrint('❌ anularVenta: $e');
    } finally {
      _procesando = false;
      notifyListeners();
    }
    return exito;
  }

  // ── Limpiar mensajes ──────────────────────────────────

  void limpiarMensajes() {
    _errorMsg   = '';
    _successMsg = '';
    notifyListeners();
  }
}