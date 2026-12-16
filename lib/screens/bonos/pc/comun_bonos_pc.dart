// Piezas comunes de Bonos en el computador: colores por origen, fechas,
// tarjetas blancas, el buscador de clientes y el botón «‹ Bonos».

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/bono.dart';
import '../../../models/cliente.dart';
import '../../../services/cliente_service.dart';
import '../../../services/metodo_pago_texto.dart';
import '../../../widgets/tablero_pc.dart';

/// Colores de Bonos (verde de la app, azul para lo de otra tienda).
class BC {
  static const filaSel = Color(0xFFF0FDF8);
  static const verdeOscuro = Color(0xFF065F46);
  static const azulOscuro = Color(0xFF0369A1);
  static const azulTinta = Color(0xFF075985);
  static const azulSuave = Color(0xFFF0F9FF);
  static const azulBorde = Color(0xFFBAE6FD);
  static const azulVivo = Color(0xFF0EA5E9);
  static const ambarTinta = Color(0xFF92400E);
  static const rojoTinta = Color(0xFF9F1239);
}

/// De dónde salió el bono: vendido aquí, saldo a favor u otra tienda.
class OrigenBono {
  final String clave, texto;
  final Color color, chipFondo, chipTinta;
  const OrigenBono(this.clave, this.texto, this.color, this.chipFondo, this.chipTinta);

  static const aqui = OrigenBono('aqui', 'Vendido aquí', TPc.verdeVivo, TPc.borde, BC.verdeOscuro);
  static const favor = OrigenBono('favor', 'Saldo a favor', TPc.ambarVivo, TPc.ambarSuave, BC.ambarTinta);
  static const otra = OrigenBono('otra', 'Otra tienda', BC.azulVivo, TPc.azulFondo, BC.azulTinta);

  static OrigenBono de(Bono b) => b.esOtraTienda ? otra : (b.esSaldoFavor ? favor : aqui);
}

const _meses = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _dias = ['', 'lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

DateTime? fechaBono(String iso) => iso.isEmpty ? null : DateTime.tryParse(iso)?.toLocal();

/// «9 ene» o «9 ene 2027».
String fechaCortaB(String iso, {bool anio = false}) {
  final d = fechaBono(iso);
  if (d == null) return '';
  return '${d.day} ${_meses[d.month]}${anio ? ' ${d.year}' : ''}';
}

/// «mar 15 dic».
String hoyTexto([DateTime? d]) {
  final x = d ?? DateTime.now();
  return '${_dias[x.weekday]} ${x.day} ${_meses[x.month]}';
}

/// «3:12 p. m.»
String horaB(String iso) {
  final d = fechaBono(iso);
  if (d == null) return '';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

bool esHoy(String iso) {
  final d = fechaBono(iso);
  final h = DateTime.now();
  return d != null && d.year == h.year && d.month == h.month && d.day == h.day;
}

/// Días que le faltan para vencer (negativo si ya venció).
int? diasParaVencer(Bono b) {
  final d = fechaBono(b.fechaVencimiento);
  if (d == null) return null;
  final h = DateTime.now();
  return DateTime(d.year, d.month, d.day).difference(DateTime(h.year, h.month, h.day)).inDays;
}

String enDias(int n) => n == 0 ? 'hoy' : (n == 1 ? 'mañana' : 'en $n días');

/// Lo que se ve en la columna «Vence»: estado si ya no se puede usar, si
/// vence en 30 días cuántos faltan (en ámbar), y si no la fecha.
({String texto, Color color}) venceDe(Bono b) {
  switch (b.estadoReal) {
    case 'redimido':
      return (texto: 'Usado todo', color: TPc.tintaTenue);
    case 'cancelado':
      return (texto: 'Cancelado', color: TPc.rojo);
    case 'vencido':
      return (texto: 'Venció ${fechaCortaB(b.fechaVencimiento)}', color: TPc.rojo);
  }
  final n = diasParaVencer(b);
  if (n != null && n <= 30) return (texto: 'vence ${enDias(n)}', color: TPc.ambar);
  return (texto: fechaCortaB(b.fechaVencimiento, anio: true), color: TPc.tintaSuave);
}

/// La línea de abajo del cliente: lo último que pasó con el bono.
String ultimoMovimiento(Bono b) {
  if (b.ultimaFactura != null && b.ultimoMonto > 0) {
    return 'Usó ${pesosT(b.ultimoMonto)} en ${b.ultimaFactura}';
  }
  if (b.esOtraTienda) {
    final papel = b.papelNumero.isNotEmpty ? ' · papel ${b.papelNumero}' : '';
    return 'De ${b.tiendaExterna.isEmpty ? 'otra tienda' : b.tiendaExterna}$papel';
  }
  if (b.esSaldoFavor) {
    final ref = (b.factura ?? '').isNotEmpty ? ' · ${b.factura}' : '';
    return '${b.origen == 'separado' ? 'Separado cancelado' : 'Devolución o cambio'}$ref';
  }
  final cuando = esHoy(b.createdAt) ? 'hoy' : fechaCortaB(b.createdAt);
  final metodo = b.metodoPago.isEmpty ? '' : ' · ${textoMetodoPago(b.metodoPago, corto: true).toLowerCase()}';
  return 'Vendido $cuando$metodo';
}

String nombreCliente(Bono b) => (b.clienteNombre ?? '').trim().isEmpty ? 'Al portador' : b.clienteNombre!.trim();

/// Tarjeta blanca con borde verde clarito.
class CajaB extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color fondo, borde;
  final double radio;
  const CajaB({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 14),
    this.fondo = Colors.white,
    this.borde = TPc.borde,
    this.radio = 16,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: fondo,
      borderRadius: BorderRadius.circular(radio),
      border: Border.all(color: borde),
    ),
    child: child,
  );
}

/// «1 · ¿De cuánto es?»
class PasoB extends StatelessWidget {
  final String numero, titulo;
  final String? nota;
  final Color color;
  const PasoB(this.numero, this.titulo, {super.key, this.nota, this.color = TPc.verde});

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: numero, style: fT(14.5, FontWeight.w800, color)),
        TextSpan(text: ' · $titulo', style: fT(14.5, FontWeight.w800, TPc.tinta)),
        if (nota != null) TextSpan(text: '  $nota', style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
      ],
    ),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}

/// «‹ Bonos» y el título de la pantalla.
class CabezaB extends StatelessWidget {
  final String titulo;
  final VoidCallback onVolver;
  final Widget? extra;
  final bool mono;
  const CabezaB({super.key, required this.titulo, required this.onVolver, this.extra, this.mono = false});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 38,
    child: Row(
      children: [
        Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
            side: const BorderSide(color: TPc.borde),
          ),
          child: InkWell(
            key: const Key('bono_volver'),
            borderRadius: BorderRadius.circular(11),
            onTap: onVolver,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Icon(Icons.chevron_left_rounded, size: 18, color: TPc.tinta),
                  Text('Bonos', style: fT(13.5, FontWeight.w700, TPc.tinta)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            titulo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mono
                ? fT(19, FontWeight.w800, TPc.tinta, espacio: 1).copyWith(fontFamily: 'monospace')
                : fT(20, FontWeight.w800, TPc.tinta),
          ),
        ),
        if (extra != null) ...[const SizedBox(width: 10), extra!],
      ],
    ),
  );
}

/// Chip de color del origen.
class ChipOrigen extends StatelessWidget {
  final OrigenBono o;
  const ChipOrigen(this.o, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: o.chipFondo, borderRadius: BorderRadius.circular(99)),
    child: Text(o.texto, maxLines: 1, style: fT(11.5, FontWeight.w800, o.chipTinta)),
  );
}

/// Barrita de lo que le queda.
class BarraSaldo extends StatelessWidget {
  final double parte;
  final Color color, fondo;
  final double alto;
  const BarraSaldo(this.parte, {super.key, required this.color, this.fondo = TPc.fondo, this.alto = 5});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(99),
    child: Container(
      height: alto,
      color: fondo,
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: parte.clamp(0.0, 1.0),
        child: Container(color: color),
      ),
    ),
  );
}

/// Campo de texto con borde verde clarito (o del color dado al escribir).
class CampoB extends StatelessWidget {
  final TextEditingController ctrl;
  final String? hint;
  final double alto, letra;
  final FontWeight peso;
  final Color foco;
  final bool numeros, oculto, mono;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? prefijo;
  final FocusNode? focusNode;
  final bool resaltado;
  const CampoB({
    super.key,
    required this.ctrl,
    this.hint,
    this.alto = 42,
    this.letra = 15,
    this.peso = FontWeight.w600,
    this.foco = TPc.verdeVivo,
    this.numeros = false,
    this.oculto = false,
    this.mono = false,
    this.onChanged,
    this.onSubmitted,
    this.prefijo,
    this.focusNode,
    this.resaltado = false,
  });

  @override
  Widget build(BuildContext context) {
    final estilo = (mono ? fT(letra, peso, TPc.tinta).copyWith(fontFamily: 'monospace') : fT(letra, peso, TPc.tinta)).copyWith(
      height: 1.2,
    );
    // Alto fijo: el relleno de arriba y abajo centra el texto.
    final vertical = ((alto - letra * 1.2) / 2 - 2).clamp(2.0, 40.0);
    OutlineInputBorder borde(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: BorderSide(color: c, width: w),
    );
    return SizedBox(
      height: alto,
      child: TextField(
        controller: ctrl,
        focusNode: focusNode,
        obscureText: oculto,
        keyboardType: numeros ? TextInputType.number : TextInputType.text,
        inputFormatters: numeros ? [FilteringTextInputFormatter.digitsOnly, MilesB()] : null,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: estilo,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: fT(letra * .9, FontWeight.w500, TPc.tintaTenue, alto: 1.2),
          prefixIcon: prefijo,
          prefixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 0),
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: vertical),
          filled: true,
          fillColor: Colors.white,
          enabledBorder: borde(resaltado ? foco : TPc.borde, resaltado ? 2 : 1.5),
          focusedBorder: borde(foco, 2),
          border: borde(TPc.borde, 1.5),
        ),
      ),
    );
  }
}

/// Pone los puntos de mil mientras se escribe: 25000 → 25.000.
class MilesB extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue a, TextEditingValue n) {
    final d = n.text.replaceAll(RegExp(r'\D'), '');
    if (d.isEmpty) return const TextEditingValue();
    final t = pesosT(int.parse(d)).substring(1);
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

double leerPesosB(String t) => double.tryParse(t.replaceAll(RegExp(r'\D'), '')) ?? 0;

/// Etiqueta en mayúsculas encima de un campo.
class EtiquetaB extends StatelessWidget {
  final String texto;
  const EtiquetaB(this.texto, {super.key});
  @override
  Widget build(BuildContext context) => Text(texto, style: fT(12, FontWeight.w800, TPc.tintaSuave, espacio: .4));
}

/// Círculo con las iniciales del cliente.
class InicialesB extends StatelessWidget {
  final String nombre;
  final double tam;
  const InicialesB(this.nombre, {super.key, this.tam = 32});

  static const _colores = [
    Color(0xFF0EA5E9),
    Color(0xFFEF4444),
    Color(0xFFF59E0B),
    Color(0xFF10B981),
    Color(0xFFEC4899),
    Color(0xFF0D9488),
    Color(0xFF6366F1),
  ];

  @override
  Widget build(BuildContext context) {
    final p = nombre.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    final ini = p.isEmpty ? '—' : (p.length == 1 ? p[0][0] : '${p[0][0]}${p[1][0]}').toUpperCase();
    final color = p.isEmpty ? const Color(0xFF94A3B8) : _colores[nombre.codeUnits.fold(0, (a, b) => a + b) % _colores.length];
    return Container(
      width: tam,
      height: tam,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(ini, style: fT(tam * .37, FontWeight.w800, Colors.white)),
    );
  }
}

/// Fila para elegir (radio): punto, título y nota.
class OpcionB extends StatelessWidget {
  final String titulo, nota;
  final bool sel;
  final VoidCallback onTap;
  final double alto;
  final Color color, fondoSel;
  final Widget? derecha;
  final Key? clave;
  const OpcionB({
    required this.titulo,
    required this.nota,
    required this.sel,
    required this.onTap,
    this.alto = 54,
    this.color = TPc.verdeVivo,
    this.fondoSel = BC.filaSel,
    this.derecha,
    this.clave,
  }) : super(key: clave);

  @override
  Widget build(BuildContext context) => Material(
    color: sel ? fondoSel : Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: sel ? color : TPc.borde, width: 2),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: SizedBox(
        height: alto,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: sel ? color : TPc.bordeFuerte, width: 2),
                  color: sel ? color : Colors.white,
                ),
                child: sel ? const Icon(Icons.check_rounded, size: 12, color: Colors.white) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(14.5, FontWeight.w700, TPc.tinta)),
                    if (nota.isNotEmpty)
                      Text(nota, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, TPc.tintaSuave)),
                  ],
                ),
              ),
              ?derecha,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Buscar y elegir el cliente del bono. Sin escribir muestra los últimos
/// atendidos; «Al portador» deja el bono sin cliente.
class BuscaClienteB extends StatefulWidget {
  final Cliente? elegido;
  final ValueChanged<Cliente?> onElegir;
  final Future<List<Cliente>> Function(String q)? buscar;

  /// Cuántos mostrar (según el alto disponible).
  final int maximo;
  final bool conPortador;
  const BuscaClienteB({
    super.key,
    required this.elegido,
    required this.onElegir,
    this.buscar,
    this.maximo = 4,
    this.conPortador = true,
  });

  @override
  State<BuscaClienteB> createState() => _BuscaClienteBState();
}

class _BuscaClienteBState extends State<BuscaClienteB> {
  final _ctrl = TextEditingController();
  Timer? _espera;
  List<Cliente> _lista = [];
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    _cargar('');
  }

  @override
  void dispose() {
    _espera?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _cargar(String q) async {
    setState(() => _cargando = true);
    List<Cliente> r;
    try {
      r = await (widget.buscar ?? (q) => ClienteService().getClientesSimple(q: q))(q.trim());
    } catch (_) {
      r = [];
    }
    if (!mounted || _ctrl.text.trim() != q.trim()) return;
    setState(() {
      _lista = r;
      _cargando = false;
    });
  }

  String _dato(Cliente c) {
    final partes = [if ((c.cedulaNit ?? '').isNotEmpty) 'C.C. ${c.cedulaNit}', if (c.telefono.isNotEmpty) c.telefono];
    return partes.isEmpty ? 'Sin datos de contacto' : partes.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final el = widget.elegido;
    final otros = _lista.where((c) => c.id != el?.id).take(widget.maximo - (el == null ? 0 : 1)).toList();
    final filas = <Widget>[
      if (el != null) _fila(el.nombreCompleto, _dato(el), true, () => widget.onElegir(null), clave: 'cli_${el.id}'),
      for (final c in otros) _fila(c.nombreCompleto, _dato(c), false, () => widget.onElegir(c), clave: 'cli_${c.id}'),
      if (widget.conPortador)
        _fila(
          'Al portador',
          'Lo usa quien traiga el código',
          el == null,
          () => widget.onElegir(null),
          portador: true,
          clave: 'cli_portador',
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CampoB(
          key: const Key('bono_buscar_cliente'),
          ctrl: _ctrl,
          hint: 'Nombre, cédula o celular…',
          alto: 40,
          letra: 14,
          peso: FontWeight.w500,
          prefijo: const Icon(Icons.search_rounded, size: 18, color: TPc.tintaTenue),
          onChanged: (t) {
            _espera?.cancel();
            _espera = Timer(const Duration(milliseconds: 300), () => _cargar(t));
          },
        ),
        const SizedBox(height: 8),
        if (_cargando && _lista.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Center(
              child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: TPc.verde)),
            ),
          )
        else if (_ctrl.text.trim().isNotEmpty && otros.isEmpty && el == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text('No hay clientes con «${_ctrl.text.trim()}».', style: fT(12.5, FontWeight.w500, TPc.tintaSuave)),
          ),
        for (final f in filas) Padding(padding: const EdgeInsets.only(bottom: 6), child: f),
      ],
    );
  }

  Widget _fila(String nombre, String dato, bool sel, VoidCallback onTap, {bool portador = false, required String clave}) =>
      Material(
        color: sel ? BC.filaSel : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(color: sel ? TPc.verdeVivo : TPc.fondo, width: 1.5),
        ),
        child: InkWell(
          key: Key(clave),
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                InicialesB(portador ? '' : nombre),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(13.5, FontWeight.w700, TPc.tinta)),
                      Text(dato, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w500, TPc.tintaSuave)),
                    ],
                  ),
                ),
                if (sel) const Icon(Icons.check_circle_rounded, size: 18, color: TPc.verdeVivo),
              ],
            ),
          ),
        ),
      );
}

/// Botón ancho de color (acción principal).
class BotonB extends StatelessWidget {
  final String texto;
  final VoidCallback? onTap;
  final Color color;
  final double alto, letra;
  final bool cargando;
  final Key? clave;
  const BotonB(
    this.texto, {
    this.clave,
    this.onTap,
    this.color = TPc.verde,
    this.alto = 54,
    this.letra = 16,
    this.cargando = false,
  }) : super(key: clave);

  @override
  Widget build(BuildContext context) => SizedBox(
    height: alto,
    child: Material(
      color: onTap == null ? color.withValues(alpha: .45) : color,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: cargando ? null : onTap,
        child: Center(
          child: cargando
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              : Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(letra, FontWeight.w800, Colors.white)),
        ),
      ),
    ),
  );
}

/// Botón blanco con borde.
class BotonBordeB extends StatelessWidget {
  final String texto;
  final VoidCallback? onTap;
  final Color color, borde;
  final double alto;
  final Key? clave;
  const BotonBordeB(this.texto, {this.clave, this.onTap, this.color = TPc.tinta, this.borde = TPc.borde, this.alto = 42})
    : super(key: clave);

  @override
  Widget build(BuildContext context) => SizedBox(
    height: alto,
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borde, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Center(
          child: Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: fT(13.5, FontWeight.w700, onTap == null ? TPc.tintaTenue : color),
          ),
        ),
      ),
    ),
  );
}

/// Fila «etiqueta ........ valor».
class DatoB extends StatelessWidget {
  final String k, v;
  final double letra;
  final Color? colorV;
  const DatoB(this.k, this.v, {super.key, this.letra = 13.5, this.colorV});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(k, style: fT(letra, FontWeight.w500, TPc.tintaSuave)),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          v,
          textAlign: TextAlign.right,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: fT(letra, FontWeight.w700, colorV ?? TPc.tinta),
        ),
      ),
    ],
  );
}

/// Aviso corto abajo de la pantalla.
void avisoB(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(msg),
      backgroundColor: error ? TPc.rojo : TPc.verde,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ),
  );
}
