import 'api_cliente.dart';

/// Plan Firebase: registra o borra el token FCM de la sesión actual en el backend.
class DispositivoServicio {
  DispositivoServicio(this._api);

  final ApiCliente _api;

  /// `PUT /repartidor/dispositivo` con `{token, plataforma: 'android'}`. Lanza ApiError si falla.
  Future<void> registrar(String token) async {
    await _api.solicitar('PUT', '/repartidor/dispositivo', cuerpo: {'token': token, 'plataforma': 'android'});
  }

  /// `DELETE /repartidor/dispositivo` (antes del logout). Lanza ApiError si falla.
  Future<void> borrar() async {
    await _api.solicitar('DELETE', '/repartidor/dispositivo');
  }
}
