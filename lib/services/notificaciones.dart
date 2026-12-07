import 'dart:async';

/// Plan Firebase: un aviso push recibido (nuevo pedido, ruta asignada o retirada).
///
/// Nunca trae montos: solo número de pedido, tienda, ruta y fecha (los arma el backend).
class AvisoRecibido {
  const AvisoRecibido({
    required this.titulo,
    required this.cuerpo,
    this.tipo,
    this.fecha,
    this.pedidoId,
  });

  /// Desde los campos de FCM: `notification.title`, `notification.body` y `data`.
  factory AvisoRecibido.desde({String? titulo, String? cuerpo, Map<String, dynamic> datos = const {}}) {
    return AvisoRecibido(
      titulo: (titulo ?? '').trim(),
      cuerpo: (cuerpo ?? '').trim(),
      tipo: datos['tipo']?.toString(),
      fecha: datos['fecha']?.toString(),
      pedidoId: int.tryParse(datos['pedido_id']?.toString() ?? ''),
    );
  }

  static const tipoPedidoDespachado = 'pedido_despachado';
  static const tipoRutaAsignada = 'ruta_asignada';
  static const tipoRutaRetirada = 'ruta_retirada';

  final String titulo;
  final String cuerpo;
  final String? tipo;
  final String? fecha;
  final int? pedidoId;

  /// Texto del SnackBar con la app abierta: "Nuevo pedido para hoy: PED-000123 · Tienda · Ruta".
  String get textoCorto {
    if (titulo.isEmpty) return cuerpo;
    if (cuerpo.isEmpty) return titulo;
    return '$titulo: $cuerpo';
  }
}

/// Acceso a las notificaciones push del teléfono. La implementación real
/// (`NotificacionesFirebase`) solo funciona en Android; en las pruebas se usa
/// una falsa y en web/Windows, [NotificacionesApagadas].
abstract class Notificaciones {
  /// Prepara el servicio. Devuelve false si en esta plataforma o compilación no hay
  /// avisos (web, Windows, o APK sin `google-services.json`): la app sigue igual.
  Future<bool> iniciar();

  /// Pide el permiso "Notificaciones" una sola vez (Android 13 o más). Si el
  /// usuario ya respondió antes, no vuelve a preguntar. Devuelve si están permitidas.
  Future<bool> pedirPermisoUnaVez();

  /// Token FCM del teléfono, o null si no se pudo obtener.
  Future<String?> obtenerToken();

  /// Tokens nuevos cuando FCM renueva el del teléfono.
  Stream<String> get tokenRenovado;

  /// Avisos que llegan con la app abierta (Android no los muestra solo).
  Stream<AvisoRecibido> get avisosConAppAbierta;

  /// Avisos que el usuario tocó con la app en segundo plano.
  Stream<AvisoRecibido> get avisosTocados;

  /// Aviso que abrió la app cuando estaba cerrada (una sola vez), o null.
  Future<AvisoRecibido?> avisoInicial();
}

/// Sin avisos (web, Windows o sin Firebase configurado).
class NotificacionesApagadas implements Notificaciones {
  const NotificacionesApagadas();

  @override
  Future<bool> iniciar() async => false;
  @override
  Future<bool> pedirPermisoUnaVez() async => false;
  @override
  Future<String?> obtenerToken() async => null;
  @override
  Stream<String> get tokenRenovado => const Stream.empty();
  @override
  Stream<AvisoRecibido> get avisosConAppAbierta => const Stream.empty();
  @override
  Stream<AvisoRecibido> get avisosTocados => const Stream.empty();
  @override
  Future<AvisoRecibido?> avisoInicial() async => null;
}
