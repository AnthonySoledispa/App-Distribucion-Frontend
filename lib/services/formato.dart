/// Formatos para mostrar fechas, dinero y cantidades (es-EC).
///
/// Los instantes del backend llegan en UTC; se muestran en la hora del negocio
/// (Ecuador continental, UTC-5 todo el año, sin horario de verano), no en la
/// zona del teléfono.
abstract final class Formato {
  static const _desfaseNegocio = Duration(hours: -5);

  static String _dos(int n) => n.toString().padLeft(2, '0');

  /// 'YYYY-MM-DD' -> 'dd/mm/aaaa'. Si el texto no es una fecha, lo devuelve igual.
  static String fechaCorta(String iso) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
    if (m == null) return iso;
    return '${m[3]}/${m[2]}/${m[1]}';
  }

  /// Instante -> 'dd/mm/aaaa hh:mm' en la hora del negocio.
  static String fechaHora(DateTime instante) {
    final d = instante.toUtc().add(_desfaseNegocio);
    return '${_dos(d.day)}/${_dos(d.month)}/${d.year} ${_dos(d.hour)}:${_dos(d.minute)}';
  }

  static const _meses = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
    'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];

  /// Instante -> 'hh:mm' en la hora del negocio.
  static String hora(DateTime instante) {
    final d = instante.toUtc().add(_desfaseNegocio);
    return '${_dos(d.hour)}:${_dos(d.minute)}';
  }

  /// Instante -> '21 de diciembre de 2026 a las 19:24' en la hora del negocio.
  static String fechaHoraLarga(DateTime instante) {
    final d = instante.toUtc().add(_desfaseNegocio);
    return '${d.day} de ${_meses[d.month - 1]} de ${d.year} a las ${_dos(d.hour)}:${_dos(d.minute)}';
  }

  /// 'YYYY-MM-DD' -> '21 de diciembre de 2026'. Si no es una fecha, la devuelve igual.
  static String fechaLarga(String iso) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
    if (m == null) return iso;
    return '${int.parse(m[3]!)} de ${_meses[int.parse(m[2]!) - 1]} de ${m[1]}';
  }

  /// 'YYYY-MM-DD' -> 'dd/mm'. Si no es una fecha, la devuelve igual.
  static String diaMes(String iso) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
    if (m == null) return iso;
    return '${m[3]}/${m[2]}';
  }

  /// 12.5 -> '$12,50'; 1234.5 -> '$1.234,50'; -3 -> '-$3,00'.
  static String dinero(double valor) {
    final centavos = (valor.abs() * 100).round();
    final enteros = centavos ~/ 100;
    final dec = _dos(centavos % 100);
    final signo = valor < 0 && centavos != 0 ? '-' : '';
    return '$signo\$${_miles(enteros)},$dec';
  }

  /// Monto escrito por el usuario a número: acepta coma o punto decimal
  /// ('12,50', '12.5', ' 7 '). Sin signo, sin miles y sin letras; si no, null.
  /// No limita los decimales: eso lo avisa `validarMonto`.
  static double? parsearMonto(String texto) {
    final t = texto.trim();
    if (!RegExp(r'^\d+([.,]\d+)?$').hasMatch(t)) return null;
    return double.tryParse(t.replaceFirst(',', '.'));
  }

  /// Dinero a centavos enteros: las comparaciones nunca se hacen con decimales
  /// (0,1 + 0,2 = 0,30 exacto).
  static int centavos(double valor) => (valor * 100).round();

  /// Cantidad con hasta 3 decimales, sin ceros sobrantes: 2 -> '2', 2.5 -> '2,5'.
  static String cantidad(double valor) {
    var t = valor.toStringAsFixed(3);
    if (t.contains('.')) {
      t = t.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    if (t == '-0') t = '0';
    final partes = t.split('.');
    final negativo = partes[0].startsWith('-');
    final entero = int.parse(partes[0].replaceFirst('-', ''));
    final base = '${negativo ? '-' : ''}${_miles(entero)}';
    return partes.length > 1 ? '$base,${partes[1]}' : base;
  }

  static String _miles(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return b.toString();
  }
}
