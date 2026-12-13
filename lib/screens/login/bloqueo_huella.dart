// lib/screens/login/bloqueo_huella.dart
//
// Entrar con huella (celular Android):
//   CandadoHuella      → envuelve la app; con la huella activa la tapa al
//                        abrirla y al volver después de 5 minutos fuera.
//   PantallaBloqueo    → «Hola, Ana» sobre el cielo de la hora: huella grande,
//                        «Entrar con contraseña» y «Cambiar de usuario».
//   ofrecerHuella      → después de entrar con contraseña, una sola vez:
//                        «¿Entrar con tu huella la próxima vez?».
//   InterruptorHuella  → la fila del perfil para activarla o quitarla.
//   elegirSalida       → «Bloquear» o «Cerrar sesión del todo».

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/biometria_service.dart';
import '../clientes/widgets/clientes_movil.dart' show cf;
import '../compras/pc/estilo_pc.dart' show EP;
import 'cielo_del_dia.dart';

const _fondoOscuro = Color(0x6B061E14);

String primerNombre(String n) {
  final p = n.trim().split(RegExp(r'\s+'));
  if (p.isEmpty || p.first.isEmpty) return '';
  final x = p.first.toLowerCase();
  return x[0].toUpperCase() + x.substring(1);
}

String rolTexto(String rol) => switch (rol) {
      'superadmin' => 'Superadmin',
      'admin' => 'Administrador',
      'supervisor' => 'Supervisor',
      'cajero' => 'Cajero',
      _ => rol,
    };

String? mensajeHuella(ResultadoHuella r) => switch (r) {
      ResultadoHuella.ok || ResultadoHuella.cancelada => null,
      ResultadoHuella.bloqueada => 'Muchos intentos. Espera un momento o entra con tu contraseña.',
      ResultadoHuella.noDisponible =>
        'Este celular no tiene huellas guardadas. Entra con tu contraseña.',
      ResultadoHuella.error => 'No se pudo leer la huella. Intenta otra vez o entra con tu contraseña.',
    };

// ══════════════════════════════════════════════════════════════
// El candado
// ══════════════════════════════════════════════════════════════

class CandadoHuella extends StatefulWidget {
  final Widget child;
  /// Tiempo fuera de la app que vuelve a pedir la huella.
  final Duration espera;
  final DateTime Function()? ahora;
  const CandadoHuella({super.key, required this.child, this.espera = const Duration(minutes: 5), this.ahora});

  @override
  State<CandadoHuella> createState() => _CandadoHuellaState();
}

class _CandadoHuellaState extends State<CandadoHuella> with WidgetsBindingObserver {
  DateTime? _salio;

  DateTime get _ahora => widget.ahora?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      _salio ??= _ahora;
    } else if (s == AppLifecycleState.resumed) {
      final salio = _salio;
      _salio = null;
      if (salio != null && _ahora.difference(salio) >= widget.espera) {
        context.read<AuthProvider>().bloquear();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final bloq = auth.isLoggedIn && auth.bloqueada;
    return Stack(children: [
      // Lo de abajo sigue vivo (no pierde lo que estaba haciendo), pero no
      // se puede tocar ni lo lee el lector de pantalla.
      Positioned.fill(
        child: ExcludeSemantics(
          excluding: bloq,
          child: AbsorbPointer(absorbing: bloq, child: TickerMode(enabled: !bloq, child: widget.child)),
        ),
      ),
      if (bloq)
        Positioned.fill(
          // Navigator propio: los campos de texto y los diálogos funcionan
          // encima de todo.
          child: HeroControllerScope.none(
            child: Navigator(
              key: const ValueKey('candado'),
              onGenerateRoute: (_) => PageRouteBuilder(
                pageBuilder: (_, _, _) => const PantallaBloqueo(),
                transitionDuration: Duration.zero,
              ),
            ),
          ),
        ),
    ]);
  }
}

// ══════════════════════════════════════════════════════════════
// Pantalla de bloqueo
// ══════════════════════════════════════════════════════════════

class PantallaBloqueo extends StatefulWidget {
  const PantallaBloqueo({super.key});

  @override
  State<PantallaBloqueo> createState() => _PantallaBloqueoState();
}

class _PantallaBloqueoState extends State<PantallaBloqueo> {
  bool _conContrasena = false;
  bool _pidiendo = false;
  bool _entrando = false;
  bool _ver = false;
  String? _aviso;
  final _clave = TextEditingController();

  @override
  void initState() {
    super.initState();
    // La ventana de la huella se abre sola.
    WidgetsBinding.instance.addPostFrameCallback((_) => _pedirHuella());
  }

  @override
  void dispose() {
    _clave.dispose();
    super.dispose();
  }

  Future<void> _pedirHuella() async {
    if (_pidiendo || !mounted) return;
    setState(() {
      _pidiendo = true;
      _aviso = null;
    });
    final r = await BiometriaService.instance.pedir();
    if (!mounted) return;
    setState(() {
      _pidiendo = false;
      _aviso = mensajeHuella(r);
    });
    if (r == ResultadoHuella.ok) context.read<AuthProvider>().desbloquear();
  }

  Future<void> _entrar() async {
    final c = _clave.text;
    if (c.isEmpty || _entrando) return;
    setState(() {
      _entrando = true;
      _aviso = null;
    });
    final error = await context.read<AuthProvider>().entrarConContrasena(c);
    if (!mounted) return;
    setState(() {
      _entrando = false;
      _aviso = error;
    });
  }

  Future<void> _cambiarUsuario() async {
    final auth = context.read<AuthProvider>();
    final nombre = primerNombre(auth.nombre);
    final si = await showDialog<bool>(
      context: context,
      barrierColor: _fondoOscuro,
      builder: (c) => AlertDialog(
        backgroundColor: EP.blanco,
        surfaceTintColor: EP.blanco,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('¿Cambiar de usuario?', style: cf(size: 17, w: FontWeight.w800)),
        content: Text('Se cierra la sesión de $nombre y se quita la huella de este celular.',
            style: cf(size: 13.5, color: EP.gris, h: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false),
              child: Text('Cancelar', style: cf(size: 13.5, w: FontWeight.w600, color: EP.gris))),
          FilledButton(
            key: const Key('hb_confirmar_cambio'),
            onPressed: () => Navigator.pop(c, true),
            style: FilledButton.styleFrom(backgroundColor: EP.verde),
            child: Text('Cambiar de usuario', style: cf(size: 13.5, w: FontWeight.w700, color: Colors.white)),
          ),
        ],
      ),
    );
    if (si == true) await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final nombre = primerNombre(auth.nombre);
    final sub = [rolTexto(auth.rol), auth.tiendaNombre].where((x) => x.isNotEmpty).join(' · ');
    // El mismo cielo del login: cambia con la hora.
    return CieloVivo(builder: (context, ahora) {
      final c = cieloDe(ahora);
      final t = tarjetaDe(ahora);
      return Scaffold(
        backgroundColor: t.fondo,
        body: LayoutBuilder(builder: (_, caja) {
          final alto = math.max(250.0, caja.maxHeight * .46);
          return SingleChildScrollView(
            child: Column(children: [
              SizedBox(
                height: alto,
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned(
                    left: 0, right: 0, top: 0, height: alto + 50,
                    child: CustomPaint(painter: PintorCielo(hora: ahora, tamAstro: 52)),
                  ),
                  Positioned.fill(
                    child: SafeArea(
                      bottom: false,
                      child: Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                            key: const Key('hb_hora'),
                            padding: const EdgeInsets.fromLTRB(12, 6, 13, 6),
                            decoration: BoxDecoration(
                              color: c.vidrio,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: c.vidrioBorde),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(iconoDe(ahora), size: 14, color: c.tinta),
                              const SizedBox(width: 7),
                              Text('${saludoDe(ahora)} · ${horaCorta(ahora)}',
                                  style: cf(size: 12.5, w: FontWeight.w700, color: c.tinta)),
                            ]),
                          ),
                          const SizedBox(height: 22),
                          Container(
                            width: 78, height: 78,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: EP.blanco,
                              shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: c.vidrio, spreadRadius: 8)],
                            ),
                            child: Text(nombre.isEmpty ? '?' : nombre[0],
                                style: cf(size: 30, w: FontWeight.w800, color: EP.verde)),
                          ),
                          const SizedBox(height: 16),
                          Text(nombre.isEmpty ? 'Hola' : 'Hola, $nombre', key: const Key('hb_hola'),
                              textAlign: TextAlign.center,
                              style: cf(size: 28, w: FontWeight.w800, ls: -0.4, color: c.tinta)),
                          if (sub.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(sub, textAlign: TextAlign.center, style: cf(size: 14, color: c.sub)),
                          ],
                        ]),
                      ),
                    ),
                  ),
                ]),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: math.max(0, caja.maxHeight - alto)),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(28, 30, 28, 20),
                  decoration: BoxDecoration(
                    color: t.fondo,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        // Alto mínimo: así «Entrar con contraseña» queda abajo.
                        constraints: BoxConstraints(
                          maxWidth: 380,
                          minHeight: math.max(0, caja.maxHeight - alto - 50 - MediaQuery.paddingOf(context).bottom),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Column(children: [
                            if (_conContrasena) _formContrasena(auth) else _botonHuella(),
                            if (_aviso != null) ...[
                              const SizedBox(height: 16),
                              Container(
                                key: const Key('hb_aviso'),
                                width: double.infinity,
                                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                                decoration: BoxDecoration(color: EP.ambarFondo, borderRadius: BorderRadius.circular(12)),
                                child: Text(_aviso!, textAlign: TextAlign.center,
                                    style: cf(size: 13, color: EP.ambar, h: 1.4)),
                              ),
                            ],
                          ]),
                          Padding(
                            padding: const EdgeInsets.only(top: 24),
                            child: Column(children: [
                              if (!_conContrasena)
                                SizedBox(
                                  width: double.infinity,
                                  height: 50,
                                  child: OutlinedButton.icon(
                                    key: const Key('hb_con_contrasena'),
                                    onPressed: () => setState(() {
                                      _conContrasena = true;
                                      _aviso = null;
                                    }),
                                    icon: const Icon(Icons.lock_outline_rounded, size: 18, color: EP.gris),
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: EP.blanco,
                                      side: const BorderSide(color: EP.borde, width: 1.5),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    label: Text('Entrar con contraseña', style: cf(size: 15, w: FontWeight.w700)),
                                  ),
                                ),
                              const SizedBox(height: 6),
                              TextButton(
                                key: const Key('hb_cambiar_usuario'),
                                onPressed: _cambiarUsuario,
                                child: Text(nombre.isEmpty ? 'Cambiar de usuario' : '¿No eres $nombre? Cambiar de usuario',
                                    textAlign: TextAlign.center,
                                    style: cf(size: 13.5, w: FontWeight.w600, color: EP.verde)),
                              ),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          );
        }),
      );
    });
  }

  Widget _botonHuella() => Column(children: [
        Semantics(
          button: true,
          label: 'Entrar con tu huella',
          child: InkWell(
            key: const Key('hb_huella'),
            customBorder: const CircleBorder(),
            onTap: _pidiendo ? null : _pedirHuella,
            child: Container(
              width: 124, height: 124,
              decoration: BoxDecoration(
                color: EP.blanco,
                shape: BoxShape.circle,
                border: Border.all(color: EP.verdeBorde, width: 2),
                boxShadow: const [BoxShadow(color: Color(0x24006C49), blurRadius: 30, offset: Offset(0, 10))],
              ),
              child: const Icon(Icons.fingerprint_rounded, size: 72, color: EP.verde),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Toca para entrar con tu huella', style: cf(size: 15, w: FontWeight.w700, color: EP.verde)),
        const SizedBox(height: 4),
        Text('Si tu celular tiene reconocimiento de cara seguro, también sirve.',
            textAlign: TextAlign.center, style: cf(size: 13, color: EP.gris, h: 1.45)),
      ]);

  Widget _formContrasena(AuthProvider auth) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(auth.email, textAlign: TextAlign.center, style: cf(size: 13.5, color: EP.gris)),
        const SizedBox(height: 10),
        TextField(
          key: const Key('hb_clave'),
          controller: _clave,
          autofocus: true,
          obscureText: !_ver,
          enableSuggestions: false,
          autocorrect: false,
          onSubmitted: (_) => _entrar(),
          onChanged: (_) => setState(() {}),
          style: cf(size: 15, w: FontWeight.w600),
          decoration: InputDecoration(
            hintText: 'Tu contraseña',
            hintStyle: cf(size: 15, color: EP.gris3),
            filled: true,
            fillColor: EP.blanco,
            prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20, color: EP.verde),
            suffixIcon: IconButton(
              tooltip: _ver ? 'Ocultar' : 'Ver',
              onPressed: () => setState(() => _ver = !_ver),
              icon: Icon(_ver ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: EP.gris),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: EP.borde, width: 1.5)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: EP.borde, width: 1.5)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: EP.verde, width: 2)),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: FilledButton(
            key: const Key('hb_entrar'),
            onPressed: _clave.text.isEmpty || _entrando ? null : _entrar,
            style: FilledButton.styleFrom(
              backgroundColor: EP.verde,
              disabledBackgroundColor: EP.borde,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _entrando
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text('Entrar', style: cf(size: 15.5, w: FontWeight.w700, color: _clave.text.isEmpty ? EP.gris : Colors.white)),
          ),
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          key: const Key('hb_volver_huella'),
          onPressed: () => setState(() {
            _conContrasena = false;
            _clave.clear();
            _aviso = null;
          }),
          icon: const Icon(Icons.fingerprint_rounded, size: 18, color: EP.verde),
          label: Text('Usar mi huella', style: cf(size: 13.5, w: FontWeight.w700, color: EP.verde)),
        ),
      ]);
}

// ══════════════════════════════════════════════════════════════
// Ofrecerla después de entrar con contraseña
// ══════════════════════════════════════════════════════════════

/// Pregunta una sola vez por usuario y celular. Devuelve true si la activó.
Future<bool> ofrecerHuella(BuildContext context) async {
  final b = BiometriaService.instance;
  final email = context.read<AuthProvider>().email;
  if (!b.soportaPlataforma || email.isEmpty) return false;
  if (await b.activadaPara(email) || await b.yaPreguntada(email)) return false;
  if (!await b.disponible() || !context.mounted) return false;

  final si = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: EP.blanco,
    barrierColor: _fondoOscuro,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (c) => const HojaActivarHuella(),
  );
  if (si != true) {
    await b.marcarPreguntada(email);
    return false;
  }
  // Se pide la huella una vez para confirmar que funciona.
  final r = await b.pedir();
  if (r != ResultadoHuella.ok) {
    await b.marcarPreguntada(email);
    if (context.mounted) {
      _aviso(context, mensajeHuella(r) ?? 'No se activó. Puedes hacerlo luego en tu perfil.', error: true);
    }
    return false;
  }
  await b.activar(email);
  if (context.mounted) _aviso(context, 'Listo: la próxima vez entras con tu huella.');
  return true;
}

void _aviso(BuildContext context, String t, {bool error = false}) {
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
    content: Text(t, style: cf(size: 13, color: Colors.white)),
    backgroundColor: error ? EP.ambar : EP.verde,
    behavior: SnackBarBehavior.floating,
  ));
}

class HojaActivarHuella extends StatelessWidget {
  const HojaActivarHuella({super.key});

  @override
  Widget build(BuildContext context) {
    Widget punto(String t) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.check_rounded, size: 18, color: EP.verde)),
            const SizedBox(width: 10),
            Expanded(child: Text(t, style: cf(size: 13.5, h: 1.4))),
          ]),
        );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Center(child: Container(width: 40, height: 4,
              decoration: BoxDecoration(color: EP.borde, borderRadius: BorderRadius.circular(4)))),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 56, height: 56,
              decoration: BoxDecoration(color: EP.verdeFondo, borderRadius: BorderRadius.circular(16)),
              child: const Icon(Icons.fingerprint_rounded, size: 34, color: EP.verde),
            ),
          ),
          const SizedBox(height: 14),
          Text('¿Entrar con tu huella la próxima vez?', style: cf(size: 21, w: FontWeight.w800, h: 1.25)),
          const SizedBox(height: 6),
          Text('Así no escribes la contraseña cada vez que abres la app.', style: cf(size: 14, color: EP.gris, h: 1.45)),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(color: EP.bg, borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              punto('Tu huella no sale del celular: ni la app ni el servidor la ven.'),
              punto('Tu contraseña no se guarda.'),
              punto('Lo puedes quitar cuando quieras en tu perfil.'),
            ]),
          ),
          const SizedBox(height: 12),
          Text('Actívala solo si este celular es tuyo: entra cualquier huella guardada en él.',
              style: cf(size: 12.5, color: EP.ambar, h: 1.45)),
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: FilledButton(
              key: const Key('hb_activar'),
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: EP.verde,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('Activar huella', style: cf(size: 15.5, w: FontWeight.w700, color: Colors.white)),
            ),
          ),
          const SizedBox(height: 4),
          TextButton(
            key: const Key('hb_ahora_no'),
            onPressed: () => Navigator.pop(context, false),
            child: Text('Ahora no', style: cf(size: 14.5, w: FontWeight.w600, color: EP.gris)),
          ),
        ]),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
// Perfil: el interruptor y «¿Salir de la app?»
// ══════════════════════════════════════════════════════════════

class InterruptorHuella extends StatefulWidget {
  const InterruptorHuella({super.key});

  @override
  State<InterruptorHuella> createState() => _InterruptorHuellaState();
}

class _InterruptorHuellaState extends State<InterruptorHuella> {
  bool? _activa;
  bool _disponible = false;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final b = BiometriaService.instance;
    final email = context.read<AuthProvider>().email;
    final a = await b.activadaPara(email);
    final d = await b.disponible();
    if (mounted) {
      setState(() {
        _activa = a;
        _disponible = d;
      });
    }
  }

  Future<void> _cambiar(bool v) async {
    final b = BiometriaService.instance;
    final email = context.read<AuthProvider>().email;
    setState(() => _ocupado = true);
    if (v) {
      final r = await b.pedir();
      if (r == ResultadoHuella.ok) {
        await b.activar(email);
      } else if (mounted) {
        final m = mensajeHuella(r);
        if (m != null) _aviso(context, m, error: true);
      }
    } else {
      await b.desactivar();
    }
    if (!mounted) return;
    setState(() => _ocupado = false);
    await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    if (!BiometriaService.instance.soportaPlataforma || _activa == null) return const SizedBox.shrink();
    final activa = _activa!;
    final puede = activa || _disponible;
    final sub = !puede
        ? 'Guarda una huella en los ajustes del celular para usarla'
        : 'Al abrir la app y si la dejas más de 5 minutos';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        decoration: BoxDecoration(color: EP.blanco, borderRadius: BorderRadius.circular(16), border: Border.all(color: EP.borde)),
        child: Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: EP.verdeFondo, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.fingerprint_rounded, size: 24, color: EP.verde),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Entrar con huella', style: cf(size: 14.5, w: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(sub, style: cf(size: 12, color: EP.gris, h: 1.35)),
          ])),
          Switch(
            key: const Key('hb_interruptor'),
            value: activa,
            activeThumbColor: Colors.white,
            activeTrackColor: EP.verde,
            onChanged: !puede || _ocupado ? null : _cambiar,
          ),
        ]),
      ),
    );
  }
}

enum Salida { bloquear, cerrar }

/// Con la huella activa: «Bloquear» (vuelve con la huella) o
/// «Cerrar sesión del todo» (quita la huella, pide correo y contraseña).
Future<Salida?> elegirSalida(BuildContext context) => showDialog<Salida>(
      context: context,
      barrierColor: _fondoOscuro,
      builder: (c) {
        Widget opcion(Salida s, IconData i, String t, String sub, Color color, {bool marcada = false}) => InkWell(
              key: Key('hb_salida_${s.name}'),
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.pop(c, s),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  color: marcada ? EP.verdeFondo : EP.blanco,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: marcada ? EP.verde : EP.borde, width: marcada ? 2 : 1.5),
                ),
                child: Row(children: [
                  Icon(i, size: 22, color: color),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t, style: cf(size: 15, w: FontWeight.w800, color: color)),
                    const SizedBox(height: 2),
                    Text(sub, style: cf(size: 12.5, color: EP.gris, h: 1.4)),
                  ])),
                ]),
              ),
            );
        return Dialog(
          backgroundColor: EP.blanco,
          surfaceTintColor: EP.blanco,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('¿Salir de la app?', style: cf(size: 19, w: FontWeight.w800)),
              const SizedBox(height: 14),
              opcion(Salida.bloquear, Icons.lock_outline_rounded, 'Bloquear', 'Vuelves a entrar con tu huella',
                  EP.verde, marcada: true),
              const SizedBox(height: 10),
              opcion(Salida.cerrar, Icons.logout_rounded, 'Cerrar sesión del todo',
                  'Se quita la huella; pide correo y contraseña. Para cambiar de usuario.', EP.rojo),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text('Cancelar', style: cf(size: 14, w: FontWeight.w600, color: EP.gris)),
                ),
              ),
            ]),
          ),
        );
      },
    );
