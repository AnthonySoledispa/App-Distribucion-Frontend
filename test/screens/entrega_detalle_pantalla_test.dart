import 'dart:async';
import 'dart:convert';
import 'dart:ui' show SemanticsAction;

import 'package:distrigo_repartidor/screens/entrega_detalle_pantalla.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/sesion_controlador.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../fakes/entorno.dart';
import '../fakes/entregas_json.dart';
import '../fakes/montar.dart';
import '../fakes/respuestas.dart';
import 'login_pantalla_test.dart' show tamanoTelefono;

/// Backend simulado del repartidor: ruta-hoy, detalle y confirmar.
class Backend {
  bool entregada = false;
  bool confirmable = true;

  /// Respuesta del detalle (null = nota normal según [entregada]/[confirmable]).
  http.Response? detalle;

  /// Respuesta del PATCH (null = éxito). Si [esperarPatch] no es null, el
  /// PATCH queda pendiente hasta completarlo.
  http.Response? Function()? patch;
  Completer<void>? esperarPatch;

  Map<String, dynamic> nota() => notaJson(
    id: 11,
    estado: entregada ? 'entregado' : 'despachado',
    confirmable: confirmable && !entregada,
    entregadoEn: entregada ? '2026-12-03T17:45:00.000Z' : null,
  );

  Future<http.Response> responder(http.Request p) async {
    final ruta = p.url.path;
    if (ruta.endsWith('/auth/login')) return loginOk();
    if (ruta.endsWith('/repartidor/ruta-hoy')) {
      return okResp(rutaHoyJson(entregas: [
        entregaJson(id: 10, atrasada: true, fecha: '2026-12-02'),
        entregaJson(
          id: 11,
          estado: entregada ? 'entregado' : 'despachado',
          entregadoEn: entregada ? '2026-12-03T17:45:00.000Z' : null,
        ),
      ]));
    }
    if (ruta.endsWith('/repartidor/entregas/11/confirmar') && p.method == 'PATCH') {
      if (esperarPatch != null) await esperarPatch!.future;
      final r = patch?.call();
      if (r != null) return r;
      entregada = true;
      return okResp(nota());
    }
    if (ruta.endsWith('/repartidor/entregas/11')) return detalle ?? okResp(nota());
    return okResp({'mensaje': 'ok'});
  }
}

Future<(Entorno, Backend)> abrirApp(WidgetTester t, {Backend? b, double w = 390, double h = 844}) async {
  tamanoTelefono(t, w: w, h: h);
  final back = b ?? Backend();
  final e = Entorno(responder: back.responder);
  await e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
  await montarApp(t, e, entregas: EntregasServicio(e.api));
  await t.pumpAndSettle();
  return (e, back);
}

Future<void> abrirDetalle(WidgetTester t) async {
  final tarjeta = find.byKey(const ValueKey('entrega-11'));
  await t.scrollUntilVisible(tarjeta, 150, scrollable: find.byType(Scrollable).first);
  // Con letra grande la tarjeta puede medir más que la pantalla: se toca el
  // nombre de la tienda (arriba de la tarjeta).
  final nombre = find.descendant(of: tarjeta, matching: find.text('Tienda Don Lucho 11'));
  await t.ensureVisible(nombre);
  // ensureVisible solo pide el desplazamiento: hay que dejar que se aplique
  // antes de tocar (si no, el toque usa la posición anterior).
  await t.pumpAndSettle();
  await t.tap(nombre);
  await t.pumpAndSettle();
}

/// Desplaza la lista del detalle hasta que [f] se vea (la lista solo
/// construye lo que está en pantalla).
Future<void> verEnDetalle(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(
    f,
    150,
    scrollable: find
        .descendant(of: find.byType(EntregaDetallePantalla), matching: find.byType(Scrollable))
        .first,
  );
  await t.pumpAndSettle();
}

Future<void> abrirDialogo(WidgetTester t) async {
  final boton = find.text('Confirmar entrega');
  await verEnDetalle(t, boton);
  await t.tap(boton);
  await t.pumpAndSettle();
}

Iterable<http.Request> patches(Entorno e) =>
    e.servidor.peticiones.where((p) => p.method == 'PATCH');

void main() {
  testWidgets('W15 (RF-38): al tocar la tarjeta se abre la nota completa, sin saldo ni crédito', (t) async {
    final (e, _) = await abrirApp(t);
    await abrirDetalle(t);

    expect(find.byType(EntregaDetallePantalla), findsOneWidget);
    expect(find.text('Entrega PED-000011'), findsOneWidget);
    expect(find.text('Nota de entrega NE-000011'), findsOneWidget);
    expect(find.text('Pedido PED-000011 · Entrega del 03/12/2026 · Ruta Norte'), findsOneWidget);
    expect(find.text('Tienda Don Lucho'), findsOneWidget);
    expect(find.text('Lucho'), findsOneWidget);
    expect(find.text('0991234567'), findsOneWidget);
    expect(find.text('Av. 10 de Agosto y Bolívar'), findsOneWidget);
    expect(find.text('Total \$31,00'), findsOneWidget);
    expect(find.text('Forma de pago: Crédito'), findsOneWidget);

    await verEnDetalle(t, find.text('Azúcar'));
    expect(find.text('Arroz 1 kg'), findsOneWidget);
    expect(find.text('4 u × \$1,25'), findsOneWidget);
    expect(find.text('\$5,00'), findsOneWidget);
    expect(find.text('2,5 kg × \$10,40'), findsOneWidget);
    expect(find.text('\$26,00'), findsOneWidget);

    // Nunca saldo ni crédito de la tienda.
    expect(find.textContaining(RegExp('saldo|disponible|límite', caseSensitive: false)), findsNothing);
    expect(e.servidor.a('/repartidor/entregas/11').single.headers['Authorization'], 'Bearer jwt-falso');
    await finalizar(t, e);
  });

  testWidgets('etiquetas para lector de pantalla y filas de ≥ 48 dp', (t) async {
    final (e, _) = await abrirApp(t);
    await abrirDetalle(t);
    expect(find.bySemanticsLabel('Teléfono: 0991234567'), findsOneWidget);
    expect(find.bySemanticsLabel('Dirección: Av. 10 de Agosto y Bolívar'), findsOneWidget);
    expect(find.bySemanticsLabel('Total \$31,00, forma de pago Crédito'), findsOneWidget);
    await verEnDetalle(t, find.text('Azúcar'));
    expect(
      find.bySemanticsLabel('Azúcar, 2,5 kg a \$10,40, subtotal \$26,00'),
      findsOneWidget,
    );
    final telefono = find.ancestor(of: find.text('0991234567'), matching: find.byType(ConstrainedBox)).first;
    expect(t.getSize(telefono).height, greaterThanOrEqualTo(48));
    await abrirDialogo(t);
    expect(t.getSize(find.widgetWithText(FilledButton, 'Confirmar')).height, greaterThanOrEqualTo(48));
    expect(t.getSize(find.widgetWithText(TextButton, 'Cancelar')).height, greaterThanOrEqualTo(48));
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    await finalizar(t, e);
  });

  testWidgets('lector de pantalla: la tarjeta se abre con doble toque y el teléfono se copia con pulsación larga', (t) async {
    final (e, _) = await abrirApp(t);
    final tarjeta = find.byKey(const ValueKey('entrega-11'));
    await t.scrollUntilVisible(tarjeta, 150, scrollable: find.byType(Scrollable).first);

    // La acción tiene que estar en el nodo que anuncia TalkBack (no basta con
    // tocar por posición, como hace tester.tap).
    final nodoTarjeta = t.getSemantics(find.ancestor(of: tarjeta, matching: find.byType(Semantics)).first);
    expect(nodoTarjeta.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    nodoTarjeta.owner!.performAction(nodoTarjeta.id, SemanticsAction.tap);
    await t.pumpAndSettle();
    expect(find.byType(EntregaDetallePantalla), findsOneWidget);

    String? copiado;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copiado = (c.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final nodoTelefono = t.getSemantics(find.bySemanticsLabel('Teléfono: 0991234567'));
    expect(nodoTelefono.getSemanticsData().hasAction(SemanticsAction.longPress), isTrue);
    nodoTelefono.owner!.performAction(nodoTelefono.id, SemanticsAction.longPress);
    await t.pump(); // Clipboard.setData es asíncrono
    await t.pump(const Duration(milliseconds: 500));
    expect(copiado, '0991234567');
    expect(find.text('Teléfono copiado.'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 5));
    await finalizar(t, e);
  });

  testWidgets('W16 (CA-06, RF-37): confirmar con observación -> PATCH, vuelve a Mi ruta, SnackBar y lista actualizada', (t) async {
    // Modulo 8: pantalla alta (como W12) para ver a la vez el resumen y las dos tarjetas;
    // la barra de pestañas y la tarjeta "Entrega actual" ocupan más alto.
    final (e, _) = await abrirApp(t, h: 1400);
    expect(find.text('0 de 2 entregadas'), findsOneWidget);
    await abrirDetalle(t);
    final boton = find.widgetWithText(FilledButton, 'Confirmar entrega');
    await verEnDetalle(t, boton);
    expect(t.getSize(boton).height, greaterThanOrEqualTo(52));
    await abrirDialogo(t);

    expect(find.text('¿Confirmar la entrega?'), findsOneWidget);
    expect(find.text('Tienda Don Lucho · PED-000011 · \$31,00'), findsOneWidget);
    expect(find.text('0/255'), findsOneWidget, reason: 'contador de caracteres');
    await t.enterText(find.byType(TextField), '  Recibió el dueño  ');
    await t.pump();
    expect(find.text('20/255'), findsOneWidget);

    await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await t.pumpAndSettle();

    final p = patches(e).single;
    expect(p.url.path, '/api/repartidor/entregas/11/confirmar');
    expect(jsonDecode(p.body), {'observacion': 'Recibió el dueño'});
    expect(find.byType(EntregaDetallePantalla), findsNothing, reason: 'volvió a Mi ruta');
    expect(find.text('Entrega confirmada.'), findsOneWidget);
    expect(find.text('1 de 2 entregadas'), findsOneWidget);
    expect(find.text('Entregado'), findsOneWidget);
    expect(e.servidor.a('/repartidor/ruta-hoy').length, 2, reason: 'la lista se recargó');
    await finalizar(t, e);
  });

  testWidgets('la observación se limita a 255 caracteres', (t) async {
    final (e, _) = await abrirApp(t);
    await abrirDetalle(t);
    await abrirDialogo(t);
    await t.enterText(find.byType(TextField), 'a' * 300);
    await t.pump();
    expect(find.text('255/255'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await t.pumpAndSettle();
    expect((jsonDecode(patches(e).single.body) as Map)['observacion'], hasLength(255));
    await finalizar(t, e);
  });

  testWidgets('cancelar no envía nada y conserva lo escrito', (t) async {
    final (e, _) = await abrirApp(t);
    await abrirDetalle(t);
    await abrirDialogo(t);
    await t.enterText(find.byType(TextField), 'Portón azul');
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(find.text('¿Confirmar la entrega?'), findsNothing);
    expect(patches(e), isEmpty);
    await abrirDialogo(t);
    expect(find.text('Portón azul'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    await finalizar(t, e);
  });

  testWidgets('mientras se envía: botón desactivado, sin cerrar ni repetir = 1 PATCH', (t) async {
    final b = Backend()..esperarPatch = Completer<void>();
    final (e, _) = await abrirApp(t, b: b);
    await abrirDetalle(t);
    await abrirDialogo(t);

    final confirmar = find.widgetWithText(FilledButton, 'Confirmar');
    await t.tap(confirmar);
    await t.tap(confirmar, warnIfMissed: false);
    await t.pump();
    expect(find.bySemanticsLabel('Enviando confirmación'), findsOneWidget);
    final botones = t.widgetList<ButtonStyleButton>(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    ));
    expect(botones.every((w) => w.onPressed == null), isTrue, reason: 'Confirmar y Cancelar desactivados');
    await t.tap(find.text('Cancelar'), warnIfMissed: false);
    await t.pump();
    expect(find.text('¿Confirmar la entrega?'), findsOneWidget);
    expect(patches(e).length, 1);

    b.esperarPatch!.complete();
    await t.pumpAndSettle();
    expect(patches(e).length, 1);
    expect(find.text('Entrega confirmada.'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('sin conexión al confirmar: mensaje en el diálogo, se conserva lo escrito y se puede reintentar', (t) async {
    var fallar = true;
    // Primer PATCH: error de red. Después: éxito (null = respuesta normal).
    final b = Backend()
      ..patch = () {
        if (fallar) throw http.ClientException('sin red');
        return null;
      };
    final (e, _) = await abrirApp(t, b: b);
    await abrirDetalle(t);
    await abrirDialogo(t);
    await t.enterText(find.byType(TextField), 'Dejé con la vecina');
    await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await t.pumpAndSettle();

    expect(find.text('¿Confirmar la entrega?'), findsOneWidget, reason: 'el diálogo sigue abierto');
    expect(
      find.text('No se pudo conectar con el servidor. Verifique su conexión e intente de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('Dejé con la vecina'), findsOneWidget);

    fallar = false;
    await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await t.pumpAndSettle();
    expect(jsonDecode(patches(e).last.body), {'observacion': 'Dejé con la vecina'});
    expect(find.text('Entrega confirmada.'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('409 ya entregada al confirmar: explica, recarga y quita el botón', (t) async {
    final b = Backend();
    b.patch = () {
      b.entregada = true; // otro dispositivo ya la confirmó
      return jsonResp(409, {
        'ok': false,
        'codigo': 'ENTREGA_NO_CONFIRMABLE',
        'mensaje': 'x',
        'detalles': {'estado': 'entregado'},
      });
    };
    final (e, _) = await abrirApp(t, b: b);
    await abrirDetalle(t);
    await abrirDialogo(t);
    await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await t.pumpAndSettle();

    expect(find.text('¿Confirmar la entrega?'), findsNothing);
    expect(find.text('Esta entrega ya estaba confirmada.'), findsWidgets);
    await verEnDetalle(t, find.text('Entregado el 03/12/2026 12:45'));
    expect(find.text('Confirmar entrega'), findsNothing);
    expect(find.text('Entregado el 03/12/2026 12:45'), findsOneWidget);
    expect(e.servidor.a('/repartidor/entregas/11').length, 2, reason: 'detalle recargado');
    await finalizar(t, e);
  });

  testWidgets('W17 (RNF-01): 404 al confirmar -> mensaje y "Volver a Mi ruta"', (t) async {
    final b = Backend();
    b.patch = () {
      b.detalle = errResp(404, 'ENTREGA_NO_ENCONTRADA');
      return errResp(404, 'ENTREGA_NO_ENCONTRADA');
    };
    final (e, _) = await abrirApp(t, b: b);
    await abrirDetalle(t);
    await abrirDialogo(t);
    await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await t.pumpAndSettle();

    expect(find.text('Esta entrega ya no está asignada a usted.'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing, reason: 'un 404 no se arregla reintentando');
    await t.tap(find.text('Volver a Mi ruta'));
    await t.pumpAndSettle();
    expect(find.byType(EntregaDetallePantalla), findsNothing);
    expect(find.text('Mi ruta de hoy'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('no confirmable: ya entregada -> sin botón, motivo y hora', (t) async {
    final (e, _) = await abrirApp(t, b: Backend()..entregada = true);
    await abrirDetalle(t);
    await verEnDetalle(t, find.text('Esta entrega ya estaba confirmada.'));
    expect(find.text('Confirmar entrega'), findsNothing);
    expect(find.text('Esta entrega ya estaba confirmada.'), findsOneWidget);
    expect(find.text('Entregado el 03/12/2026 12:45'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('no confirmable: para otro día -> sin botón y motivo', (t) async {
    final (e, _) = await abrirApp(t, b: Backend()..confirmable = false);
    await abrirDetalle(t);
    await verEnDetalle(t, find.text('Esta entrega es para otro día.'));
    expect(find.text('Confirmar entrega'), findsNothing);
    expect(find.text('Esta entrega es para otro día.'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('error de red al abrir el detalle: Reintentar lo recupera', (t) async {
    final b = Backend()..detalle = errResp(503, 'BD_NO_DISPONIBLE');
    final (e, _) = await abrirApp(t, b: b);
    await abrirDetalle(t);
    expect(find.text('El servicio no está disponible en este momento. Intente más tarde.'), findsOneWidget);
    b.detalle = null;
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();
    expect(find.text('Nota de entrega NE-000011'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('W18 (RF-08): 401 al abrir el detalle -> login con aviso (el detalle se cierra)', (t) async {
    final b = Backend()..detalle = errResp(401, 'SESION_EXPIRADA');
    final (e, _) = await abrirApp(t, b: b);
    await abrirDetalle(t);
    await t.pumpAndSettle();
    expect(e.controlador.estado, EstadoSesion.anonimo);
    expect(find.byType(EntregaDetallePantalla), findsNothing);
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Su sesión expiró. Inicie sesión nuevamente.'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('W18: 401 al confirmar -> login, sin diálogos ni detalle encima', (t) async {
    final b = Backend()..patch = () => errResp(401, 'TOKEN_INVALIDO');
    final (e, _) = await abrirApp(t, b: b);
    await abrirDetalle(t);
    await abrirDialogo(t);
    await t.enterText(find.byType(TextField), 'algo');
    await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
    await t.pumpAndSettle();
    expect(e.controlador.estado, EstadoSesion.anonimo);
    expect(find.text('¿Confirmar la entrega?'), findsNothing);
    expect(find.byType(EntregaDetallePantalla), findsNothing);
    expect(find.text('Su sesión fue cerrada. Inicie sesión nuevamente.'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('W19: letra al 200 % en 360x640: detalle y diálogo sin desbordes', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final (e, _) = await abrirApp(t, w: 360, h: 640);
    expect(t.takeException(), isNull);
    await abrirDetalle(t);
    expect(t.takeException(), isNull);
    await verEnDetalle(t, find.text('Total'));
    expect(t.takeException(), isNull);
    await abrirDialogo(t);
    expect(t.takeException(), isNull);
    expect(find.text('¿Confirmar la entrega?'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    await finalizar(t, e);
  });
}
