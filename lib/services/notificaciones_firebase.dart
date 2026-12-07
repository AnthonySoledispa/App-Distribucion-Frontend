import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'notificaciones.dart';

/// Plan Firebase: avisos push con Firebase Cloud Messaging. Solo Android (D-F5).
///
/// Usa el token de registro de FCM (`getToken` / `onTokenRefresh`), que el backend envía con
/// `sendEachForMulticast({tokens})`. firebase_messaging 17 y firebase-admin 14.5 los marcan como
/// obsoletos en favor del Firebase Installation ID (`register()` / `onRegistered` y `fids`), pero
/// siguen funcionando; migrar exige cambiar app y backend a la vez (ver Planes/firebase-notificaciones.md).
///
/// Sin `android/app/google-services.json` el plugin de Gradle no se aplica y
/// `Firebase.initializeApp()` falla: [iniciar] devuelve false y la app sigue sin avisos.
/// Con la app cerrada o en segundo plano, Android muestra el aviso solo (lo trae
/// `notification`); con la app abierta llega por [avisosConAppAbierta] (D-F4: SnackBar).
class NotificacionesFirebase implements Notificaciones {
  NotificacionesFirebase({FlutterSecureStorage? almacen})
    : _almacen = almacen ?? const FlutterSecureStorage();

  /// Marca que el permiso ya se pidió una vez (no guarda nada del usuario).
  static const _clavePermiso = 'distrigo_permiso_notificaciones_pedido';

  final FlutterSecureStorage _almacen;
  bool _listo = false;

  static bool get _esAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  FirebaseMessaging get _fcm => FirebaseMessaging.instance;

  static AvisoRecibido _aviso(RemoteMessage m) => AvisoRecibido.desde(
    titulo: m.notification?.title,
    cuerpo: m.notification?.body,
    datos: m.data,
  );

  @override
  Future<bool> iniciar() async {
    if (_listo) return true;
    if (!_esAndroid) return false;
    try {
      await Firebase.initializeApp();
      _listo = true;
    } catch (_) {
      // APK sin google-services.json (o Firebase no disponible): sin avisos.
      _listo = false;
    }
    return _listo;
  }

  @override
  Future<bool> pedirPermisoUnaVez() async {
    if (!_listo) return false;
    try {
      final yaPedido = await _almacen.read(key: _clavePermiso) == 'si';
      if (!yaPedido) {
        await _almacen.write(key: _clavePermiso, value: 'si');
        final r = await _fcm.requestPermission();
        return r.authorizationStatus == AuthorizationStatus.authorized;
      }
      final s = await _fcm.getNotificationSettings();
      return s.authorizationStatus == AuthorizationStatus.authorized;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> obtenerToken() async {
    if (!_listo) return null;
    try {
      // ignore: deprecated_member_use
      return await _fcm.getToken();
    } catch (_) {
      // Sin Google Play Services o sin red: se reintenta en el próximo inicio de sesión.
      return null;
    }
  }

  @override
  // ignore: deprecated_member_use
  Stream<String> get tokenRenovado => _listo ? _fcm.onTokenRefresh : const Stream.empty();

  @override
  Stream<AvisoRecibido> get avisosConAppAbierta =>
      _listo ? FirebaseMessaging.onMessage.map(_aviso) : const Stream.empty();

  @override
  Stream<AvisoRecibido> get avisosTocados =>
      _listo ? FirebaseMessaging.onMessageOpenedApp.map(_aviso) : const Stream.empty();

  @override
  Future<AvisoRecibido?> avisoInicial() async {
    if (!_listo) return null;
    try {
      final m = await _fcm.getInitialMessage();
      return m == null ? null : _aviso(m);
    } catch (_) {
      return null;
    }
  }
}
