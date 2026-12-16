import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../models/cliente.dart';
import '../../../providers/cliente_provider.dart';
import '../../admin_inicio/dock_escritorio.dart' show IconoModulo;
import '../widgets/cliente_contacto.dart' show celularLocal, telefonoBonito;
import '../widgets/cliente_form.dart' show leerPesos;
import 'comun_clientes_pc.dart';
import 'historial_cliente.dart' show pesosPc;

/// Lo que devuelve la ventana al guardar.
typedef ClienteGuardado = ({Cliente cliente, bool venderle});

/// Ventana para crear (o editar) un cliente en el computador: a la izquierda
/// cómo se va a ver, a la derecha lo que hay que llenar. Solo el nombre y el
/// celular son obligatorios; lo demás va plegado en «Más datos».
class ClienteNuevoPc extends StatefulWidget {
  final Cliente? cliente;
  final int? tiendaId;

  /// Los clientes de la tienda, para avisar si el celular ya está. null si
  /// la lista está filtrada (no se puede asegurar que no esté).
  final List<Cliente>? existentes;

  const ClienteNuevoPc({super.key, this.cliente, this.tiendaId, this.existentes});

  static Future<ClienteGuardado?> mostrar(
    BuildContext context, {
    Cliente? cliente,
    int? tiendaId,
    List<Cliente>? existentes,
  }) =>
      showDialog<ClienteGuardado>(
        context: context,
        barrierColor: const Color(0x4706281E),
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920, maxHeight: 540),
            child: ClienteNuevoPc(cliente: cliente, tiendaId: tiendaId, existentes: existentes),
          ),
        ),
      );

  @override
  State<ClienteNuevoPc> createState() => _ClienteNuevoPcState();
}

class _ClienteNuevoPcState extends State<ClienteNuevoPc> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _apellido = TextEditingController();
  final _celular = TextEditingController();
  final _cedula = TextEditingController();
  final _correo = TextEditingController();
  final _direccion = TextEditingController();
  final _cupo = TextEditingController();
  bool _mas = false;
  bool _intento = false;
  String? _error;

  bool get _editando => widget.cliente != null;

  @override
  void initState() {
    super.initState();
    final c = widget.cliente;
    if (c != null) {
      _nombre.text = c.nombre;
      _apellido.text = c.apellido;
      _celular.text = telefonoBonito(c.telefono);
      _cedula.text = c.cedulaNit ?? '';
      _correo.text = c.email;
      _direccion.text = c.direccion;
      if (c.limiteCredito > 0) _cupo.text = pesosPc(c.limiteCredito).substring(1);
      _mas = c.email.isNotEmpty || c.direccion.isNotEmpty || c.limiteCredito > 0;
    }
    for (final t in [_nombre, _apellido, _celular]) {
      t.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final t in [_nombre, _apellido, _celular, _cedula, _correo, _direccion, _cupo]) {
      t.dispose();
    }
    super.dispose();
  }

  /// El cliente que ya tiene ese celular (si hay).
  Cliente? get _repetido {
    final d = celularLocal(_celular.text);
    if (d.length < 7) return null;
    return widget.existentes
        ?.where((c) => c.id != widget.cliente?.id && celularLocal(c.telefono) == d)
        .firstOrNull;
  }

  Future<void> _guardar({bool venderle = false}) async {
    setState(() {
      _error = null;
      _intento = true;
    });
    if (!_form.currentState!.validate()) return;
    final prov = context.read<ClienteProvider>();
    final data = {
      'nombre': _nombre.text.trim(),
      'apellido': _apellido.text.trim(),
      'cedula_nit': _cedula.text.trim().isEmpty ? null : _cedula.text.trim(),
      'telefono': celularLocal(_celular.text),
      'email': _correo.text.trim(),
      'direccion': _direccion.text.trim(),
      'limite_credito': leerPesos(_cupo.text) ?? 0,
      if (widget.tiendaId != null) 'tienda': widget.tiendaId,
    };
    final ok = _editando
        ? await prov.editarCliente(widget.cliente!.id, data)
        : await prov.crearCliente(data);
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = prov.error ?? 'No se pudo guardar. Intenta otra vez.');
      return;
    }
    final guardado = _editando
        ? prov.clientes.where((c) => c.id == widget.cliente!.id).firstOrNull ?? widget.cliente!
        : prov.clientes.first;
    Navigator.pop<ClienteGuardado>(context, (cliente: guardado, venderle: venderle));
  }

  @override
  Widget build(BuildContext context) {
    final nombre = _nombre.text.trim();
    final completo = '$nombre ${_apellido.text.trim()}'.trim();
    final color = colorDeNombre(completo);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        color: Colors.white,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _vista(completo, color),
          Expanded(child: _formulario()),
        ]),
      ),
    );
  }

  Widget _vista(String completo, Color color) {
    final tel = celularLocal(_celular.text);
    return Container(
      width: 300,
      padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(color, Colors.white, .82)!, Color.lerp(color, Colors.white, .93)!, Colors.white],
          stops: const [0, .45, 1],
        ),
        border: Border(right: BorderSide(color: Color.lerp(color, Colors.white, .85)!)),
      ),
      child: Column(children: [
        Text('ASÍ SE VA A VER', style: fPc(11.5, FontWeight.w800, Color.lerp(color, Colors.black, .45)!, espacio: .6)),
        const SizedBox(height: 14),
        Container(
          key: const Key('nuevo_vista'),
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Color.lerp(color, Colors.white, .7)!),
            boxShadow: [BoxShadow(color: color.withValues(alpha: .10), blurRadius: 18, offset: const Offset(0, 6))],
          ),
          child: Column(children: [
            AvatarCliente(
              iniciales: completo.isEmpty ? '?' : inicialesDe(_nombre.text, _apellido.text),
              color: completo.isEmpty ? const Color(0xFFCBD5E1) : color,
              tam: 72,
              aro: true,
            ),
            const SizedBox(height: 10),
            Text(completo.isEmpty ? 'Nombre del cliente' : completo,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: fPc(17, FontWeight.w800, completo.isEmpty ? CPc.tintaTenue : CPc.tinta)),
            const SizedBox(height: 2),
            Text(tel.isEmpty ? 'celular' : telefonoBonito(tel), style: fPc(13, FontWeight.w500, CPc.tintaSuave)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: CPc.fondo, borderRadius: BorderRadius.circular(99)),
              child: Text(_editando ? 'Cliente desde ${mesesPc[widget.cliente!.createdAt.month - 1]} ${widget.cliente!.createdAt.year}' : 'Cliente nuevo',
                  style: fPc(11.5, FontWeight.w800, CPc.verde)),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Text('el color sale solo, según el nombre', style: fPc(11.5, FontWeight.w500, CPc.tintaTenue)),
        const Spacer(),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Color.lerp(color, Colors.white, .7)!),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.lightbulb_outline_rounded, size: 16, color: CPc.ambar),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Con el celular le llegan sus recibos y recordatorios por WhatsApp.',
                  style: fPc(12, FontWeight.w500, CPc.tintaSuave, alto: 1.5)),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _formulario() {
    final guardando = context.select<ClienteProvider, bool>((p) => p.guardando);
    final repetido = _repetido;
    final tel = celularLocal(_celular.text);
    String? notaCel;
    Color colorNota = CPc.tintaTenue;
    if (repetido != null) {
      notaCel = 'Ojo: ya está ${repetido.nombreCompleto} con este número';
      colorNota = CPc.ambar;
    } else if (tel.length == 10 && widget.existentes != null) {
      notaCel = '✓ No hay otro cliente con este número';
      colorNota = CPc.verde;
    }
    return Form(
      key: _form,
      // Después del primer intento, cada aviso se va apenas se corrige.
      autovalidateMode: _intento ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const IconoModulo(icono: 'clientes', fondo: Color(0xFFDBEAFE), tam: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_editando ? 'Editar cliente' : 'Cliente nuevo',
                        style: fPc(20, FontWeight.w800, CPc.tinta, espacio: -.3)),
                    const SizedBox(height: 3),
                    Text(_editando ? 'Cambia lo que necesites y guarda.' : 'Solo el nombre y el celular son obligatorios.',
                        style: fPc(13, FontWeight.w500, CPc.tintaTenue)),
                  ]),
                ),
                _cerrar(),
              ]),
              const SizedBox(height: 16),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: _campo('Nombre', _nombre,
                      llave: 'nuevo_nombre',
                      foco: !_editando,
                      validar: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nombre' : null),
                ),
                const SizedBox(width: 12),
                Expanded(child: _campo('Apellido', _apellido, llave: 'nuevo_apellido')),
              ]),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: _campo('Celular', _celular,
                      llave: 'nuevo_celular',
                      hint: '311 737 4019',
                      numeros: true,
                      nota: notaCel,
                      colorNota: colorNota,
                      validar: (v) {
                        final d = celularLocal(v ?? '');
                        if (d.isEmpty) return 'Escribe el celular';
                        if (d.length == 10 || d.length == 7) return null;
                        return 'Son 10 números';
                      }),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _campo('Cédula', _cedula,
                      llave: 'nuevo_cedula', hint: 'si la da', numeros: true, nota: 'sirve para la factura electrónica'),
                ),
              ]),
              const SizedBox(height: 14),
              _masDatos(),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, key: const Key('nuevo_error'), style: fPc(12.5, FontWeight.w600, CPc.rojo)),
              ],
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 6, 28, 22),
          child: Row(children: [
            SizedBox(
              height: 46,
              child: OutlinedButton(
                onPressed: guardando ? null : () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: CPc.borde, width: 1.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                child: Text('Cancelar', style: fPc(14, FontWeight.w700, CPc.tintaSuave)),
              ),
            ),
            const Spacer(),
            if (!_editando) ...[
              SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  key: const Key('nuevo_vender'),
                  onPressed: guardando ? null : () => _guardar(venderle: true),
                  icon: const Icon(Icons.shopping_cart_outlined, size: 17, color: CPc.verde),
                  label: Text('Guardar y venderle', style: fPc(14, FontWeight.w800, CPc.verde)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: CPc.bordeFuerte, width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            BotonVerdePc(
              key: const Key('nuevo_guardar'),
              texto: guardando ? 'Guardando…' : (_editando ? 'Guardar cambios' : 'Guardar cliente'),
              icono: Icons.check_rounded,
              alto: 46,
              onTap: guardando ? null : _guardar,
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _cerrar() => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => Navigator.pop(context),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: CPc.borde)),
          child: const Icon(Icons.close_rounded, size: 18, color: CPc.tintaTenue),
        ),
      );

  Widget _masDatos() => Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), border: Border.all(color: CPc.borde)),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Material(
            color: CPc.suave,
            child: InkWell(
              key: const Key('nuevo_mas'),
              onTap: () => setState(() => _mas = !_mas),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(children: [
                  Text('Más datos', style: fPc(13.5, FontWeight.w800, CPc.tinta)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('correo, dirección y fiado · opcional',
                        overflow: TextOverflow.ellipsis, style: fPc(12, FontWeight.w500, CPc.tintaTenue)),
                  ),
                  Icon(_mas ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: CPc.tintaTenue, size: 20),
                ]),
              ),
            ),
          ),
          if (_mas)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: _campo('Correo', _correo, llave: 'nuevo_correo', hint: 'nombre@correo.com', validar: (v) {
                    final t = (v ?? '').trim();
                    if (t.isEmpty) return null;
                    return RegExp(r'^[\w\.\-+]+@[\w\.-]+\.\w+$').hasMatch(t) ? null : 'Revisa el correo';
                  }),
                ),
                const SizedBox(width: 12),
                Expanded(child: _campo('Dirección', _direccion, llave: 'nuevo_direccion', hint: 'barrio, calle…')),
                const SizedBox(width: 12),
                SizedBox(
                  width: 160,
                  child: _campo('Cupo de fiado', _cupo,
                      llave: 'nuevo_cupo', hint: '0 = no fía', numeros: true, prefijo: r'$'),
                ),
              ]),
            ),
        ]),
      );

  Widget _campo(
    String etiqueta,
    TextEditingController ctrl, {
    required String llave,
    String? hint,
    bool numeros = false,
    bool foco = false,
    String? nota,
    Color colorNota = CPc.tintaTenue,
    String? prefijo,
    String? Function(String?)? validar,
  }) {
    OutlineInputBorder borde(Color c, [double w = 1.5]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(etiqueta, style: fPc(12, FontWeight.w700, CPc.tintaSuave)),
      const SizedBox(height: 5),
      TextFormField(
        key: Key(llave),
        controller: ctrl,
        autofocus: foco,
        validator: validar,
        keyboardType: numeros ? TextInputType.number : TextInputType.text,
        textCapitalization: numeros ? TextCapitalization.none : TextCapitalization.words,
        inputFormatters: numeros ? [FilteringTextInputFormatter.allow(RegExp(r'[\d. ]'))] : null,
        style: fPc(14, FontWeight.w600, CPc.tinta),
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: fPc(14, FontWeight.w500, const Color(0xFFA7B8B0)),
          prefixText: prefijo == null ? null : '$prefijo ',
          prefixStyle: fPc(14, FontWeight.w800, CPc.verde),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          enabledBorder: borde(CPc.bordeFuerte),
          focusedBorder: borde(CPc.verdeVivo, 2),
          errorBorder: borde(CPc.rojo),
          focusedErrorBorder: borde(CPc.rojo, 2),
          border: borde(CPc.bordeFuerte),
          errorStyle: fPc(11.5, FontWeight.w600, CPc.rojo),
        ),
      ),
      if (nota != null) ...[
        const SizedBox(height: 4),
        Text(nota, style: fPc(11.5, FontWeight.w500, colorNota)),
      ],
    ]);
  }
}
