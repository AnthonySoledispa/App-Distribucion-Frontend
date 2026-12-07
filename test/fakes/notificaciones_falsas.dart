import 'dart:async';

import 'package:distrigo_repartidor/services/notificaciones.dart';

/// Plan Firebase: notificaciones simuladas (sin Firebase). La prueba controla si hay
/// avisos en el teléfono, el permiso, el token y empuja avisos y tokens nuevos.
class NotificacionesFalsas implements Notificaciones {
  NotificacionesFalsas({
    this.disponible = true,
    this.permiso = true,
    this.token = 'fcm-token-falso:APA91b',
    this.inicial,
  });

  bool disponible;
  bool permiso;
  String? token;
  AvisoRecibido? inicial;

  int vecesPermiso = 0;
  int vecesToken = 0;

  final _renovado = StreamController<String>.broadcast();
  final _abierta = StreamController<AvisoRecibido>.broadcast();
  final _tocados = StreamController<AvisoRecibido>.broadcast();

  void renovarToken(String nuevo) => _renovado.add(nuevo);
  void llegaConAppAbierta(AvisoRecibido a) => _abierta.add(a);
  void tocarAviso(AvisoRecibido a) => _tocados.add(a);

  @override
  Future<bool> iniciar() async => disponible;

  @override
  Future<bool> pedirPermisoUnaVez() async {
    vecesPermiso++;
    return permiso;
  }

  @override
  Future<String?> obtenerToken() async {
    vecesToken++;
    return token;
  }

  @override
  Stream<String> get tokenRenovado => _renovado.stream;
  @override
  Stream<AvisoRecibido> get avisosConAppAbierta => _abierta.stream;
  @override
  Stream<AvisoRecibido> get avisosTocados => _tocados.stream;
  @override
  Future<AvisoRecibido?> avisoInicial() async => inicial;

  Future<void> cerrar() async {
    await _renovado.close();
    await _abierta.close();
    await _tocados.close();
  }
}

const avisoDespacho = AvisoRecibido(
  titulo: 'Nuevo pedido para hoy',
  cuerpo: 'PED-000123 · Tienda Don Lucho · Ruta Centro',
  tipo: AvisoRecibido.tipoPedidoDespachado,
  fecha: '2026-12-03',
  pedidoId: 123,
);
