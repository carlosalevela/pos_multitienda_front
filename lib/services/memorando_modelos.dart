// lib/services/memorando_modelos.dart
//
// Texto base de los memorandos, con el formato que usa la administración
// (el de "Llegadas tarde" es el de su propio memorando). Al elegir el
// motivo, el formulario se llena con esto; solo se escribe lo propio del
// caso (fechas, horas) y todo se puede editar antes de guardar.

/// Lo propio del caso va en el lugar de esta marca.
const marcaCaso = '{caso}';

class ModeloMemorando {
  final String asunto;
  final List<String> parrafos;
  final List<String> solicitudes;
  const ModeloMemorando(this.asunto, this.parrafos, this.solicitudes);
}

/// "Centro Comercial Unicentro" si el lugar lo menciona ("C.C. Unicentro",
/// "Centro Comercial Unicentro"…); si no, null.
String? centroComercial(String lugar) {
  final m = RegExp(r'(?:centro\s+comercial|c\.\s*c\.?)\s+([^\-–,·]+)', caseSensitive: false)
      .firstMatch(lugar);
  final nombre = m?.group(1)?.trim();
  return nombre == null || nombre.isEmpty ? null : 'Centro Comercial $nombre';
}

/// Primera parte del nombre de la empresa ("Consentida" de
/// "Consentida – Boutique y Accesorios").
String marcaEmpresa(String empresa) {
  final e = empresa.trim();
  final corte = e.split(RegExp(r'\s+[–\-]\s+')).first.trim();
  if (corte.isEmpty) return e;
  // "CONSENTIDA ACCESORIOS" → "Consentida Accesorios"
  return corte.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase()).join(' ');
}

ModeloMemorando modeloMemorando(String motivo, {String empresa = '', String lugar = ''}) {
  final cc = centroComercial(lugar);
  final marca = marcaEmpresa(empresa);
  final unicentro = lugar.toLowerCase().contains('unicentro');
  const intro = 'Por medio del presente memorando, se realiza un llamado de atención formal';
  switch (motivo) {
    case 'Llegadas tarde':
      return ModeloMemorando(
        cc != null
            ? 'Incumplimiento reiterado del horario laboral y retrasos en la apertura del establecimiento'
            : 'Incumplimiento reiterado del horario laboral',
        [
          '$intro debido a los constantes retrasos en el cumplimiento del horario laboral, situación '
              'que ya ha sido comunicada verbalmente en varias ocasiones y que, a la fecha, continúa presentándose.',
          marcaCaso,
          'Se recuerda que es responsabilidad de cada colaboradora cumplir estrictamente con los horarios '
              'establecidos en su contrato laboral y con la programación asignada por la empresa.',
          if (cc != null)
            'En su caso particular, es fundamental garantizar la llegada puntual para realizar oportunamente '
                'la apertura del establecimiento comercial${marca.isEmpty ? '' : ' de $marca'} en el $cc, '
                'teniendo en cuenta que el incumplimiento de los horarios de apertura puede generar sanciones '
                'económicas por parte de la administración del centro comercial.',
          if (unicentro)
            'De acuerdo con las condiciones contractuales establecidas con Unicentro, la apertura tardía puede '
                'generar una multa equivalente al 40% del valor del contrato, lo que representa un perjuicio '
                'económico para la empresa.',
        ],
        [
          'Cumplir estrictamente con el horario de ingreso establecido en su contrato y programación laboral.',
          if (cc != null) 'Llegar con la anticipación necesaria para garantizar la apertura oportuna del establecimiento.'
          else 'Llegar con la anticipación necesaria para iniciar su jornada a tiempo.',
          'Asumir con responsabilidad las funciones asignadas y evitar que esta situación vuelva a presentarse.',
        ],
      );
    case 'Falta sin aviso':
      return ModeloMemorando(
        'Inasistencia a la jornada laboral sin aviso ni justificación',
        [
          '$intro por la inasistencia a su jornada laboral sin aviso previo ni justificación, lo cual afecta '
              'la atención del punto de venta y la organización del equipo de trabajo.',
          marcaCaso,
          'Se recuerda que toda ausencia debe ser informada con anticipación a la administración y soportada '
              'con la justificación correspondiente (incapacidad médica, calamidad doméstica u otra causa válida).',
          if (cc != null)
            'En su caso particular, la ausencia sin aviso pone en riesgo la apertura y la atención del '
                'establecimiento en el $cc, cuyas condiciones exigen mantener el punto de venta abierto y '
                'atendido en los horarios establecidos.',
        ],
        const [
          'Asistir puntualmente a todas las jornadas programadas.',
          'Avisar con anticipación a la administración cualquier ausencia y presentar el soporte que la justifique.',
          'Presentar por escrito, dentro de los tres (3) días hábiles siguientes, la explicación de la ausencia.',
        ],
      );
    case 'Incumplimiento de funciones':
      return const ModeloMemorando(
        'Incumplimiento de las funciones asignadas',
        [
          '$intro por el incumplimiento de las funciones propias de su cargo, situación que afecta el '
              'adecuado funcionamiento del punto de venta.',
          marcaCaso,
          'Se recuerda que es responsabilidad de cada colaboradora cumplir con las funciones asignadas, los '
              'procedimientos establecidos y las instrucciones impartidas por la administración.',
        ],
        [
          'Cumplir con las funciones y procedimientos asignados a su cargo.',
          'Seguir las instrucciones impartidas por la administración.',
          'Informar oportunamente cualquier dificultad que le impida cumplir con sus tareas.',
        ],
      );
    case 'Faltante en caja':
      return const ModeloMemorando(
        'Faltante de dinero en el cierre de caja',
        [
          '$intro por el faltante de dinero presentado en el cierre de la caja a su cargo.',
          marcaCaso,
          'Se recuerda que el manejo y la custodia del dinero de la caja son responsabilidad de quien la tiene '
              'asignada, y que todo movimiento debe quedar registrado en el sistema.',
        ],
        [
          'Verificar el dinero recibido y entregado en cada venta.',
          'Registrar en el sistema todos los movimientos de la caja.',
          'Realizar el conteo y el cierre de caja con el cuidado necesario para evitar diferencias.',
        ],
      );
    case 'Trato con clientes':
      return const ModeloMemorando(
        'Inadecuada atención al cliente',
        [
          '$intro por la atención inadecuada brindada a clientes del establecimiento, lo cual afecta la '
              'imagen de la empresa y la experiencia de compra.',
          marcaCaso,
          'Se recuerda que la atención amable, respetuosa y oportuna a los clientes es una de las funciones '
              'principales de su cargo.',
        ],
        [
          'Brindar a todos los clientes una atención amable y respetuosa.',
          'Mantener una actitud de servicio durante toda la jornada.',
          'Informar a la administración cualquier situación difícil con un cliente, en lugar de resolverla '
              'de forma inadecuada.',
        ],
      );
    default:
      return const ModeloMemorando(
        'Llamado de atención',
        [
          '$intro por la situación que se describe a continuación.',
          marcaCaso,
          'Se recuerda que es responsabilidad de cada colaboradora cumplir con el reglamento interno de '
              'trabajo, su contrato laboral y las instrucciones impartidas por la empresa.',
        ],
        [
          'Corregir la situación descrita.',
          'Evitar que esta situación vuelva a presentarse.',
        ],
      );
  }
}

/// El cuerpo listo: párrafos separados por una línea en blanco, con lo
/// propio del caso en su lugar.
String cuerpoMemorando(ModeloMemorando m, String caso) => m.parrafos
    .map((p) => p == marcaCaso ? caso.trim() : p)
    .where((p) => p.isNotEmpty)
    .join('\n\n');

/// Cierre fijo (igual en todos los memorandos).
List<String> cierreMemorando(String lugar) {
  final cc = centroComercial(lugar);
  return [
    'Se deja constancia de que este memorando constituye un llamado de atención formal. En caso de '
        'persistir los incumplimientos, la empresa evaluará las medidas disciplinarias correspondientes, de '
        'conformidad con el reglamento interno de trabajo, el contrato laboral y la legislación vigente.',
    'Esperamos su compromiso, responsabilidad y disposición para corregir esta situación, garantizando el '
        'adecuado funcionamiento del punto de venta'
        '${cc == null ? '' : ' y el cumplimiento de las obligaciones adquiridas por la empresa ante el $cc'}.',
  ];
}

/// Párrafos y solicitudes de un memorando guardado. Los viejos (sin cuerpo)
/// se arman con el modelo de su motivo, para que también salgan con el
/// formato de la empresa.
({String asunto, String lugar, List<String> parrafos, List<String> solicitudes}) textoMemorando({
  required String motivo,
  required String hechos,
  required String asunto,
  required String lugar,
  required String cuerpo,
  required String solicitudes,
  String empresa = '',
  String lugarPorDefecto = '',
}) {
  final l = lugar.isNotEmpty ? lugar : lugarPorDefecto;
  final m = modeloMemorando(motivo, empresa: empresa, lugar: l);
  final c = cuerpo.trim().isNotEmpty ? cuerpo : cuerpoMemorando(m, hechos);
  return (
    asunto: asunto.isNotEmpty ? asunto : m.asunto,
    lugar: l,
    parrafos: c.split(RegExp(r'\n\s*\n')).map((p) => p.trim()).where((p) => p.isNotEmpty).toList(),
    solicitudes: (solicitudes.trim().isNotEmpty
            ? solicitudes.split('\n')
            : m.solicitudes)
        .map((x) => x.trim())
        .where((x) => x.isNotEmpty)
        .toList(),
  );
}
