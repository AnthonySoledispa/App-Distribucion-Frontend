import '../models/api_error.dart';
import '../models/entrega.dart';
import 'api_cliente.dart';

/// Llamadas del repartidor al backend (Módulos 5 y 6). Requieren sesión de repartidor.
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

  /// Confirma la entrega y, si hay [montoCobro], registra su cobro (RF-44).
  ///
  /// Cuerpo: `{observacion?, cobro?: {monto, metodo, comprobante?}}`. La
  /// observación y el comprobante vacíos (o solo espacios) no se envían; `cobro`
  /// solo va si hay monto. En un pedido al contado quien llama envía siempre
  /// `montoCobro = total` (el backend lo exige). El monto se redondea a centavos.
  Future<NotaEntrega> confirmar(
    int pedidoId, {
    String? observacion,
    double? montoCobro,
    String? metodo,
    String? comprobante,
  }) async {
    final obs = observacion?.trim() ?? '';
    final comp = comprobante?.trim() ?? '';
    final cuerpo = <String, dynamic>{
      if (obs.isNotEmpty) 'observacion': obs,
      if (montoCobro != null)
        'cobro': {
          'monto': (montoCobro * 100).round() / 100,
          'metodo': metodo ?? MetodoPago.efectivo,
          if (comp.isNotEmpty) 'comprobante': comp,
        },
    };
    final crudo = await _api.solicitar(
      'PATCH',
      '/repartidor/entregas/$pedidoId/confirmar',
      cuerpo: cuerpo,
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
