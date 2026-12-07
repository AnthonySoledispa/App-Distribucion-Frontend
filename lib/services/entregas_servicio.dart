import '../models/api_error.dart';
import '../models/entrega.dart';
import '../models/foto_comprobante.dart';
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

  /// Plan R2: sube la foto del comprobante de la entrega [pedidoId] y devuelve
  /// su llave, que luego va en `cobro.archivo` al confirmar.
  ///
  /// 1. `POST /repartidor/entregas/:id/comprobante` con `{tipo_mime, tamano_bytes}`
  ///    devuelve la URL firmada (5 minutos), el método y las cabeceras.
  /// 2. `PUT` de los bytes a esa URL, sin token ([ApiCliente.subir]).
  Future<String> subirComprobante(int pedidoId, FotoComprobante foto) async {
    final crudo = await _api.solicitar(
      'POST',
      '/repartidor/entregas/$pedidoId/comprobante',
      cuerpo: {'tipo_mime': foto.tipoMime, 'tamano_bytes': foto.tamano},
    );
    final (llave, url, cabeceras) = _leer(() {
      final d = crudo as Map<String, dynamic>;
      final c = (d['cabeceras'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, v.toString()));
      return (d['llave'] as String, d['url_subida'] as String, c);
    });
    await _api.subir(url, foto.bytes, cabeceras);
    return llave;
  }

  /// Confirma la entrega y, si hay [montoCobro], registra su cobro (RF-44).
  ///
  /// Cuerpo: `{observacion?, cobro?: {monto, metodo, comprobante?, archivo?}}`.
  /// `archivo` es la llave de la foto ya subida (plan R2, solo con transferencia). La
  /// observación y el comprobante vacíos (o solo espacios) no se envían; `cobro`
  /// solo va si hay monto. En un pedido al contado quien llama envía siempre
  /// `montoCobro = total` (el backend lo exige). El monto se redondea a centavos.
  Future<NotaEntrega> confirmar(
    int pedidoId, {
    String? observacion,
    double? montoCobro,
    String? metodo,
    String? comprobante,
    String? archivo,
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
          if (archivo != null && archivo.isNotEmpty) 'archivo': archivo,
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
