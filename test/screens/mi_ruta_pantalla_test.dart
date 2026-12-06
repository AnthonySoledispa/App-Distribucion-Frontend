import 'package:distrigo_repartidor/models/api_error.dart';
import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/formato.dart';
import 'package:distrigo_repartidor/services/sesion_controlador.dart';
import 'package:distrigo_repartidor/widgets/tarjeta_entrega.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../fakes/entorno.dart';
import '../fakes/entregas_falsas.dart';
import '../fakes/entregas_json.dart';
import '../fakes/montar.dart';
import '../fakes/respuestas.dart';
import 'login_pantalla_test.dart' show tamanoTelefono;

RutaDeHoy ruta([List<Map<String, dynamic>>? entregas]) =>
    RutaDeHoy.fromJson(rutaHoyJson(entregas: entregas));

Future<Entorno> conSesion(
  WidgetTester t, {
  EntregasServicio? entregas,
  EntregasServicio Function(Entorno e)? entregasDe,
  Future<http.Response> Function(http.Request)? responder,
  double w = 390,
  double h = 844,
}) async {
  tamanoTelefono(t, w: w, h: h);
  final e = Entorno(
    responder: responder ??
        (p) async => p.url.path.endsWith('login') ? loginOk() : okResp({'mensaje': 'ok'}),
  );
  await e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
  await montarApp(t, e, entregas: entregasDe?.call(e) ?? entregas);
  await t.pump();
  return e;
}

EntregasFalsas conRuta(RutaDeHoy Function() r) => EntregasFalsas()..respuestaRuta = r;

void main() {
  testWidgets('muestra el saludo, la etiqueta y cierra sesión desde la barra', (t) async {
    final e = await conSesion(t);
    expect(find.text('Mi ruta de hoy'), findsOneWidget);
    expect(find.text('Hola, Rosa Pérez'), findsOneWidget);
    expect(find.text('Repartidor'), findsOneWidget);
    expect(find.byTooltip('Cerrar sesión'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('W12: 3 entregas -> "1 de 3 entregadas", fecha, ruta y chips con texto', (t) async {
    final srv = conRuta(() => ruta());
    // Pantalla alta: esta prueba revisa contenido y orden de las 3 tarjetas
    // (los tamaños pequeños se prueban en W19).
    final e = await conSesion(t, entregas: srv, h: 1400);
    await t.pump();

    expect(find.text('Entregas del 03/12/2026'), findsOneWidget);
    expect(find.text('Ruta Norte'), findsOneWidget);
    expect(find.text('1 de 3 entregadas'), findsOneWidget);
    expect(find.byType(TarjetaEntrega), findsNWidgets(3));
    expect(find.text('Tienda Don Lucho 10'), findsOneWidget);
    expect(find.text(r'$25,50'), findsNWidgets(3));
    expect(find.text('PED-000011 · 2 productos'), findsOneWidget);
    // Estado y atraso como TEXTO (no solo color).
    expect(find.text('Despachado'), findsNWidgets(2));
    expect(find.text('Entregado'), findsOneWidget);
    expect(find.text('Atrasada · del 02/12/2026'), findsOneWidget);
    expect(find.text('Entregado el 03/12/2026 10:30'), findsOneWidget);
    // Orden del backend.
    final tops = [10, 11, 12]
        .map((id) => t.getTopLeft(find.byKey(ValueKey('entrega-$id'))).dy)
        .toList();
    expect(tops, orderedEquals([...tops]..sort()));
    expect(srv.llamadasRuta, 1);
    await finalizar(t, e);
  });

  testWidgets('W12: lo que lee el lector de pantalla incluye "Atrasada"', (t) async {
    final srv = conRuta(() => ruta([entregaJson(id: 7, atrasada: true, fecha: '2026-12-01')]));
    final e = await conSesion(t, entregas: srv);
    await t.pump();
    final s = t.getSemantics(find.byType(TarjetaEntrega));
    expect(s.label, contains('Atrasada · del 01/12/2026'));
    expect(s.label, contains('Tienda Don Lucho 7'));
    await finalizar(t, e);
  });

  testWidgets('W12: el lector de pantalla lee la dirección y "Entregado el …" (lo mismo que se ve)', (t) async {
    final sinDireccion = entregaJson(id: 9)..['direccion'] = null;
    final srv = conRuta(() => ruta([
          entregaJson(id: 7),
          entregaJson(id: 8, estado: 'entregado', entregadoEn: '2026-12-03T16:00:00.000Z'),
          sinDireccion,
        ]));
    final e = await conSesion(t, entregas: srv, h: 1400);
    await t.pump();
    String etiqueta(int id) => t
        .getSemantics(find.ancestor(of: find.byKey(ValueKey('entrega-$id')), matching: find.byType(Semantics)).first)
        .label;

    expect(
      etiqueta(7),
      'Tienda Don Lucho 7, Av. 10 de Agosto y Bolívar, Despachado, PED-000007, Total ${Formato.dinero(25.5)}, Contado',
    );
    final hora = Formato.fechaHora(DateTime.utc(2026, 12, 3, 16));
    expect(find.text('Entregado el $hora'), findsOneWidget); // se ve…
    expect(etiqueta(8), endsWith(', Entregado el $hora')); // …y se lee
    expect(etiqueta(8), contains('Av. 10 de Agosto y Bolívar'));
    expect(etiqueta(9), 'Tienda Don Lucho 9, Despachado, PED-000009, Total ${Formato.dinero(25.5)}, Contado');
    await finalizar(t, e);
  });

  testWidgets('W13: vacío -> "No tiene entregas asignadas para hoy."', (t) async {
    final e = await conSesion(t); // servicio por defecto: ruta vacía
    await t.pump();
    expect(find.text('No tiene entregas asignadas para hoy.'), findsOneWidget);
    expect(find.byType(TarjetaEntrega), findsNothing);
    expect(find.text('Entregas del 03/12/2026'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('W13: cargando -> spinner; error -> alerta + Reintentar que recupera', (t) async {
    final srv = EntregasFalsas();
    final e = await conSesion(t, entregas: srv);
    expect(find.bySemanticsLabel('Cargando sus entregas'), findsOneWidget);

    srv.rutas.single.completeError(const ApiError(estado: 0, codigo: 'RED'));
    await t.pump();
    expect(
      find.text('No se pudo conectar con el servidor. Verifique su conexión e intente de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('Reintentar'), findsOneWidget);

    await t.tap(find.text('Reintentar'));
    await t.pump();
    expect(srv.llamadasRuta, 2);
    expect(find.bySemanticsLabel('Cargando sus entregas'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing, reason: 'no se puede volver a tocar mientras carga');

    srv.rutas.last.complete(ruta());
    await t.pump();
    expect(find.text('1 de 3 entregadas'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    await finalizar(t, e);
  });

  testWidgets('W13: tocar Reintentar varias veces seguidas = 1 petición', (t) async {
    final srv = EntregasFalsas();
    final e = await conSesion(t, entregas: srv);
    srv.rutas.single.completeError(const ApiError(estado: 503, codigo: 'BD_NO_DISPONIBLE'));
    await t.pump();
    expect(find.text('El servicio no está disponible en este momento. Intente más tarde.'),
        findsOneWidget);

    // Varios toques en el mismo cuadro, antes de que se redibuje.
    final boton = find.text('Reintentar');
    await t.tap(boton);
    await t.tap(boton, warnIfMissed: false);
    await t.tap(boton, warnIfMissed: false);
    await t.pump();
    expect(srv.llamadasRuta, 2, reason: '1 inicial + 1 reintento');
    srv.rutas.last.complete(ruta([]));
    await t.pump();
    await finalizar(t, e);
  });

  testWidgets('W14: deslizar hacia abajo refresca y muestra los datos nuevos', (t) async {
    var llamada = 0;
    final srv = conRuta(() {
      llamada++;
      return llamada == 1
          ? ruta()
          : ruta([
              entregaJson(id: 10, estado: 'entregado', entregadoEn: '2026-12-03T16:00:00.000Z'),
              entregaJson(id: 11, estado: 'entregado', entregadoEn: '2026-12-03T16:10:00.000Z'),
              entregaJson(id: 12, estado: 'entregado', entregadoEn: '2026-12-03T15:30:00.000Z'),
            ]);
    });
    final e = await conSesion(t, entregas: srv);
    await t.pump();
    expect(find.text('1 de 3 entregadas'), findsOneWidget);

    await t.fling(find.byType(RefreshIndicator), const Offset(0, 400), 1000);
    await t.pumpAndSettle();
    expect(srv.llamadasRuta, 2);
    expect(find.text('3 de 3 entregadas'), findsOneWidget);
    expect(find.text('Despachado'), findsNothing);
    await finalizar(t, e);
  });

  testWidgets('W14: deslizar también funciona con la lista vacía', (t) async {
    final srv = entregasVacias();
    final e = await conSesion(t, entregas: srv);
    await t.pump();
    await t.fling(find.byType(RefreshIndicator), const Offset(0, 400), 1000);
    await t.pumpAndSettle();
    expect(srv.llamadasRuta, 2);
    await finalizar(t, e);
  });

  testWidgets('refresco fallido conserva la lista y avisa', (t) async {
    var llamada = 0;
    final srv = conRuta(() {
      llamada++;
      if (llamada == 1) return ruta();
      throw const ApiError(estado: 0, codigo: 'TIEMPO_AGOTADO');
    });
    final e = await conSesion(t, entregas: srv);
    await t.pump();
    await t.fling(find.byType(RefreshIndicator), const Offset(0, 400), 1000);
    await t.pumpAndSettle();
    // La lista sigue ahí (la primera tarjeta visible) y aparece el aviso.
    expect(find.text('1 de 3 entregadas'), findsOneWidget);
    expect(find.byKey(const ValueKey('entrega-10')), findsOneWidget);
    expect(find.textContaining('No se pudo conectar'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('RF-08: sesión vencida en ruta-hoy -> login con aviso; al entrar de nuevo vuelve a Mi ruta', (t) async {
    var vencida = true;
    final e = await conSesion(
      t,
      responder: (p) async {
        if (p.url.path.endsWith('login')) return loginOk();
        if (p.url.path.endsWith('/repartidor/ruta-hoy')) {
          return vencida ? errResp(401, 'SESION_EXPIRADA') : okResp(rutaHoyJson());
        }
        return okResp({'mensaje': 'ok'});
      },
      // ApiCliente real del entorno: el 401 lo resuelve SesionControlador.
      entregasDe: (e) => EntregasServicio(e.api),
    );
    await t.pumpAndSettle();
    expect(e.controlador.estado, EstadoSesion.anonimo);
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Su sesión expiró. Inicie sesión nuevamente.'), findsOneWidget);
    expect(find.byType(TarjetaEntrega), findsNothing);

    vencida = false;
    await escribirLogin(t);
    await t.ensureVisible(find.text('Ingresar'));
    await t.tap(find.text('Ingresar'));
    await t.pumpAndSettle();
    expect(e.controlador.estado, EstadoSesion.autenticado);
    expect(find.text('Mi ruta de hoy'), findsOneWidget);
    expect(find.text('1 de 3 entregadas'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('W19 (parcial): 360x640 con nombres largos sin desbordes; tarjetas ≥ 48 px y Reintentar 52 px', (t) async {
    final largo = entregaJson(id: 1, atrasada: true, fecha: '2026-11-30', total: 123456.78)
      ..['cliente_nombre'] = 'Comercial y Distribuidora La Gran Esperanza del Norte Hermanos Zambrano'
      ..['direccion'] = 'Calle Principal sin número, frente al parque central, junto a la iglesia, barrio San José';
    final srv = conRuta(() => ruta([largo, entregaJson(id: 2), entregaJson(id: 3)]));
    final e = await conSesion(t, entregas: srv, w: 360, h: 640);
    await t.pump();
    expect(t.takeException(), isNull);
    for (final card in find.byType(TarjetaEntrega).evaluate()) {
      expect(card.size!.height, greaterThanOrEqualTo(48));
    }
    await finalizar(t, e);

    final error = EntregasFalsas()..respuestaRuta = () => throw const ApiError(estado: 0, codigo: 'RED');
    final e2 = await conSesion(t, entregas: error, w: 360, h: 640);
    await t.pump();
    expect(t.takeException(), isNull);
    expect(t.getSize(find.ancestor(of: find.text('Reintentar'), matching: find.byType(SizedBox)).first).height, 52);
    await finalizar(t, e2);
  });

  testWidgets('W08: confirmar cierra la sesión y vuelve al login con el flash', (t) async {
    final e = await conSesion(t);
    await t.tap(find.byTooltip('Cerrar sesión'));
    await t.pumpAndSettle();
    expect(find.text('¿Desea cerrar sesión?'), findsOneWidget);
    await t.tap(find.text('Cerrar sesión'));
    await t.pumpAndSettle();
    expect(e.controlador.estado, EstadoSesion.anonimo);
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Sesión cerrada correctamente.'), findsOneWidget);
    expect(e.almacen.sesion, isNull);
    await finalizar(t, e);
  });

  testWidgets('W08: cancelar no hace nada', (t) async {
    final e = await conSesion(t);
    await t.tap(find.byTooltip('Cerrar sesión'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(e.controlador.estado, EstadoSesion.autenticado);
    expect(find.text('Hola, Rosa Pérez'), findsOneWidget);
    expect(e.servidor.a('/auth/logout'), isEmpty);
    await finalizar(t, e);
  });
}
