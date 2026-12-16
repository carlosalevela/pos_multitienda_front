// lib/screens/admin_inicio/barra_cielo.dart
//
// La barra de arriba en el computador: el logo, la tienda, el saludo y la
// pantalla, si la caja está abierta, la hora y el usuario (con su menú).
//
// El fondo es un cielo que cambia con la hora (los mismos cinco momentos del
// login) y, en fechas especiales, se viste para la ocasión: Navidad, Velitas,
// Año nuevo, Amor y amistad, Día de la Madre, Día del Padre, 20 de julio y
// Halloween. Los adornos van solo en el centro para no tapar nada.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/caja_provider.dart';
import '../../services/update_service.dart';
import '../login/cielo_del_dia.dart' show Momento, momentoDe, relojCielo, horaCorta, saludoDe;

// ── Fechas especiales ───────────────────────────────────────────────

enum FechaEspecial { navidad, velitas, anoNuevo, amor, madre, padre, independencia, halloween }

/// El domingo número [n] del mes (1 = primero); [n] = -1 es el último.
DateTime _domingo(int anio, int mes, int n) {
  if (n < 0) {
    var d = DateTime(anio, mes + 1, 0);
    while (d.weekday != DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return d;
  }
  var d = DateTime(anio, mes, 1);
  while (d.weekday != DateTime.sunday) {
    d = d.add(const Duration(days: 1));
  }
  return d.add(Duration(days: 7 * (n - 1)));
}

/// El tercer sábado de septiembre (Amor y amistad en Colombia).
DateTime _amorYAmistad(int anio) {
  var d = DateTime(anio, 9, 1);
  while (d.weekday != DateTime.saturday) {
    d = d.add(const Duration(days: 1));
  }
  return d.add(const Duration(days: 14));
}

/// La semana que termina en [dia] (los 7 días hasta ese día, incluido).
bool _semanaHasta(DateTime hoy, DateTime dia) {
  final dif = DateTime(dia.year, dia.month, dia.day).difference(hoy).inDays;
  return dif >= 0 && dif < 7;
}

/// Qué fecha especial es hoy, o null si es un día normal.
FechaEspecial? fechaEspecialDe(DateTime t) {
  final hoy = DateTime(t.year, t.month, t.day);
  final m = t.month, d = t.day;
  if (m == 12 && (d == 7 || d == 8)) return FechaEspecial.velitas;
  if (m == 12 && d <= 25) return FechaEspecial.navidad;
  if ((m == 12 && d == 31) || (m == 1 && d <= 6)) return FechaEspecial.anoNuevo;
  if (m == 2 && (d == 13 || d == 14)) return FechaEspecial.amor;
  if (m == 9 && _semanaHasta(hoy, _amorYAmistad(t.year))) return FechaEspecial.amor;
  if (m == 5 && _semanaHasta(hoy, _domingo(t.year, 5, -1))) return FechaEspecial.madre;
  if (m == 6 && _semanaHasta(hoy, _domingo(t.year, 6, 3))) return FechaEspecial.padre;
  if (m == 7 && d == 20) return FechaEspecial.independencia;
  if (m == 10 && d >= 25) return FechaEspecial.halloween;
  return null;
}

// ── Cómo se ve ──────────────────────────────────────────────────────

class TemaBarra {
  final List<Color> fondo;
  final Color tinta, sub, borde;
  final bool oscuro;
  final String saludo;
  const TemaBarra(this.fondo, this.tinta, this.sub, this.borde, this.saludo, {this.oscuro = false});
}

TemaBarra temaBarraDe(DateTime t, String nombre) {
  final n = nombre.trim().split(' ').first;
  String con(String s) => n.isEmpty ? s : '$s, $n';
  switch (fechaEspecialDe(t)) {
    case FechaEspecial.navidad:
      final faltan = 24 - t.day;
      final extra = t.day == 25
          ? ''
          : faltan <= 0
          ? ' · hoy es Nochebuena'
          : faltan == 1
          ? ' · mañana es Nochebuena'
          : ' · faltan $faltan días';
      return TemaBarra(
        const [Color(0xFFFEF2F2), Color(0xFFFFFBEB), Color(0xFFECFDF5)],
        const Color(0xFF7F1D1D),
        const Color(0xFF166534),
        const Color(0xFFFECACA),
        '¡${con('Feliz Navidad')}!$extra',
      );
    case FechaEspecial.velitas:
      return TemaBarra(
        const [Color(0xFF1E3A5F), Color(0xFF3B4F7A), Color(0xFF6B5B95)],
        const Color(0xFFFEF3C7),
        const Color(0xFFFDE68A),
        const Color(0xFF3B4F7A),
        con('Feliz día de velitas'),
        oscuro: true,
      );
    case FechaEspecial.anoNuevo:
      final anio = t.month == 12 ? t.year + 1 : t.year;
      return TemaBarra(
        const [Color(0xFFFFFBEB), Color(0xFFFEF3C7), Color(0xFFF5F3FF)],
        const Color(0xFF713F12),
        const Color(0xFF92400E),
        const Color(0xFFFDE68A),
        '¡${con('Feliz $anio')}! Que sea un gran año',
      );
    case FechaEspecial.amor:
      return TemaBarra(
        const [Color(0xFFFFF1F2), Color(0xFFFCE7F3), Color(0xFFFDF2F8)],
        const Color(0xFF831843),
        const Color(0xFF9D174D),
        const Color(0xFFFBCFE8),
        '¡${con(t.month == 2 ? 'Feliz San Valentín' : 'Feliz amor y amistad')}!',
      );
    case FechaEspecial.madre:
      return TemaBarra(
        const [Color(0xFFFAF5FF), Color(0xFFF3E8FF), Color(0xFFFCE7F3)],
        const Color(0xFF581C87),
        const Color(0xFF7E22CE),
        const Color(0xFFE9D5FF),
        '¡Feliz día a todas las mamás!',
      );
    case FechaEspecial.padre:
      return TemaBarra(
        const [Color(0xFFEFF6FF), Color(0xFFDBEAFE), Color(0xFFE0F2FE)],
        const Color(0xFF1E3A8A),
        const Color(0xFF1D4ED8),
        const Color(0xFFBFDBFE),
        '¡Feliz día a los papás!',
      );
    case FechaEspecial.independencia:
      return TemaBarra(
        const [Color(0xFFFFFBEB), Color(0xFFFEF9C3), Color(0xFFEFF6FF), Color(0xFFFEF2F2)],
        const Color(0xFF1E3A8A),
        const Color(0xFFB91C1C),
        const Color(0xFFFDE68A),
        '¡Feliz día de la independencia!',
      );
    case FechaEspecial.halloween:
      return TemaBarra(
        const [Color(0xFFFFF7ED), Color(0xFFFFEDD5), Color(0xFFF3E8FF)],
        const Color(0xFF7C2D12),
        const Color(0xFF6B21A8),
        const Color(0xFFFED7AA),
        '¡${con('Feliz Halloween')}!',
      );
    case null:
      break;
  }
  final s = con(saludoDe(t));
  return switch (momentoDe(t)) {
    Momento.amanecer => TemaBarra(
      const [Color(0xFFCFEFE0), Color(0xFFE6F8EE), Color(0xFFFFE4C7)],
      const Color(0xFF064E3B),
      const Color(0xFF0F6E55),
      const Color(0xFFA7F3D0),
      '$s · llegaste temprano',
    ),
    Momento.manana => TemaBarra(
      const [Color(0xFFBDEED6), Color(0xFFDDF8EA), Color(0xFFF3FFF8)],
      const Color(0xFF064E3B),
      const Color(0xFF0F6E55),
      const Color(0xFFA7F3D0),
      s,
    ),
    Momento.mediodia => TemaBarra(
      const [Color(0xFFBAE6FD), Color(0xFFD1FAE5), Color(0xFFFEF3C7)],
      const Color(0xFF064E3B),
      const Color(0xFF065F46),
      const Color(0xFFA7F3D0),
      s,
    ),
    Momento.atardecer => TemaBarra(
      const [Color(0xFFF9A77E), Color(0xFFFFC79B), Color(0xFFFBE6CF)],
      const Color(0xFF5A2410),
      const Color(0xFF7A3A1C),
      const Color(0xFFF8C3A0),
      '$s · recta final',
    ),
    Momento.noche => TemaBarra(
      const [Color(0xFF17262A), Color(0xFF22353A), Color(0xFF34494A)],
      const Color(0xFFE6F0EA),
      const Color(0xFFA9C2B8),
      const Color(0xFF2C4442),
      s,
      oscuro: true,
    ),
  };
}

const _diasCortos = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado'];
const _mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
String _fechaBarra(DateTime t) => '${_diasCortos[t.weekday % 7]} ${t.day} ${_mesesCortos[t.month - 1]}';

// ── La barra ────────────────────────────────────────────────────────

class BarraCielo extends StatefulWidget {
  final String branch, userName, userRole;

  /// La pantalla abierta («Clientes», «Caja»…), o null en el inicio.
  final String? pantalla;
  final VoidCallback? onSalir;

  const BarraCielo({
    super.key,
    required this.branch,
    required this.userName,
    required this.userRole,
    this.pantalla,
    this.onSalir,
  });

  static const alto = 64.0;

  @override
  State<BarraCielo> createState() => _BarraCieloState();
}

class _BarraCieloState extends State<BarraCielo> {
  Timer? _cada;

  @override
  void initState() {
    super.initState();
    _cada = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _cada?.cancel();
    super.dispose();
  }

  TextStyle _f(double t, FontWeight w, Color c) => GoogleFonts.inter(fontSize: t, fontWeight: w, color: c, height: 1.2);

  /// Con espacio: el nombre a su ancho (hasta 400) y los adornos llenan
  /// justo el hueco libre hasta la caja, centrados. Sin espacio: solo el
  /// nombre, que se corta si hace falta.
  Widget _textoTienda({required bool conAdornos, required Widget child, required Widget adornos}) {
    if (!conAdornos) return Expanded(child: child);
    return Expanded(
      child: Row(children: [
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400), child: child),
        Expanded(child: SizedBox.expand(child: adornos)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = relojCielo();
    final tema = temaBarraDe(t, widget.userName);
    final fecha = fechaEspecialDe(t);
    final momento = momentoDe(t);
    final ancho = MediaQuery.sizeOf(context).width;
    final angosto = ancho < 900;
    final caja = context.watch<CajaProvider?>();
    final abierta = caja?.cajaAbierta ?? false;
    final vidrio = tema.oscuro ? const Color(0x29FFFFFF) : const Color(0xB8FFFFFF);
    final vidrioBorde = tema.oscuro ? const Color(0x40FFFFFF) : const Color(0xE6FFFFFF);

    Widget pastilla({required Widget child, Key? key, VoidCallback? onTap, Color? fondo, Color? borde}) => Material(
      key: key,
      color: fondo ?? vidrio,
      shape: StadiumBorder(side: BorderSide(color: borde ?? vidrioBorde)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: child),
      ),
    );

    final sub = [tema.saludo, if (widget.pantalla != null) widget.pantalla!];

    return Container(
      key: const Key('barra_cielo'),
      height: BarraCielo.alto,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: tema.fondo),
        border: Border(bottom: BorderSide(color: tema.borde)),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    'assets/logo_sis_pos.png',
                    width: 40,
                    height: 40,
                    errorBuilder: (_, _, _) => const SizedBox(width: 40, height: 40),
                  ),
                ),
                const SizedBox(width: 12),
                _textoTienda(
                  conAdornos: !angosto && ancho >= 1100,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.branch.isEmpty ? 'SIS POS' : _titulo(widget.branch),
                        key: const Key('barra_tienda'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _f(16, FontWeight.w800, tema.tinta),
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: sub.first),
                            if (sub.length > 1) ...[
                              const TextSpan(text: ' · '),
                              TextSpan(text: sub.last, style: _f(12, FontWeight.w700, tema.sub)),
                            ],
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _f(12, FontWeight.w500, tema.sub),
                      ),
                    ],
                  ),
                  adornos: IgnorePointer(
                    child: CustomPaint(
                      key: const Key('barra_adornos'),
                      painter: _Adornos(fecha: fecha, momento: momento, dia: t.year * 400 + t.month * 32 + t.day),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Versión nueva: se ve solo cuando hay una.
                ValueListenableBuilder<Map<String, dynamic>?>(
                  valueListenable: UpdateService.updateDisponible,
                  builder: (ctx, info, _) => info == null
                      ? const SizedBox()
                      : Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: pastilla(
                            key: const Key('barra_actualizar'),
                            fondo: const Color(0xFFF59E0B),
                            borde: const Color(0xFFD97706),
                            onTap: () {
                              UpdateService.contraido.value = false;
                              UpdateService.mostrarDialogo(ctx);
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.download_rounded, size: 15, color: Colors.white),
                                const SizedBox(width: 6),
                                Text(
                                  angosto ? 'Actualizar' : 'Actualizar a v${info['version']}',
                                  style: _f(12.5, FontWeight.w800, Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                if (caja != null && (abierta || context.read<AuthProvider?>()?.esCajero == true)) ...[
                  pastilla(
                    key: const Key('barra_caja'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: abierta ? const Color(0xFF34D399) : const Color(0xFFF59E0B),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: (abierta ? const Color(0xFF34D399) : const Color(0xFFF59E0B)).withValues(alpha: .3),
                                spreadRadius: 3,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(abierta ? 'Caja abierta' : 'Caja cerrada', style: _f(12.5, FontWeight.w700, tema.tinta)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                ],
                if (!angosto) ...[
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(horaCorta(t), key: const Key('barra_hora'), style: _f(13, FontWeight.w800, tema.tinta)),
                      Text(_fechaBarra(t), style: _f(11, FontWeight.w500, tema.sub)),
                    ],
                  ),
                  const SizedBox(width: 12),
                ],
                _Usuario(
                  nombre: widget.userName,
                  rol: widget.userRole,
                  tienda: widget.branch,
                  tinta: tema.tinta,
                  sub: tema.sub,
                  fondo: vidrio,
                  borde: vidrioBorde,
                  angosto: angosto,
                  onSalir: widget.onSalir ?? () => context.read<AuthProvider>().logout(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// «VARIEDADES MORENITA» → «Variedades Morenita» (si viene todo en mayúsculas).
  static String _titulo(String s) {
    if (s != s.toUpperCase()) return s;
    return s.toLowerCase().split(' ').map((p) => p.isEmpty ? p : '${p[0].toUpperCase()}${p.substring(1)}').join(' ');
  }
}

class _Usuario extends StatelessWidget {
  final String nombre, rol, tienda;
  final Color tinta, sub, fondo, borde;
  final bool angosto;
  final VoidCallback onSalir;

  const _Usuario({
    required this.nombre,
    required this.rol,
    required this.tienda,
    required this.tinta,
    required this.sub,
    required this.fondo,
    required this.borde,
    required this.angosto,
    required this.onSalir,
  });

  @override
  Widget build(BuildContext context) {
    TextStyle f(double t, FontWeight w, Color c) => GoogleFonts.inter(fontSize: t, fontWeight: w, color: c, height: 1.2);
    final inicial = nombre.isNotEmpty ? nombre[0].toUpperCase() : '?';
    Widget circulo(double t) => Container(
      width: t,
      height: t,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [Color(0xFFF472B6), Color(0xFFFB7185)]),
      ),
      child: Text(inicial, style: f(t * .4, FontWeight.w800, Colors.white)),
    );
    return PopupMenuButton<String>(
      key: const Key('barra_usuario'),
      tooltip: 'Tu cuenta',
      offset: const Offset(0, 50),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFD1FAE5)),
      ),
      onSelected: (v) {
        if (v == 'salir') onSalir();
        if (v == 'version') UpdateService.verificarAhora();
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Row(
            children: [
              circulo(36),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nombre, style: f(13.5, FontWeight.w800, const Color(0xFF0F1A14))),
                    Text(
                      tienda.isEmpty ? rol : '$rol · $tienda',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: f(11.5, FontWeight.w500, const Color(0xFF6B7A73)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'version',
          child: Row(
            children: [
              const Icon(Icons.system_update_alt_rounded, size: 18, color: Color(0xFF3F5249)),
              const SizedBox(width: 10),
              Text('Buscar actualizaciones · v$currentVersion', style: f(13, FontWeight.w600, const Color(0xFF3F5249))),
            ],
          ),
        ),
        PopupMenuItem<String>(
          key: const Key('barra_salir'),
          value: 'salir',
          child: Row(
            children: [
              const Icon(Icons.logout_rounded, size: 18, color: Color(0xFFBE123C)),
              const SizedBox(width: 10),
              Text('Cerrar sesión', style: f(13, FontWeight.w700, const Color(0xFFBE123C))),
            ],
          ),
        ),
      ],
      child: Container(
        height: 42,
        padding: EdgeInsets.fromLTRB(4, 0, angosto ? 4 : 10, 0),
        decoration: ShapeDecoration(
          color: fondo,
          shape: StadiumBorder(side: BorderSide(color: borde)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            circulo(34),
            if (!angosto) ...[
              const SizedBox(width: 9),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nombre.split(' ').first, style: f(13, FontWeight.w700, tinta)),
                  Text(rol, style: f(11, FontWeight.w500, sub)),
                ],
              ),
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: sub),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Adornos: solo en el centro de la barra ──────────────────────────

class _Adornos extends CustomPainter {
  final FechaEspecial? fecha;
  final Momento momento;
  final int dia;
  _Adornos({required this.fecha, required this.momento, required this.dia});

  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    if (w < 160) return;
    final cx = w / 2;
    final p = Paint()..isAntiAlias = true;

    switch (fecha) {
      case FechaEspecial.navidad:
        const luces = [Color(0xFFEF4444), Color(0xFFF59E0B), Color(0xFF22C55E), Color(0xFF3B82F6), Color(0xFFEC4899)];
        _cuerda(c, w, const Color(0xFF166534), 12, const [.25, .5, .75], (o, k) => _bombillo(c, o, luces[k % luces.length]));
        _pino(c, Offset(cx - 15, 30), 30);
        _simetrico(w, 34, 60, (x) => _copo(c, Offset(x, 47), 4));
      case FechaEspecial.velitas:
        _simetrico(w, 0, 46, (x) => _estrella(c, Offset(x, 9), 1.6, const Color(0xFFFDE68A)));
        final n = ((w - 40) / 90).floor().clamp(3, 11);
        final paso = (w - 40) / n;
        for (var i = 0; i < n; i++) {
          final lejos = ((i + .5) - n / 2).abs() / (n / 2); // 0 en el centro, 1 en la orilla
          final alto = 36 - lejos * 10;
          _vela(c, Offset(20 + paso * (i + .5) - 8, 60 - alto), alto);
        }
      case FechaEspecial.anoNuevo:
        const cols = [Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFF8B5CF6), Color(0xFF10B981), Color(0xFF3B82F6), Color(0xFFEF4444)];
        _cuerda(c, w, const Color(0xFFD97706), 10, const [.2, .4, .6, .8], (o, k) => _banderin(c, o, cols[k % cols.length]));
        final tp = TextPainter(
          text: TextSpan(
            text: '${dia ~/ 400 + (dia % 400 ~/ 32 == 12 ? 1 : 0)}',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xA6F59E0B), letterSpacing: .5),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(c, Offset(cx - tp.width / 2, 34));
      case FechaEspecial.amor:
        _cuerda(c, w, const Color(0xFFF9A8D4), 12, const [.25, .5, .75],
            (o, k) => _corazon(c, o + const Offset(-7, 2), k % 3 == 1 ? 15 : 11, k % 3 == 1 ? const Color(0xFFF43F5E) : const Color(0xFFF472B6)));
      case FechaEspecial.madre:
        const cols = [Color(0xFFC084FC), Color(0xFFF472B6), Color(0xFFFDA4AF)];
        _cuerda(c, w, const Color(0xFF86EFAC), 12, const [.25, .5, .75], (o, k) => _flor(c, o + const Offset(0, 8), cols[k % 3]));
      case FechaEspecial.padre:
        _cuerda(c, w, const Color(0xFF93C5FD), 10, const [.5], (o, k) => _corbata(c, o + const Offset(-11, -1)));
      case FechaEspecial.independencia:
        const cols = [Color(0xFFFCD116), Color(0xFF003893), Color(0xFFCE1126)];
        _cuerda(c, w, const Color(0xFF64748B), 10, const [.2, .4, .6, .8], (o, k) => _banderin(c, o, cols[k % 3]));
        _bandera(c, Offset(cx - 17, 32));
      case FechaEspecial.halloween:
        _simetrico(w, 40, 90, (x) => _murcielago(c, Offset(x - 11, 8)));
        _calabaza(c, Offset(cx - 16, 28), 32);
        _calabaza(c, Offset(cx - 70, 36), 24);
        _calabaza(c, Offset(cx + 46, 36), 24);
      case null:
        switch (momento) {
          case Momento.amanecer:
            _sol(c, Offset(w * .72, 58), 22, const Color(0xFFFFC98A));
            _nube(c, Offset(w * .22, 18), .8, .7);
          case Momento.manana:
            _sol(c, Offset(w * .74, 30), 20, const Color(0xFFFFE08A));
            _nube(c, Offset(w * .2, 18), 1, .8);
            _nube(c, Offset(w * .48, 34), .7, .6);
          case Momento.mediodia:
            _sol(c, Offset(w * .76, 20), 24, const Color(0xFFFDE68A));
            _nube(c, Offset(w * .2, 16), 1, .8);
            _nube(c, Offset(w * .48, 34), .8, .55);
          case Momento.atardecer:
            _sol(c, Offset(w * .72, 62), 24, const Color(0xFFFF8F4D));
            _nube(c, Offset(w * .28, 24), .9, .45);
          case Momento.noche:
            var k = 0;
            _simetrico(w, 0, 44, (x) {
              const ys = [12.0, 30.0, 20.0, 44.0];
              _estrella(c, Offset(x, ys[k % 4]), k % 3 == 0 ? 1.8 : 1.2, Colors.white);
              k++;
            });
            final l = Offset(w * .78, 28);
            c.drawCircle(l, 14, p..color = const Color(0xFFF4F1DC));
            c.drawCircle(l + const Offset(7, -4), 13, p..color = const Color(0xFF263A3E));
        }
    }
  }

  /// Un cable de borde a borde (con 16 de margen) en tramos iguales; en cada
  /// tramo cuelga algo en las posiciones [ts] (0 a 1), pegado al cable.
  void _cuerda(Canvas c, double w, Color color, double caida, List<double> ts, void Function(Offset punto, int k) colgar) {
    const m = 16.0, y0 = 3.0;
    final n = ((w - 2 * m) / 130).round().clamp(1, 40);
    final tramo = (w - 2 * m) / n;
    final cable = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    var k = 0;
    for (var i = 0; i < n; i++) {
      final x = m + i * tramo;
      c.drawPath(
        Path()
          ..moveTo(x, y0)
          ..quadraticBezierTo(x + tramo / 2, y0 + 2 * caida, x + tramo, y0),
        cable,
      );
      for (final t in ts) {
        colgar(Offset(x + tramo * t, y0 + 4 * caida * t * (1 - t)), k++);
      }
    }
  }

  /// Llama [f] en puntos parejos y simétricos respecto al centro, saltándose
  /// los que quedan a menos de [hueco] del centro.
  void _simetrico(double w, double hueco, double paso, void Function(double x) f) {
    final cx = w / 2;
    for (var d = hueco <= 0 ? paso / 2 : hueco; cx - d >= 14; d += paso) {
      f(cx - d);
      f(cx + d);
    }
  }

  void _bombillo(Canvas c, Offset o, Color col) {
    c.drawRect(Rect.fromCenter(center: o + const Offset(0, 2), width: 3.4, height: 3.6), Paint()..color = const Color(0xFF14532D));
    final b = o + const Offset(0, 8.5);
    c.drawCircle(b, 8, Paint()..color = col.withValues(alpha: .18));
    c.drawOval(Rect.fromCenter(center: b, width: 6.6, height: 9.5), Paint()..color = col);
  }

  void _banderin(Canvas c, Offset o, Color col) {
    c.drawPath(
      Path()
        ..moveTo(o.dx - 7, o.dy - 1)
        ..lineTo(o.dx + 7, o.dy - 1)
        ..lineTo(o.dx, o.dy + 14)
        ..close(),
      Paint()..color = col.withValues(alpha: .9),
    );
  }

  void _estrella(Canvas c, Offset o, double r, Color col) =>
      c.drawCircle(o, r, Paint()..color = col.withValues(alpha: .8));

  void _sol(Canvas c, Offset o, double r, Color col) {
    c.drawCircle(
      o,
      r * 1.5,
      Paint()
        ..shader = RadialGradient(
          colors: [col, col, col.withValues(alpha: 0)],
          stops: const [0, .55, 1],
        ).createShader(Rect.fromCircle(center: o, radius: r * 1.5)),
    );
  }

  void _nube(Canvas c, Offset o, double esc, double a) {
    final p = Paint()..color = Colors.white.withValues(alpha: a);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(o.dx, o.dy, 70 * esc, 16 * esc), const Radius.circular(99)), p);
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(o.dx + 16 * esc, o.dy - 9 * esc, 32 * esc, 22 * esc), const Radius.circular(99)),
      p,
    );
  }

  void _pino(Canvas c, Offset o, double t) {
    final p = Path()
      ..moveTo(o.dx + t / 2, o.dy + 2)
      ..lineTo(o.dx + t - 4, o.dy + t * .45)
      ..lineTo(o.dx + t * .68, o.dy + t * .45)
      ..lineTo(o.dx + t - 1, o.dy + t * .8)
      ..lineTo(o.dx + 3, o.dy + t * .8)
      ..lineTo(o.dx + t * .32, o.dy + t * .45)
      ..lineTo(o.dx + 4, o.dy + t * .45)
      ..close();
    c.drawPath(p, Paint()..color = const Color(0xFF15803D));
    c.drawRect(Rect.fromLTWH(o.dx + t / 2 - 3, o.dy + t * .8, 6, 7), Paint()..color = const Color(0xFF92400E));
    c.drawCircle(Offset(o.dx + t / 2, o.dy + 3), 3, Paint()..color = const Color(0xFFFACC15));
    c.drawCircle(Offset(o.dx + t * .38, o.dy + t * .6), 2, Paint()..color = const Color(0xFFEF4444));
    c.drawCircle(Offset(o.dx + t * .62, o.dy + t * .7), 2, Paint()..color = const Color(0xFF3B82F6));
  }

  void _copo(Canvas c, Offset o, double r) {
    final p = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final sombra = Paint()
      ..color = const Color(0x660E7490)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (final pinta in [sombra, p]) {
      for (var i = 0; i < 3; i++) {
        final a = i * math.pi / 3 + math.pi / 2;
        final d = Offset(math.cos(a) * r, math.sin(a) * r);
        c.drawLine(o - d, o + d, pinta);
      }
    }
  }

  void _vela(Canvas c, Offset o, double alto) {
    c.drawOval(Rect.fromCenter(center: o + const Offset(8, 7), width: 14, height: 18), Paint()..color = const Color(0x59FDE68A));
    final llama = Path()
      ..moveTo(o.dx + 8, o.dy + 1)
      ..cubicTo(o.dx + 11, o.dy + 5, o.dx + 11, o.dy + 9, o.dx + 8, o.dy + 11)
      ..cubicTo(o.dx + 5, o.dy + 9, o.dx + 5, o.dy + 5, o.dx + 8, o.dy + 1);
    c.drawPath(llama, Paint()..color = const Color(0xFFF59E0B));
    final cuerpo = RRect.fromRectAndRadius(Rect.fromLTWH(o.dx + 4, o.dy + 12, 8, alto - 12), const Radius.circular(2));
    c.drawRRect(cuerpo, Paint()..color = Colors.white);
    c.drawRRect(
      cuerpo,
      Paint()
        ..color = const Color(0xFFFCD34D)
        ..style = PaintingStyle.stroke,
    );
  }

  void _corazon(Canvas c, Offset o, double t, Color col) {
    final k = t / 14;
    final p = Path()
      ..moveTo(o.dx + 7 * k, o.dy + 12.5 * k)
      ..cubicTo(o.dx + 7 * k, o.dy + 12.5 * k, o.dx + 1 * k, o.dy + 8.6 * k, o.dx + 1 * k, o.dy + 4.6 * k)
      ..cubicTo(o.dx + 1 * k, o.dy + 1 * k, o.dx + 5.5 * k, o.dy, o.dx + 7 * k, o.dy + 3 * k)
      ..cubicTo(o.dx + 8.5 * k, o.dy, o.dx + 13 * k, o.dy + 1 * k, o.dx + 13 * k, o.dy + 4.6 * k)
      ..cubicTo(o.dx + 13 * k, o.dy + 8.6 * k, o.dx + 7 * k, o.dy + 12.5 * k, o.dx + 7 * k, o.dy + 12.5 * k);
    c.drawPath(p, Paint()..color = col.withValues(alpha: .8));
  }

  void _flor(Canvas c, Offset o, Color col) {
    for (var i = 0; i < 5; i++) {
      final a = i * 2 * math.pi / 5;
      c.drawCircle(o + Offset(math.cos(a) * 5, math.sin(a) * 5), 3.6, Paint()..color = col.withValues(alpha: .9));
    }
    c.drawCircle(o, 2.6, Paint()..color = const Color(0xFFFDE68A));
  }

  void _corbata(Canvas c, Offset o) {
    final p = Path()
      ..moveTo(o.dx + 8, o.dy + 2)
      ..lineTo(o.dx + 14, o.dy + 2)
      ..lineTo(o.dx + 13, o.dy + 7)
      ..lineTo(o.dx + 18, o.dy + 27)
      ..lineTo(o.dx + 11, o.dy + 33)
      ..lineTo(o.dx + 4, o.dy + 27)
      ..lineTo(o.dx + 9, o.dy + 7)
      ..close();
    c.drawPath(p, Paint()..color = const Color(0x8C3B82F6));
  }

  void _bandera(Canvas c, Offset o) {
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(o.dx, o.dy, 34, 24), const Radius.circular(3));
    c.save();
    c.clipRRect(r);
    c.drawRect(Rect.fromLTWH(o.dx, o.dy, 34, 12), Paint()..color = const Color(0xFFFCD116));
    c.drawRect(Rect.fromLTWH(o.dx, o.dy + 12, 34, 6), Paint()..color = const Color(0xFF003893));
    c.drawRect(Rect.fromLTWH(o.dx, o.dy + 18, 34, 6), Paint()..color = const Color(0xFFCE1126));
    c.restore();
  }

  void _calabaza(Canvas c, Offset o, double t) {
    final centro = o + Offset(t / 2, t * .6);
    c.drawOval(Rect.fromCenter(center: centro, width: t * .92, height: t * .72), Paint()..color = const Color(0xFFF97316));
    c.drawOval(Rect.fromCenter(center: centro, width: t * .36, height: t * .72), Paint()..color = const Color(0xFFFB923C));
    final tallo = Path()
      ..moveTo(o.dx + t / 2, o.dy + t * .26)
      ..quadraticBezierTo(o.dx + t / 2 + 1, o.dy + t * .26 - 6, o.dx + t / 2 + 5, o.dy + t * .26 - 7);
    c.drawPath(
      tallo,
      Paint()
        ..color = const Color(0xFF166534)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    final cara = Paint()..color = const Color(0xFF7C2D12);
    for (final x in [t * .32, t * .58]) {
      c.drawPath(
        Path()
          ..moveTo(o.dx + x, o.dy + t * .55)
          ..lineTo(o.dx + x + 3, o.dy + t * .55 - 3)
          ..lineTo(o.dx + x + 6, o.dy + t * .55)
          ..close(),
        cara,
      );
    }
    c.drawPath(
      Path()
        ..moveTo(o.dx + t * .34, o.dy + t * .72)
        ..quadraticBezierTo(o.dx + t * .5, o.dy + t * .72 + 5, o.dx + t * .66, o.dy + t * .72),
      cara
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  void _murcielago(Canvas c, Offset o) {
    final p = Path()
      ..moveTo(o.dx + 11, o.dy + 4)
      ..quadraticBezierTo(o.dx + 6, o.dy - 2, o.dx, o.dy + 4)
      ..quadraticBezierTo(o.dx + 4, o.dy + 5, o.dx + 5, o.dy + 9)
      ..quadraticBezierTo(o.dx + 8, o.dy + 6, o.dx + 11, o.dy + 10)
      ..quadraticBezierTo(o.dx + 14, o.dy + 6, o.dx + 17, o.dy + 9)
      ..quadraticBezierTo(o.dx + 18, o.dy + 5, o.dx + 22, o.dy + 4)
      ..quadraticBezierTo(o.dx + 16, o.dy - 2, o.dx + 11, o.dy + 4);
    c.drawPath(p, Paint()..color = const Color(0xBF4C1D95));
  }

  @override
  bool shouldRepaint(_Adornos o) => o.fecha != fecha || o.momento != momento || o.dia != dia;
}
