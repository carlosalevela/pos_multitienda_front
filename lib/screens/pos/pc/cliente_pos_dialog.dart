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
import '../../clientes/widgets/cliente_contacto.dart' show celularLocal;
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
  // Dónde está el cajero, para mostrar el tip de ese campo.
  final _fNombre = FocusNode();
  final _fApellido = FocusNode();
  final _fCelular = FocusNode();
  final _fCedula = FocusNode();
  String _activo = 'nombre';

  @override
  void initState() {
    super.initState();
    _buscar('');
    for (final (nodo, clave) in [
      (_fNombre, 'nombre'), (_fApellido, 'apellido'), (_fCelular, 'celular'), (_fCedula, 'cedula'),
    ]) {
      nodo.addListener(() {
        if (nodo.hasFocus && mounted && _activo != clave) setState(() => _activo = clave);
      });
    }
  }

  @override
  void dispose() {
    _espera?.cancel();
    _esperaCel?.cancel();
    for (final c in [_q, _nombre, _apellido, _celular, _cedula, _credito]) {
      c.dispose();
    }
    _qFoco.dispose();
    for (final f in [_fNombre, _fApellido, _fCelular, _fCedula]) {
      f.dispose();
    }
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
      _activo = ini.nombre.isEmpty ? 'nombre' : 'celular';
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
    if (_dueno != null) return 'Cambia el celular o elige a ${_dueno!.nombre.trim().split(' ').first}';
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
      _errorServidor = errorClienteLegible(r.error);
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
          constraints: BoxConstraints(maxWidth: _creando ? 900 : 560, maxHeight: _creando ? 680 : 620),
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
        // Flexible: en el celular el texto se corta en vez de salirse.
        Flexible(
          child: OutlinedButton.icon(
            key: const Key('cl_ir_crear'),
            onPressed: _irACrear,
            style: _bordeado(),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
            label: Text(q.isEmpty ? 'Crear cliente' : 'Crear cliente «${q.length > 14 ? '${q.substring(0, 14)}…' : q}»',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: cf(size: 13, w: FontWeight.w700, color: EP.verde)),
          ),
        ),
        const SizedBox(width: 8),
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

  // Con espacio, al lado van los tips; en pantallas angostas solo el tip
  // del campo donde está el cajero.
  Widget _pantallaCrear() => LayoutBuilder(builder: (context, caja) {
        final ancho = caja.maxWidth >= 780;
        final problema = _problema;
        final listo = problema == null && !_guardando;
        void volver() => setState(() {
              _creando = false;
              _errorServidor = null;
            });

        final encabezado = _encabezado(
          icono: IconButton(
            key: const Key('cl_volver'),
            tooltip: 'Volver a buscar',
            onPressed: _guardando ? null : volver,
            style: IconButton.styleFrom(backgroundColor: EP.grisFondo),
            icon: const Icon(Icons.arrow_back_rounded, size: 18, color: EP.gris),
          ),
          titulo: 'Cliente nuevo',
          sub: 'Solo el nombre y el celular son obligatorios. Lo demás, si el cliente quiere.',
        );
        final formulario = SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _formulario()),
        );
        final botones = <Widget>[
          TextButton(onPressed: _guardando ? null : volver,
              child: Text('Volver', style: cf(size: 13.5, w: FontWeight.w600, color: EP.gris))),
          const SizedBox(width: 6),
          FilledButton.icon(
            key: const Key('cl_crear'),
            onPressed: listo ? _crear : null,
            style: _lleno(),
            icon: _guardando
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Icon(Icons.check_rounded, size: 17, color: listo ? Colors.white : EP.gris),
            label: Text(problema ?? 'Crear y elegir',
                style: cf(size: 13.5, w: FontWeight.w700, color: listo ? Colors.white : EP.gris)),
          ),
        ];
        // Angosto: «Así queda» arriba y los botones en su propia fila.
        final pie = ancho
            ? _pie([Expanded(child: _asiQueda()), const SizedBox(width: 10), ...botones])
            : Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                decoration: const BoxDecoration(color: EP.grisFondo, border: Border(top: BorderSide(color: EP.borde))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _asiQueda(),
                  const SizedBox(height: 10),
                  Row(children: [botones[0], const SizedBox(width: 6), Expanded(child: botones[2])]),
                ]),
              );

        if (!ancho) {
          return Column(mainAxisSize: MainAxisSize.min, children: [
            encabezado,
            Flexible(child: formulario),
            pie,
          ]);
        }
        final alto = caja.maxHeight.isFinite ? caja.maxHeight.clamp(420.0, 660.0) : 660.0;
        return SizedBox(
          height: alto,
          child: Column(children: [
            encabezado,
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: formulario),
                _panelTips(),
              ]),
            ),
            pie,
          ]),
        );
      });

  // Cada tip y aviso tiene su lugar fijo en la lista (vacío si no toca):
  // si la lista se corre, Flutter vuelve a crear los campos y se pierde lo
  // que el cajero estaba escribiendo.
  List<Widget> _formulario() {
    const nada = SizedBox.shrink();
    return [
      _errorServidor == null
          ? nada
          : Padding(padding: const EdgeInsets.only(bottom: 14), child: _aviso(_errorServidor!, rojo: true)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _campo('Nombre', _nombre, key: 'cl_nombre', nodo: _fNombre,
            foco: _nombre.text.isEmpty, capital: true, hint: 'Ej. María')),
        const SizedBox(width: 12),
        Expanded(child: _campo('Apellido', _apellido, key: 'cl_apellido', nodo: _fApellido,
            opcional: true, capital: true, hint: 'Ej. López')),
      ]),
      _activo == 'nombre' || _activo == 'apellido'
          ? _tip('Pregúntale: «¿A nombre de quién lo dejo?». Con el apellido es más fácil encontrarlo la próxima vez.',
              key: const Key('cl_tip_nombre'))
          : nada,
      const SizedBox(height: 16),
      _campo('Celular', _celular, key: 'cl_celular', nodo: _fCelular, foco: _nombre.text.isNotEmpty,
          hint: '300 000 0000', icono: Icons.smartphone_rounded, teclado: TextInputType.phone,
          formato: [FilteringTextInputFormatter.allow(RegExp(r'[\d +]'))],
          cambio: _revisarCelular),
      _dueno != null
          ? _avisoDueno(_dueno!)
          : _activo == 'celular'
              ? _tip('Léeselo en voz alta para confirmarlo. A este número le llegan el recibo y los avisos del separado por WhatsApp.',
                  key: const Key('cl_tip_celular'))
              : nada,
      const SizedBox(height: 16),
      _campo('Cédula / NIT', _cedula, key: 'cl_cedula', nodo: _fCedula, opcional: true,
          hint: 'Ej. 1085 123 456', icono: Icons.badge_outlined, teclado: TextInputType.number),
      _activo == 'cedula'
          ? _tip('¿Quiere factura a su nombre o le vas a fiar? Pídela. Si no la tiene o no quiere darla, '
              'toca «Crear y elegir» y listo.', key: const Key('cl_tip_cedula'))
          : nada,
      const SizedBox(height: 16),
      _fiar(),
    ];
  }

  Widget _avisoDueno(Cliente d) {
    final primero = d.nombre.trim().split(' ').first;
    return Container(
      key: const Key('cl_aviso_dueno'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(color: EP.ambarFondo, borderRadius: BorderRadius.circular(12),
          border: Border.all(color: EP.ambarBorde)),
      child: Row(children: [
        const Icon(Icons.warning_amber_rounded, size: 18, color: EP.ambar),
        const SizedBox(width: 10),
        Expanded(child: Text.rich(TextSpan(style: cf(size: 12.5, color: EP.ambar, h: 1.45), children: [
          const TextSpan(text: 'Este celular ya es de '),
          TextSpan(text: d.nombreCompleto, style: cf(size: 12.5, w: FontWeight.w800, color: EP.ambar)),
          const TextSpan(text: '. Si es él o ella, elígelo; si no, revisa el número.'),
        ]))),
        const SizedBox(width: 10),
        OutlinedButton(
          key: const Key('cl_elegir_dueno'),
          onPressed: () => Navigator.of(context).pop(d),
          style: OutlinedButton.styleFrom(
            foregroundColor: EP.ambar,
            backgroundColor: EP.blanco,
            side: const BorderSide(color: EP.ambar, width: 1.5),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text('Elegir a $primero', style: cf(size: 12.5, w: FontWeight.w800, color: EP.ambar)),
        ),
      ]),
    );
  }

  // Crédito aparte y plegado: casi nunca se usa al crear.
  Widget _fiar() => Container(
        decoration: BoxDecoration(
          border: Border.all(color: EP.borde, width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            key: const Key('cl_mas_datos'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _masDatos = !_masDatos),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
              child: Row(children: [
                const Icon(Icons.credit_card_rounded, size: 17, color: EP.gris),
                const SizedBox(width: 10),
                Expanded(child: Text.rich(TextSpan(children: [
                  TextSpan(text: '¿Le van a fiar? ', style: cf(size: 13, w: FontWeight.w700)),
                  TextSpan(text: 'Límite de crédito · solo con permiso del administrador',
                      style: cf(size: 12.5, color: EP.gris)),
                ]))),
                Icon(_masDatos ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: EP.gris),
              ]),
            ),
          ),
          if (_masDatos)
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 0, 13, 13),
              child: _campo('Límite de crédito', _credito, key: 'cl_credito', opcional: true, hint: '\$ 0',
                  teclado: TextInputType.number, formato: [FilteringTextInputFormatter.digitsOnly]),
            ),
        ]),
      );

  Widget _tip(String t, {Key? key}) => Container(
        key: key,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(color: EP.verdeFondo, borderRadius: BorderRadius.circular(9)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 1),
              child: Icon(Icons.lightbulb_outline_rounded, size: 15, color: EP.verde)),
          const SizedBox(width: 7),
          Expanded(child: Text(t, style: cf(size: 12.5, color: EP.verde, h: 1.45))),
        ]),
      );

  Widget _panelTips() {
    final activo = _activo == 'apellido' ? 'nombre' : _activo;
    Widget item(String clave, IconData icono, String titulo, String texto) {
      final on = activo == clave;
      return Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
        decoration: BoxDecoration(
          color: on ? EP.blanco : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? EP.verdeBorde : Colors.transparent, width: 1.5),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 30, height: 30,
            decoration: BoxDecoration(color: on ? EP.verde : EP.blanco, borderRadius: BorderRadius.circular(9)),
            child: Icon(icono, size: 16, color: on ? Colors.white : EP.verde),
          ),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: cf(size: 13.5, w: FontWeight.w800)),
            const SizedBox(height: 3),
            Text(texto, style: cf(size: 12.5, color: EP.gris, h: 1.45)),
          ])),
        ]),
      );
    }

    return Container(
      key: const Key('cl_panel_tips'),
      width: 290,
      decoration: const BoxDecoration(
        color: Color(0xFFF2FBF6),
        border: Border(left: BorderSide(color: Color(0xFFD7EFE2))),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Row(children: [
              const Icon(Icons.lightbulb_outline_rounded, size: 18, color: EP.verde),
              const SizedBox(width: 8),
              Text('Tips para pedir los datos', style: cf(size: 14, w: FontWeight.w800)),
            ]),
          ),
          item('nombre', Icons.person_outline_rounded, 'Nombre',
              'Escríbelo como el cliente lo dice. Con el apellido es más fácil encontrarlo la próxima vez.'),
          item('celular', Icons.chat_outlined, 'Celular',
              'Léeselo en voz alta para confirmarlo. Ahí le llegan el recibo y los avisos del separado por WhatsApp.'),
          item('cedula', Icons.badge_outlined, 'Cédula',
              'Pídela si el cliente quiere: sirve para la factura a su nombre, para fiarle y para no crearlo dos veces. '
                  'Si no la tiene o no quiere darla, sigue sin ella.'),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFD7EFE2))),
            child: Text.rich(TextSpan(style: cf(size: 12, color: EP.gris, h: 1.45), children: [
              const TextSpan(text: 'Lo opcional se puede completar después en '),
              TextSpan(text: 'Clientes', style: cf(size: 12, w: FontWeight.w800)),
              const TextSpan(text: '.'),
            ])),
          ),
        ]),
      ),
    );
  }

  /// Cómo va a quedar el cliente, antes de crearlo.
  Widget _asiQueda() {
    final nombre = [_nombre.text.trim(), _apellido.text.trim()].where((p) => p.isNotEmpty).join(' ');
    if (nombre.isEmpty) {
      return Row(key: const Key('cl_asi_queda'), children: [
        const Icon(Icons.person_outline_rounded, size: 16, color: EP.gris3),
        const SizedBox(width: 8),
        Flexible(child: Text('Escribe el nombre y el celular para crearlo',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12.5, color: EP.gris))),
      ]);
    }
    final ced = _cedula.text.trim();
    final cel = celularLocal(_celular.text);
    final celTxt = cel.length == 10
        ? '${cel.substring(0, 3)} ${cel.substring(3, 6)} ${cel.substring(6)}'
        : (cel.isEmpty ? 'Sin celular' : cel);
    return Row(key: const Key('cl_asi_queda'), children: [
      CircleAvatar(radius: 17, backgroundColor: EP.verdeFondo,
          child: Text(nombre[0].toUpperCase(), style: cf(size: 14, w: FontWeight.w800, color: EP.verde))),
      const SizedBox(width: 10),
      Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 13.5, w: FontWeight.w800)),
        Text('$celTxt · ${ced.isEmpty ? 'Sin cédula' : 'CC $ced'}',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: cf(size: 12, color: EP.gris)),
      ])),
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
          {required String key, FocusNode? nodo, bool foco = false, bool opcional = false, bool capital = false,
          String? hint, IconData? icono, TextInputType? teclado, List<TextInputFormatter>? formato,
          void Function(String)? cambio}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: rotulo.toUpperCase(), style: cf(size: 10.5, w: FontWeight.w800, color: EP.verde, ls: .6)),
          if (opcional)
            TextSpan(text: '  · opcional', style: cf(size: 11, w: FontWeight.w600, color: EP.gris3))
          else
            TextSpan(text: ' *', style: cf(size: 11, w: FontWeight.w800, color: EP.verde)),
        ])),
        const SizedBox(height: 6),
        TextField(
          key: Key(key),
          controller: c,
          focusNode: nodo,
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
