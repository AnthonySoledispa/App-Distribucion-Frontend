import 'package:distrigo_repartidor/app.dart';
import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/services/avisos_controlador.dart';
import 'package:distrigo_repartidor/services/dispositivo_servicio.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/sesion_controlador.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../fakes/entorno.dart';
import '../fakes/entregas_falsas.dart';
import '../fakes/entregas_json.dart';
import '../fakes/notificaciones_falsas.dart';
import '../fakes/respuestas.dart';
import 'login_pantalla_test.dart' show tamanoTelefono;

/// App completa con sesión iniciada, ruta vacía y el controlador de avisos (como main.dart).
class AppConAvisos {
  late Entorno e;
  late NotificacionesFalsas notif;
  late AvisosControlador avisos;
  late EntregasFalsas entregas;

  Future<void> montar(WidgetTester t, {bool permiso = true}) async {
    tamanoTelefono(t);
    e = Entorno(
      responder: (p) async => p.url.path.endsWith('login') ? loginOk() : okResp({'registrado': true, 'mensaje': 'ok'}),
    );
    notif = NotificacionesFalsas(permiso: permiso);
    avisos = AvisosControlador(sesion: e.controlador, notificaciones: notif, dispositivo: DispositivoServicio(e.api));
    e.controlador.antesDeCerrarSesion = avisos.antesDeCerrarSesion;
    entregas = EntregasFalsas()..respuestaRuta = () => RutaDeHoy.fromJson(rutaHoyJson(entregas: []));
    await t.runAsync(avisos.iniciar);
    await e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SesionControlador>.value(value: e.controlador),
          ChangeNotifierProvider<AvisosControlador>.value(value: avisos),
          Provider<EntregasServicio>.value(value: entregas),
        ],
        child: const DistriGoApp(),
      ),
    );
    await t.pump();
  }

  Future<void> finalizar(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    avisos.dispose();
    e.controlador.dispose();
    await t.runAsync(notif.cerrar);
  }
}

void main() {
  testWidgets('W31: aviso con la app abierta -> SnackBar con el texto y la lista se recarga', (t) async {
    final a = AppConAvisos();
    await a.montar(t);
    expect(find.text('Mi ruta de hoy'), findsOneWidget);
    final antes = a.entregas.llamadasRuta;

    a.notif.llegaConAppAbierta(avisoDespacho);
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));

    expect(find.text('Nuevo pedido para hoy: PED-000123 · Tienda Don Lucho · Ruta Centro'), findsOneWidget);
    expect(a.entregas.llamadasRuta, antes + 1);
    // No lleva montos.
    expect(find.textContaining(r'$'), findsNothing);
    await t.pump(const Duration(seconds: 7)); // se va el SnackBar
    await a.finalizar(t);
  });

  testWidgets('W32: tocar el aviso con otra pantalla encima vuelve a "Mi ruta de hoy" y recarga', (t) async {
    final a = AppConAvisos();
    await a.montar(t);
    final contexto = t.element(find.text('Mi ruta de hoy'));
    Navigator.of(contexto).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Pantalla encima'))));
    await t.pumpAndSettle();
    expect(find.text('Pantalla encima'), findsOneWidget);
    final antes = a.entregas.llamadasRuta;

    a.notif.tocarAviso(avisoDespacho);
    await t.pumpAndSettle();

    expect(find.text('Pantalla encima'), findsNothing);
    expect(find.text('Mi ruta de hoy'), findsOneWidget);
    expect(a.entregas.llamadasRuta, antes + 1);
    await a.finalizar(t);
  });

  testWidgets('W33: permiso de notificaciones negado -> la app funciona igual y no muestra errores', (t) async {
    final a = AppConAvisos();
    await a.montar(t, permiso: false);
    await t.runAsync(() => a.avisos.registroEnCurso);
    await t.pump();
    expect(a.notif.vecesPermiso, 1);
    expect(find.text('Mi ruta de hoy'), findsOneWidget);
    expect(find.text('Hola, Rosa Pérez'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await a.finalizar(t);
  });
}
