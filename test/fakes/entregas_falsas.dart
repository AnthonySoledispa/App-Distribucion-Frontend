import 'dart:async';

import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';

/// Servicio simulado: cada llamada queda pendiente hasta que la prueba la
/// resuelva (o se responde al instante con [respuestaRuta] / [respuestaConfirmar]).
class EntregasFalsas implements EntregasServicio {
  final List<Completer<RutaDeHoy>> rutas = [];
  final List<(int, String?, Completer<NotaEntrega>)> confirmaciones = [];

  /// Cobro de cada llamada a confirmar, en orden (M6): {montoCobro, metodo, comprobante}.
  final List<Map<String, Object?>> cobros = [];

  /// Si no es null, rutaDeHoy responde al instante con esto (o lanza si es un error).
  FutureOr<RutaDeHoy> Function()? respuestaRuta;
  FutureOr<NotaEntrega> Function(int id)? respuestaConfirmar;

  int get llamadasRuta => _llamadasRuta;
  int _llamadasRuta = 0;
  int get llamadasConfirmar => _llamadasConfirmar;
  int _llamadasConfirmar = 0;

  @override
  Future<RutaDeHoy> rutaDeHoy() {
    _llamadasRuta++;
    final r = respuestaRuta;
    if (r != null) return Future.sync(r);
    final c = Completer<RutaDeHoy>();
    rutas.add(c);
    return c.future;
  }

  @override
  Future<NotaEntrega> detalle(int pedidoId) => throw UnimplementedError();

  @override
  Future<NotaEntrega> confirmar(
    int pedidoId, {
    String? observacion,
    double? montoCobro,
    String? metodo,
    String? comprobante,
  }) {
    _llamadasConfirmar++;
    cobros.add({'montoCobro': montoCobro, 'metodo': metodo, 'comprobante': comprobante});
    final r = respuestaConfirmar;
    if (r != null) return Future.sync(() => r(pedidoId));
    final c = Completer<NotaEntrega>();
    confirmaciones.add((pedidoId, observacion, c));
    return c.future;
  }
}
