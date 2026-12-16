// lib/screens/pos/pos_avisos.dart
//
// «Avisos» (la campana del POS): se abre centrado en la pantalla con lo que
// necesita atención: productos que se acaban, separados vencidos y por vencer.

part of 'pos_screen.dart';

/// «maria esperanza» → «Maria Esperanza».
String nombreBonito(String s) => s
    .trim()
    .split(RegExp(r'\s+'))
    .where((p) => p.isNotEmpty)
    .map((p) => p[0].toUpperCase() + p.substring(1).toLowerCase())
    .join(' ');

/// «Maria Esperanza» → «ME».
String iniciales(String s) {
  final partes = s.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return '?';
  return partes.take(2).map((p) => p[0].toUpperCase()).join();
}

extension _Avisos on _PosScreenState {
  Widget _avisosPanel(double anchoPantalla) {
    final vencidos = _notifProv?.vencidos ?? [];
    final porVencer = _notifProv?.porVencer ?? [];
    final total = _countStockBajo + (_notifProv?.totalAlertas ?? 0);
    final hay = total > 0;

    void ir(String ruta) {
      _closeNotifMenu();
      widget.onNavigate?.call(ruta);
    }

    final cabeza = Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: _vMenta, borderRadius: BorderRadius.circular(14)),
            child: const Text('🔔', style: TextStyle(fontSize: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Avisos', style: posT(17, w: FontWeight.w800)),
                Text(hay ? 'Lo que necesita atención hoy' : 'No hay nada pendiente', style: posT(12.5, c: _vTenue)),
              ],
            ),
          ),
          if (hay)
            Container(
              key: const Key('avisos_total'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(999)),
              child: Text('$total', style: posT(12.5, w: FontWeight.w800, c: Colors.white)),
            ),
          const SizedBox(width: 8),
          PosToque(
            key: const Key('avisos_cerrar'),
            etiqueta: 'Cerrar',
            onTap: _closeNotifMenu,
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: _kSurfaceLow, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.close_rounded, size: 17, color: _vSuave),
            ),
          ),
        ],
      ),
    );

    final linea = Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 20), color: _vMentaClara);

    if (!hay) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cabeza,
          linea,
          Container(
            key: const Key('avisos_vacio'),
            margin: const EdgeInsets.all(20),
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFF0FDF8), _vMenta],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                const Text('🎉', style: TextStyle(fontSize: 40)),
                const SizedBox(height: 8),
                Text('Todo al día', style: posT(16, w: FontWeight.w800, c: _vOscuro)),
                const SizedBox(height: 4),
                Text(
                  'No hay productos por acabarse\nni separados vencidos.',
                  textAlign: TextAlign.center,
                  style: posT(13, c: _vSuave, alto: 1.5),
                ),
              ],
            ),
          ),
        ],
      );
    }

    Widget seccion(String emoji, String titulo, int n, bool rojo, List<Map<String, dynamic>> filas, bool vencido) {
      final tinta = rojo ? const Color(0xFFB91C1C) : PosC.ambarTinta;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 15)),
              const SizedBox(width: 8),
              Text(titulo, style: posT(13.5, w: FontWeight.w800, c: tinta)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                decoration: BoxDecoration(
                  color: rojo ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('$n', style: posT(11.5, w: FontWeight.w800, c: tinta)),
              ),
            ],
          ),
          for (final v in filas.take(3)) ...[const SizedBox(height: 8), _filaAviso(v, rojo: rojo, vencido: vencido, ir: ir)],
          if (filas.length > 3)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('y ${filas.length - 3} más…', style: posT(12.5, w: FontWeight.w600, c: _vTenue)),
            ),
        ],
      );
    }

    final partes = <Widget>[
      if (_countStockBajo > 0)
        PosToque(
          key: const Key('avisos_stock'),
          etiqueta: 'Se están acabando',
          onTap: () => ir('inventory'),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
                  child: const Text('📦', style: TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Se están acabando', style: posT(14.5, w: FontWeight.w800)),
                      Text(
                        _countStockBajo == 1
                            ? '1 producto necesita reposición'
                            : '$_countStockBajo productos necesitan reposición',
                        style: posT(12.5, c: PosC.ambarTinta),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: const Color(0xFFFCD34D), width: 1.5),
                  ),
                  child: Text('Ver ›', style: posT(12.5, w: FontWeight.w800, c: PosC.ambarTinta)),
                ),
              ],
            ),
          ),
        ),
      if (vencidos.isNotEmpty) seccion('⏰', 'Separados vencidos', vencidos.length, true, vencidos, true),
      if (porVencer.isNotEmpty) seccion('📅', 'Por vencer', porVencer.length, false, porVencer, false),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        cabeza,
        linea,
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < partes.length; i++) ...[if (i > 0) const SizedBox(height: 16), partes[i]],
              ],
            ),
          ),
        ),
        if (vencidos.isNotEmpty || porVencer.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
            child: PosToque(
              key: const Key('avisos_separados'),
              etiqueta: 'Ver todos los separados',
              onTap: () => ir('separados'),
              child: Container(
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _vMenta,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: _kBorder),
                ),
                child: Text('🗂️ Ver todos los separados', style: posT(13.5, w: FontWeight.w800, c: _vVerdeMedio)),
              ),
            ),
          )
        else
          const SizedBox(height: 16),
      ],
    );
  }

  Widget _filaAviso(Map<String, dynamic> v,
      {required bool rojo, required bool vencido, required void Function(String) ir}) {
    final nombre = nombreBonito(v['cliente']?.toString() ?? '—');
    final dias = ((v['dias_restantes'] as num?) ?? 0).abs().toInt();
    final saldo = double.tryParse('${v['saldo_pendiente']}') ?? 0;
    final tinta = rojo ? const Color(0xFFB91C1C) : PosC.ambarTinta;
    final detalle = vencido
        ? (dias == 0 ? 'Venció hoy' : 'Venció hace $dias ${dias == 1 ? 'día' : 'días'}')
        : (dias == 0 ? 'Vence hoy' : 'Vence en $dias ${dias == 1 ? 'día' : 'días'}');
    return PosToque(
      etiqueta: nombre,
      onTap: () => ir('separados'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: rojo ? const Color(0xFFFECACA) : const Color(0xFFFDE68A)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: rojo ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7),
              ),
              child: Text(iniciales(nombre), style: posT(14, w: FontWeight.w800, c: tinta)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: posT(14.5, w: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: rojo ? const Color(0xFFDC2626) : const Color(0xFFF59E0B),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(child: Text(detalle, style: posT(12.5, w: FontWeight.w600, c: tinta))),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('debe', style: posT(11, c: _vTenue)),
                Text(pesos(saldo), style: posT(15, w: FontWeight.w800)),
              ],
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, size: 18, color: _vTenue),
          ],
        ),
      ),
    );
  }
}
