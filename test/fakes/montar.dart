import 'package:distrigo_repartidor/app.dart';
import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/sesion_controlador.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'entorno.dart';
import 'entregas_falsas.dart';
import 'entregas_json.dart';

/// Servicio de entregas por defecto: responde al instante con la ruta vacía.
EntregasFalsas entregasVacias() =>
    EntregasFalsas()..respuestaRuta = () => RutaDeHoy.fromJson(rutaHoyJson(entregas: []));

/// Monta la app completa con el controlador de [e] (sin llamar a iniciar()).
/// [entregas] por defecto es [entregasVacias]; para usar el backend simulado
/// de [e] pase `EntregasServicio(e.api)`.
Future<void> montarApp(
  WidgetTester tester,
  Entorno e, {
  EntregasServicio? entregas,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SesionControlador>.value(value: e.controlador),
        Provider<EntregasServicio>.value(value: entregas ?? entregasVacias()),
      ],
      child: const DistriGoApp(),
    ),
  );
}

/// Desmonta y libera temporizadores para que la prueba termine limpia.
Future<void> finalizar(WidgetTester tester, Entorno e) async {
  await tester.pumpWidget(const SizedBox());
  e.controlador.dispose();
}

Future<void> escribirLogin(
  WidgetTester tester, {
  String correo = 'rosa@distrigo.test',
  String contrasena = 'clave-secreta',
}) async {
  await tester.enterText(find.byType(TextFormField).at(0), correo);
  await tester.enterText(find.byType(TextFormField).at(1), contrasena);
}
