import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/entregas_json.dart';
import '../fakes/montar.dart';
import 'mi_ruta_pantalla_test.dart' show conRuta, conSesion;

// M6 (D14): "Cobrado hoy" en Mi ruta sale del resumen del backend; la app no
// suma montos ni muestra saldo, límite o crédito de la tienda.
RutaDeHoy rutaCon(double cobrado) {
  final j = rutaHoyJson();
  j['resumen'] = <String, dynamic>{...(j['resumen'] as Map), 'cobrado_hoy': cobrado};
  return RutaDeHoy.fromJson(j);
}

void main() {
  testWidgets('Mi ruta muestra "Cobrado hoy" con el dato del backend y nada de saldo', (t) async {
    final e = await conSesion(t, entregas: conRuta(() => rutaCon(1234.5)), h: 1400);
    await t.pump();
    expect(find.text('1 de 3 entregadas'), findsOneWidget);
    expect(find.text(r'Cobrado hoy: $1.234,50'), findsOneWidget);
    expect(find.textContaining(RegExp('saldo|l[ií]mite|cr[eé]dito', caseSensitive: false)), findsNothing);
    await finalizar(t, e);
  });

  testWidgets(r'sin cobrado_hoy en la respuesta muestra $0,00', (t) async {
    final e = await conSesion(t, entregas: conRuta(() => RutaDeHoy.fromJson(rutaHoyJson())), h: 1400);
    await t.pump();
    expect(find.text(r'Cobrado hoy: $0,00'), findsOneWidget);
    await finalizar(t, e);
  });
}
