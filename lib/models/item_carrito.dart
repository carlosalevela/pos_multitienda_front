// models/item_carrito.dart

import 'producto.dart';

class ItemCarrito {
  final Producto producto;
  int            cantidad;
  double         descuento;           // ← se mantiene (compatibilidad)
  double?        precioPersonalizado; // ← NUEVO
  /// El cajero lo pidió al por mayor sin llegar a la cantidad mínima.
  /// Solo cuenta si la tienda maneja mayoreo y el producto tiene ese precio.
  bool           mayoreoManual;

  ItemCarrito({
    required this.producto,
    this.cantidad      = 1,
    this.descuento     = 0,
    this.mayoreoManual = false,
  });

  /// La tienda maneja mayoreo y el producto tiene precio por mayor:
  /// solo entonces se muestra el botón «MAYOR».
  bool get puedeMayoreo =>
      producto.manejaMayoreo && producto.precioMayoreo != null;

  /// Llegó a la cantidad mínima: por mayor automático.
  bool get mayoreoAutomatico {
    if (!puedeMayoreo) return false;
    final umbral = producto.umbralMayoreo;
    if (umbral == null) return false;
    return cantidad >= umbral;
  }

  /// Se cobra al por mayor (automático o puesto a mano).
  bool get aplicaMayoreo => mayoreoAutomatico || (puedeMayoreo && mayoreoManual);

  /// Por mayor sin llegar al mínimo: así lo ve el admin en la venta.
  bool get esMayoreoManual => aplicaMayoreo && !mayoreoAutomatico;

  // Precio unitario efectivo (precedencia: manual → mayoreo → normal - descuento)
  double get precioUnitario {
    if (precioPersonalizado != null) return precioPersonalizado!;
    if (aplicaMayoreo) return producto.precioMayoreo!;
    return producto.precio - descuento;
  }

  // Subtotal siempre usa precioUnitario
  double get subtotal => precioUnitario * cantidad;

  /// Lo que costaría al precio normal.
  double get subtotalNormal => producto.precio * cantidad;

  /// Lo que se ahorra el cliente por el precio por mayor.
  double get ahorroMayoreo => (aplicaMayoreo && precioPersonalizado == null)
      ? (subtotalNormal - subtotal).clamp(0, double.infinity).toDouble()
      : 0;

  // Porcentaje de descuento calculado automáticamente
  double get descuentoPct {
    if (producto.precio <= 0) return 0;
    return ((producto.precio - precioUnitario) / producto.precio * 100)
        .clamp(0.0, 100.0);
  }

  bool get tieneDescuento =>
      precioUnitario < producto.precio;
}
