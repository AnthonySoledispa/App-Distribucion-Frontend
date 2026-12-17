import '../models/api_error.dart';
import '../models/repartidor.dart';
import 'api_cliente.dart';

/// Modulo 8: historial de entregas y sueldo del repartidor. Solo lo suyo (el backend usa el token).
class RepartidorServicio {
  RepartidorServicio(this._api);

  final ApiCliente _api;

  /// Entregas que confirmó entre [desde] y [hasta] ('YYYY-MM-DD'); sin fechas, los últimos 7 días.
  Future<HistorialEntregas> historial({String? desde, String? hasta}) async {
    final q = [if (desde != null) 'desde=$desde', if (hasta != null) 'hasta=$hasta'].join('&');
    final crudo = await _api.solicitar('GET', '/repartidor/historial${q.isEmpty ? '' : '?$q'}');
    return _leer(() => HistorialEntregas.fromJson(crudo as Map<String, dynamic>));
  }

  /// Su sueldo, lo pendiente, lo del mes y sus últimos pagos recibidos.
  Future<MiSueldo> sueldo() async {
    final crudo = await _api.solicitar('GET', '/repartidor/sueldo');
    return _leer(() => MiSueldo.fromJson(crudo as Map<String, dynamic>));
  }

  T _leer<T>(T Function() convertir) {
    try {
      return convertir();
    } catch (_) {
      throw const ApiError(estado: 200, codigo: 'RESPUESTA_INVALIDA');
    }
  }
}
