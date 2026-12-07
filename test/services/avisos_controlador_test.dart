import 'dart:async';
import 'dart:convert';

import 'package:distrigo_repartidor/services/avisos_controlador.dart';
import 'package:distrigo_repartidor/services/dispositivo_servicio.dart';
import 'package:distrigo_repartidor/services/notificaciones.dart';
import 'package:distrigo_repartidor/services/sesion_controlador.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../fakes/almacen_memoria.dart';
import '../fakes/entorno.dart';
import '../fakes/notificaciones_falsas.dart';
import '../fakes/respuestas.dart';

Future<void> vaciar() => pumpEventQueue();

/// Servidor por defecto: login, perfil y logout responden bien; /repartidor/dispositivo 200.
Future<http.Response> backend(http.Request p) async {
  final ruta = p.url.path;
  if (ruta.endsWith('login')) return loginOk();
  if (ruta.endsWith('dispositivo')) {
    return okResp(p.method == 'PUT' ? {'registrado': true, 'plataforma': 'android'} : {'borrado': true});
  }
  if (ruta.endsWith('perfil')) return okResp(usuarioJson());
  return okResp({'mensaje': 'ok'});
}

/// Entorno + controlador de avisos conectado como en main.dart.
class Montaje {
  Montaje({NotificacionesFalsas? notificaciones, Future<http.Response> Function(http.Request)? responder, AlmacenMemoria? almacen})
    : notif = notificaciones ?? NotificacionesFalsas(),
      e = Entorno(responder: responder ?? backend, almacen: almacen) {
    avisos = AvisosControlador(
      sesion: e.controlador,
      notificaciones: notif,
      dispositivo: DispositivoServicio(e.api),
      tiempoMaximoBorrado: const Duration(milliseconds: 200),
    );
    e.controlador.antesDeCerrarSesion = avisos.antesDeCerrarSesion;
  }

  final NotificacionesFalsas notif;
  final Entorno e;
  late final AvisosControlador avisos;

  Iterable<http.Request> get dispositivo => e.servidor.a('/repartidor/dispositivo');
  List<String> get metodosDispositivo => dispositivo.map((p) => p.method).toList();

  Future<void> liberar() async {
    avisos.dispose();
    e.controlador.dispose();
    await notif.cerrar();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('registro del token', () {
    test('U33: tras el login pide el permiso, obtiene el token y lo registra con PUT y el JWT', () async {
      final m = Montaje();
      await m.avisos.iniciar();
      expect(m.dispositivo, isEmpty, reason: 'sin sesión no registra nada');
      await m.e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
      await m.avisos.registroEnCurso;
      final put = m.dispositivo.single;
      expect(put.method, 'PUT');
      expect(put.headers['Authorization'], 'Bearer jwt-falso');
      expect(jsonDecode(put.body), {'token': 'fcm-token-falso:APA91b', 'plataforma': 'android'});
      expect(m.notif.vecesPermiso, 1);
      await m.liberar();
    });

    test('U34: con sesión guardada también registra, y solo una vez por sesión', () async {
      final m = Montaje(almacen: AlmacenMemoria(sesionGuardada(ultimaActividad: DateTime.utc(2026, 11, 25, 11, 59))));
      await m.avisos.iniciar();
      await m.e.controlador.iniciar();
      await m.avisos.registroEnCurso;
      await vaciar();
      expect(m.e.controlador.estado, EstadoSesion.autenticado);
      expect(m.metodosDispositivo, ['PUT']);
      expect(m.dispositivo.single.headers['Authorization'], 'Bearer jwt-guardado');
      // Otros cambios de la sesión (actividad, aviso de inactividad) no lo repiten.
      m.e.controlador.limpiarFlash();
      m.e.controlador.evaluarInactividad();
      await m.avisos.registroEnCurso;
      expect(m.metodosDispositivo, ['PUT']);
      await m.liberar();
    });

    test('U35: si FCM renueva el token, se registra el nuevo; sin sesión no se envía', () async {
      final m = Montaje();
      await m.avisos.iniciar();
      m.notif.renovarToken('antes-de-login');
      await vaciar();
      expect(m.dispositivo, isEmpty);
      await m.e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
      await m.avisos.registroEnCurso;
      m.notif.renovarToken('fcm-renovado_2:APA91b');
      await vaciar();
      await m.avisos.registroEnCurso;
      expect(m.dispositivo.map((p) => jsonDecode(p.body)['token']).toList(), ['fcm-token-falso:APA91b', 'fcm-renovado_2:APA91b']);
      await m.liberar();
    });

    test('U36: permiso negado o sin token: no rompe nada (sin token no hay PUT)', () async {
      final negado = Montaje(notificaciones: NotificacionesFalsas(permiso: false));
      await negado.avisos.iniciar();
      await negado.e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
      await negado.avisos.registroEnCurso;
      expect(negado.e.controlador.estado, EstadoSesion.autenticado);
      // El token se registra igual: si luego activa las notificaciones en Ajustes, empiezan a llegar.
      expect(negado.metodosDispositivo, ['PUT']);
      await negado.liberar();

      final sinToken = Montaje(notificaciones: NotificacionesFalsas(token: null));
      await sinToken.avisos.iniciar();
      await sinToken.e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
      await sinToken.avisos.registroEnCurso;
      expect(sinToken.dispositivo, isEmpty);
      expect(sinToken.e.controlador.estado, EstadoSesion.autenticado);
      await sinToken.liberar();
    });

    test('U37: si el PUT falla (500 o sin red), la sesión sigue normal', () async {
      for (final falla in <Future<http.Response> Function()>[
        () async => errResp(500, 'ERROR_INTERNO'),
        () async => throw http.ClientException('sin red'),
      ]) {
        final m = Montaje(responder: (p) => p.url.path.endsWith('dispositivo') ? falla() : backend(p));
        await m.avisos.iniciar();
        await m.e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
        await m.avisos.registroEnCurso;
        expect(m.e.controlador.estado, EstadoSesion.autenticado);
        expect(m.e.controlador.flash, isNull);
        await m.liberar();
      }
    });

    test('U38: sin avisos en esta plataforma (web, Windows, sin google-services.json): ni PUT ni DELETE', () async {
      final m = Montaje(notificaciones: NotificacionesFalsas(disponible: false));
      await m.avisos.iniciar();
      expect(m.avisos.disponible, isFalse);
      await m.e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
      await vaciar();
      await m.e.controlador.cerrarSesion();
      expect(m.dispositivo, isEmpty);
      expect(m.notif.vecesPermiso, 0);
      expect(m.e.servidor.a('/auth/logout'), hasLength(1));
      await m.liberar();
    });

    test('NotificacionesApagadas no hace nada', () async {
      const n = NotificacionesApagadas();
      expect(await n.iniciar(), isFalse);
      expect(await n.obtenerToken(), isNull);
      expect(await n.avisoInicial(), isNull);
    });
  });

  group('cierre de sesión', () {
    test('U39: el DELETE va antes del logout, con el JWT de la sesión que se cierra', () async {
      final m = Montaje();
      await m.avisos.iniciar();
      await m.e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
      await m.avisos.registroEnCurso;
      await m.e.controlador.cerrarSesion();
      final orden = m.e.servidor.peticiones.map((p) => '${p.method} ${p.url.path}').toList();
      final iDelete = orden.indexOf('DELETE /api/repartidor/dispositivo');
      final iLogout = orden.indexOf('POST /api/auth/logout');
      expect(iDelete, greaterThanOrEqualTo(0));
      expect(iDelete, lessThan(iLogout));
      expect(m.dispositivo.last.headers['Authorization'], 'Bearer jwt-falso');
      expect(m.e.controlador.estado, EstadoSesion.anonimo);
      await m.liberar();
    });

    test('U40: si el DELETE falla o tarda, el logout sigue y la sesión local se cierra', () async {
      final casos = <Future<http.Response> Function()>[
        () async => throw http.ClientException('sin red'),
        () async => errResp(500, 'ERROR_INTERNO'),
        () => Completer<http.Response>().future, // nunca responde: corta el tiempo máximo (200 ms)
      ];
      for (final falla in casos) {
        final m = Montaje(responder: (p) => p.method == 'DELETE' ? falla() : backend(p));
        await m.avisos.iniciar();
        await m.e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
        await m.avisos.registroEnCurso;
        await m.e.controlador.cerrarSesion();
        expect(m.e.servidor.a('/auth/logout'), hasLength(1));
        expect(m.e.controlador.estado, EstadoSesion.anonimo);
        expect(m.e.almacen.sesion, isNull);
        await m.liberar();
      }
    });
  });

  group('avisos recibidos', () {
    test('U41: con la app abierta y sesión: guarda el aviso y sube versionAviso; sin sesión se ignora', () async {
      final m = Montaje();
      await m.avisos.iniciar();
      var cambios = 0;
      m.avisos.addListener(() => cambios++);
      m.notif.llegaConAppAbierta(avisoDespacho);
      await vaciar();
      expect(m.avisos.versionAviso, 0, reason: 'sin sesión');
      await m.e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
      m.notif.llegaConAppAbierta(avisoDespacho);
      await vaciar();
      expect(m.avisos.versionAviso, 1);
      expect(m.avisos.ultimoAviso!.textoCorto, 'Nuevo pedido para hoy: PED-000123 · Tienda Don Lucho · Ruta Centro');
      expect(cambios, greaterThanOrEqualTo(1));
      await m.liberar();
    });

    test('U42: aviso tocado o que abrió la app: sube versionAbrirRuta', () async {
      final m = Montaje(notificaciones: NotificacionesFalsas(inicial: avisoDespacho));
      await m.avisos.iniciar();
      expect(m.avisos.versionAbrirRuta, 1, reason: 'aviso inicial');
      m.notif.tocarAviso(avisoDespacho);
      await vaciar();
      expect(m.avisos.versionAbrirRuta, 2);
      await m.liberar();
    });

    test('U43: AvisoRecibido lee los campos de FCM y arma el texto corto', () {
      final a = AvisoRecibido.desde(
        titulo: ' Ruta asignada ',
        cuerpo: 'Ruta Centro para el 08/12',
        datos: {'tipo': 'ruta_asignada', 'fecha': '2026-12-08'},
      );
      expect([a.titulo, a.tipo, a.fecha, a.pedidoId], ['Ruta asignada', 'ruta_asignada', '2026-12-08', null]);
      expect(a.textoCorto, 'Ruta asignada: Ruta Centro para el 08/12');
      expect(AvisoRecibido.desde(titulo: 'x', datos: {'pedido_id': '45'}).pedidoId, 45);
      expect(AvisoRecibido.desde(cuerpo: 'solo cuerpo').textoCorto, 'solo cuerpo');
      expect(AvisoRecibido.desde(titulo: 'Solo título').textoCorto, 'Solo título');
    });
  });
}
