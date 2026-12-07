import 'package:distrigo_repartidor/models/api_error.dart';
import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/services/api_cliente.dart';
import 'package:distrigo_repartidor/services/auth_servicio.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/ruta_controlador.dart';
import 'package:distrigo_repartidor/services/sesion_controlador.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/almacen_memoria.dart';
import '../fakes/entregas_falsas.dart';
import '../fakes/entregas_json.dart';
import '../fakes/respuestas.dart';

RutaDeHoy ruta([List<Map<String, dynamic>>? entregas]) =>
    RutaDeHoy.fromJson(rutaHoyJson(entregas: entregas));

NotaEntrega notaEntregada(int id) =>
    NotaEntrega.fromJson(notaJson(id: id, estado: 'entregado', confirmable: false));

const sinRed = ApiError(estado: 0, codigo: 'RED');
const sesionInvalida = ApiError(estado: 401, codigo: 'TOKEN_INVALIDO');

/// Las entregas 10 y 11 de `rutaHoyJson` son al contado por $25,50. Desde el
/// Módulo 6 (RF-44) un pedido al contado se confirma siempre con su cobro por el
/// total, como lo hará el diálogo; antes estas pruebas las confirmaban sin cobro.
const totalContado = 25.5;
Future<ResultadoConfirmacion> confirmarContado(RutaControlador c, int id, {String? observacion}) =>
    c.confirmar(id, observacion: observacion, montoCobro: totalContado, metodo: 'efectivo');

/// Deja que terminen las microtareas (then/finally) pendientes.
Future<void> vaciar() => Future<void>.delayed(Duration.zero);

void main() {
  late EntregasFalsas srv;
  late RutaControlador c;
  late List<EstadoRuta> historial;

  setUp(() {
    srv = EntregasFalsas();
    c = RutaControlador(servicio: srv, observarCicloVida: false);
    historial = [];
    c.addListener(() {
      if (historial.isEmpty || historial.last != c.estado) historial.add(c.estado);
    });
  });

  tearDown(() => c.dispose());

  group('U23: estados de RutaControlador (RF-36, RNF-07)', () {
    test('inicial -> cargando -> listo con los datos', () async {
      expect(c.estado, EstadoRuta.inicial);
      final f = c.cargar();
      expect(c.estado, EstadoRuta.cargando);
      srv.rutas.single.complete(ruta());
      await f;
      expect(historial, [EstadoRuta.cargando, EstadoRuta.listo]);
      expect(c.entregas, hasLength(3));
      expect(c.progreso, '1 de 3 entregadas');
      expect(c.error, isNull);
    });

    test('vacío: el backend no devuelve entregas', () async {
      srv.respuestaRuta = () => ruta([]);
      await c.cargar();
      expect(c.estado, EstadoRuta.vacio);
      expect(c.entregas, isEmpty);
      expect(c.progreso, '0 de 0 entregadas');
    });

    test('error sin datos -> estado error con texto; Reintentar recupera', () async {
      srv.respuestaRuta = () => throw sinRed;
      await c.cargar();
      expect(c.estado, EstadoRuta.error);
      expect(c.error,
          'No se pudo conectar con el servidor. Verifique su conexión e intente de nuevo.');

      srv.respuestaRuta = () => ruta();
      await c.cargar(); // botón Reintentar
      expect(c.estado, EstadoRuta.listo);
      expect(c.error, isNull);
      expect(historial,
          [EstadoRuta.cargando, EstadoRuta.error, EstadoRuta.cargando, EstadoRuta.listo]);
    });

    test('error 500 y respuesta inválida muestran "servicio no disponible"', () async {
      for (final e in [
        const ApiError(estado: 500, codigo: 'ERROR_INTERNO'),
        const ApiError(estado: 200, codigo: 'RESPUESTA_INVALIDA'),
      ]) {
        final ctrl = RutaControlador(servicio: srv, observarCicloVida: false);
        srv.respuestaRuta = () => throw e;
        await ctrl.cargar();
        expect(ctrl.estado, EstadoRuta.error);
        expect(ctrl.error, 'El servicio no está disponible en este momento. Intente más tarde.');
        ctrl.dispose();
      }
    });

    test('error inesperado (no ApiError) también termina en error, nunca en cargando', () async {
      srv.respuestaRuta = () => throw StateError('x');
      await c.cargar();
      expect(c.estado, EstadoRuta.error);
      expect(c.error, 'Ocurrió un error inesperado. Intente de nuevo.');
    });

    test('refresco fallido conserva la lista y da un aviso', () async {
      srv.respuestaRuta = () => ruta();
      await c.cargar();
      srv.respuestaRuta = () => throw sinRed;
      final f = c.refrescar();
      expect(c.refrescando, isTrue);
      expect(c.estado, EstadoRuta.listo, reason: 'no vuelve a "cargando" con datos visibles');
      await f;
      expect(c.estado, EstadoRuta.listo);
      expect(c.entregas, hasLength(3));
      expect(c.avisoRefresco, isNotNull);
      expect(c.refrescando, isFalse);
    });

    test('refresco que trae lista vacía pasa a vacío', () async {
      srv.respuestaRuta = () => ruta();
      await c.cargar();
      srv.respuestaRuta = () => ruta([]);
      await c.refrescar();
      expect(c.estado, EstadoRuta.vacio);
    });
  });

  group('solo lo que devuelve el backend', () {
    test('mismas entregas, mismo orden, sin filtrar entregadas ni atrasadas', () async {
      final json = [
        entregaJson(id: 30, atrasada: true, fecha: '2026-11-28'),
        entregaJson(id: 5),
        entregaJson(id: 99, estado: 'entregado', entregadoEn: '2026-12-03T14:00:00.000Z'),
        entregaJson(id: 1, estado: 'entregado', entregadoEn: '2026-12-03T13:00:00.000Z'),
      ];
      srv.respuestaRuta = () => ruta(json);
      await c.cargar();
      expect(c.entregas.map((e) => e.pedidoId), [30, 5, 99, 1]);
      expect(identical(c.entregas, c.ruta!.entregas), isTrue);
    });

    test('el progreso usa el resumen del backend, no un conteo propio', () async {
      final r = RutaDeHoy.fromJson({
        ...rutaHoyJson(),
        'resumen': {'total': 7, 'pendientes': 4, 'entregadas': 3},
      });
      srv.respuestaRuta = () => r;
      await c.cargar();
      expect(c.progreso, '3 de 7 entregadas');
    });
  });

  group('"Atrasada" con texto, no solo color', () {
    test('etiquetas por estado', () {
      final atrasada = EntregaResumen.fromJson(
          entregaJson(id: 1, atrasada: true, fecha: '2026-12-01'));
      final hoy = EntregaResumen.fromJson(entregaJson(id: 2));
      final entregada = EntregaResumen.fromJson(entregaJson(id: 3, estado: 'entregado'));
      expect(RutaControlador.etiquetas(atrasada), ['Despachado', 'Atrasada · del 01/12/2026']);
      expect(RutaControlador.etiquetas(hoy), ['Despachado']);
      expect(RutaControlador.etiquetas(entregada), ['Entregado']);
    });
  });

  group('una sola petición a la vez', () {
    test('tocar Reintentar muchas veces = 1 petición', () async {
      final futuros = [for (var i = 0; i < 5; i++) c.cargar()];
      futuros.add(c.refrescar());
      expect(srv.llamadasRuta, 1);
      expect(c.cargandoAlgo, isTrue);
      srv.rutas.single.complete(ruta());
      await Future.wait(futuros);
      expect(c.cargandoAlgo, isFalse);
      expect(c.estado, EstadoRuta.listo);
      // Terminada la primera, una nueva carga sí hace otra petición.
      final f = c.cargar();
      expect(srv.llamadasRuta, 2);
      srv.rutas.last.complete(ruta());
      await f;
    });

    test('doble confirmar la misma entrega = 1 petición y mismo resultado', () async {
      srv.respuestaRuta = () => ruta();
      await c.cargar();
      srv.respuestaRuta = null;

      final a = confirmarContado(c, 11, observacion: 'ok');
      final b = confirmarContado(c, 11, observacion: 'otra');
      expect(identical(a, b), isTrue);
      expect(srv.llamadasConfirmar, 1);
      expect(c.estaConfirmando(11), isTrue);

      srv.confirmaciones.single.$3.complete(notaEntregada(11));
      final r = await a;
      expect(r.exito, isTrue);
      expect(r.mensaje, 'Entrega confirmada y cobro de \$25,50 registrado.');
      expect(r.montoCobrado, totalContado);
      expect(r.nota!.entregada, isTrue);
      expect(c.estaConfirmando(11), isFalse);
      expect(srv.confirmaciones.single.$2, 'ok');
      expect(srv.cobros.single, {'montoCobro': totalContado, 'metodo': 'efectivo', 'comprobante': null});

      // Tras confirmar se recarga la lista una vez.
      await vaciar();
      expect(srv.llamadasRuta, 2);
      srv.rutas.single.complete(ruta());
    });

    test('confirmar entregas distintas en paralelo sí envía ambas', () async {
      srv.respuestaConfirmar = notaEntregada;
      srv.respuestaRuta = () => ruta();
      final rs = await Future.wait([confirmarContado(c, 10), confirmarContado(c, 11)]);
      expect(srv.llamadasConfirmar, 2);
      expect(srv.cobros.every((x) => x['montoCobro'] == totalContado), isTrue);
      expect(rs.every((r) => r.exito), isTrue);
    });

    test('la recarga tras confirmar empieza después de la confirmación', () async {
      // Hay una carga en curso (iniciada ANTES de confirmar): no sirve para ver
      // el cambio, así que se encola otra al terminar esa.
      final carga = c.cargar();
      srv.respuestaConfirmar = notaEntregada;
      await confirmarContado(c, 11);
      expect(srv.llamadasRuta, 1);
      srv.rutas.single.complete(ruta());
      await carga;
      await vaciar();
      expect(srv.llamadasRuta, 2, reason: 'recarga encolada tras la que estaba en curso');
      srv.rutas.last.complete(ruta());
    });
  });

  group('confirmar: errores', () {
    setUp(() async {
      srv.respuestaRuta = () => ruta();
      await c.cargar();
    });

    test('409 ya entregada -> mensaje y recarga', () async {
      srv.respuestaConfirmar = (_) => throw const ApiError(
            estado: 409,
            codigo: 'ENTREGA_NO_CONFIRMABLE',
            detalles: {'estado': 'entregado'},
          );
      final r = await confirmarContado(c, 11);
      expect(r.exito, isFalse);
      expect(r.mensaje, 'Esta entrega ya estaba confirmada.');
      expect(r.desactualizada, isTrue);
      await vaciar();
      expect(srv.llamadasRuta, 2);
    });

    test('404 ya no asignada -> mensaje y recarga', () async {
      srv.respuestaConfirmar = (_) => throw const ApiError(estado: 404, codigo: 'ENTREGA_NO_ENCONTRADA');
      final r = await confirmarContado(c, 11);
      expect(r.mensaje, 'Esta entrega ya no está asignada a usted.');
      expect(r.desactualizada, isTrue);
      await vaciar();
      expect(srv.llamadasRuta, 2);
    });

    test('sin red -> mensaje, sin recargar y se puede reintentar', () async {
      srv.respuestaConfirmar = (_) => throw sinRed;
      final r = await confirmarContado(c, 11);
      expect(r.exito, isFalse);
      expect(r.mensaje, startsWith('No se pudo conectar'));
      expect(r.desactualizada, isFalse, reason: 'sin red no cambia nada en el servidor');
      await vaciar();
      expect(srv.llamadasRuta, 1);
      expect(c.estaConfirmando(11), isFalse);
      srv.respuestaConfirmar = notaEntregada;
      expect((await confirmarContado(c, 11)).exito, isTrue);
    });

    test('sesión vencida al confirmar -> sin mensaje, datos descartados', () async {
      srv.respuestaConfirmar = (_) => throw sesionInvalida;
      final r = await confirmarContado(c, 11);
      expect(r.exito, isFalse);
      expect(r.mensaje, isNull);
      expect(c.estado, EstadoRuta.sesionVencida);
      expect(c.ruta, isNull);
    });
  });

  group('sesión vencida (RF-08)', () {
    test('401 en la carga -> sesionVencida, sin error ni datos', () async {
      srv.respuestaRuta = () => ruta();
      await c.cargar();
      srv.respuestaRuta = () => throw sesionInvalida;
      await c.refrescar();
      expect(c.estado, EstadoRuta.sesionVencida);
      expect(c.error, isNull);
      expect(c.avisoRefresco, isNull);
      expect(c.ruta, isNull, reason: 'no quedan datos del repartidor anterior');
    });

    test('al volver a la app con la sesión vencida no se pide nada', () async {
      srv.respuestaRuta = () => throw sesionInvalida;
      await c.cargar();
      c.alReanudar();
      expect(srv.llamadasRuta, 1);
    });

    test('tras volver a iniciar sesión, cargar() recupera la ruta', () async {
      srv.respuestaRuta = () => throw sesionInvalida;
      await c.cargar();
      srv.respuestaRuta = () => ruta();
      await c.cargar();
      expect(c.estado, EstadoRuta.listo);
      expect(c.entregas, hasLength(3));
    });

    test('con el ApiCliente real: el 401 lleva la sesión a anónimo (login)', () async {
      final almacen = AlmacenMemoria();
      final ahora = DateTime.utc(2026, 12, 3, 15);
      await almacen.guardar(sesionGuardada(ultimaActividad: ahora));
      final servidor = Servidor((p) async => p.url.path.endsWith('/auth/perfil')
          ? okResp(usuarioJson())
          : errResp(401, 'SESION_EXPIRADA'));
      late SesionControlador sesion;
      final api = ApiCliente(
        cliente: servidor.cliente,
        baseUrl: 'http://x/api',
        tokenProvider: () => sesion.token,
        reloj: () => ahora,
      );
      sesion = SesionControlador(
        api: api,
        auth: AuthServicio(api, reloj: () => ahora),
        almacen: almacen,
        reloj: () => ahora,
        observarCicloVida: false,
      );
      await sesion.iniciar();
      expect(sesion.estado, EstadoSesion.autenticado);

      final ctrl = RutaControlador(servicio: EntregasServicio(api), observarCicloVida: false);
      await ctrl.cargar();
      expect(ctrl.estado, EstadoRuta.sesionVencida);
      expect(sesion.estado, EstadoSesion.anonimo);
      expect(sesion.flash, 'Su sesión expiró. Inicie sesión nuevamente.');
      expect(servidor.a('/repartidor/ruta-hoy').single.headers['Authorization'],
          'Bearer jwt-guardado');
      ctrl.dispose();
      sesion.dispose();
    });
  });

  group('ciclo de vida', () {
    test('al reanudar refresca si ya había cargado', () async {
      srv.respuestaRuta = () => ruta();
      c.alReanudar();
      expect(srv.llamadasRuta, 0, reason: 'antes de la primera carga no hace nada');
      await c.cargar();
      c.alReanudar();
      await vaciar();
      expect(srv.llamadasRuta, 2);
    });

    test('tras dispose una respuesta tardía no notifica ni falla', () async {
      final ctrl = RutaControlador(servicio: srv, observarCicloVida: false);
      final f = ctrl.cargar();
      ctrl.dispose();
      srv.rutas.last.complete(ruta());
      await f;
      expect(ctrl.ruta, isNull);
    });
  });
}
