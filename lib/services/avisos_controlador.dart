// Los parámetros con nombre no pueden ser privados: se asignan en la lista de inicialización.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'dispositivo_servicio.dart';
import 'notificaciones.dart';
import 'sesion_controlador.dart';

/// Plan Firebase (F-4): une las notificaciones del teléfono con la sesión.
///
/// - Al quedar autenticado (login o sesión guardada): pide el permiso una vez,
///   obtiene el token y lo registra con `PUT /repartidor/dispositivo`. Si FCM lo
///   renueva, lo vuelve a registrar.
/// - Al cerrar sesión, [antesDeCerrarSesion] lo borra (`DELETE`) sin bloquear la salida.
/// - Aviso con la app abierta: [ultimoAviso] y [versionAviso] (Mi ruta muestra un
///   SnackBar y recarga). Aviso tocado: [versionAbrirRuta] (Mi ruta se muestra y recarga).
/// Nada de esto lanza: si algo falla, la app sigue igual, sin avisos.
class AvisosControlador extends ChangeNotifier {
  AvisosControlador({
    required SesionControlador sesion,
    required Notificaciones notificaciones,
    required DispositivoServicio dispositivo,
    Duration tiempoMaximoBorrado = const Duration(seconds: 3),
  }) : _sesion = sesion,
       _notificaciones = notificaciones,
       _dispositivo = dispositivo,
       _tiempoMaximoBorrado = tiempoMaximoBorrado;

  final SesionControlador _sesion;
  final Notificaciones _notificaciones;
  final DispositivoServicio _dispositivo;
  final Duration _tiempoMaximoBorrado;
  final List<StreamSubscription<Object>> _suscripciones = [];

  bool _disponible = false;
  bool _iniciado = false;
  bool _liberado = false;
  String? _registradoPara; // JWT de la sesión para la que ya se registró el token
  Future<void> _registro = Future.value();

  AvisoRecibido? _ultimoAviso;
  int _versionAviso = 0;
  int _versionAbrirRuta = 0;

  /// Hay avisos en este teléfono (Android con Firebase configurado).
  bool get disponible => _disponible;
  AvisoRecibido? get ultimoAviso => _ultimoAviso;
  int get versionAviso => _versionAviso;
  int get versionAbrirRuta => _versionAbrirRuta;

  /// Termina cuando el registro del token en curso (si hay) acaba. Para las pruebas.
  Future<void> get registroEnCurso => _registro;

  /// Se llama una vez al arrancar la app.
  Future<void> iniciar() async {
    if (_iniciado) return;
    _iniciado = true;
    try {
      _disponible = await _notificaciones.iniciar();
    } catch (_) {
      _disponible = false;
    }
    if (_liberado || !_disponible) return;
    _suscripciones
      ..add(_notificaciones.tokenRenovado.listen(_alRenovarToken, onError: (_) {}))
      ..add(_notificaciones.avisosConAppAbierta.listen(_alRecibirConAppAbierta, onError: (_) {}))
      ..add(_notificaciones.avisosTocados.listen((_) => _abrirRuta(), onError: (_) {}));
    _sesion.addListener(_alCambiarSesion);
    _alCambiarSesion();
    try {
      if (await _notificaciones.avisoInicial() != null) _abrirRuta();
    } catch (_) {
      // Sin aviso inicial.
    }
  }

  /// Para SesionControlador: borra el token de esta sesión antes del logout.
  /// Si no hay red o el servidor tarda, sigue igual (la sesión cerrada ya corta los avisos).
  Future<void> antesDeCerrarSesion() async {
    if (!_disponible) return;
    _registradoPara = null;
    try {
      await _dispositivo.borrar().timeout(_tiempoMaximoBorrado);
    } catch (_) {
      // Sin red, 401 o tiempo agotado: no bloquea la salida.
    }
  }

  // ---- Internos ----

  bool get _autenticado => _sesion.estado == EstadoSesion.autenticado && _sesion.token != null;

  void _alCambiarSesion() {
    if (!_autenticado) {
      _registradoPara = null;
      return;
    }
    final jwt = _sesion.token;
    if (jwt == _registradoPara) return;
    _registradoPara = jwt;
    _registro = _registro.then((_) => _registrarToken(jwt));
  }

  Future<void> _registrarToken(String? jwt) async {
    try {
      await _notificaciones.pedirPermisoUnaVez();
      final token = await _notificaciones.obtenerToken();
      // La sesión pudo cerrarse o cambiar mientras tanto.
      if (token == null || _liberado || !_autenticado || _sesion.token != jwt) return;
      await _dispositivo.registrar(token);
    } catch (_) {
      // Permiso negado, sin token o sin red: la app sigue sin avisos.
    }
  }

  void _alRenovarToken(String token) {
    if (!_autenticado) return;
    _registro = _registro.then((_) async {
      try {
        if (_autenticado) await _dispositivo.registrar(token);
      } catch (_) {
        // Se reintenta en el próximo inicio de sesión.
      }
    });
  }

  void _alRecibirConAppAbierta(AvisoRecibido aviso) {
    if (!_autenticado) return;
    _ultimoAviso = aviso;
    _versionAviso++;
    _avisar();
  }

  void _abrirRuta() {
    _versionAbrirRuta++;
    _avisar();
  }

  void _avisar() {
    if (!_liberado) notifyListeners();
  }

  @override
  void dispose() {
    _liberado = true;
    _sesion.removeListener(_alCambiarSesion);
    for (final s in _suscripciones) {
      s.cancel();
    }
    super.dispose();
  }
}
