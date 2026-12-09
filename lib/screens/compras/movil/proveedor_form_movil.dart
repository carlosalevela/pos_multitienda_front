// lib/screens/compras/movil/proveedor_form_movil.dart
//
// Crear o editar un proveedor en el celular: hoja desde abajo con los campos
// uno debajo del otro, el teclado que corresponde a cada uno y el error del
// servidor en la misma hoja (antes era el diálogo del computador, con dos
// campos por fila, y solo decía "No se pudo guardar").

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../clientes/widgets/clientes_movil.dart' show CM, cf;
import 'orden_movil.dart' show botonVerde;

class HojaProveedorForm extends StatefulWidget {
  /// null: proveedor nuevo.
  final Map<String, dynamic>? proveedor;
  /// Solo el superadmin elige la empresa; para los demás va vacía.
  final List<Map<String, dynamic>> empresas;
  /// Devuelve null si se guardó; si no, el error para mostrar.
  final Future<String?> Function(Map<String, dynamic> datos) onGuardar;

  const HojaProveedorForm({
    super.key,
    this.proveedor,
    this.empresas = const [],
    required this.onGuardar,
  });

  static Future<bool?> mostrar(
    BuildContext context, {
    Map<String, dynamic>? proveedor,
    List<Map<String, dynamic>> empresas = const [],
    required Future<String?> Function(Map<String, dynamic> datos) onGuardar,
  }) =>
      showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => HojaProveedorForm(
            proveedor: proveedor, empresas: empresas, onGuardar: onGuardar),
      );

  @override
  State<HojaProveedorForm> createState() => _HojaProveedorFormState();
}

class _HojaProveedorFormState extends State<HojaProveedorForm> {
  late final _nombre    = TextEditingController(text: _txt('nombre'));
  late final _nit       = TextEditingController(text: _txt('nit'));
  late final _telefono  = TextEditingController(text: _txt('telefono'));
  late final _email     = TextEditingController(text: _txt('email'));
  late final _ciudad    = TextEditingController(text: _txt('ciudad'));
  late final _direccion = TextEditingController(text: _txt('direccion'));
  String? _empresa;
  bool _guardando = false;
  bool _intento = false;   // ya tocó Guardar: se marcan los campos que faltan
  String? _error;

  bool get _edicion => widget.proveedor != null;
  bool get _eligeEmpresa => widget.empresas.isNotEmpty;

  String _txt(String k) => '${widget.proveedor?[k] ?? ''}';

  @override
  void initState() {
    super.initState();
    final actual = widget.proveedor?['empresa_id'];
    if (actual != null) {
      _empresa = '$actual';
    } else if (widget.empresas.length == 1) {
      _empresa = '${widget.empresas.first['id']}';
    }
    _nombre.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_nombre, _nit, _telefono, _email, _ciudad, _direccion]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _faltaNombre =>
      _nombre.text.trim().isEmpty ? 'Escribe el nombre del proveedor.' : null;

  String? get _emailMalo {
    final e = _email.text.trim();
    if (e.isEmpty) return null;
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e) ? null : 'El correo no es válido.';
  }

  Future<void> _guardar() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _intento = true;
      _error = null;
    });
    if (_faltaNombre != null || _emailMalo != null) return;
    if (_eligeEmpresa && _empresa == null) {
      setState(() => _error = 'Elige la empresa del proveedor.');
      return;
    }
    setState(() => _guardando = true);
    final e = await widget.onGuardar({
      'nombre':    _nombre.text.trim(),
      'nit':       _nit.text.trim(),
      'telefono':  _telefono.text.replaceAll(RegExp(r'[^\d+]'), ''),
      'email':     _email.text.trim(),
      'ciudad':    _ciudad.text.trim(),
      'direccion': _direccion.text.trim(),
      if (_empresa != null) 'empresa_id': _empresa,
    });
    if (!mounted) return;
    if (e == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _guardando = false;
      _error = e;
    });
  }

  InputDecoration _deco(String etiqueta, IconData icono, {String? error, String? ayuda}) =>
      InputDecoration(
        labelText: etiqueta,
        helperText: ayuda,
        errorText: error,
        isDense: true,
        prefixIcon: Icon(icono, size: 19, color: CM.gris2),
        labelStyle: cf(size: 13, color: CM.gris),
        helperStyle: cf(size: 11.5, color: CM.gris2),
        errorStyle: cf(size: 11.5, w: FontWeight.w600, color: CM.rojo),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CM.borde, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CM.verde, width: 1.6)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CM.rojo, width: 1.5)),
        focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CM.rojo, width: 1.6)),
      );

  Widget _seccion(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Text(t, style: cf(size: 10.5, w: FontWeight.w800, color: CM.verdeOs, ls: .8)),
      );

  Widget _campo(TextEditingController c, String etiqueta, IconData icono, {
    TextInputType? teclado,
    TextCapitalization mayus = TextCapitalization.none,
    String? error,
    String? ayuda,
    bool ultimo = false,
    bool autofoco = false,
    List<TextInputFormatter>? formato,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          autofocus: autofoco,
          keyboardType: teclado,
          textCapitalization: mayus,
          inputFormatters: formato,
          textInputAction: ultimo ? TextInputAction.done : TextInputAction.next,
          onSubmitted: ultimo ? (_) => _guardar() : null,
          style: cf(size: 14.5, w: FontWeight.w600),
          decoration: _deco(etiqueta, icono, error: error, ayuda: ayuda),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: teclado),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .92),
        decoration: const BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 10, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)))),
                Row(children: [
                  Container(
                    width: 42, height: 42,
                    decoration: BoxDecoration(color: CM.fondo, borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: CM.borde)),
                    child: Icon(_edicion ? Icons.edit_outlined : Icons.add_business_outlined,
                        size: 21, color: CM.verdeOs),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_edicion ? 'Editar proveedor' : 'Nuevo proveedor',
                        style: cf(size: 17, w: FontWeight.w800)),
                    Text(_edicion ? _txt('nombre') : 'Solo el nombre es obligatorio.',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: cf(size: 12, color: CM.gris)),
                  ])),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: _guardando ? null : () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded, color: CM.gris),
                  ),
                ]),
              ]),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_eligeEmpresa) ...[
                    _seccion('EMPRESA'),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final e in widget.empresas)
                        ChoiceChip(
                          label: Text('${e['nombre'] ?? ''}'),
                          selected: _empresa == '${e['id']}',
                          onSelected: _guardando ? null : (_) => setState(() {
                            _empresa = '${e['id']}';
                            if (_error == 'Elige la empresa del proveedor.') _error = null;
                          }),
                          labelStyle: cf(size: 13, w: FontWeight.w700,
                              color: _empresa == '${e['id']}' ? CM.oscuro : CM.gris),
                          // Sin el lila de Material 3: verde claro si está elegida.
                          color: WidgetStatePropertyAll(
                              _empresa == '${e['id']}' ? const Color(0xFFD1FAE5) : Colors.white),
                          side: BorderSide(color: _empresa == '${e['id']}' ? CM.verde : CM.borde, width: 1.5),
                          showCheckmark: false,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        ),
                    ]),
                  ],
                  _seccion('PROVEEDOR'),
                  _campo(_nombre, 'Nombre *', Icons.storefront_outlined,
                      mayus: TextCapitalization.words, autofoco: !_edicion,
                      error: _intento ? _faltaNombre : null),
                  _campo(_nit, 'NIT', Icons.badge_outlined,
                      ayuda: 'Sin NIT se puede crear igual.'),
                  _seccion('CONTACTO'),
                  _campo(_telefono, 'Teléfono o celular', Icons.phone_outlined,
                      teclado: TextInputType.phone,
                      formato: [FilteringTextInputFormatter.allow(RegExp(r'[\d+ ]'))]),
                  _campo(_email, 'Correo', Icons.mail_outline_rounded,
                      teclado: TextInputType.emailAddress,
                      error: _intento ? _emailMalo : null),
                  _seccion('UBICACIÓN'),
                  _campo(_ciudad, 'Ciudad', Icons.location_city_outlined,
                      mayus: TextCapitalization.words),
                  _campo(_direccion, 'Dirección', Icons.place_outlined,
                      mayus: TextCapitalization.sentences, ultimo: true),
                ]),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: CM.borde))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                if (_error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: const Color(0xFFFFF1F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFECDD3))),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.error_outline_rounded, size: 18, color: CM.rojo),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_error!,
                          style: cf(size: 12.5, w: FontWeight.w700, color: CM.rojo))),
                    ]),
                  ),
                FilledButton(
                  onPressed: _guardando ? null : _guardar,
                  style: botonVerde(),
                  child: _guardando
                      ? const SizedBox(width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : Text(_edicion ? 'Guardar cambios' : 'Crear proveedor',
                          style: cf(size: 14.5, w: FontWeight.w800, color: Colors.white)),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
