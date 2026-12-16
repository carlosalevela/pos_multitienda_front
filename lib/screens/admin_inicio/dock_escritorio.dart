import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_colors.dart';

/// Barra de abajo del computador (tipo Mac): los íconos crecen al pasar el
/// mouse y dicen su nombre; «Más» abre el panel con todos los módulos.

/// Un módulo de la app tal como se ve en la barra y en el panel «Más».
class ModuloDock {
  final String nombre, desc, icono;
  final Color fondo;
  const ModuloDock(this.nombre, this.icono, this.fondo, this.desc);
}

/// Módulos por la clave de pantalla que usa el panel principal.
const modulosDock = <String, ModuloDock>{
  'dashboard': ModuloDock(
    'Inicio',
    'inicio',
    Color(0xFFD1FAE5),
    'Resumen del día de la tienda',
  ),
  'pos': ModuloDock(
    'Vender',
    'vender',
    Color(0xFFD1FAE5),
    'Cobrar a los clientes',
  ),
  'cash': ModuloDock(
    'Caja',
    'caja',
    Color(0xFFCCFBF1),
    'Abrir, cerrar y cuadrar la caja',
  ),
  'inventory': ModuloDock(
    'Inventario',
    'inventario',
    Color(0xFFFEF3C7),
    'Productos, stock y precios',
  ),
  'compras': ModuloDock(
    'Compras',
    'compras',
    Color(0xFFD1FAE5),
    'Pedidos a proveedores y recibir mercancía',
  ),
  'clientes': ModuloDock(
    'Clientes',
    'clientes',
    Color(0xFFDBEAFE),
    'Datos, crédito y niveles',
  ),
  'separados': ModuloDock(
    'Separados',
    'separados',
    Color(0xFFD1FAE5),
    'Apartados con abonos y fechas',
  ),
  'devoluciones': ModuloDock(
    'Devoluciones',
    'devoluciones',
    Color(0xFFFEE2E2),
    'Cambios y devoluciones de clientes',
  ),
  'etiquetas': ModuloDock(
    'Etiquetas',
    'etiquetas',
    Color(0xFFFCE7F3),
    'Imprimir etiquetas con código',
  ),
  'contabilidad': ModuloDock(
    'Contabilidad',
    'contabilidad',
    Color(0xFFFEF3C7),
    'Ventas, ganancias y cuentas',
  ),
  'gastos': ModuloDock(
    'Gastos y nómina',
    'gastos',
    Color(0xFFE0F2FE),
    'Lo que sale de la caja',
  ),
  'nomina': ModuloDock(
    'Nómina',
    'nomina',
    Color(0xFFD1FAE5),
    'Pagos a los empleados',
  ),
  'reports': ModuloDock(
    'Reportes',
    'reportes',
    Color(0xFFFEF3C7),
    'Reportes del turno',
  ),
  'formatos': ModuloDock(
    'Formatos diarios',
    'formatos',
    Color(0xFFFEF3C7),
    'Formatos del día',
  ),
  'bonos': ModuloDock(
    'Bonos',
    'bonos',
    Color(0xFFEDE9FE),
    'Bonos de los vendedores',
  ),
  'documentos': ModuloDock(
    'Documentos',
    'documentos',
    Color(0xFFCCFBF1),
    'PDFs guardados: facturas, cierres',
  ),
  'empleados': ModuloDock(
    'Empleados',
    'empleados',
    Color(0xFFDBEAFE),
    'Usuarios, roles y tiendas',
  ),
  'empresas': ModuloDock(
    'Empresas y sucursales',
    'empresas',
    Color(0xFFFEF9C3),
    'Las tiendas de la empresa',
  ),
  'configuracion': ModuloDock(
    'Configuración',
    'configuracion',
    Color(0xFFF1F5F9),
    'Ajustes de la tienda y la app',
  ),
};

/// Orden de la barra; '|' separa grupos. Lo que el rol no puede ver se quita.
const ordenDock = <String>[
  'dashboard',
  'pos',
  'cash',
  'inventory',
  'compras',
  'clientes',
  'separados',
  'devoluciones',
  '|',
  'contabilidad',
  'reports',
  'formatos',
];

/// Grupos del panel «Más».
const gruposMas = <(String, List<String>)>[
  (
    'TRABAJO DEL DÍA',
    [
      'dashboard',
      'pos',
      'cash',
      'inventory',
      'compras',
      'clientes',
      'separados',
      'devoluciones',
      'etiquetas',
    ],
  ),
  (
    'PLATA Y REPORTES',
    [
      'contabilidad',
      'gastos',
      'nomina',
      'reports',
      'formatos',
      'bonos',
      'documentos',
    ],
  ),
  ('ADMINISTRACIÓN', ['empleados', 'empresas', 'configuracion']),
];

/// Las pantallas de la barra para este rol, con los separadores limpios.
List<String> itemsDock(Set<String> permitidas) {
  final out = <String>[];
  for (final s in ordenDock) {
    if (s == '|') {
      if (out.isNotEmpty && out.last != '|') out.add('|');
    } else if (permitidas.contains(s)) {
      out.add(s);
    }
  }
  if (out.isNotEmpty && out.last == '|') out.removeLast();
  return out;
}

/// Tamaño base de los íconos según el ancho disponible.
double baseDock(double ancho, int iconos, int separadores) {
  // Ancho = n·base + espacios + lo que crecen al pasar el mouse (≈1.22·base).
  final libre = ancho * 0.94 - (iconos - 1) * 8 - separadores * 9 - 26;
  return (libre / (iconos + 1.22)).clamp(36.0, 52.0);
}

/// Alto que hay que dejar libre abajo para que la barra no tape la pantalla.
double reservaDock(double base) => base + 44;

class BarraDock extends StatefulWidget {
  /// Claves de pantalla y '|' para separar; «Más» va siempre al final.
  final List<String> items;
  final String activo;
  final bool masAbierto;
  final bool avisoMas;
  final double base;
  final ValueChanged<String> onAbrir;
  final VoidCallback onMas;

  const BarraDock({
    super.key,
    required this.items,
    required this.activo,
    required this.masAbierto,
    required this.onAbrir,
    required this.onMas,
    this.avisoMas = false,
    this.base = 52,
  });

  @override
  State<BarraDock> createState() => _BarraDockState();
}

class _BarraDockState extends State<BarraDock> {
  int _sobre = -1;

  static const _dur = Duration(milliseconds: 140);

  double _tam(int i) {
    if (_sobre < 0) return widget.base;
    const factores = [1.5, 1.26, 1.1];
    final lejos = (i - _sobre).abs();
    return widget.base * (lejos < factores.length ? factores[lejos] : 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final enBarra = widget.items.where((s) => s != '|').toSet();
    final hijos = <Widget>[];
    var i = 0;
    for (final s in widget.items) {
      if (s == '|') {
        hijos.add(
          Container(
            width: 1,
            height: widget.base * 0.75,
            margin: EdgeInsets.only(
              left: 4,
              right: 4,
              bottom: 13 + widget.base * 0.12,
            ),
            color: AppColors.borde,
          ),
        );
        continue;
      }
      final m = modulosDock[s]!;
      final idx = i++;
      hijos.add(
        _Icono(
          key: Key('dock_$s'),
          nombre: m.nombre,
          icono: m.icono,
          fondo: m.fondo,
          base: widget.base,
          tam: _tam(idx),
          sobre: _sobre == idx,
          activo: !widget.masAbierto && widget.activo == s,
          aviso: false,
          onEntrar: () => setState(() => _sobre = idx),
          onTap: () => widget.onAbrir(s),
        ),
      );
    }
    if (hijos.isNotEmpty) {
      hijos.add(
        Container(
          width: 1,
          height: widget.base * 0.75,
          margin: EdgeInsets.only(
            left: 4,
            right: 4,
            bottom: 13 + widget.base * 0.12,
          ),
          color: AppColors.borde,
        ),
      );
    }
    final idxMas = i;
    hijos.add(
      _Icono(
        key: const Key('dock_mas'),
        nombre: 'Más',
        icono: 'mas',
        fondo: Colors.white,
        borde: true,
        base: widget.base,
        tam: _tam(idxMas),
        sobre: _sobre == idxMas,
        // Con el panel abierto, o si la pantalla de ahora solo está en «Más».
        activo: widget.masAbierto || !enBarra.contains(widget.activo),
        aviso: widget.avisoMas,
        onEntrar: () => setState(() => _sobre = idxMas),
        onTap: widget.onMas,
      ),
    );

    return MouseRegion(
      onExit: (_) => setState(() => _sobre = -1),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.borde),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A064E3B),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var k = 0; k < hijos.length; k++) ...[
              if (k > 0) const SizedBox(width: 8),
              hijos[k],
            ],
          ],
        ),
      ),
    );
  }
}

class _Icono extends StatelessWidget {
  final String nombre, icono;
  final Color fondo;
  final bool borde, sobre, activo, aviso;
  final double base, tam;
  final VoidCallback onEntrar, onTap;

  const _Icono({
    super.key,
    required this.nombre,
    required this.icono,
    required this.fondo,
    required this.base,
    required this.tam,
    required this.sobre,
    required this.activo,
    required this.aviso,
    required this.onEntrar,
    required this.onTap,
    this.borde = false,
  });

  @override
  Widget build(BuildContext context) {
    const dur = _BarraDockState._dur;
    return Semantics(
      button: true,
      selected: activo,
      label: aviso ? '$nombre, hay algo nuevo' : nombre,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => onEntrar(),
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // La barra no cambia de alto: el ícono crece hacia arriba.
              AnimatedContainer(
                duration: dur,
                curve: Curves.easeOut,
                width: tam,
                height: base,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: AnimatedContainer(
                        duration: dur,
                        curve: Curves.easeOut,
                        width: tam,
                        height: tam,
                        decoration: BoxDecoration(
                          color: fondo,
                          borderRadius: BorderRadius.circular(tam * 0.27),
                          border: borde
                              ? Border.all(color: AppColors.borde, width: 1.5)
                              : activo
                              ? Border.all(
                                  color: AppColors.mentaMedia,
                                  width: 2,
                                )
                              : null,
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x1F064E3B),
                              blurRadius: 8,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: SvgPicture.asset(
                          'assets/iconos/$icono.svg',
                          width: tam * 0.72,
                          height: tam * 0.72,
                        ),
                      ),
                    ),
                    if (aviso)
                      Positioned(
                        right: -3,
                        bottom: tam - 11,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: AppColors.aviso,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                    if (sobre)
                      Positioned(
                        left: -80,
                        right: -80,
                        bottom: tam + 10,
                        child: IgnorePointer(
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.verdeOscuro,
                                borderRadius: BorderRadius.circular(9),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x2E000000),
                                    blurRadius: 16,
                                    offset: Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Text(
                                nombre,
                                key: const Key('dock_nombre'),
                                maxLines: 1,
                                style: GoogleFonts.inter(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: activo ? AppColors.verdeMedio : Colors.transparent,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Panel «Más»: todos los módulos del rol, agrupados y con buscador.
class PanelMas extends StatefulWidget {
  final Set<String> permitidas;
  final String activo;
  final ValueChanged<String> onAbrir;
  final VoidCallback onCerrar;
  final double reservaAbajo;

  const PanelMas({
    super.key,
    required this.permitidas,
    required this.activo,
    required this.onAbrir,
    required this.onCerrar,
    this.reservaAbajo = 100,
  });

  @override
  State<PanelMas> createState() => _PanelMasState();
}

class _PanelMasState extends State<PanelMas> {
  String _q = '';

  static String _plano(String s) => s
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');

  bool _coincide(ModuloDock m) {
    if (_q.trim().isEmpty) return true;
    final q = _plano(_q.trim());
    return _plano(m.nombre).contains(q) || _plano(m.desc).contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final grupos = <(String, List<String>)>[
      for (final (titulo, pantallas) in gruposMas)
        (
          titulo,
          pantallas
              .where(
                (s) =>
                    widget.permitidas.contains(s) && _coincide(modulosDock[s]!),
              )
              .toList(),
        ),
    ].where((g) => g.$2.isNotEmpty).toList();

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onCerrar,
      },
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: GestureDetector(
            // Tocar el fondo (fuera de los módulos) cierra el panel.
            onTap: widget.onCerrar,
            behavior: HitTestBehavior.opaque,
            child: Container(
              key: const Key('panel_mas'),
              color: AppColors.menta.withValues(alpha: 0.95),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  40,
                  30,
                  40,
                  widget.reservaAbajo + 16,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1240),
                    child: Column(
                      children: [
                        _buscador(),
                        const SizedBox(height: 22),
                        if (grupos.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 30),
                            child: Text(
                              'No hay módulos con «${_q.trim()}».',
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                color: AppColors.tintaSuave,
                              ),
                            ),
                          ),
                        for (final (titulo, pantallas) in grupos) ...[
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              titulo,
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: AppColors.tintaTenue,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          LayoutBuilder(
                            builder: (context, c) {
                              final columnas = (c.maxWidth / 150).floor().clamp(
                                3,
                                8,
                              );
                              final ancho =
                                  (c.maxWidth - (columnas - 1) * 10) / columnas;
                              return SizedBox(
                                width: c.maxWidth,
                                child: Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    for (final s in pantallas)
                                      SizedBox(
                                        width: ancho,
                                        child: _Modulo(
                                          screen: s,
                                          activo: widget.activo == s,
                                          onTap: () => widget.onAbrir(s),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 22),
                        ],
                        Text(
                          'Toca «Más» otra vez, o la tecla Esc, para cerrar.',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: AppColors.tintaTenue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buscador() {
    return GestureDetector(
      onTap: () {}, // que tocar el buscador no cierre el panel
      child: Container(
        width: 420,
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.borde, width: 1.5),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.search_rounded,
              size: 20,
              color: AppColors.tintaTenue,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                key: const Key('panel_mas_buscar'),
                autofocus: true,
                onChanged: (v) => setState(() => _q = v),
                onSubmitted: (_) {
                  // Enter abre el primero que coincida.
                  for (final (_, pantallas) in gruposMas) {
                    for (final s in pantallas) {
                      if (widget.permitidas.contains(s) &&
                          _coincide(modulosDock[s]!)) {
                        widget.onAbrir(s);
                        return;
                      }
                    }
                  }
                },
                style: GoogleFonts.inter(fontSize: 15, color: AppColors.tinta),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: 'Buscar módulo… (ej: etiquetas)',
                  hintStyle: GoogleFonts.inter(
                    fontSize: 15,
                    color: AppColors.tintaTenue,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Modulo extends StatefulWidget {
  final String screen;
  final bool activo;
  final VoidCallback onTap;
  const _Modulo({
    required this.screen,
    required this.activo,
    required this.onTap,
  });

  @override
  State<_Modulo> createState() => _ModuloState();
}

class _ModuloState extends State<_Modulo> {
  bool _sobre = false;

  @override
  Widget build(BuildContext context) {
    final m = modulosDock[widget.screen]!;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _sobre = true),
      onExit: (_) => setState(() => _sobre = false),
      child: GestureDetector(
        key: Key('mas_${widget.screen}'),
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
          decoration: BoxDecoration(
            color: _sobre || widget.activo
                ? Colors.white.withValues(alpha: 0.8)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.activo ? AppColors.mentaMedia : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(
            children: [
              AnimatedScale(
                duration: const Duration(milliseconds: 140),
                scale: _sobre ? 1.08 : 1,
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: m.fondo,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1A064E3B),
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: SvgPicture.asset(
                    'assets/iconos/${m.icono}.svg',
                    width: 44,
                    height: 44,
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                m.nombre,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.tinta,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                m.desc,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  height: 1.35,
                  color: AppColors.tintaSuave,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ícono propio de un módulo sobre su fondo de color (como en la barra).
class IconoModulo extends StatelessWidget {
  final String icono;
  final Color fondo;
  final double tam;
  const IconoModulo({super.key, required this.icono, required this.fondo, this.tam = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: tam,
      height: tam,
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(tam * 0.29),
        boxShadow: const [BoxShadow(color: Color(0x1A064E3B), blurRadius: 8, offset: Offset(0, 3))],
      ),
      alignment: Alignment.center,
      child: SvgPicture.asset('assets/iconos/$icono.svg', width: tam * 0.72, height: tam * 0.72),
    );
  }
}
