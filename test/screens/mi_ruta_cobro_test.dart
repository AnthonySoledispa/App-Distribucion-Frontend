import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/widgets/tarjeta_entrega.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/entregas_json.dart';
import '../fakes/montar.dart';
import 'mi_ruta_pantalla_test.dart' show conRuta, conSesion;

// W26 (M6, RF-39, D14, RNF-05): Mi ruta muestra "Cobrado hoy" del backend y el
// chip "Contado" o "Crédito" junto al total de cada pedido; sin saldo, límite
// ni crédito de la tienda; 360x640 con letra grande sin desbordes.

RutaDeHoy rutaMixta({double cobradoHoy = 45.5, String? nombreLargo}) {
  final contado = entregaJson(id: 1);
  final credito = entregaJson(id: 2, total: 31)..['tipo_pago'] = 'credito';
  final entregado = entregaJson(id: 3, estado: 'entregado', entregadoEn: '2026-12-03T15:30:00.000Z')
    ..['tipo_pago'] = 'credito';
  if (nombreLargo != null) {
    contado['cliente_nombre'] = nombreLargo;
    contado['total'] = 123456.78;
  }
  final j = rutaHoyJson(entregas: [contado, credito, entregado]);
  j['resumen'] = <String, dynamic>{...(j['resumen'] as Map), 'cobrado_hoy': cobradoHoy};
  return RutaDeHoy.fromJson(j);
}

final sinDatosTienda = RegExp('saldo|l[ií]mite|disponible', caseSensitive: false);

void main() {
  testWidgets('W26: "Cobrado hoy" del backend y chips Contado/Crédito junto al total', (t) async {
    final e = await conSesion(t, entregas: conRuta(() => rutaMixta()), h: 1400);
    await t.pump();

    expect(find.text('1 de 3 entregadas'), findsOneWidget);
    expect(find.text(r'Cobrado hoy: $45,50'), findsOneWidget);

    Finder chipDe(int id, String texto) => find.descendant(
          of: find.byKey(ValueKey('entrega-$id')),
          matching: find.byKey(ValueKey('forma-pago-$texto')),
        );
    expect(chipDe(1, 'Contado'), findsOneWidget);
    expect(chipDe(2, 'Crédito'), findsOneWidget);
    expect(chipDe(3, 'Crédito'), findsOneWidget);
    expect(find.byType(ChipFormaPago), findsNWidgets(3));
    // El chip está en la misma fila que el total.
    final total = find.descendant(of: find.byKey(const ValueKey('entrega-2')), matching: find.text(r'$31,00'));
    expect((t.getCenter(total).dy - t.getCenter(chipDe(2, 'Crédito')).dy).abs(), lessThan(12));

    expect(find.textContaining(sinDatosTienda), findsNothing);
    await finalizar(t, e);
  });

  testWidgets('W26: el lector de pantalla también oye la forma de pago', (t) async {
    final e = await conSesion(t, entregas: conRuta(() => rutaMixta()), h: 1400);
    await t.pump();
    String etiqueta(int id) => t
        .getSemantics(find.ancestor(of: find.byKey(ValueKey('entrega-$id')), matching: find.byType(Semantics)).first)
        .label;
    expect(etiqueta(1), endsWith(r'Total $25,50, Contado'));
    expect(etiqueta(2), endsWith(r'Total $31,00, Crédito'));
    await finalizar(t, e);
  });

  testWidgets('W26: sin forma de pago en la respuesta no se muestra chip', (t) async {
    final sinTipo = entregaJson(id: 5)..remove('tipo_pago');
    final e = await conSesion(t, entregas: conRuta(() => RutaDeHoy.fromJson(rutaHoyJson(entregas: [sinTipo]))));
    await t.pump();
    expect(find.byType(ChipFormaPago), findsNothing);
    await finalizar(t, e);
  });

  testWidgets('W26 (RNF-05): 360x640 con letra al 200 % y nombre largo: sin desbordes', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final ruta = rutaMixta(
      cobradoHoy: 123456.78,
      nombreLargo: 'Comercial y Distribuidora La Gran Esperanza del Norte Hermanos Zambrano',
    );
    final e = await conSesion(t, entregas: conRuta(() => ruta), w: 360, h: 640);
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.text(r'Cobrado hoy: $123.456,78'), findsOneWidget);
    // Se recorre la lista hasta el final: ninguna tarjeta se desborda.
    await t.scrollUntilVisible(find.byKey(const ValueKey('entrega-3')), 200, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await finalizar(t, e);
  });
}
