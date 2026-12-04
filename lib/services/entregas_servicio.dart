import '../models/api_error.dart';
import '../models/entrega.dart';
import 'api_cliente.dart';

/// Llamadas del repartidor al backend (Módulo 5). Requieren sesión de repartidor.
class EntregasServicio {
  EntregasServicio(this._api);

  final ApiCliente _api;

  /// Máximo de caracteres de la observación al confirmar (igual que el backend).
  static const maxObservacion = 255;

  /// Entregas de hoy y atrasadas del repartidor.
  Future<RutaDeHoy> rutaDeHoy() async {
    final crudo = await _api.solicitar('GET', '/repartidor/ruta-hoy');
    return _leer(() => RutaDeHoy.fromJson(crudo as Map<String, dynamic>));
  }

  /// Nota de entrega completa de un pedido asignado al repartidor.
  Future<NotaEntrega> detalle(int pedidoId) async {
    final crudo = await _api.solicitar('GET', '/repartidor/entregas/$pedidoId');
    return _leer(() => NotaEntrega.fromJson(crudo as Map<String, dynamic>));
  }

  /// Confirma la entrega. La observación vacía o solo con espacios no se envía.
  Future<NotaEntrega> confirmar(int pedidoId, {String? observacion}) async {
    final obs = observacion?.trim() ?? '';
    final crudo = await _api.solicitar(
      'PATCH',
      '/repartidor/entregas/$pedidoId/confirmar',
      cuerpo: obs.isEmpty ? <String, dynamic>{} : {'observacion': obs},
    );
    return _leer(() => NotaEntrega.fromJson(crudo as Map<String, dynamic>));
  }

  /// Convierte datos mal formados en un ApiError controlado.
  T _leer<T>(T Function() convertir) {
    try {
      return convertir();
    } catch (_) {
      throw const ApiError(estado: 200, codigo: 'RESPUESTA_INVALIDA');
    }
  }
}
