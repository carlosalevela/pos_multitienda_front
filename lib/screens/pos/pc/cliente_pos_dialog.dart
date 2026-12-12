// lib/screens/pos/pc/cliente_pos_dialog.dart
//
// «¿A nombre de quién?» en el POS del computador: buscar un cliente (o ver
// los últimos atendidos sin escribir) y crearlo en la misma ventana si no
// existe. Devuelve el cliente elegido o null. No habla con el servidor: usa
// los servicios que le pasan (así se prueba).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/cliente.dart';
import '../../clientes/widgets/clientes_movil.dart' show cf;
import '../../compras/pc/estilo_pc.dart' show EP;
import 'cliente_pos_reglas.dart';

class ServiciosClientePos {
  /// Vacío = los últimos clientes atendidos.
  final Future<List<Cliente>> Function(String q) buscar;
  /// Crea el cliente; devuelve el creado o el error para mostrar.
  final Future<({Cliente? cliente, String? error})> Function(Map<String, dynamic> datos) crear;
  const ServiciosClientePos({required this.buscar, required this.crear});
}

Future<Cliente?> elegirClientePos(BuildContext context, ServiciosClientePos servicios,
        {String titulo = '¿A nombre de quién?'}) =>
    showDialog<Cliente>(
      context: context,
      barrierColor: const Color(0x6B061E14),
      builder: (_) => ClientePosDialog(servicios: servicios, titulo: titulo),
    );

class ClientePosDialog extends StatefulWidget {
  final ServiciosClientePos servicios;
  final String titulo;
  const ClientePosDialog({super.key, required this.servicios, this.titulo = '¿A nombre de quién?'});

  @override
  State<ClientePosDialog> createState() => _ClientePosDialogState();
}

class _ClientePosDialogState extends State<ClientePosDialog> {
  // Buscar
  final _q = TextEditingController();
  final _qFoco = FocusNode();
  final _scroll = ScrollController();
  List<Cliente> _lista = [];
  bool _cargando = true;
  int _sel = 0;
  int _pedido = 0;
  Timer? _espera;

  // Crear
  bool _creando = false;
  final _nombre = TextEditingController();
  final _apellido = TextEditingController();
  final _celular = TextEditingController();
  final _cedula = TextEditingController();
  final _credito = TextEditingController();
  bool _masDatos = false;
  bool _guardando = false;
  String? _errorServidor;
  Cliente? _dueno;
  int _pedidoCel = 0;
  Timer? _esperaCel;

  @override
  void initState() {
    super.initState();
    _buscar('');
  }

  @override
  void dispose() {
    _espera?.cancel();
    _esperaCel?.cancel();
    for (final c in [_q, _nombre, _apellido, _celular, _cedula, _credito]) {
      c.dispose();
    }
    _qFoco.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ── Buscar ──

  Future<void> _buscar(String t) async {
    final n = ++_pedido;
    setState(() => _cargando = true);
    List<Cliente> l;
    try {
      l = await widget.servicios.buscar(t.trim());
    } catch (_) {
      l = [];
    }
    if (!mounted || n != _pedido) return;
    setState(() {
      _lista = l;
      _sel = 0;
      _cargando = false;
    });
  }

  void _escribio(String t) {
    _espera?.cancel();
    final q = t.trim();
    // Una sola letra trae demasiados: espera a la segunda.
    if (q.length == 1) return;
    _espera = Timer(const Duration(milliseconds: 250), () => _buscar(q));
  }

  void _mover(int d) {
    if (_lista.isEmpty) return;
    setState(() => _sel = (_sel + d).clamp(0, _lista.length - 1));
    if (_scroll.hasClients) {
      const alto = 62.0;
      final y = _sel * alto;
      final p = _scroll.position;
      if (y < p.pixels) {
        _scroll.jumpTo(y);
      } else if (y + alto > p.pixels + p.viewportDimension) {
        _scroll.jumpTo((y + alto - p.viewportDimension).clamp(0, p.maxScrollExtent));
      }
    }
  }

  void _elegir([Cliente? c]) {
    final x = c ?? (_lista.isEmpty ? null : _lista[_sel]);
    if (x != null) Navigator.of(context).pop(x);
  }

  void _irACrear() {
    final ini = inicioClienteNuevo(_q.text);
    setState(() {
      _creando = true;
      _nombre.text = ini.nombre;
      _celular.text = ini.celular;
      _errorServidor = null;
      _dueno = null;
    });
    if (ini.celular.isNotEmpty) _revisarCelular(ini.celular);
  }

  // ── Crear ──

  void _revisarCelular(String t) {
    _esperaCel?.cancel();
    setState(() => _dueno = null);
    if (!celularValido(t)) return;
    final n = ++_pedidoCel;
    _esperaCel = Timer(const Duration(milliseconds: 300), () async {
      List<Cliente> l;
      try {
        l = await widget.servicios.buscar(t.replaceAll(RegExp(r'\D'), ''));
      } catch (_) {
        l = [];
      }
      if (!mounted || n != _pedidoCel) return;
      setState(() => _dueno = duenoDelCelular(_celular.text, l));
    });
  }

  String? get _problema {
    final p = problemaClienteNuevo(_nombre.text, _celular.text);
    if (p != null) return p;
    if (_dueno != null) return 'Ese celular ya es de otro cliente';
    return null;
  }

  Future<void> _crear() async {
    if (_problema != null || _guardando) return;
    setState(() {
      _guardando = true;
      _errorServidor = null;
    });
    final credito = double.tryParse(_credito.text.replaceAll(RegExp(r'[^\d]'), ''));
    final r = await widget.servicios.crear({
      'nombre': _nombre.text.trim(),
      'apellido': _apellido.text.trim(),
      'telefono': _celular.text.replaceAll(RegExp(r'\D'), ''),
      if (_cedula.text.trim().isNotEmpty) 'cedula_nit': _cedula.text.trim(),
      if (credito != null && credito > 0) 'limite_credito': credito,
      'email': '',
      'direccion': '',
      'activo': true,
    });
    if (!mounted) return;
    if (r.cliente != null) {
      Navigator.of(context).pop(r.cliente);
      return;
    }
    setState(() {
      _guardando = false;
      _errorServidor = r.error ?? 'No se pudo crear el cliente.';
    });
  }

  // ── Pantalla ──

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: EP.blanco,
        surfaceTintColor: EP.blanco,
        insetPadding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
          child: _creando ? _pantallaCrear() : _pantallaBuscar(),
        ),
      );

  Widget _encabezado({required Widget icono, required String titulo, required String sub, VoidCallback? cerrar}) =>
      Container(
        padding: const EdgeInsets.fromLTRB(22, 18, 18, 16),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: EP.borde))),
        child: Row(children: [
          icono,
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: cf(size: 17, w: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(sub, style: cf(size: 12, color: EP.gris)),
          ])),
          if (cerrar != null)
            IconButton(
              key: const Key('cl_cerrar'),
              tooltip: 'Cerrar',
              onPressed: cerrar,
              style: IconButton.styleFrom(backgroundColor: EP.grisFondo),
              icon: const Icon(Icons.close_rounded, size: 18, color: EP.gris),
            ),
        ]),
      );

  Widget _pie(List<Widget> hijos) => Container(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
        decoration: const BoxDecoration(color: EP.grisFondo, border: Border(top: BorderSide(color: EP.borde))),
        child: Row(children: hijos),
      );

  Widget _pantallaBuscar() {
    final q = _q.text.trim();
    final rotulo = _cargando
        ? 'Buscando…'
        : q.isEmpty
            ? (_lista.isEmpty ? 'Todavía no hay clientes atendidos' : 'Últimos clientes atendidos')
            : _lista.isEmpty
                ? 'Nadie con «$q»'
                : '${_lista.length == 1 ? '1 cliente' : '${_lista.length} clientes'} con «$q»';
    final elegido = _lista.isEmpty ? null : _lista[_sel.clamp(0, _lista.length - 1)];
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _encabezado(
        icono: _icono(Icons.person_search_rounded),
        titulo: widget.titulo,
        sub: 'Busca por nombre, cédula o celular',
        cerrar: () => Navigator.of(context).pop(),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 6),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowDown): () => _mover(1),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => _mover(-1),
          },
          child: TextField(
            key: const Key('cl_buscar'),
            controller: _q,
            focusNode: _qFoco,
            autofocus: true,
            onChanged: (t) {
              setState(() {});
              _escribio(t);
            },
            onSubmitted: (_) {
              if (_lista.isNotEmpty) {
                _elegir();
              } else if (q.isNotEmpty) {
                _irACrear();
              }
              _qFoco.requestFocus();
            },
            style: cf(size: 14.5, w: FontWeight.w600),
            decoration: _deco('Nombre, cédula o celular', icono: Icons.search_rounded,
                sufijo: _cargando
                    ? const Padding(padding: EdgeInsets.all(14),
                        child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: EP.verde)))
                    : Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Center(widthFactor: 1, child: _tecla('Esc para cerrar')),
                      )),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 6),
        child: Align(alignment: Alignment.centerLeft,
            child: Text(rotulo, key: const Key('cl_rotulo'), style: cf(size: 11.5, w: FontWeight.w600, color: EP.gris3))),
      ),
      Flexible(
        child: _lista.isEmpty
            ? Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
                child: Text(
                  q.isEmpty ? 'Escribe el nombre, la cédula o el celular.' : 'Revisa cómo se escribe o créalo como cliente nuevo.',
                  textAlign: TextAlign.center, style: cf(size: 13, color: EP.gris)),
              )
            : ListView.builder(
                controller: _scroll,
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                itemCount: _lista.length,
                itemExtent: 62,
                itemBuilder: (_, i) => _filaCliente(_lista[i], i == _sel),
              ),
      ),
      _pie([
        OutlinedButton.icon(
          key: const Key('cl_ir_crear'),
          onPressed: _irACrear,
          style: _bordeado(),
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
          label: Text(q.isEmpty ? 'Crear cliente' : 'Crear cliente «${q.length > 14 ? '${q.substring(0, 14)}…' : q}»',
              style: cf(size: 13, w: FontWeight.w700, color: EP.verde)),
        ),
        const Spacer(),
        TextButton(onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancelar', style: cf(size: 13.5, w: FontWeight.w600, color: EP.gris))),
        const SizedBox(width: 6),
        FilledButton(
          key: const Key('cl_elegir'),
          onPressed: elegido == null ? null : () => _elegir(elegido),
          style: _lleno(),
          child: Text(elegido == null ? 'Elegir' : 'Elegir a ${elegido.nombre.trim().split(' ').first}',
              style: cf(size: 13.5, w: FontWeight.w700, color: Colors.white)),
        ),
      ]),
    ]);
  }

  Widget _filaCliente(Cliente c, bool on) {
    final etiquetas = etiquetasCliente(c);
    return Material(
      color: on ? EP.verdeFondo : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: Key('cl_fila_${c.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _elegir(c),
        onHover: (h) {
          if (h) setState(() => _sel = _lista.indexOf(c));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(children: [
            CircleAvatar(radius: 19, backgroundColor: on ? Colors.white : EP.verdeFondo,
                child: Text(inicialDe(c), style: cf(size: 14, w: FontWeight.w800, color: EP.verde))),
            const SizedBox(width: 12),
            Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.nombreCompleto, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 14, w: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(datosCliente(c), maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12, color: EP.gris)),
            ])),
            const SizedBox(width: 8),
            Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (etiquetas.isNotEmpty) _etiqueta(etiquetas.first),
              if (etiquetas.length > 1) ...[const SizedBox(height: 3), _etiqueta(etiquetas[1])],
              if (etiquetas.length < 2 && on) ...[
                if (etiquetas.isNotEmpty) const SizedBox(height: 3),
                Text('Enter para elegir', style: cf(size: 10.5, color: EP.gris3)),
              ],
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _pantallaCrear() {
    final problema = _problema;
    final listo = problema == null && !_guardando;
    void volver() => setState(() {
          _creando = false;
          _errorServidor = null;
        });
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _encabezado(
        icono: IconButton(
          key: const Key('cl_volver'),
          tooltip: 'Volver a buscar',
          onPressed: _guardando ? null : volver,
          style: IconButton.styleFrom(backgroundColor: EP.grisFondo),
          icon: const Icon(Icons.arrow_back_rounded, size: 18, color: EP.gris),
        ),
        titulo: 'Cliente nuevo',
        sub: 'Con nombre y celular ya se puede separar y avisarle por WhatsApp',
      ),
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_errorServidor != null) ...[
              _aviso(_errorServidor!, rojo: true),
              const SizedBox(height: 12),
            ],
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _campo('Nombre *', _nombre, key: 'cl_nombre', foco: _nombre.text.isEmpty,
                  capital: true, hint: 'Ej. María')),
              const SizedBox(width: 10),
              Expanded(child: _campo('Apellido', _apellido, key: 'cl_apellido', capital: true, hint: 'Opcional')),
            ]),
            const SizedBox(height: 14),
            _campo('Celular *', _celular, key: 'cl_celular', foco: _nombre.text.isNotEmpty, hint: '300 000 0000',
                icono: Icons.smartphone_rounded, teclado: TextInputType.phone,
                formato: [FilteringTextInputFormatter.allow(RegExp(r'[\d +]'))],
                cambio: _revisarCelular),
            if (_dueno != null) ...[
              const SizedBox(height: 10),
              Container(
                key: const Key('cl_aviso_dueno'),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(color: EP.ambarFondo, borderRadius: BorderRadius.circular(10)),
                child: Text.rich(TextSpan(style: cf(size: 12.5, color: EP.ambar, h: 1.45), children: [
                  const WidgetSpan(alignment: PlaceholderAlignment.middle,
                      child: Padding(padding: EdgeInsets.only(right: 6),
                          child: Icon(Icons.warning_amber_rounded, size: 16, color: EP.ambar))),
                  const TextSpan(text: 'Este celular ya es de '),
                  TextSpan(text: _dueno!.nombreCompleto, style: cf(size: 12.5, w: FontWeight.w800, color: EP.ambar)),
                  const TextSpan(text: '. '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: InkWell(
                      key: const Key('cl_elegir_dueno'),
                      onTap: () => Navigator.of(context).pop(_dueno),
                      child: Text('Elegir a ${_dueno!.nombre.trim().split(' ').first}',
                          style: cf(size: 12.5, w: FontWeight.w800, color: EP.ambar)
                              .copyWith(decoration: TextDecoration.underline, decorationColor: EP.ambar)),
                    ),
                  ),
                  const TextSpan(text: ' o cambia el número.'),
                ])),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(border: Border.all(color: EP.borde), borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                InkWell(
                  key: const Key('cl_mas_datos'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _masDatos = !_masDatos),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
                    child: Row(children: [
                      Text('Más datos', style: cf(size: 13, w: FontWeight.w700, color: EP.gris)),
                      Text(' · cédula, límite de crédito', style: cf(size: 12.5, color: EP.gris3)),
                      const Spacer(),
                      Icon(_masDatos ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: EP.gris),
                    ]),
                  ),
                ),
                if (_masDatos)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: _campo('Cédula / NIT', _cedula, key: 'cl_cedula', hint: 'Opcional',
                          teclado: TextInputType.number)),
                      const SizedBox(width: 10),
                      Expanded(child: _campo('Límite de crédito', _credito, key: 'cl_credito', hint: '\$ 0',
                          teclado: TextInputType.number,
                          formato: [FilteringTextInputFormatter.digitsOnly])),
                    ]),
                  ),
              ]),
            ),
          ]),
        ),
      ),
      _pie([
        Text('* obligatorio', style: cf(size: 12, color: EP.gris3)),
        const Spacer(),
        TextButton(onPressed: _guardando ? null : volver,
            child: Text('Volver', style: cf(size: 13.5, w: FontWeight.w600, color: EP.gris))),
        const SizedBox(width: 6),
        FilledButton(
          key: const Key('cl_crear'),
          onPressed: listo ? _crear : null,
          style: _lleno(),
          child: _guardando
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(problema ?? 'Crear y elegir',
                  style: cf(size: 13.5, w: FontWeight.w700, color: listo ? Colors.white : EP.gris)),
        ),
      ]),
    ]);
  }

  // ── Piezas ──

  Widget _icono(IconData i) => Container(
        width: 38, height: 38,
        decoration: BoxDecoration(color: EP.verdeFondo, borderRadius: BorderRadius.circular(11)),
        child: Icon(i, size: 20, color: EP.verde),
      );

  Widget _tecla(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(border: Border.all(color: EP.borde), borderRadius: BorderRadius.circular(5)),
        child: Text(t, style: cf(size: 10.5, w: FontWeight.w600, color: EP.gris3)),
      );

  Widget _etiqueta(EtiquetaCliente e) {
    final (fondo, tinta) = switch (e.tono) {
      TonoEtiqueta.azul => (EP.azulFondo, EP.azul),
      TonoEtiqueta.ambar => (EP.ambarFondo, EP.ambar),
      TonoEtiqueta.verde => (EP.verdeFondo, EP.verde),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(6)),
      child: Text(e.texto, style: cf(size: 11, w: FontWeight.w700, color: tinta)),
    );
  }

  Widget _aviso(String t, {bool rojo = false}) => Container(
        key: const Key('cl_error'),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: rojo ? EP.rojoFondo : EP.ambarFondo, borderRadius: BorderRadius.circular(10)),
        child: Text(t, style: cf(size: 12.5, color: rojo ? EP.rojo : EP.ambar, h: 1.4)),
      );

  Widget _campo(String rotulo, TextEditingController c,
          {required String key, bool foco = false, bool capital = false, String? hint, IconData? icono,
          TextInputType? teclado, List<TextInputFormatter>? formato, void Function(String)? cambio}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(rotulo.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w800, color: EP.verde, ls: .6)),
        const SizedBox(height: 6),
        TextField(
          key: Key(key),
          controller: c,
          autofocus: foco,
          keyboardType: teclado,
          inputFormatters: formato,
          textCapitalization: capital ? TextCapitalization.words : TextCapitalization.none,
          onChanged: (t) {
            cambio?.call(t);
            setState(() {});
          },
          onSubmitted: (_) => _crear(),
          style: cf(size: 14, w: FontWeight.w600),
          decoration: _deco(hint ?? '', icono: icono),
        ),
      ]);

  InputDecoration _deco(String hint, {IconData? icono, Widget? sufijo}) => InputDecoration(
        hintText: hint,
        hintStyle: cf(size: 13.5, color: EP.gris3),
        isDense: true,
        filled: true,
        fillColor: EP.blanco,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        prefixIcon: icono == null ? null : Icon(icono, size: 18, color: EP.verde),
        suffixIcon: sufijo,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: EP.borde, width: 1.5)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: EP.borde, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: EP.verde, width: 2)),
      );

  ButtonStyle _lleno() => FilledButton.styleFrom(
        backgroundColor: EP.verde,
        disabledBackgroundColor: EP.borde,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: Colors.transparent)),
      );

  ButtonStyle _bordeado() => OutlinedButton.styleFrom(
        foregroundColor: EP.verde,
        side: const BorderSide(color: EP.verdeBorde, width: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      );
}
