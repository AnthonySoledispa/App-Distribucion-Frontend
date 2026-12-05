import 'dart:io';

/// Credenciales y URL de las pruebas contra el backend real.
///
/// Variables E2E_REPARTIDOR_CORREO, E2E_REPARTIDOR_CONTRASENA, E2E_ADMIN_CORREO,
/// E2E_ADMIN_CONTRASENA o, si faltan, TEST_* del .env del backend. Nunca se
/// imprimen.
class CredencialesPrueba {
  CredencialesPrueba._(this._env);

  factory CredencialesPrueba.cargar() => CredencialesPrueba._(_leerEnv());

  final Map<String, String> _env;

  String get base => Platform.environment['E2E_API_URL'] ?? 'http://localhost:3000/api';

  String? get repCorreo => _cred('E2E_REPARTIDOR_CORREO', 'TEST_REPARTIDOR_CORREO');
  String? get repClave => _cred('E2E_REPARTIDOR_CONTRASENA', 'TEST_REPARTIDOR_CONTRASENA');
  String? get admCorreo => _cred('E2E_ADMIN_CORREO', 'TEST_ADMIN_CORREO');
  String? get admClave => _cred('E2E_ADMIN_CONTRASENA', 'TEST_ADMIN_CONTRASENA');

  bool get hayRepartidor => repCorreo != null && repClave != null;
  bool get hayAdmin => admCorreo != null && admClave != null;

  String? _cred(String e2e, String test) {
    final v = Platform.environment[e2e] ?? _env[test];
    return (v == null || v.isEmpty) ? null : v;
  }

  static Map<String, String> _leerEnv() {
    final mapa = <String, String>{};
    final archivo = File('../App_DistriGo_Backen/.env');
    if (!archivo.existsSync()) return mapa;
    for (final linea in archivo.readAsLinesSync()) {
      final l = linea.trim();
      if (l.isEmpty || l.startsWith('#') || !l.contains('=')) continue;
      final i = l.indexOf('=');
      var v = l.substring(i + 1).trim();
      if (v.length >= 2 &&
          ((v.startsWith('"') && v.endsWith('"')) ||
              (v.startsWith("'") && v.endsWith("'")))) {
        v = v.substring(1, v.length - 1);
      }
      mapa[l.substring(0, i).trim()] = v;
    }
    return mapa;
  }
}
