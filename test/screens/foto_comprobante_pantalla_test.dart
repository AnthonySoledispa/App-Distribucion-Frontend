import 'dart:async';
import 'dart:typed_data';

import 'package:distrigo_repartidor/app.dart';
import 'package:distrigo_repartidor/models/foto_comprobante.dart';
import 'package:distrigo_repartidor/screens/entrega_detalle_pantalla.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/selector_fotos.dart';
import 'package:distrigo_repartidor/services/sesion_controlador.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../fakes/entorno.dart';
import '../fakes/montar.dart';
import '../fakes/respuestas.dart';
import 'cobro_entrega_pantalla_test.dart' show BackendCobro, abrirDialogoDe, botonConfirmar, cuerpo;
import 'entrega_detalle_pantalla_test.dart' show abrirDetalle, patches;
import 'login_pantalla_test.dart' show tamanoTelefono;

// Plan R2 (fase R2-5): "Adjuntar foto (opcional)" en el diálogo de confirmar
// con Transferencia. Pedido 11 al contado, total $31,00.

const urlR2 = 'https://cuenta.r2.cloudflarestorage.com/distrigo/comprobantes/2026/12/abc.jpg?X-Amz-Signature=f1';
final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(2044, 0x41)]);

/// Backend con la subida del comprobante: POST pide la URL y el PUT va a "R2".
class BackendFoto extends BackendCobro {
  /// Respuesta del PUT a R2 (por defecto 200). Si [esperarPut] no es null, queda pendiente.
  int estadoPut = 200;
  Completer<void>? esperarPut;

  /// Servidor sin almacenamiento: el POST responde 503 ALMACENAMIENTO_NO_CONFIGURADO.
  bool sinAlmacenamiento = false;

  @override
  Future<http.Response> responder(http.Request p) async {
    if (p.url.path.endsWith('/repartidor/entregas/11/comprobante') && p.method == 'POST') {
      if (sinAlmacenamiento) return errResp(503, 'ALMACENAMIENTO_NO_CONFIGURADO');
      return jsonResp(201, {
        'ok': true,
        'data': {
          'llave': 'comprobantes/2026/12/abc.jpg',
          'url_subida': urlR2,
          'metodo': 'PUT',
          'cabeceras': {'Content-Type': 'image/jpeg'},
          'expira_en': '2026-12-06T15:05:00.000Z',
        },
      });
    }
    if (p.method == 'PUT') {
      if (esperarPut != null) await esperarPut!.future;
      return http.Response('', estadoPut);
    }
    return super.responder(p);
  }
}

/// Selector de fotos falso: devuelve [siguiente] y anota de dónde se pidió.
class SelectorFalso implements SelectorFotos {
  FotoElegida siguiente = FotoComprobante.revisar(jpeg, nombre: 'IMG_1.jpg');
  final List<OrigenFoto> pedidos = [];

  @override
  Future<FotoElegida> elegir(OrigenFoto origen) async {
    pedidos.add(origen);
    return siguiente;
  }
}

Future<(Entorno, BackendFoto, SelectorFalso)> abrirConFoto(
  WidgetTester t, {
  double letra = 1,
  double w = 390,
  double h = 844,
}) async {
  tamanoTelefono(t, w: w, h: h);
  if (letra != 1) {
    t.platformDispatcher.textScaleFactorTestValue = letra;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  }
  final b = BackendFoto();
  final sel = SelectorFalso();
  final e = Entorno(responder: b.responder);
  await e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
  await t.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SesionControlador>.value(value: e.controlador),
        Provider<EntregasServicio>.value(value: EntregasServicio(e.api)),
        Provider<SelectorFotos>.value(value: sel),
      ],
      child: const DistriGoApp(),
    ),
  );
  await t.pumpAndSettle();
  await abrirDetalle(t);
  await abrirDialogoDe(t, 'Confirmar entrega y cobro');
  await tocar(t, find.text(r'Recibí $31,00'));
  return (e, b, sel);
}

final botonAdjuntar = find.byKey(const ValueKey('boton-adjuntar-foto'));
final fotoElegida = find.byKey(const ValueKey('foto-elegida'));
final errorFoto = find.byKey(const ValueKey('error-foto'));

Future<void> tocar(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> elegirDe(WidgetTester t, String origen) async {
  await tocar(t, botonAdjuntar);
  await t.tap(find.text(origen));
  await t.pumpAndSettle();
}

Future<void> transferenciaConComprobante(WidgetTester t) async {
  await tocar(t, find.text('Transferencia'));
  await t.enterText(find.byKey(const ValueKey('campo-comprobante')), 'TRX-77');
  await t.pump();
}

void main() {
  testWidgets('W28: "Adjuntar foto (opcional)" solo con Transferencia; Cámara o Galería, miniatura, Quitar y errores', (t) async {
    final (e, _, sel) = await abrirConFoto(t);
    expect(botonAdjuntar, findsNothing, reason: 'con Efectivo no aparece');

    await transferenciaConComprobante(t);
    expect(find.text('Adjuntar foto (opcional)'), findsOneWidget);
    expect(t.getSize(botonAdjuntar).height, greaterThanOrEqualTo(48));

    await tocar(t, botonAdjuntar);
    expect(find.text('Cámara'), findsOneWidget);
    expect(find.text('Galería'), findsOneWidget);
    await t.tap(find.text('Cámara'));
    await t.pumpAndSettle();
    expect(sel.pedidos, [OrigenFoto.camara]);
    expect(fotoElegida, findsOneWidget);
    expect(find.text('Foto del comprobante · 2 KB'), findsOneWidget);
    expect(find.bySemanticsLabel('Miniatura de la foto del comprobante'), findsOneWidget);
    expect(find.bySemanticsLabel('Quitar la foto del comprobante'), findsOneWidget);

    await tocar(t, find.text('Quitar'));
    expect(fotoElegida, findsNothing);
    expect(botonAdjuntar, findsOneWidget);

    sel.siguiente = (foto: null, error: FotoComprobante.msjTipo);
    await elegirDe(t, 'Galería');
    expect(find.text(FotoComprobante.msjTipo), findsOneWidget);
    expect(fotoElegida, findsNothing);

    sel.siguiente = FotoComprobante.revisar(jpeg);
    await elegirDe(t, 'Galería');
    expect(errorFoto, findsNothing, reason: 'una foto buena borra el error');
    await tocar(t, find.text('Efectivo'));
    expect(fotoElegida, findsNothing, reason: 'cambiar a Efectivo quita la foto');
    await tocar(t, find.text('Transferencia'));
    expect(botonAdjuntar, findsOneWidget);
    expect(e.servidor.peticiones.where((p) => p.method != 'GET'), hasLength(1), reason: 'solo el login: elegir no sube nada');
    await finalizar(t, e);
  });

  testWidgets('W29: con foto: pide la URL, sube a R2 ("Subiendo comprobante…") y confirma con cobro.archivo', (t) async {
    final (e, b, _) = await abrirConFoto(t);
    await transferenciaConComprobante(t);
    await elegirDe(t, 'Galería');

    b.esperarPut = Completer<void>();
    await t.ensureVisible(botonConfirmar);
    await t.tap(botonConfirmar);
    await t.pump();
    await t.pump();
    expect(find.text('Subiendo comprobante…'), findsOneWidget);
    expect(patches(e), isEmpty, reason: 'no confirma hasta terminar la subida');
    b.esperarPut!.complete();
    await t.pumpAndSettle();

    final pasos = e.servidor.peticiones.where((p) => p.method != 'GET').skip(1).map((p) => '${p.method} ${p.url.host}${p.url.path}');
    expect(pasos, [
      'POST x/api/repartidor/entregas/11/comprobante',
      'PUT cuenta.r2.cloudflarestorage.com/distrigo/comprobantes/2026/12/abc.jpg',
      'PATCH x/api/repartidor/entregas/11/confirmar',
    ]);
    final put = e.servidor.peticiones.singleWhere((p) => p.method == 'PUT');
    expect(put.headers.containsKey('Authorization'), isFalse);
    expect(put.bodyBytes, jpeg);
    expect(cuerpo(patches(e).single), {
      'cobro': {'monto': 31, 'metodo': 'transferencia', 'comprobante': 'TRX-77', 'archivo': 'comprobantes/2026/12/abc.jpg'},
    });
    expect(find.byType(EntregaDetallePantalla), findsNothing, reason: 'volvió a Mi ruta');
    expect(find.text(r'Entrega confirmada y cobro de $31,00 registrado.'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('W30: si la subida falla, no confirma, el error sale junto a la foto y se puede reintentar o quitarla', (t) async {
    final (e, b, _) = await abrirConFoto(t);
    await transferenciaConComprobante(t);
    await elegirDe(t, 'Galería');

    b.estadoPut = 403;
    await tocar(t, botonConfirmar);
    expect(find.text('No se pudo subir la foto del comprobante. Intente de nuevo o quite la foto.'), findsOneWidget);
    expect(patches(e), isEmpty);
    expect(find.byType(DialogoConfirmarEntrega), findsOneWidget, reason: 'el diálogo sigue abierto');
    expect(fotoElegida, findsOneWidget, reason: 'la foto se conserva para reintentar');
    expect(find.text('TRX-77'), findsOneWidget);

    // Reintento: ahora R2 responde bien.
    b.estadoPut = 200;
    await tocar(t, botonConfirmar);
    expect(cuerpo(patches(e).single)['cobro'], containsPair('archivo', 'comprobantes/2026/12/abc.jpg'));
    expect(find.byType(EntregaDetallePantalla), findsNothing);
    await finalizar(t, e);
  });

  testWidgets('W30: el servidor no recibe fotos (503 ALMACENAMIENTO_NO_CONFIGURADO): se quita la foto y se confirma sin ella', (t) async {
    final (e, b, _) = await abrirConFoto(t);
    await transferenciaConComprobante(t);
    await elegirDe(t, 'Cámara');

    b.sinAlmacenamiento = true;
    await tocar(t, botonConfirmar);
    expect(find.text('Por ahora el servidor no recibe fotos de comprobante. Quite la foto y confirme sin ella.'), findsOneWidget);
    expect(fotoElegida, findsNothing, reason: 'la foto se quitó');
    expect(botonAdjuntar, findsOneWidget);
    expect(patches(e), isEmpty);

    await tocar(t, botonConfirmar);
    expect(cuerpo(patches(e).single)['cobro'], {'monto': 31, 'metodo': 'transferencia', 'comprobante': 'TRX-77'});
    await finalizar(t, e);
  });

  testWidgets('W30: letra grande (200 %) en un teléfono de 360 px: foto elegida y "Subiendo comprobante…" sin desbordes', (t) async {
    final (e, b, _) = await abrirConFoto(t, letra: 2, w: 360, h: 780);
    await transferenciaConComprobante(t);
    await elegirDe(t, 'Galería');
    expect(fotoElegida, findsOneWidget);
    expect(t.takeException(), isNull);
    b.esperarPut = Completer<void>();
    await t.ensureVisible(botonConfirmar);
    await t.tap(botonConfirmar);
    await t.pump();
    await t.pump();
    expect(find.text('Subiendo comprobante…'), findsOneWidget);
    expect(t.takeException(), isNull);
    b.esperarPut!.complete();
    await t.pumpAndSettle();
    expect(patches(e), hasLength(1));
    await finalizar(t, e);
  });
}
