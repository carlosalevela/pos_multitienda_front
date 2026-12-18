// «Ver planilla grande»: el formato oficial completo, tal como se copia al
// papel, con lo que hay que copiar resaltado en amarillo. Se puede acercar
// (rueda del ratón o dos dedos) y desde aquí se manda, guarda o imprime.

import 'package:flutter/material.dart';

import '../../../widgets/tablero_pc.dart';
import '../../caja/widgets/registro_movimiento_diario.dart';
import 'acciones_formato.dart';
import 'formato_vista.dart';

Future<void> mostrarPlanillaGrande(BuildContext context, VistaTurno v) => showDialog(
      context: context,
      builder: (_) => _PlanillaGrande(vista: v),
    );

class _PlanillaGrande extends StatefulWidget {
  final VistaTurno vista;
  const _PlanillaGrande({required this.vista});

  @override
  State<_PlanillaGrande> createState() => _PlanillaGrandeState();
}

class _PlanillaGrandeState extends State<_PlanillaGrande> {
  AccionFormato? _accion;

  Future<void> _hacer(AccionFormato a) async {
    if (_accion != null) return;
    setState(() => _accion = a);
    try {
      await hacerAccion(context, widget.vista, a);
    } finally {
      if (mounted) setState(() => _accion = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vista;
    final t = v.turno;
    final d = diaDelTurno(t);
    final e = estiloCuadre(v.cuadre);
    final pastilla = v.cuadre == Cuadre.cuadro ? 'Cuadró' : '${e.texto} ${plataF(v.diferencia.abs())}';

    Widget boton(AccionFormato a, String texto, String icono, {bool principal = false}) {
      final ocupado = _accion == a;
      final hijo = Row(mainAxisSize: MainAxisSize.min, children: [
        if (ocupado)
          SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: principal ? Colors.white : FV.verde))
        else
          IconoPropio(icono, tam: principal ? 24 : 21, fondo: principal ? Colors.white : Colors.transparent,
              radio: 6, sombra: false),
        const SizedBox(width: 7),
        Text(texto, style: fT(13, principal ? FontWeight.w800 : FontWeight.w700, principal ? Colors.white : FV.tinta)),
      ]);
      final f = _accion == null ? () => _hacer(a) : null;
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: SizedBox(
          height: 38,
          child: principal
              ? FilledButton(
                  key: Key('fmt_grande_${a.name}'),
                  onPressed: f,
                  style: FilledButton.styleFrom(
                    backgroundColor: FV.verde,
                    padding: const EdgeInsets.fromLTRB(8, 0, 14, 0),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  child: hijo)
              : OutlinedButton(
                  key: Key('fmt_grande_${a.name}'),
                  onPressed: f,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: FV.bordeFuerte),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  child: hijo),
        ),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            decoration: const BoxDecoration(color: FV.encabezado, border: Border(bottom: BorderSide(color: FV.borde))),
            child: Row(children: [
              const IconoPropio('formatos', tam: 40, fondo: Colors.white, sombra: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Registro de movimiento diario', style: fT(17, FontWeight.w800, FV.tinta)),
                  Text('Turno #${t.id} · ${tituloDia(d).toLowerCase()} · ${t.empleadoNombre}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: fT(12, FontWeight.w400, FV.tinta2)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: e.fondo, borderRadius: BorderRadius.circular(99)),
                child: Text(pastilla, style: fT(12, FontWeight.w800, e.tinta)),
              ),
              boton(AccionFormato.whatsapp, 'WhatsApp', 'cierre_mensaje'),
              boton(AccionFormato.guardar, 'Guardar PDF', 'cierre_pdf'),
              boton(AccionFormato.imprimir, 'Imprimir', 'cierre_imprimir', principal: true),
              const SizedBox(width: 8),
              SizedBox(
                width: 36,
                height: 36,
                child: OutlinedButton(
                  key: const Key('fmt_grande_cerrar'),
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    side: const BorderSide(color: FV.borde),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Icon(Icons.close_rounded, size: 18, color: FV.tinta2),
                ),
              ),
            ]),
          ),
          Flexible(
            child: Container(
              color: const Color(0xFFE9EFEC),
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 3,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Material(
                    elevation: 2,
                    color: Colors.white,
                    child: RegistroMovimientoDiario(data: v.registro, resaltar: true),
                  ),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: FV.borde))),
            child: Row(children: [
              Container(width: 30, height: 12, decoration: BoxDecoration(
                  color: RegistroMovimientoDiario.amarillo, borderRadius: BorderRadius.circular(3),
                  border: Border.all(color: const Color(0xFFFDE68A)))),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Lo resaltado es lo que se copia al formato de papel. Para acercar, usa la rueda del ratón.',
                    style: fT(12, FontWeight.w400, FV.tinta2)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
