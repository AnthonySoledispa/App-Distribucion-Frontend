import 'dart:convert';

import 'package:distrigo_repartidor/screens/entrega_detalle_pantalla.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../fakes/montar.dart';
import '../fakes/respuestas.dart';
import 'entrega_detalle_pantalla_test.dart' show Backend, abrirApp, abrirDetalle, patches, verEnDetalle;

// M6 (F3 y F4): sección "Cobro" del detalle y diálogo de confirmación con el
// cobro de ESTE pedido (RF-44, RF-40, RF-42, D4). Pedido 11, total $31,00.

Map<String, dynamic> cobroJson({
  String tipo = 'contado',
  num total = 31,
  num cobrado = 0,
  num? porCobrar,
  List<Map<String, dynamic>> pagos = const [],
}) => {
  'tipo_pago': tipo,
  'total': total,
  'cobrado': cobrado,
  'por_cobrar': porCobrar ?? total - cobrado,
  'cobrable': cobrado < total,
  'metodos': ['efectivo', 'transferencia'],
  'pagos': pagos,
};

/// Backend simulado con la nota del pedido 11 al contado o a crédito y su cobro.
class BackendCobro extends Backend {
  BackendCobro({this.tipo = 'contado', this.cobrado = 0, this.pagos = const []});

  final String tipo;
  num cobrado;
  List<Map<String, dynamic>> pagos;

  @override
  Map<String, dynamic> nota() {
    final n = super.nota();
    (n['cabecera'] as Map<String, dynamic>)['tipo_pago'] = tipo;
    n['cobro'] = cobroJson(tipo: tipo, cobrado: cobrado, pagos: pagos);
    return n;
  }
}

Map<String, dynamic> cuerpo(http.Request p) => jsonDecode(p.body) as Map<String, dynamic>;

Finder get botonConfirmar => find.widgetWithText(FilledButton, 'Confirmar');

Future<void> abrirDialogoDe(WidgetTester t, String textoBoton) async {
  final boton = find.text(textoBoton);
  await verEnDetalle(t, boton);
  await t.tap(boton);
  await t.pumpAndSettle();
}

/// Teclea carácter por carácter (enterText reemplaza todo de una vez).
Future<void> teclear(WidgetTester t, Finder campo, String texto) async {
  for (final ch in texto.split('')) {
    final actual = t.widget<TextField>(campo).controller!.text;
    await t.enterText(campo, actual + ch);
    await t.pump();
  }
}

String textoDe(WidgetTester t, Finder campo) => t.widget<TextField>(campo).controller!.text;

final sinDatosTienda = RegExp('saldo|l[ií]mite|cr[eé]dito disponible|disponible', caseSensitive: false);

void main() {
  testWidgets('W20 (D4): detalle al contado: "Cobrar al contado \$31,00", botón "Confirmar entrega y cobro", sin saldo ni límite', (t) async {
    final (e, _) = await abrirApp(t, b: BackendCobro());
    await abrirDetalle(t);
    await verEnDetalle(t, find.text('Cobro'));
    expect(find.text(r'Cobrar al contado: $31,00', findRichText: true), findsOneWidget);
    final boton = find.widgetWithText(FilledButton, 'Confirmar entrega y cobro');
    await verEnDetalle(t, boton);
    expect(t.getSize(boton).height, greaterThanOrEqualTo(52));
    expect(find.textContaining(sinDatosTienda), findsNothing);
    await finalizar(t, e);
  });

  testWidgets('detalle a crédito: abono opcional y botón "Confirmar entrega"', (t) async {
    final (e, _) = await abrirApp(t, b: BackendCobro(tipo: 'credito'));
    await abrirDetalle(t);
    await verEnDetalle(t, find.text('Pedido a crédito. Puede registrar un abono (opcional).'));
    expect(find.widgetWithText(FilledButton, 'Confirmar entrega'), findsOneWidget);
    expect(find.textContaining(sinDatosTienda), findsNothing);
    await finalizar(t, e);
  });

  testWidgets('W21 (RF-44): contado: Confirmar deshabilitado hasta marcar "Recibí"; el PATCH lleva cobro.monto = total', (t) async {
    final (e, _) = await abrirApp(t, b: BackendCobro());
    await abrirDetalle(t);
    await abrirDialogoDe(t, 'Confirmar entrega y cobro');

    expect(find.text(r'Se registrará el cobro de $31,00 al contado.'), findsOneWidget);
    expect(t.widget<FilledButton>(botonConfirmar).onPressed, isNull, reason: 'sin marcar "Recibí"');
    await t.tap(botonConfirmar);
    await t.pump();
    expect(patches(e), isEmpty);

    await t.tap(find.text(r'Recibí $31,00'));
    await t.pump();
    expect(t.widget<FilledButton>(botonConfirmar).onPressed, isNotNull);
    await t.tap(botonConfirmar);
    await t.pumpAndSettle();

    expect(cuerpo(patches(e).single), {
      'cobro': {'monto': 31, 'metodo': 'efectivo'},
    });
    expect(find.byType(EntregaDetallePantalla), findsNothing, reason: 'volvió a Mi ruta');
    expect(find.text(r'Entrega confirmada y cobro de $31,00 registrado.'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('contado por transferencia: exige comprobante (sin petición) y lo envía', (t) async {
    final (e, _) = await abrirApp(t, b: BackendCobro());
    await abrirDetalle(t);
    await abrirDialogoDe(t, 'Confirmar entrega y cobro');
    await t.tap(find.text(r'Recibí $31,00'));
    await t.tap(find.text('Transferencia'));
    await t.pumpAndSettle();

    await t.tap(botonConfirmar);
    await t.pumpAndSettle();
    expect(find.text('Indique el número de comprobante de la transferencia.'), findsOneWidget);
    expect(patches(e), isEmpty);

    final comp = find.byKey(const ValueKey('campo-comprobante'));
    await t.enterText(comp, 'TRX;12');
    await t.pump();
    expect(textoDe(t, comp), 'TRX12', reason: 'el ";" no entra');
    await t.tap(botonConfirmar);
    await t.pumpAndSettle();
    expect(cuerpo(patches(e).single), {
      'cobro': {'monto': 31, 'metodo': 'transferencia', 'comprobante': 'TRX12'},
    });
    await finalizar(t, e);
  });

  testWidgets('W22 (RF-44): crédito sin abono -> PATCH sin cobro', (t) async {
    final (e, _) = await abrirApp(t, b: BackendCobro(tipo: 'credito'));
    await abrirDetalle(t);
    await abrirDialogoDe(t, 'Confirmar entrega');
    expect(find.byKey(const ValueKey('campo-monto')), findsNothing, reason: 'abono apagado por defecto');
    await t.tap(botonConfirmar);
    await t.pumpAndSettle();
    expect(cuerpo(patches(e).single), isEmpty);
    expect(find.text('Entrega confirmada.'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('W22 (RF-40): crédito con abono de 30 -> cobro {monto: 30, metodo}', (t) async {
    final (e, _) = await abrirApp(t, b: BackendCobro(tipo: 'credito'));
    await abrirDetalle(t);
    await abrirDialogoDe(t, 'Confirmar entrega');
    await t.tap(find.text('Registrar abono ahora'));
    await t.pumpAndSettle();
    expect(find.text(r'Hasta $31,00 (pendiente de este pedido)'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('campo-monto')), '30');
    await t.tap(botonConfirmar);
    await t.pumpAndSettle();
    expect(cuerpo(patches(e).single), {
      'cobro': {'monto': 30, 'metodo': 'efectivo'},
    });
    expect(find.text(r'Entrega confirmada y cobro de $30,00 registrado.'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('W23 (RF-42): crédito con monto mayor que el total -> error en línea, sin petición', (t) async {
    final (e, _) = await abrirApp(t, b: BackendCobro(tipo: 'credito'));
    await abrirDetalle(t);
    await abrirDialogoDe(t, 'Confirmar entrega');
    await t.tap(find.text('Registrar abono ahora'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('campo-monto')), '31,01');
    await t.tap(botonConfirmar);
    await t.pumpAndSettle();
    expect(find.text(r'No puede superar $31,00.'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('campo-monto')), '0');
    await t.tap(botonConfirmar);
    await t.pumpAndSettle();
    expect(find.text('Ingrese un monto válido.'), findsOneWidget);
    expect(patches(e), isEmpty);
    await finalizar(t, e);
  });

  testWidgets('W24 (TP-06): 409 ABONO_EXCEDE_SALDO -> mensaje y el diálogo sigue abierto con lo escrito', (t) async {
    final b = BackendCobro(tipo: 'credito')
      ..patch = () => errResp(409, 'ABONO_EXCEDE_SALDO', 'El abono supera el saldo pendiente del pedido.');
    final (e, _) = await abrirApp(t, b: b);
    await abrirDetalle(t);
    await abrirDialogoDe(t, 'Confirmar entrega');
    await t.tap(find.text('Registrar abono ahora'));
    await t.pumpAndSettle();
    final monto = find.byKey(const ValueKey('campo-monto'));
    await t.enterText(monto, '20');
    await t.tap(botonConfirmar);
    await t.pumpAndSettle();

    expect(patches(e), hasLength(1));
    expect(find.text('El monto supera lo pendiente de este pedido.'), findsOneWidget);
    expect(find.text('¿Confirmar la entrega?'), findsOneWidget, reason: 'el diálogo sigue abierto');
    expect(textoDe(t, monto), '20');
    expect(e.servidor.a('/repartidor/ruta-hoy').length, 1, reason: 'no recarga la lista');
    await finalizar(t, e);
  });

  testWidgets('W25 (RF-41): entregado a crédito: "Cobrado", lo pendiente de este pedido y la lista de pagos', (t) async {
    final b = BackendCobro(tipo: 'credito', cobrado: 30, pagos: [
      {'numero': 'PAG-000041', 'tipo': 'abono', 'monto': 30, 'metodo': 'transferencia', 'fecha_pago': '2026-12-03'},
    ])..entregada = true;
    final (e, _) = await abrirApp(t, b: b);
    await abrirDetalle(t);
    await verEnDetalle(t, find.text('PAG-000041'));
    expect(find.text(r'Cobrado: $30,00'), findsOneWidget);
    expect(find.text(r'Pendiente de este pedido: $1,00'), findsOneWidget);
    expect(find.text('Transferencia'), findsOneWidget);
    expect(find.text(r'$30,00'), findsOneWidget);
    expect(find.textContaining(sinDatosTienda), findsNothing);
    await finalizar(t, e);
  });

  testWidgets('entregado al contado: "Cobrado" y su pago, sin "Pendiente"', (t) async {
    final b = BackendCobro(cobrado: 31, pagos: [
      {'numero': 'PAG-000042', 'tipo': 'contado', 'monto': 31, 'metodo': 'efectivo', 'fecha_pago': '2026-12-03'},
    ])..entregada = true;
    final (e, _) = await abrirApp(t, b: b);
    await abrirDetalle(t);
    await verEnDetalle(t, find.text('PAG-000042'));
    expect(find.text(r'Cobrado: $31,00'), findsOneWidget);
    expect(find.textContaining('Pendiente'), findsNothing);
    expect(find.text('Efectivo'), findsOneWidget);
    await finalizar(t, e);
  });

  testWidgets('W27: "1a2,5x05" en el monto deja "12,50"; Transferencia sin comprobante: error sin petición', (t) async {
    final (e, _) = await abrirApp(t, b: BackendCobro(tipo: 'credito'));
    await abrirDetalle(t);
    await abrirDialogoDe(t, 'Confirmar entrega');
    await t.tap(find.text('Registrar abono ahora'));
    await t.pumpAndSettle();
    final monto = find.byKey(const ValueKey('campo-monto'));
    await teclear(t, monto, '1a2,5x05');
    expect(textoDe(t, monto), '12,50');

    await t.tap(find.text('Transferencia'));
    await t.pumpAndSettle();
    await t.tap(botonConfirmar);
    await t.pumpAndSettle();
    expect(find.text('Indique el número de comprobante de la transferencia.'), findsOneWidget);
    expect(patches(e), isEmpty);
    await finalizar(t, e);
  });

  testWidgets('letra al 200 % en 360x640: diálogo al contado con transferencia sin desbordes', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final (e, _) = await abrirApp(t, b: BackendCobro(), w: 360, h: 640);
    await abrirDetalle(t);
    expect(t.takeException(), isNull);
    await verEnDetalle(t, find.text('Cobro'));
    expect(t.takeException(), isNull);
    await abrirDialogoDe(t, 'Confirmar entrega y cobro');
    // Con letra grande el diálogo se desplaza: se lleva el chip a la vista.
    await t.ensureVisible(find.text('Transferencia'));
    await t.pumpAndSettle();
    await t.tap(find.text('Transferencia'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final comp = find.byKey(const ValueKey('campo-comprobante'));
    await t.ensureVisible(comp);
    await t.pumpAndSettle();
    expect(comp, findsOneWidget);
    expect(t.takeException(), isNull);
    await t.ensureVisible(find.text('Cancelar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(patches(e), isEmpty);
    await finalizar(t, e);
  });
}
