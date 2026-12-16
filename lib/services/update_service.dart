import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../core/api_client.dart';

const _currentVersion = '1.6.10';

/// Versión actual expuesta para mostrar en UI.
const currentVersion = _currentVersion;

/// El logo de SIS POS (la tiendita), para el aviso de versión nueva.
const logoSisPos = 'assets/logo_sis_pos.png';

/// Compara versiones semánticas. Devuelve true si [remote] > [local].
bool _esNueva(String local, String remote) {
  try {
    final l = local.split('.').map(int.parse).toList();
    final r = remote.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      final lv = i < l.length ? l[i] : 0;
      final rv = i < r.length ? r[i] : 0;
      if (rv > lv) return true;
      if (rv < lv) return false;
    }
  } catch (_) {}
  return false;
}

/// Lo que se ve al tocar la versión: buscando, al día o no se pudo revisar.
enum RevisionManual { buscando, alDia, error }

class UpdateService {
  /// Notifica cuando hay una actualización disponible.
  /// null = sin actualización, non-null = {version, url, obligatoria, notas}
  static final updateDisponible = ValueNotifier<Map<String, dynamic>?>(null);

  /// Mensaje de error si la verificación falla. null = sin error.
  static final updateError = ValueNotifier<String?>(null);

  /// Para abrir la ventana desde el aviso global (arriba de todas las pantallas).
  static final navigatorKey = GlobalKey<NavigatorState>();

  /// El aviso de arriba se contrajo: queda solo el botoncito con el logo.
  /// Sigue contraído para esa versión; una versión más nueva lo vuelve a abrir.
  static final contraido = ValueNotifier<bool>(false);

  /// Lo que pasó al tocar la versión (para el aviso flotante). null = nada.
  static final revision = ValueNotifier<RevisionManual?>(null);

  /// Qué está en curso (una venta con productos, un cierre de caja). Mientras
  /// haya algo, no se interrumpe ni se deja instalar: al instalar la app se
  /// cierra y se perdería.
  static final ocupado = ValueNotifier<Set<String>>(<String>{});

  static void marcarOcupado(String quien, bool si) {
    final actual = ocupado.value;
    if (actual.contains(quien) == si) return;
    ocupado.value = si ? {...actual, quien} : ({...actual}..remove(quien));
    if (!si) _quizasMostrar();
  }

  static bool get estaOcupado => ocupado.value.isNotEmpty;

  static bool _dialogoAbierto = false;
  /// La versión cuyo mensaje ya salió solo: no vuelve a salir sola (queda
  /// el aviso de arriba). Una versión más nueva sí sale.
  static String? _yaMostrada;
  static Timer? _limpiarRevision;

  @visibleForTesting
  static void reiniciarParaPruebas() {
    _dialogoAbierto = false;
    _yaMostrada = null;
    _limpiarRevision?.cancel();
    updateDisponible.value = null;
    updateError.value = null;
    contraido.value = false;
    revision.value = null;
    ocupado.value = <String>{};
  }

  /// Lo que hace la revisión cuando el servidor dice que hay versión nueva.
  @visibleForTesting
  static void recibirParaPruebas(Map<String, dynamic> info) => _recibir(info);

  /// Revisa si hay versión nueva. Si la hay y su mensaje no ha salido, lo
  /// abre (cuando no hay venta ni cierre en curso; si los hay, sale al
  /// terminar).
  static Future<void> chequear([BuildContext? context]) async {
    updateError.value = null;
    try {
      final r = await ApiClient.instance.get(
        '/config/version/',
        queryParameters: {'v': _currentVersion},
      );
      final data        = r.data as Map<String, dynamic>;
      final remoteVer   = data['version']      as String? ?? '';
      final downloadUrl = data['download_url'] as String? ?? '';
      final obligatoria = data['obligatoria']  as bool?   ?? false;

      if (!_esNueva(_currentVersion, remoteVer)) {
        updateDisponible.value = null;
        return;
      }
      if (downloadUrl.isEmpty) return;

      _recibir({
        'version':     remoteVer,
        'url':         downloadUrl,
        'apk_url':     data['apk_url'] as String? ?? '',
        'obligatoria': obligatoria,
        'notas':       [for (final n in (data['notas'] as List? ?? const [])) '$n'],
      });
    } catch (e, st) {
      final msg = e.toString();
      debugPrint('[UpdateService] Error al verificar versión: $msg');
      debugPrint('[UpdateService] StackTrace: $st');
      updateError.value = msg.length > 120 ? '${msg.substring(0, 120)}…' : msg;
    }
  }

  static void _recibir(Map<String, dynamic> info) {
    final anterior = updateDisponible.value?['version'];
    if (anterior != info['version']) contraido.value = false;
    updateDisponible.value = info;
    _quizasMostrar();
  }

  /// Al tocar la versión: "Buscando…" y luego "Ya tienes la última
  /// versión", el mensaje de la nueva, o "No se pudo revisar".
  static Future<void> verificarAhora() async {
    if (revision.value == RevisionManual.buscando) return;
    _limpiarRevision?.cancel();
    revision.value = RevisionManual.buscando;
    final inicio = DateTime.now();
    await chequear();
    // Que se alcance a ver que buscó, aunque el servidor conteste rápido.
    final falta = const Duration(milliseconds: 700) - DateTime.now().difference(inicio);
    if (falta > Duration.zero) await Future<void>.delayed(falta);

    if (updateError.value != null) {
      revision.value = RevisionManual.error;
    } else if (updateDisponible.value != null) {
      revision.value = null;
      contraido.value = false;
      final ctx = navigatorKey.currentContext;
      if (ctx != null && ctx.mounted) await mostrarDialogo(ctx);
      return;
    } else {
      revision.value = RevisionManual.alDia;
    }
    // El error queda más tiempo, para alcanzar a tocar «Reintentar».
    final dura = revision.value == RevisionManual.error ? 8 : 4;
    _limpiarRevision = Timer(Duration(seconds: dura), () => revision.value = null);
  }

  /// Abre el mensaje solo: la primera vez que llega una versión, o siempre
  /// si es obligatoria. Nunca en medio de una venta o un cierre.
  static void _quizasMostrar() {
    final datos = updateDisponible.value;
    if (datos == null || estaOcupado || _dialogoAbierto) return;
    final obligatoria = datos['obligatoria'] == true;
    if (!obligatoria && _yaMostrada == datos['version']) return;
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return;
    _yaMostrada = '${datos['version']}';
    mostrarDialogo(ctx);
  }

  /// Muestra el mensaje de actualización con la info ya almacenada (o la provista).
  static Future<void> mostrarDialogo(BuildContext context, {Map<String, dynamic>? info}) async {
    final datos = info ?? updateDisponible.value;
    if (datos == null) return;
    if (!context.mounted || _dialogoAbierto) return;
    _dialogoAbierto = true;
    _yaMostrada = '${datos['version']}';
    try {
      await _abrir(context, datos);
    } finally {
      _dialogoAbierto = false;
    }
  }

  static Future<void> _abrir(BuildContext context, Map<String, dynamic> datos) async {
    final obligatoria = datos['obligatoria'] as bool? ?? false;
    Widget cuerpo(bool ancho) => MensajeActualizacion(
          version:     datos['version'] as String,
          downloadUrl: datos['url'] as String,
          apkUrl:      datos['apk_url'] as String? ?? '',
          obligatoria: obligatoria,
          notas:       [for (final n in (datos['notas'] as List? ?? const [])) '$n'],
          ancho:       ancho,
        );
    if (MediaQuery.sizeOf(context).width >= 600) {
      await showDialog<void>(
        context: context,
        barrierDismissible: !obligatoria,
        builder: (_) => Dialog(
          insetPadding: const EdgeInsets.all(24),
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: cuerpo(true)),
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context:            context,
        isDismissible:      !obligatoria,
        enableDrag:         !obligatoria,
        isScrollControlled: true,
        backgroundColor:    Colors.transparent,
        builder: (_) => cuerpo(false),
      );
    }
  }
}

// ── Piezas comunes ────────────────────────────────────────────

class _P {
  static const verde    = Color(0xFF047857);
  static const verdeMed = Color(0xFF059669);
  static const verdeBri = Color(0xFF10B981);
  static const menta    = Color(0xFFF0FDF4);
  static const menta2   = Color(0xFFD1FAE5);
  static const borde    = Color(0xFFA7F3D0);
  static const oscuro   = Color(0xFF064E3B);
  static const verdeOs  = Color(0xFF047857);
  static const tinta    = Color(0xFF0F1A14);
  static const gris     = Color(0xFF475569);
  static const gris2    = Color(0xFF64748B);
  static const linea    = Color(0xFFD1FAE5);
  static const rojo     = Color(0xFFBA1A1A);
  static const rojo50   = Color(0xFFFFDAD6);
}

/// El logo con esquinas redondas (o en círculo) y su sombra azul suave.
class LogoSisPos extends StatelessWidget {
  final double tam;
  final bool circulo;
  final bool sombra;
  const LogoSisPos({super.key, this.tam = 40, this.circulo = false, this.sombra = true});

  @override
  Widget build(BuildContext context) {
    final radio = circulo ? tam / 2 : tam * 0.26;
    return Container(
      width: tam, height: tam,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radio),
        boxShadow: sombra
            ? [BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: 0.26),
                blurRadius: tam * 0.28, offset: Offset(0, tam * 0.1))]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radio),
        child: Image.asset(logoSisPos, width: tam, height: tam, fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => Container(color: const Color(0xFF2563EB),
                child: Icon(Icons.storefront_rounded, color: Colors.white, size: tam * 0.55))),
      ),
    );
  }
}

Widget _insignia(String t, {double size = 11}) => Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.7, vertical: size * 0.2),
      decoration: BoxDecoration(color: _P.verdeMed, borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white, width: 2)),
      child: Text(t, style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: Colors.white)),
    );

/// "Pestaña Cuentas, cuadre de inventario y 1 más": lo primero de las notas.
String resumenNotas(List<String> notas) {
  if (notas.isEmpty) return 'Mejoras y arreglos';
  String corta(String n) {
    final t = n.trim().replaceAll(RegExp(r'[.:].*$'), '');
    return t.length > 42 ? '${t.substring(0, 40)}…' : t;
  }
  final a = corta(notas.first);
  if (notas.length == 1) return a;
  return '$a y ${notas.length - 1} ${notas.length == 2 ? 'cosa' : 'cosas'} más';
}

// ══════════════════════════════════════════════════════════════
// Aviso global: arriba de todas las pantallas (todos los roles)
// ══════════════════════════════════════════════════════════════

/// Envuelve la app: revisa al abrir, cada minuto y al volver a la app.
/// Cuando hay versión nueva sale el mensaje; con "Más tarde" queda el aviso
/// arriba, que se puede contraer a un botoncito con el logo.
class AvisoActualizacion extends StatefulWidget {
  final Widget child;
  final Duration cada;
  const AvisoActualizacion({super.key, required this.child, this.cada = const Duration(minutes: 1)});

  @override
  State<AvisoActualizacion> createState() => _AvisoActualizacionState();
}

class _AvisoActualizacionState extends State<AvisoActualizacion> with WidgetsBindingObserver {
  Timer? _timer, _inicio;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inicio = Timer(const Duration(seconds: 3), UpdateService.chequear);
    _timer = Timer.periodic(widget.cada, (_) => UpdateService.chequear());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) UpdateService.chequear();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _inicio?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _abrir() {
    final ctx = UpdateService.navigatorKey.currentContext;
    if (ctx != null) UpdateService.mostrarDialogo(ctx);
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width >= 600;
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: UpdateService.updateDisponible,
      builder: (_, info, _) => ValueListenableBuilder<bool>(
        valueListenable: UpdateService.contraido,
        builder: (_, contraido, _) {
          final notas = [for (final n in (info?['notas'] as List? ?? const [])) '$n'];
          return Stack(children: [
            Column(children: [
              if (info != null && !contraido)
                BarraActualizacion(
                  version: '${info['version']}',
                  resumen: resumenNotas(notas),
                  ancho: ancho,
                  onActualizar: _abrir,
                  onVerQueTrae: _abrir,
                ),
              Expanded(child: widget.child),
            ]),
            // Contraído: en el computador, el botoncito abajo a la derecha. En
            // el celular va en la barra de arriba (ChipActualizacionBarra).
            if (info != null && contraido && ancho)
              Positioned(
                right: 24, bottom: 24,
                child: BotonActualizacion(
                  version: '${info['version']}',
                  onTap: () {
                    UpdateService.contraido.value = false;
                    _abrir();
                  },
                ),
              ),
            Positioned(
              top: 12, left: 0, right: 0,
              child: Center(
                child: ValueListenableBuilder<RevisionManual?>(
                  valueListenable: UpdateService.revision,
                  builder: (_, r, _) => r == null ? const SizedBox.shrink() : AvisoRevision(estado: r),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// El aviso de arriba ("SIS POS 1.6.4 está lista").
class BarraActualizacion extends StatelessWidget {
  final String version;
  final String resumen;
  final bool ancho;
  final VoidCallback? onActualizar;
  final VoidCallback? onVerQueTrae;
  final VoidCallback? onContraer;
  const BarraActualizacion({
    super.key,
    required this.version,
    this.resumen = '',
    this.ancho = true,
    this.onActualizar,
    this.onVerQueTrae,
    this.onContraer,
  });

  // Sin tooltips: el aviso va por encima del navegador y ahí no hay Overlay
  // donde mostrarlos (fallaría al dibujar).
  Widget _contraer() => Semantics(
        button: true,
        label: 'Contraer el aviso',
        excludeSemantics: true,
        child: Material(
          color: ancho ? Colors.white : Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10),
              side: ancho ? const BorderSide(color: _P.borde) : BorderSide.none),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onContraer ?? () => UpdateService.contraido.value = true,
            child: const SizedBox(width: 40, height: 40,
                child: Icon(Icons.keyboard_arrow_up_rounded, size: 22, color: _P.verdeOs)),
          ),
        ),
      );

  Widget _boton() => SizedBox(
        height: 40,
        child: FilledButton.icon(
          onPressed: onActualizar,
          icon: const Icon(Icons.download_rounded, size: 17),
          label: const Text('Actualizar'),
          style: FilledButton.styleFrom(
            backgroundColor: ancho ? _P.verde : _P.verdeMed,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!ancho) {
      // Celular: tarjeta debajo de la barra de estado.
      return Semantics(
        liveRegion: true,
        child: Material(
          color: const Color(0xFFF0FDF4),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _P.borde, width: 1.5),
                boxShadow: [BoxShadow(color: _P.verdeMed.withValues(alpha: 0.12), blurRadius: 14, offset: const Offset(0, 5))],
              ),
              child: Row(children: [
                const LogoSisPos(tam: 40, sombra: false),
                const SizedBox(width: 10),
                Expanded(child: GestureDetector(
                  onTap: onVerQueTrae,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('Versión $version lista', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _P.tinta)),
                    if (resumen.isNotEmpty)
                      Text(resumen, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: _P.gris)),
                  ]),
                )),
                const SizedBox(width: 8),
                _boton(),
                _contraer(),
              ]),
            ),
          ),
        ),
      );
    }
    return Semantics(
      liveRegion: true,
      child: Material(
        color: _P.menta,
        child: Container(
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _P.borde))),
          padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
          child: Row(children: [
            const LogoSisPos(tam: 36),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Flexible(child: Text('SIS POS $version está lista', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _P.tinta))),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: _P.verdeMed, borderRadius: BorderRadius.circular(999)),
                  child: const Text('NUEVA', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
              ]),
              const SizedBox(height: 1),
              if (resumen.isNotEmpty)
                Text(resumen, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: _P.gris)),
            ])),
            const SizedBox(width: 6),
            Semantics(
              button: true,
              label: 'Ver qué trae',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onVerQueTrae,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  child: Text('Ver qué trae', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _P.verde)),
                ),
              ),
            ),
            const SizedBox(width: 6),
            _boton(),
            const SizedBox(width: 8),
            _contraer(),
          ]),
        ),
      ),
    );
  }
}

/// Contraído en el computador: el botoncito redondo con el logo.
class BotonActualizacion extends StatelessWidget {
  final String version;
  final VoidCallback onTap;
  const BotonActualizacion({super.key, required this.version, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Actualización $version lista. Abrir aviso',
        excludeSemantics: true,
        child: Material(
          color: Colors.white,
          elevation: 8,
          shadowColor: const Color(0x330F172A),
          shape: const StadiumBorder(side: BorderSide(color: _P.borde)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(7, 7, 16, 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const _LogoConPunto(tam: 38),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('Versión $version', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: _P.tinta)),
                  const Text('Actualizar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _P.verdeOs)),
                ]),
              ]),
            ),
          ),
        ),
      );
}

class _LogoConPunto extends StatelessWidget {
  final double tam;
  const _LogoConPunto({required this.tam});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: tam, height: tam,
        child: Stack(clipBehavior: Clip.none, children: [
          LogoSisPos(tam: tam, circulo: true, sombra: false),
          Positioned(
            top: -1, right: -1,
            child: Container(
              width: tam * 0.32, height: tam * 0.32,
              decoration: BoxDecoration(color: _P.verdeBri, shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2)),
            ),
          ),
        ]),
      );
}

/// Contraído en el celular: el chip con el logo en la barra de arriba. No
/// se ve si no hay versión nueva o si el aviso está abierto.
class ChipActualizacionBarra extends StatelessWidget {
  const ChipActualizacionBarra({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: UpdateService.updateDisponible,
        builder: (_, info, _) => ValueListenableBuilder<bool>(
          valueListenable: UpdateService.contraido,
          builder: (ctx, contraido, _) {
            if (info == null || !contraido) return const SizedBox.shrink();
            return Semantics(
              button: true,
              label: 'Actualización ${info['version']} lista. Abrir aviso',
              excludeSemantics: true,
              child: Material(
                color: _P.menta,
                shape: const StadiumBorder(side: BorderSide(color: _P.borde, width: 1.5)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () {
                    UpdateService.contraido.value = false;
                    UpdateService.mostrarDialogo(ctx);
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 11, 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const _LogoConPunto(tam: 30),
                      const SizedBox(width: 6),
                      Text('${info['version']}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _P.verdeOs)),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      );
}

/// Al tocar la versión: "Buscando actualizaciones…", "Ya tienes la última
/// versión" o "No se pudo revisar".
class AvisoRevision extends StatelessWidget {
  final RevisionManual estado;
  const AvisoRevision({super.key, required this.estado});

  @override
  Widget build(BuildContext context) {
    final (titulo, sub, icono) = switch (estado) {
      RevisionManual.buscando => ('Buscando actualizaciones…', 'Un momento', null),
      RevisionManual.alDia    => ('Ya tienes la última versión', 'SIS POS $_currentVersion', Icons.check_circle_rounded),
      RevisionManual.error    => ('No se pudo revisar', 'Revisa la conexión a internet', Icons.wifi_off_rounded),
    };
    return Semantics(
      liveRegion: true,
      child: Material(
        color: Colors.white,
        elevation: 10,
        shadowColor: const Color(0x400F172A),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 360),
          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16),
              border: Border.all(color: estado == RevisionManual.error ? const Color(0xFFFCD34D) : _P.borde)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 42, height: 42,
              child: Stack(clipBehavior: Clip.none, children: [
                const LogoSisPos(tam: 42, sombra: false),
                Positioned(
                  right: -5, bottom: -5,
                  child: Container(
                    width: 22, height: 22,
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: icono == null
                        ? const CircularProgressIndicator(strokeWidth: 2.4, color: _P.verdeMed)
                        : Icon(icono, size: 18,
                            color: estado == RevisionManual.error ? const Color(0xFFB45309) : _P.verdeMed),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 14),
            Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(titulo, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _P.tinta)),
              Text(sub, style: const TextStyle(fontSize: 12.5, color: _P.gris)),
            ])),
            if (estado == RevisionManual.error) ...[
              const SizedBox(width: 10),
              TextButton(
                onPressed: UpdateService.verificarAhora,
                style: TextButton.styleFrom(foregroundColor: _P.verde,
                    textStyle: const TextStyle(fontWeight: FontWeight.w800)),
                child: const Text('Reintentar'),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
// El mensaje (diálogo en el computador, hoja en el celular)
// ══════════════════════════════════════════════════════════════

class MensajeActualizacion extends StatefulWidget {
  final String version;
  final String downloadUrl;
  final String apkUrl;
  final bool   obligatoria;
  final List<String> notas;
  final bool   ancho;
  const MensajeActualizacion({
    super.key,
    required this.version,
    required this.downloadUrl,
    required this.apkUrl,
    required this.obligatoria,
    this.notas = const [],
    this.ancho = true,
  });

  @override
  State<MensajeActualizacion> createState() => _MensajeActualizacionState();
}

class _MensajeActualizacionState extends State<MensajeActualizacion> {
  double  _progreso    = 0;
  int     _recibido    = 0;
  int     _total       = 0;
  bool    _descargando = false;
  String  _estado      = '';
  String? _error;

  void _progresoDe(int rec, int total) {
    if (!mounted) return;
    setState(() {
      _recibido = rec;
      _total = total;
      if (total > 0) _progreso = rec / total;
    });
  }

  Future<void> _descargar() async {
    setState(() { _descargando = true; _estado = 'Descargando…'; _error = null; _progreso = 0; });
    try {
      final dio = Dio(BaseOptions(
        followRedirects: true,
        maxRedirects:    5,
        receiveTimeout:  const Duration(minutes: 10),
        connectTimeout:  const Duration(seconds: 30),
      ));
      final dir = await getTemporaryDirectory();

      if (Platform.isAndroid) {
        final url = widget.apkUrl;
        if (url.isEmpty) {
          setState(() { _descargando = false; _error = 'No hay enlace de descarga para el celular.'; });
          return;
        }
        final path = '${dir.path}/SIS_POS_${widget.version}.apk';
        await dio.download(url, path, onReceiveProgress: _progresoDe);
        setState(() => _estado = 'Abriendo el instalador…');
        await OpenFilex.open(path);
      } else {
        final path = '${dir.path}\\SIS_POS_${widget.version}_setup.exe';
        await dio.download(widget.downloadUrl, path, onReceiveProgress: _progresoDe);
        setState(() => _estado = 'Abriendo el instalador…');
        await Process.start(path, [], runInShell: false, mode: ProcessStartMode.detached);
        await Future.delayed(const Duration(seconds: 1));
        exit(0);
      }
    } catch (e) {
      if (mounted) setState(() { _descargando = false; _error = 'No se pudo descargar. Revisa la conexión e intenta otra vez.'; });
      debugPrint('[UpdateService] descarga: $e');
    }
  }

  String _mb(int b) => (b / (1024 * 1024)).toStringAsFixed(b >= 10 * 1024 * 1024 ? 0 : 1);

  Widget _cabezaAncha() => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(28, 28, 28, 22),
        decoration: const BoxDecoration(color: _P.menta, border: Border(bottom: BorderSide(color: _P.menta2))),
        // La columna ocupa todo el ancho para que el logo, el título y las
        // versiones queden centrados en la ventana (antes quedaban corridos
        // a la izquierda, según el largo del texto).
        child: Stack(clipBehavior: Clip.none, children: [
          SizedBox(width: double.infinity, child: Column(children: [
            SizedBox(
              width: 84, height: 84,
              child: Stack(clipBehavior: Clip.none, children: [
                const LogoSisPos(tam: 84),
                Positioned(right: -12, bottom: -7, child: _insignia('NUEVA')),
              ]),
            ),
            const SizedBox(height: 14),
            Text(_titulo, textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: _P.tinta)),
            const SizedBox(height: 4),
            Text(_subtitulo, textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, color: _P.gris, height: 1.4)),
            const SizedBox(height: 12),
            _versiones(),
          ])),
          if (!widget.obligatoria && !_descargando)
            Positioned(
              top: -14, right: -14,
              child: IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: _P.gris2),
              ),
            ),
        ]),
      );

  Widget _cabezaCelular() => Row(children: [
        SizedBox(
          width: 64, height: 64,
          child: Stack(clipBehavior: Clip.none, children: [
            const LogoSisPos(tam: 64),
            Positioned(right: -9, bottom: -6, child: _insignia('NUEVA', size: 10)),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_titulo, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: _P.tinta, height: 1.2)),
          const SizedBox(height: 3),
          Text(_descargando ? 'Descargando… no cierres la app' : 'Tienes $_currentVersion · se instala en un minuto',
              style: const TextStyle(fontSize: 13, color: _P.gris)),
        ])),
      ]);

  String get _titulo => 'SIS POS ${widget.version} ya está lista';
  String get _subtitulo => widget.obligatoria
      ? 'Esta versión es obligatoria: hay que actualizar para seguir.'
      : 'Se instala en un minuto. Tus ventas y datos quedan igual.';

  Widget _versiones() => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _P.linea)),
          child: const Text('Tienes $_currentVersion', style: TextStyle(fontSize: 12.5, color: _P.gris)),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Icon(Icons.arrow_forward_rounded, size: 16, color: _P.gris2),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: _P.verdeMed, borderRadius: BorderRadius.circular(999)),
          child: Text('Nueva ${widget.version}',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white)),
        ),
      ]);

  Widget _queTrae() => Container(
        width: double.infinity,
        padding: widget.ancho ? EdgeInsets.zero : const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: widget.ancho ? null : BoxDecoration(color: _P.menta, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('QUÉ TRAE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800,
              color: _P.oscuro, letterSpacing: .9)),
          const SizedBox(height: 8),
          for (final n in widget.notas)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(Icons.check_rounded, size: 18, color: _P.verdeMed),
                ),
                const SizedBox(width: 9),
                Expanded(child: Text(n, style: const TextStyle(fontSize: 13.5, color: _P.tinta, height: 1.35))),
              ]),
            ),
        ]),
      );

  Widget _progresoUi() {
    final pct = (_progreso * 100).round();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(
            _total > 0 ? '${_mb(_recibido)} de ${_mb(_total)} MB' : _estado,
            style: const TextStyle(fontSize: 13, color: _P.gris))),
        Text('$pct%', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: _P.verdeOs)),
      ]),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: LinearProgressIndicator(
          value: _progreso > 0 ? _progreso : null,
          minHeight: 10,
          backgroundColor: _P.menta2,
          valueColor: const AlwaysStoppedAnimation<Color>(_P.verdeMed),
        ),
      ),
      const SizedBox(height: 8),
      const Text('Al terminar se abre el instalador y la app vuelve con la versión nueva.',
          style: TextStyle(fontSize: 12.5, color: _P.gris)),
    ]);
  }

  Widget _ocupadoUi() => ValueListenableBuilder<Set<String>>(
        valueListenable: UpdateService.ocupado,
        builder: (_, enCurso, _) => enCurso.isEmpty || _descargando
            ? const SizedBox.shrink()
            : Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(10)),
                child: Text(
                  enCurso.contains('cierre')
                      ? 'Termina el cierre de caja antes de actualizar: al instalar, la app se cierra.'
                      : 'Termina la venta antes de actualizar: al instalar, la app se cierra y '
                          'se perdería el carrito.',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF92400E), height: 1.4),
                ),
              ),
      );

  Widget _botones() => ValueListenableBuilder<Set<String>>(
        valueListenable: UpdateService.ocupado,
        builder: (_, enCurso, _) {
          final principal = FilledButton.icon(
            onPressed: _descargando || enCurso.isNotEmpty ? null : _descargar,
            icon: _descargando
                ? const SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: _P.oscuro))
                : const Icon(Icons.download_rounded, size: 19),
            label: Text(_descargando ? 'Descargando…' : (_error != null ? 'Reintentar' : 'Actualizar ahora')),
            style: FilledButton.styleFrom(
              backgroundColor: widget.ancho ? _P.verde : _P.verdeMed,
              foregroundColor: Colors.white,
              disabledBackgroundColor: _P.borde,
              disabledForegroundColor: _P.oscuro,
              minimumSize: Size(0, widget.ancho ? 48 : 52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(widget.ancho ? 12 : 14)),
              textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          );
          final tarde = !widget.obligatoria && !_descargando;
          if (widget.ancho) {
            return Row(children: [
              if (tarde) ...[
                Expanded(flex: 10, child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _P.tinta,
                    minimumSize: const Size(0, 48),
                    side: const BorderSide(color: Color(0xFFA7F3D0)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                  ),
                  child: const Text('Más tarde'),
                )),
                const SizedBox(width: 10),
              ],
              Expanded(flex: 14, child: principal),
            ]);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            principal,
            if (tarde)
              TextButton(
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(
                  foregroundColor: _P.gris,
                  minimumSize: const Size(0, 46),
                  textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                child: const Text('Más tarde'),
              ),
          ]);
        },
      );

  Widget _errorUi() => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: _P.rojo50, borderRadius: BorderRadius.circular(10)),
        child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: _P.rojo)),
      );

  @override
  Widget build(BuildContext context) {
    if (widget.ancho) {
      return SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _cabezaAncha(),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_descargando) _progresoUi()
              else if (widget.notas.isNotEmpty) _queTrae(),
              const SizedBox(height: 14),
              if (_error != null) ...[_errorUi(), const SizedBox(height: 12)],
              _ocupadoUi(),
              const SizedBox(height: 4),
              _botones(),
              if (!widget.obligatoria && !_descargando) ...[
                const SizedBox(height: 10),
                const Text('Con «Más tarde» queda un aviso pequeño arriba para cuando puedas.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: _P.gris2)),
              ],
            ]),
          ),
        ]),
      );
    }
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 18),
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)))),
            _cabezaCelular(),
            const SizedBox(height: 16),
            if (_descargando) _progresoUi()
            else ...[
              if (widget.obligatoria) ...[
                Text(_subtitulo, style: const TextStyle(fontSize: 13, color: _P.rojo, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
              ],
              if (widget.notas.isNotEmpty) _queTrae(),
              const SizedBox(height: 10),
              const Text('Tus ventas y datos quedan igual.', style: TextStyle(fontSize: 12.5, color: _P.gris)),
            ],
            const SizedBox(height: 14),
            if (_error != null) ...[_errorUi(), const SizedBox(height: 12)],
            _ocupadoUi(),
            const SizedBox(height: 4),
            _botones(),
          ],
        )),
      ),
    );
  }
}
