// lib/screens/pos/pc/cliente_pos_reglas.dart
//
// Reglas del cliente en el POS del computador: qué etiquetas lleva cada
// cliente en la lista, cómo se arranca «Crear cliente» con lo buscado y qué
// falta para poder crearlo. Sin pantalla, para probarlas solas.

import '../../../models/cliente.dart';
import '../../clientes/widgets/cliente_contacto.dart' show celularLocal, pesosCO;

enum TonoEtiqueta { verde, ambar, azul }

class EtiquetaCliente {
  final String texto;
  final TonoEtiqueta tono;
  const EtiquetaCliente(this.texto, this.tono);
}

/// Lo que conviene saber antes de venderle: separados abiertos, lo que debe
/// por ventas a crédito y su nivel de cliente.
List<EtiquetaCliente> etiquetasCliente(Cliente c) {
  final r = <EtiquetaCliente>[];
  final s = c.saldos;
  if (s != null && s.separadosActivos > 0) {
    r.add(EtiquetaCliente(
        s.separadosActivos == 1 ? '1 separado abierto' : '${s.separadosActivos} separados abiertos',
        TonoEtiqueta.azul));
  }
  if (s != null && s.credito > 0) {
    r.add(EtiquetaCliente('Debe ${pesosCO(s.credito)}', TonoEtiqueta.ambar));
  }
  if (c.tierInfo != null) r.add(EtiquetaCliente(c.tierInfo!.nombre, TonoEtiqueta.verde));
  return r;
}

/// La línea de abajo del nombre: «CC 1085… · 300 000 0001».
String datosCliente(Cliente c) {
  final partes = <String>[];
  final ced = c.cedulaNit?.trim() ?? '';
  partes.add(ced.isEmpty ? 'Sin cédula' : 'CC $ced');
  final cel = celularLocal(c.telefono);
  if (cel.length == 10) {
    partes.add('${cel.substring(0, 3)} ${cel.substring(3, 6)} ${cel.substring(6)}');
  } else if (c.telefono.trim().isNotEmpty) {
    partes.add(c.telefono.trim());
  } else {
    partes.add('Sin celular');
  }
  return partes.join(' · ');
}

/// Lo escrito en el buscador va al nombre o al celular del cliente nuevo.
({String nombre, String celular}) inicioClienteNuevo(String buscado) {
  final t = buscado.trim();
  final digitos = t.replaceAll(RegExp(r'\D'), '');
  if (digitos.length >= 7 && digitos.length >= t.replaceAll(' ', '').length - 1) {
    return (nombre: '', celular: digitos);
  }
  if (RegExp(r'\d').hasMatch(t)) return (nombre: '', celular: '');
  final nombre = t.split(RegExp(r'\s+')).where((p) => p.isNotEmpty)
      .map((p) => p[0].toUpperCase() + p.substring(1).toLowerCase()).join(' ');
  return (nombre: nombre, celular: '');
}

/// Celular colombiano: 10 dígitos que empiezan por 3 (con o sin el 57).
bool celularValido(String t) {
  final d = celularLocal(t);
  return d.length == 10 && d.startsWith('3');
}

/// Qué falta para crear el cliente; null si se puede.
String? problemaClienteNuevo(String nombre, String celular) {
  if (nombre.trim().isEmpty) return 'Falta el nombre';
  if (celular.trim().isEmpty) return 'Falta el celular';
  if (!celularValido(celular)) return 'El celular debe tener 10 dígitos y empezar por 3';
  return null;
}

/// El cliente que ya tiene ese celular, si hay.
Cliente? duenoDelCelular(String celular, List<Cliente> encontrados) {
  final d = celularLocal(celular);
  if (d.length != 10) return null;
  for (final c in encontrados) {
    if (celularLocal(c.telefono) == d) return c;
  }
  return null;
}

String inicialDe(Cliente c) => c.nombre.trim().isEmpty ? '?' : c.nombre.trim()[0].toUpperCase();

/// El error del servidor en palabras del cajero (Django responde en inglés
/// cuando falta un campo).
String errorClienteLegible(String? error) {
  final t = (error ?? '').trim();
  if (t.isEmpty) return 'No se pudo crear el cliente. Revisa el internet e intenta otra vez.';
  final l = t.toLowerCase();
  if (l.contains('this field is required') || l.contains('may not be blank') || l.contains('may not be null')) {
    return 'Falta un dato obligatorio. Revisa el nombre y el celular.';
  }
  if (l.contains('valid email')) return 'El correo no es válido.';
  if (l.contains('ensure this field has no more than')) return 'Uno de los datos es demasiado largo.';
  return t;
}
