// lib/screens/login/login_screen.dart
// ignore_for_file: deprecated_member_use

import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/update_service.dart' show UpdateService, currentVersion;
import 'cielo_del_dia.dart';

Future<void> _abrirWhatsAppAdmin() async {
  const url = 'https://wa.me/573167525926';
  try {
    if (Platform.isWindows) {
      await Process.run('cmd', ['/c', 'start', '', url]);
    }
  } catch (_) {}
}

// ─────────────────────────────────────────────────────────────
// PALETA
// ─────────────────────────────────────────────────────────────
class _C {
  // Textos
  static const textPrimary = Color(0xFF0F1A14);
  static const textSecond  = Color(0xFF4F5F57);
  static const textHint    = Color(0xFF6B7A73);

  // Verde marca
  static const greenDark   = Color(0xFF065F46);
  static const greenMid    = Color(0xFF0F9B6A);
  static const boton       = Color(0xFF047857);

  // Inputs / error
  static const borderColor = Color(0xFFD5DED9);
  static const error       = Color(0xFFD32F2F);
}

// ─────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey   = GlobalKey<FormState>();
  final _userCtrl  = TextEditingController();
  final _passCtrl  = TextEditingController();
  final _passFocus = FocusNode();
  bool  _obscure   = true;

  @override
  void initState() {
    super.initState();
    // La versión nueva la revisa la barra global (AvisoActualizacion).
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    context.read<AuthProvider>().clearError();
    await context.read<AuthProvider>().login(
      _userCtrl.text.trim(),
      _passCtrl.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth     = context.watch<AuthProvider>();
    final isMobile = MediaQuery.of(context).size.width < 600;

    final d = _DatosForm(
      formKey:         _formKey,
      userCtrl:        _userCtrl,
      passCtrl:        _passCtrl,
      passFocus:       _passFocus,
      obscure:         _obscure,
      auth:            auth,
      onToggleObscure: () => setState(() => _obscure = !_obscure),
      onLogin:         _login,
    );

    // El cielo vuelve a leer la hora cada minuto y al volver a la app.
    return CieloVivo(
      builder: (context, ahora) => isMobile
          ? _MobileLoginLayout(d: d, ahora: ahora)
          : _LoginEscritorio(d: d, ahora: ahora),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// LOGO MARK
// ─────────────────────────────────────────────────────────────
class _LogoMark extends StatelessWidget {
  final double size;
  const _LogoMark({this.size = 72});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F9B6A), Color(0xFF065F46)],
          begin: Alignment.topLeft,
          end:   Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF065F46).withOpacity(0.5),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Círculo decorativo interior
          Positioned(
            right: -size * 0.08,
            top: -size * 0.08,
            child: Container(
              width: size * 0.55,
              height: size * 0.55,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.07),
              ),
            ),
          ),
          // Icono
          Icon(Icons.storefront_rounded,
              size: size * 0.48,
              color: Colors.white),
          // Punto "activo" bottom-right
          Positioned(
            right: size * 0.12,
            bottom: size * 0.12,
            child: Container(
              width: size * 0.17,
              height: size * 0.17,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF34D399),
                border: Border.all(
                  color: const Color(0xFF065F46),
                  width: 2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// LO QUE COMPARTEN LAS PANTALLAS
// ─────────────────────────────────────────────────────────────
class _DatosForm {
  final GlobalKey<FormState> formKey;
  final TextEditingController userCtrl, passCtrl;
  final FocusNode passFocus;
  final bool obscure;
  final AuthProvider auth;
  final VoidCallback onToggleObscure, onLogin;

  const _DatosForm({
    required this.formKey,
    required this.userCtrl,
    required this.passCtrl,
    required this.passFocus,
    required this.obscure,
    required this.auth,
    required this.onToggleObscure,
    required this.onLogin,
  });
}

/// Cédula, contraseña, error y «Ingresar».
class _CamposLogin extends StatelessWidget {
  final _DatosForm d;
  final bool autofocus;
  const _CamposLogin({required this.d, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label(text: 'CÉDULA O CORREO'),
        const SizedBox(height: 6),
        _Field(
          controller:      d.userCtrl,
          hint:            'Cédula o correo electrónico',
          icon:            Icons.badge_outlined,
          keyboardType:    TextInputType.text,
          textInputAction: TextInputAction.next,
          autofocus:       autofocus,
          onSubmit:        (_) => FocusScope.of(context).requestFocus(d.passFocus),
          validator: (v) {
            if (v == null || v.isEmpty) return 'Ingresa tu cédula o correo';
            return null;
          },
        ),
        const SizedBox(height: 16),
        const _Label(text: 'CONTRASEÑA'),
        const SizedBox(height: 6),
        _Field(
          controller:      d.passCtrl,
          hint:            '••••••••',
          icon:            Icons.lock_outline_rounded,
          obscureText:     d.obscure,
          focusNode:       d.passFocus,
          textInputAction: TextInputAction.done,
          onSubmit:        (_) { if (!d.auth.isLoading) d.onLogin(); },
          suffixIcon: IconButton(
            tooltip: d.obscure ? 'Ver contraseña' : 'Ocultar contraseña',
            icon: Icon(
              d.obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              size: 18, color: _C.textHint,
            ),
            onPressed: d.onToggleObscure,
          ),
          validator: (v) {
            if (v == null || v.isEmpty) return 'Ingresa tu contraseña';
            if (v.length < 6)           return 'Mínimo 6 caracteres';
            return null;
          },
        ),
        if (d.auth.errorMsg.isNotEmpty) ...[
          const SizedBox(height: 14),
          _ErrorBox(msg: d.auth.errorMsg),
        ],
        const SizedBox(height: 20),
        _LoginButton(loading: d.auth.isLoading, onPressed: d.onLogin),
      ],
    );
  }
}

/// «¿Problemas para ingresar? Contacta al administrador»
class _Ayuda extends StatelessWidget {
  final String enlace;
  const _Ayuda({this.enlace = 'Contacta al administrador'});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        Text('¿Problemas para ingresar? ',
            style: GoogleFonts.inter(fontSize: 13, color: _C.textSecond)),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: _abrirWhatsAppAdmin,
            child: Text(enlace,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: _C.greenDark,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline,
                  decorationColor: _C.greenDark,
                )),
          ),
        ),
      ],
    );
  }
}

/// «v1.6.10 — al día». Tocarla busca si hay una nueva.
class _Version extends StatelessWidget {
  const _Version();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: UpdateService.updateDisponible,
      builder: (ctx, info, _) {
        final hayUpdate = info != null;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: hayUpdate
                ? () => UpdateService.mostrarDialogo(ctx)
                : UpdateService.verificarAhora,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  hayUpdate ? Icons.system_update_rounded : Icons.check_circle_rounded,
                  size: 12,
                  color: hayUpdate ? const Color(0xFFDC2626) : _C.greenMid,
                ),
                const SizedBox(width: 5),
                Text(
                  hayUpdate
                      ? 'v$currentVersion → v${info['version']} disponible'
                      : 'v$currentVersion — al día',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: hayUpdate ? const Color(0xFFDC2626) : _C.textSecond,
                    fontWeight: hayUpdate ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Pastilla con el saludo («Buenos días», «Buenas noches · 8:45 p. m.»).
class _Pastilla extends StatelessWidget {
  final String texto;
  final IconData icono;
  final Color fondo, borde, color;
  final double tam;
  const _Pastilla({
    super.key,
    required this.texto,
    required this.icono,
    required this.fondo,
    required this.borde,
    required this.color,
    this.tam = 12.5,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: tam * 1.05, vertical: tam * .5),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borde, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: tam + 2, color: color),
          const SizedBox(width: 6),
          Text(texto,
              style: GoogleFonts.inter(fontSize: tam, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}

/// El logo con un aro de vidrio alrededor (encima del cielo).
class _LogoConAro extends StatelessWidget {
  final double size;
  final Color aro;
  const _LogoConAro({required this.size, required this.aro});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .28),
        boxShadow: [BoxShadow(color: aro, spreadRadius: size * .11)],
      ),
      child: _LogoMark(size: size),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// CELULAR: cielo arriba y tarjeta abajo
// ─────────────────────────────────────────────────────────────

/// Cielo arriba (alto [fraccion] de la pantalla) y la tarjeta abajo. Si
/// no cabe (teclado abierto), todo se desliza.
class _CieloYTarjeta extends StatelessWidget {
  final DateTime ahora;
  final double fraccion, minimo;
  final Widget arriba;
  final List<Widget> tarjeta, pie;
  final EdgeInsets relleno;
  const _CieloYTarjeta({
    required this.ahora,
    required this.fraccion,
    required this.minimo,
    required this.arriba,
    required this.tarjeta,
    required this.pie,
    this.relleno = const EdgeInsets.fromLTRB(28, 16, 28, 22),
  });

  @override
  Widget build(BuildContext context) {
    final t = tarjetaDe(ahora);
    return Scaffold(
      backgroundColor: t.fondo,
      body: LayoutBuilder(builder: (context, c) {
        final alto = math.max(minimo, c.maxHeight * fraccion);
        return SingleChildScrollView(
          child: Column(
            children: [
              SizedBox(
                height: alto,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // El cielo sigue un poco debajo de la tarjeta: se ve en
                    // las esquinas redondas.
                    Positioned(
                      left: 0, right: 0, top: 0, height: alto + 50,
                      child: CustomPaint(painter: PintorCielo(hora: ahora, tamAstro: 52)),
                    ),
                    Positioned.fill(
                      child: SafeArea(bottom: false, child: Center(child: arriba)),
                    ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: math.max(0, c.maxHeight - alto)),
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: t.fondo,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  padding: relleno,
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: tarjeta),
                        Padding(
                          padding: const EdgeInsets.only(top: 20),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: pie),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _MobileLoginLayout extends StatefulWidget {
  final _DatosForm d;
  final DateTime ahora;
  const _MobileLoginLayout({required this.d, required this.ahora});

  @override
  State<_MobileLoginLayout> createState() => _MobileLoginLayoutState();
}

class _MobileLoginLayoutState extends State<_MobileLoginLayout> {
  bool _enForm = false;

  void _irAForm() => setState(() => _enForm = true);

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      transitionBuilder: (child, animation) => SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
            .animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      ),
      child: _enForm
          ? _MobileFormView(key: const ValueKey('form'), d: widget.d, ahora: widget.ahora)
          : _MobileWelcomeView(key: const ValueKey('welcome'), ahora: widget.ahora, onIniciar: _irAForm),
    );
  }
}

// ── Bienvenida (primera pantalla del celular)
class _MobileWelcomeView extends StatelessWidget {
  final DateTime ahora;
  final VoidCallback onIniciar;
  const _MobileWelcomeView({super.key, required this.ahora, required this.onIniciar});

  @override
  Widget build(BuildContext context) {
    final c = cieloDe(ahora);
    final t = tarjetaDe(ahora);
    final x = textosDe(ahora);
    final icono = iconoDe(ahora);

    return _CieloYTarjeta(
      ahora: ahora,
      fraccion: .49,
      minimo: 300,
      relleno: const EdgeInsets.fromLTRB(28, 14, 28, 22),
      arriba: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _LogoConAro(size: 88, aro: c.vidrio),
          const SizedBox(height: 26),
          Text('POS MULTITIENDA',
              style: GoogleFonts.inter(
                  fontSize: 17, fontWeight: FontWeight.w900, color: c.tinta, letterSpacing: 2.5)),
          const SizedBox(height: 4),
          Text('Sistema de gestión de ventas',
              style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500, color: c.sub)),
        ],
      ),
      tarjeta: [
        Center(
          child: Container(
            width: 40, height: 4,
            decoration: BoxDecoration(color: t.borde, borderRadius: BorderRadius.circular(2)),
          ),
        ),
        const SizedBox(height: 14),
        _Pastilla(
          key: const Key('login_saludo'),
          texto: x.saludo, icono: icono,
          fondo: t.pastilla, borde: t.pastillaBorde, color: t.pastillaTexto,
        ),
        const SizedBox(height: 14),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '${x.titulo1}\n'),
            TextSpan(text: x.titulo2, style: TextStyle(color: t.acento)),
          ]),
          style: GoogleFonts.inter(
              fontSize: 34, fontWeight: FontWeight.w900, color: t.titulo, letterSpacing: -1.2, height: 1.08),
        ),
        const SizedBox(height: 14),
        Container(
          key: const Key('login_dia'),
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          decoration: BoxDecoration(
            color: t.pastilla,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: t.pastillaBorde, width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(color: t.pastillaTexto, borderRadius: BorderRadius.circular(12)),
                child: Icon(icono, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${fechaCorta(ahora)} · ${horaCorta(ahora)}'.toUpperCase(),
                        style: GoogleFonts.inter(
                            fontSize: 11, fontWeight: FontWeight.w800,
                            color: t.pastillaTexto, letterSpacing: .8)),
                    const SizedBox(height: 3),
                    Text(x.mensaje,
                        style: GoogleFonts.inter(
                            fontSize: 13.5, height: 1.35, color: const Color(0xFF1F2A25))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
      pie: [
        SizedBox(
          height: 54,
          child: FilledButton(
            key: const Key('login_iniciar'),
            onPressed: onIniciar,
            style: FilledButton.styleFrom(
              backgroundColor: _C.boton,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Iniciar sesión', style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                const Icon(Icons.arrow_forward_rounded, size: 18),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Center(child: _Version()),
      ],
    );
  }
}

// ── Formulario (segunda pantalla del celular)
class _MobileFormView extends StatelessWidget {
  final _DatosForm d;
  final DateTime ahora;
  const _MobileFormView({super.key, required this.d, required this.ahora});

  @override
  Widget build(BuildContext context) {
    final c = cieloDe(ahora);
    final t = tarjetaDe(ahora);

    return Form(
      key: d.formKey,
      child: _CieloYTarjeta(
        ahora: ahora,
        fraccion: .345,
        minimo: 210,
        relleno: const EdgeInsets.fromLTRB(28, 24, 28, 22),
        arriba: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LogoConAro(size: 70, aro: c.vidrio),
            const SizedBox(height: 20),
            Text('POS MULTITIENDA',
                style: GoogleFonts.inter(
                    fontSize: 15, fontWeight: FontWeight.w900, color: c.tinta, letterSpacing: 2.2)),
          ],
        ),
        tarjeta: [
          _Pastilla(
            key: const Key('login_saludo'),
            texto: '${saludoDe(ahora)} · ${horaCorta(ahora)}',
            icono: iconoDe(ahora),
            fondo: t.pastilla, borde: t.pastillaBorde, color: t.pastillaTexto,
          ),
          const SizedBox(height: 14),
          Text('Inicia sesión',
              style: GoogleFonts.inter(
                  fontSize: 28, fontWeight: FontWeight.w900, color: t.titulo, letterSpacing: -.8)),
          const SizedBox(height: 4),
          Text('Ingresa tu cédula o correo y tu contraseña.',
              style: GoogleFonts.inter(fontSize: 13.5, color: _C.textSecond)),
          const SizedBox(height: 20),
          _CamposLogin(d: d),
        ],
        pie: const [
          _Ayuda(enlace: 'Contacta al admin'),
          SizedBox(height: 12),
          Center(child: _Version()),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// COMPUTADOR: el cielo de fondo y la tarjeta flotando a la derecha
// ─────────────────────────────────────────────────────────────
class _LoginEscritorio extends StatelessWidget {
  final _DatosForm d;
  final DateTime ahora;
  const _LoginEscritorio({required this.d, required this.ahora});

  @override
  Widget build(BuildContext context) {
    final c = cieloDe(ahora);
    return Scaffold(
      backgroundColor: c.abajo,
      body: LayoutBuilder(builder: (context, caja) {
        final ancho = caja.maxWidth;
        final dosColumnas = ancho >= 1020;
        final lado = (ancho * .083).clamp(32.0, 120.0);
        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: PintorCielo(
                  hora: ahora,
                  zonaSol: dosColumnas
                      ? const Rect.fromLTRB(.42, .16, .62, .46)
                      : const Rect.fromLTRB(.06, .1, .94, .42),
                  luna: dosColumnas ? const Offset(.55, .12) : const Offset(.84, .12),
                  tamAstro: dosColumnas ? 84 : 64,
                  altoColinas: (caja.maxHeight * .31).clamp(140.0, 280.0),
                  tienda: dosColumnas ? .465 : null,
                  tamTienda: 130,
                ),
              ),
            ),
            Positioned.fill(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: caja.maxHeight),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(lado, 56, lado, 48),
                    child: dosColumnas ? _dos(c) : _una(c),
                  ),
                ),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _marca(Cielo c) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _LogoMark(size: 46),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('POS MULTITIENDA',
                  style: GoogleFonts.inter(
                      fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 2, color: c.tinta)),
              Text('Sistema de gestión de ventas',
                  style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w500, color: c.sub)),
            ],
          ),
        ],
      );

  Widget _saludo(Cielo c, {double tam = 13.5}) => _Pastilla(
        key: const Key('login_saludo'),
        texto: saludoDe(ahora),
        icono: iconoDe(ahora),
        fondo: c.vidrio, borde: c.vidrioBorde, color: c.tinta, tam: tam,
      );

  /// Pantalla ancha: saludo grande a la izquierda y la tarjeta a la derecha.
  Widget _dos(Cielo c) {
    final x = textosDe(ahora);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _marca(c),
        const SizedBox(height: 40),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 60, right: 40),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _saludo(c),
                      const SizedBox(height: 18),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '${x.titulo1}\n'),
                          TextSpan(text: x.titulo2, style: TextStyle(color: c.acento)),
                        ]),
                        style: GoogleFonts.inter(
                            fontSize: 72, height: 1, fontWeight: FontWeight.w900,
                            letterSpacing: -2.6, color: c.tinta),
                      ),
                      const SizedBox(height: 22),
                      _tarjetaDia(c, x),
                    ],
                  ),
                ),
              ),
            ),
            _Tarjeta(d: d, noche: c.oscuro),
          ],
        ),
      ],
    );
  }

  /// Pantalla mediana: todo en el centro.
  Widget _una(Cielo c) => Column(
        children: [
          _marca(c),
          const SizedBox(height: 22),
          _saludo(c, tam: 12.5),
          const SizedBox(height: 18),
          _Tarjeta(d: d, noche: c.oscuro),
        ],
      );

  Widget _tarjetaDia(Cielo c, TextosCielo x) => Container(
        key: const Key('login_dia'),
        constraints: const BoxConstraints(maxWidth: 470),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(
          color: c.vidrio,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.vidrioBorde),
        ),
        child: Row(
          children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: c.oscuro ? const Color(0x29FFFFFF) : Colors.white,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(iconoDe(ahora), size: 22, color: c.tinta),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${fechaLarga(ahora)} · ${horaCorta(ahora)}'.toUpperCase(),
                      style: GoogleFonts.inter(
                          fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .9, color: c.sub)),
                  const SizedBox(height: 4),
                  Text(x.mensaje,
                      style: GoogleFonts.inter(fontSize: 15, height: 1.4, color: c.tinta)),
                ],
              ),
            ),
          ],
        ),
      );
}

/// La tarjeta blanca con el formulario (computador).
class _Tarjeta extends StatelessWidget {
  final _DatosForm d;
  final bool noche;
  const _Tarjeta({required this.d, required this.noche});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('login_tarjeta'),
      width: 440,
      padding: const EdgeInsets.fromLTRB(40, 40, 40, 28),
      decoration: BoxDecoration(
        color: noche ? const Color(0xFFF6F9F7) : Colors.white,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A281E).withOpacity(noche ? .45 : .18),
            blurRadius: 60,
            offset: const Offset(0, 22),
          ),
        ],
      ),
      child: Form(
        key: d.formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Inicia sesión',
                style: GoogleFonts.inter(
                    fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -.7, color: _C.textPrimary)),
            const SizedBox(height: 6),
            Text('Escribe tu cédula o correo y tu contraseña.',
                style: GoogleFonts.inter(fontSize: 14.5, color: _C.textSecond)),
            const SizedBox(height: 24),
            _CamposLogin(d: d, autofocus: true),
            const SizedBox(height: 20),
            const _Ayuda(),
            const SizedBox(height: 18),
            const Divider(height: 1, color: Color(0xFFE6ECE9)),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(child: Align(alignment: Alignment.centerLeft, child: _Version())),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _abrirWhatsAppAdmin,
                    child: Text('Soporte técnico',
                        style: GoogleFonts.inter(
                            fontSize: 12, fontWeight: FontWeight.w600, color: _C.greenDark)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// WIDGETS AUXILIARES
// ─────────────────────────────────────────────────────────────
class _Label extends StatelessWidget {
  final String text;
  const _Label({required this.text});
  @override
  Widget build(BuildContext context) => Text(text,
      style: GoogleFonts.inter(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: _C.textSecond,
          letterSpacing: 0.8));
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final bool autofocus, obscureText;
  final FocusNode? focusNode;
  final Widget? suffixIcon;
  final void Function(String)? onSubmit;
  final String? Function(String?)? validator;

  const _Field({
    required this.controller,
    required this.hint,
    required this.icon,
    this.textInputAction,
    this.keyboardType,
    this.autofocus   = false,
    this.obscureText = false,
    this.focusNode,
    this.suffixIcon,
    this.onSubmit,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller:       controller,
      autofocus:        autofocus,
      obscureText:      obscureText,
      focusNode:        focusNode,
      keyboardType:     keyboardType,
      textInputAction:  textInputAction,
      onFieldSubmitted: onSubmit,
      validator:        validator,
      style: GoogleFonts.inter(color: _C.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        hintText:  hint,
        hintStyle: GoogleFonts.inter(color: _C.textHint, fontSize: 14),
        prefixIcon: Icon(icon, size: 18, color: _C.textHint),
        suffixIcon: suffixIcon,
        filled:    true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _C.borderColor, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _C.borderColor, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _C.boton, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _C.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _C.error, width: 1.5),
        ),
        errorStyle: GoogleFonts.inter(color: _C.error, fontSize: 11),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String msg;
  const _ErrorBox({required this.msg});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _C.error.withOpacity(0.07),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _C.error.withOpacity(0.3)),
      ),
      child: Row(children: [
        const Icon(Icons.error_outline_rounded, color: _C.error, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(msg,
              style: GoogleFonts.inter(
                  color: _C.error, fontSize: 12,
                  fontWeight: FontWeight.w500)),
        ),
      ]),
    );
  }
}

class _LoginButton extends StatelessWidget {
  final bool loading;
  final VoidCallback onPressed;
  const _LoginButton({required this.loading, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: FilledButton(
        key: const Key('login_ingresar'),
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: _C.boton,
          foregroundColor: Colors.white,
          disabledBackgroundColor: _C.boton.withOpacity(.75),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        ),
        child: loading
            ? const SizedBox(
                width: 20, height: 20,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.0))
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Ingresar',
                      style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
      ),
    );
  }
}
