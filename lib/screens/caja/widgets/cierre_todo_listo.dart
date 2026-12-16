import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'caja_estilo.dart';

/// Cómo va cada cosa que se hace después de cerrar la caja.
enum EstadoPaso { enCurso, listo, fallo, omitido }

class PasoCierre {
  final EstadoPaso estado;
  final String texto;
  const PasoCierre(this.estado, this.texto);

  bool get termino => estado != EstadoPaso.enCurso;
}

/// Lo que la ventana «Todo listo» muestra en vivo. El cierre lo va llenando
/// mientras imprime y envía; la ventana solo lo dibuja.
class ProgresoCierre {
  final String horaCierre;
  final impresora = ValueNotifier(
      const PasoCierre(EstadoPaso.enCurso, 'Mandando a la impresora…'));
  final whatsapp = ValueNotifier(
      const PasoCierre(EstadoPaso.enCurso, 'Enviando el PDF del cierre…'));
  VoidCallback? reintentarImpresora;
  VoidCallback? reintentarWhatsApp;

  /// Si la ventana sigue abierta. Si el cajero ya la cerró, los errores
  /// se avisan abajo con un mensaje.
  bool visible = false;

  ProgresoCierre({required this.horaCierre});

  bool get terminado => impresora.value.termino && whatsapp.value.termino;
  bool get algoFallo =>
      impresora.value.estado == EstadoPaso.fallo ||
      whatsapp.value.estado == EstadoPaso.fallo;
}

/// Muestra la ventana. Devuelve true si el cajero tocó «Cerrar sesión».
Future<bool> mostrarTodoListo(BuildContext context, ProgresoCierre p,
    {bool conHuella = false}) async {
  p.visible = true;
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => TodoListoDialog(progreso: p, conHuella: conHuella),
  );
  p.visible = false;
  return r == true;
}

class TodoListoDialog extends StatelessWidget {
  final ProgresoCierre progreso;
  final bool conHuella;
  const TodoListoDialog({super.key, required this.progreso, this.conHuella = false});

  @override
  Widget build(BuildContext context) {
    final p = progreso;
    return Dialog(
      backgroundColor: CJ.blanco,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListenableBuilder(
          listenable: Listenable.merge([p.impresora, p.whatsapp]),
          builder: (context, _) {
            final enCurso = !p.terminado;
            final fallo = p.algoFallo;
            final imp = p.impresora.value;
            final String titulo, sub;
            if (enCurso) {
              titulo = 'Terminando el cierre…';
              sub = 'Un momento, ya casi.';
            } else if (fallo) {
              titulo = 'Casi listo';
              sub = imp.estado == EstadoPaso.fallo
                  ? 'Falta el recibo de la impresora.'
                  : 'Falta enviar el cierre por WhatsApp.';
            } else {
              titulo = '¡Todo listo!';
              sub = imp.estado == EstadoPaso.omitido
                  ? 'El cierre quedó guardado y enviado.'
                  : 'Recibo impreso y cierre enviado.';
            }
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _cabecera(titulo, sub, fallo && !enCurso),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                    child: Column(children: [
                      _Fila(
                        key: const Key('todo_listo_guardado'),
                        icono: 'cierre_listo',
                        titulo: 'Cierre guardado',
                        paso: PasoCierre(EstadoPaso.listo,
                            'La caja quedó cerrada a las ${p.horaCierre}'),
                        chip: 'Hecho',
                      ),
                      const SizedBox(height: 8),
                      _Fila(
                        key: const Key('todo_listo_impresora'),
                        icono: 'cierre_imprimir',
                        titulo: 'Recibo por la impresora',
                        paso: imp,
                        chip: imp.estado == EstadoPaso.omitido ? 'Sin impresora' : 'Listo',
                        reintentar: p.reintentarImpresora,
                      ),
                      const SizedBox(height: 8),
                      _Fila(
                        key: const Key('todo_listo_whatsapp'),
                        icono: 'cierre_mensaje',
                        titulo: 'WhatsApp al administrador',
                        paso: p.whatsapp.value,
                        chip: 'Enviado',
                        reintentar: p.reintentarWhatsApp,
                      ),
                    ]),
                  ),
                  _propuesta(enCurso, fallo),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                    child: Row(children: [
                      Expanded(
                        flex: 10,
                        child: SizedBox(
                          height: 44,
                          child: OutlinedButton(
                            key: const Key('todo_listo_seguir'),
                            onPressed: () => Navigator.pop(context, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: CJ.tinta2,
                              side: const BorderSide(color: CJ.borde),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text('Seguir en la app',
                                style: ct(14, w: FontWeight.w700, color: CJ.tinta2)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 13,
                        child: SizedBox(
                          height: 44,
                          child: FilledButton.icon(
                            key: const Key('todo_listo_cerrar_sesion'),
                            onPressed: enCurso ? null : () => Navigator.pop(context, true),
                            style: FilledButton.styleFrom(
                              backgroundColor: CJ.verde,
                              disabledBackgroundColor: const Color(0xFFE5EEEA),
                              foregroundColor: CJ.blanco,
                              disabledForegroundColor: const Color(0xFF9AA8A1),
                              textStyle: ct(14.5, w: FontWeight.w800),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.logout_rounded, size: 18),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(fallo && !enCurso ? 'Cerrar sesión igual' : 'Cerrar sesión'),
                            ),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _cabecera(String titulo, String sub, bool alerta) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [CJ.oscuro, CJ.verde]),
        ),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: CJ.blanco, borderRadius: BorderRadius.circular(14)),
            child: SvgPicture.asset(
                'assets/iconos/${alerta ? 'cierre_alerta' : 'cierre_listo'}.svg',
                width: 32,
                height: 32),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo,
                  key: const Key('todo_listo_titulo'),
                  style: ct(19, w: FontWeight.w800, color: CJ.blanco)),
              const SizedBox(height: 2),
              Text(sub, style: ct(12.5, color: CJ.mentaClara)),
            ]),
          ),
        ]),
      );

  Widget _propuesta(bool enCurso, bool fallo) {
    final Color fondo, borde, trazo;
    final String titulo, texto;
    final manana = conHuella
        ? 'Mañana entras con tu huella.'
        : 'Mañana entras con tu clave.';
    if (enCurso) {
      fondo = const Color(0xFFF7FAF9);
      borde = const Color(0xFFE5EEEA);
      trazo = const Color(0xFF9AA8A1);
      titulo = '¿Terminaste por hoy?';
      texto = 'Cuando termine, te proponemos cerrar sesión.';
    } else if (fallo) {
      fondo = CJ.ambarClaro;
      borde = CJ.ambarBorde;
      trazo = CJ.ambar;
      titulo = 'Puedes cerrar sesión igual';
      texto = 'Reintenta arriba, o hazlo luego desde Reportes.';
    } else {
      fondo = const Color(0xFFF0FDF8);
      borde = const Color(0xFF34D399);
      trazo = CJ.verde;
      titulo = '¿Terminaste por hoy?';
      texto = 'Cierra sesión para que nadie use la app a tu nombre. $manana';
    }
    return Container(
      key: const Key('todo_listo_propuesta'),
      margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borde, width: 1.5),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.logout_rounded, size: 24, color: trazo),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: ct(15, w: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(texto, style: ct(12.5, color: CJ.tinta2, h: 1.45)),
          ]),
        ),
      ]),
    );
  }
}

class _Fila extends StatelessWidget {
  final String icono;
  final String titulo;
  final PasoCierre paso;
  final String chip;
  final VoidCallback? reintentar;
  const _Fila({
    super.key,
    required this.icono,
    required this.titulo,
    required this.paso,
    required this.chip,
    this.reintentar,
  });

  @override
  Widget build(BuildContext context) {
    final e = paso.estado;
    final fondo = switch (e) {
      EstadoPaso.listo => const Color(0xFFF0FDF8),
      EstadoPaso.fallo => const Color(0xFFFEF2F2),
      _ => CJ.blanco,
    };
    final borde = switch (e) {
      EstadoPaso.listo => CJ.borde2,
      EstadoPaso.fallo => const Color(0xFFFECACA),
      _ => const Color(0xFFE5EEEA),
    };
    final Widget fin = switch (e) {
      EstadoPaso.enCurso => const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
              strokeWidth: 2.5, color: CJ.verde, backgroundColor: CJ.mentaClara),
        ),
      EstadoPaso.fallo => reintentar == null
          ? const SizedBox.shrink()
          : SizedBox(
              height: 30,
              child: OutlinedButton(
                key: Key('${key is ValueKey ? (key as ValueKey).value : ''}_reintentar'),
                onPressed: reintentar,
                style: OutlinedButton.styleFrom(
                  foregroundColor: CJ.rojo,
                  backgroundColor: CJ.blanco,
                  side: const BorderSide(color: Color(0xFFFCA5A5)),
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                ),
                child: Text('Reintentar',
                    style: ct(12.5, w: FontWeight.w800, color: CJ.rojo)),
              ),
            ),
      _ => Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: e == EstadoPaso.listo ? CJ.mentaTexto : const Color(0xFFF1F5F4),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(chip,
              style: ct(11.5,
                  w: FontWeight.w800,
                  color: e == EstadoPaso.listo ? const Color(0xFF065F46) : CJ.gris)),
        ),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borde),
      ),
      child: Row(children: [
        SvgPicture.asset(
            'assets/iconos/${e == EstadoPaso.fallo ? 'cierre_alerta' : icono}.svg',
            width: 26,
            height: 26),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: ct(14, w: FontWeight.w800)),
            Text(paso.texto,
                style: ct(12,
                    color: switch (e) {
                      EstadoPaso.fallo => CJ.rojo,
                      EstadoPaso.enCurso => CJ.gris2,
                      _ => CJ.tinta2,
                    })),
          ]),
        ),
        const SizedBox(width: 8),
        fin,
      ]),
    );
  }
}
