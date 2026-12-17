// Modulo 8: pestañas, entrega actual, mapa (paradas), "Cómo llegar", historial y sueldo.
import 'package:distrigo_repartidor/app.dart';
import 'package:distrigo_repartidor/models/api_error.dart';
import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/models/repartidor.dart';
import 'package:distrigo_repartidor/screens/historial_pestana.dart';
import 'package:distrigo_repartidor/screens/mapa_pestana.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/navegacion.dart';
import 'package:distrigo_repartidor/services/repartidor_servicio.dart';
import 'package:distrigo_repartidor/services/sesion_controlador.dart';
import 'package:distrigo_repartidor/services/ubicacion_servicio.dart';
import 'package:distrigo_repartidor/widgets/boton_como_llegar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../fakes/entorno.dart';
import '../fakes/entregas_json.dart';
import '../fakes/montar.dart';
import '../fakes/respuestas.dart';
import 'login_pantalla_test.dart' show tamanoTelefono;

Map<String, dynamic> conUbicacion(Map<String, dynamic> j, double lat, double lng) =>
    j..addAll({'latitud': lat, 'longitud': lng});

Map<String, dynamic> sueldoJson({String? tipo = 'diario', double? monto = 15}) => {
  'sueldo_tipo': tipo,
  'sueldo_monto': monto,
  'pendiente': {'dias': 2, 'monto': 30, 'desde': '2026-12-08', 'hasta': '2026-12-09'},
  'mes': {'desde': '2026-12-01', 'hasta': '2026-12-11', 'dias_trabajados': 6, 'devengado': 90, 'pagado': 60},
  'pagos': [
    {
      'numero': 'PR-000001',
      'periodo_desde': '2026-12-01',
      'periodo_hasta': '2026-12-05',
      'monto': 60,
      'metodo': 'efectivo',
      'fecha_pago': '2026-12-06',
    },
  ],
};

Map<String, dynamic> historialJson() => {
  'desde': '2026-12-05',
  'hasta': '2026-12-11',
  'items': [
    {
      'pedido_id': 21,
      'numero': 'PED-000021',
      'cliente_nombre': 'Tienda Gemita',
      'direccion': 'Calle 1',
      'ruta_nombre': 'Ruta Norte',
      'tipo_pago': 'contado',
      'total': 40.5,
      'cobrado': 40.5,
      'metodo': 'transferencia',
      'entregado_en': '2026-12-10T15:30:00.000Z',
    },
    {
      'pedido_id': 22,
      'numero': 'PED-000022',
      'cliente_nombre': 'Tienda Pepe',
      'direccion': null,
      'ruta_nombre': null,
      'tipo_pago': 'credito',
      'total': 10,
      'cobrado': 0,
      'metodo': null,
      'entregado_en': '2026-12-09T14:00:00.000Z',
    },
  ],
  'resumen': {'entregas': 2, 'total': 50.5, 'contado': 40.5, 'credito': 10, 'cobrado': 40.5},
};

/// Monta la app con sesión iniciada y un backend simulado para ruta, historial y sueldo.
Future<Entorno> montar(
  WidgetTester t, {
  List<Map<String, dynamic>>? entregas,
  Map<String, dynamic>? sueldo,
  double h = 1400,
}) async {
  tamanoTelefono(t, w: 390, h: h);
  final e = Entorno(
    responder: (p) async {
      final r = p.url.path;
      if (r.endsWith('/auth/login')) return loginOk();
      if (r.endsWith('/repartidor/ruta-hoy')) return okResp(rutaHoyJson(entregas: entregas));
      if (r.endsWith('/repartidor/historial')) return okResp(historialJson());
      if (r.endsWith('/repartidor/sueldo')) return okResp(sueldo ?? sueldoJson());
      return okResp({'mensaje': 'ok'});
    },
  );
  await e.controlador.iniciarSesion('rosa@distrigo.test', 'x');
  await t.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SesionControlador>.value(value: e.controlador),
        Provider<EntregasServicio>.value(value: EntregasServicio(e.api)),
        Provider<RepartidorServicio>.value(value: RepartidorServicio(e.api)),
      ],
      child: const DistriGoApp(),
    ),
  );
  await t.pumpAndSettle();
  return e;
}

List<http.Request> pedidos(Entorno e, String ruta) => e.servidor.a(ruta).toList();

void main() {
  group('modelos', () {
    test('M8-A01: EntregaResumen y NotaEntrega leen la ubicación de la tienda (o null)', () {
      final con = EntregaResumen.fromJson(conUbicacion(entregaJson(id: 1), -0.6953, -80.0936));
      expect(con.latitud, -0.6953);
      expect(con.longitud, -80.0936);
      expect(con.tieneUbicacion, isTrue);
      final sin = EntregaResumen.fromJson(entregaJson(id: 2));
      expect(sin.tieneUbicacion, isFalse);
      expect(sin.latitud, isNull);
    });

    test('M8-A02: MiSueldo e HistorialEntregas se leen del JSON del backend', () {
      final s = MiSueldo.fromJson(sueldoJson());
      expect(s.configurado, isTrue);
      expect(s.montoPendiente, 30);
      expect(s.diasPendientes, 2);
      expect(s.pagos.single.numero, 'PR-000001');
      expect(MiSueldo.fromJson(sueldoJson(tipo: null, monto: null)).configurado, isFalse);

      final h = HistorialEntregas.fromJson(historialJson());
      expect(h.items, hasLength(2));
      expect(h.items.first.entregadoEn, DateTime.utc(2026, 12, 10, 15, 30));
      expect(h.items.last.metodo, isNull);
      expect(h.cobrado, 40.5);
    });

    test('M8-A03: respuesta mal formada -> ApiError RESPUESTA_INVALIDA', () async {
      final e = Entorno(responder: (_) async => okResp({'pendiente': 'x'}));
      await expectLater(
        RepartidorServicio(e.api).sueldo(),
        throwsA(isA<ApiError>().having((x) => x.codigo, 'codigo', 'RESPUESTA_INVALIDA')),
      );
      e.controlador.dispose();
    });
  });

  group('utilidades', () {
    test('M8-A04: enlace de "Cómo llegar" a Google Maps con coordenadas o con la dirección', () {
      final u = Navegacion.enlaceComoLlegar(-0.6953, -80.0936);
      expect(u.host, 'www.google.com');
      expect(u.path, '/maps/dir/');
      expect(u.queryParameters, {'api': '1', 'destination': '-0.6953,-80.0936', 'travelmode': 'driving'});

      expect(BotonComoLlegar.enlace(latitud: 1, longitud: 2, direccion: 'X')!.path, '/maps/dir/');
      expect(BotonComoLlegar.enlace(direccion: ' Av. Amazonas ')!.queryParameters['query'], 'Av. Amazonas');
      expect(BotonComoLlegar.enlace(direccion: '  '), isNull);
      expect(BotonComoLlegar.enlace(), isNull);
    });

    test('M8-A05: paradas numeradas en el orden de la lista; la actual es la primera pendiente', () {
      final lista = [
        EntregaResumen.fromJson(conUbicacion(
          entregaJson(id: 1, estado: 'entregado', entregadoEn: '2026-12-03T15:00:00.000Z'), -0.69, -80.09)),
        EntregaResumen.fromJson(entregaJson(id: 2)), // sin ubicación: no va al mapa, pero cuenta el número
        EntregaResumen.fromJson(conUbicacion(entregaJson(id: 3), -0.70, -80.10)),
      ];
      final p = MapaPestana.paradas(lista);
      expect(p.map((x) => x.numero), [1, 3]);
      expect(p.first.entregada, isTrue);
      expect(MapaPestana.entregaActual(lista)!.pedidoId, 2);
      expect(p.any((x) => x.destacada), isFalse, reason: 'la actual (2) no tiene ubicación');
    });

    test('M8-A06: día del negocio (UTC-5) y texto de distancia', () {
      expect(HistorialPestana.diaNegocio(DateTime.utc(2026, 12, 11, 3)), '2026-12-10');
      expect(HistorialPestana.diaNegocio(DateTime.utc(2026, 12, 11, 12), restar: 6), '2026-12-05');
      expect(UbicacionServicio.textoDistancia(850.4), '850 m');
      expect(UbicacionServicio.textoDistancia(2140), '2,1 km');
      expect(UbicacionServicio.metros(const LatLng(0, 0), const LatLng(0, 0.01)), closeTo(1113, 5));
    });
  });

  group('pantallas', () {
    testWidgets('M8-W01: pestañas, "Entrega actual" con "Cómo llegar" y lista "Siguientes"', (t) async {
      final e = await montar(t);
      for (final p in ['Pedidos', 'Mapa', 'Historial', 'Perfil']) {
        expect(find.descendant(of: find.byType(NavigationBar), matching: find.text(p)), findsOneWidget);
      }
      expect(find.text('Entrega actual'), findsOneWidget);
      expect(find.text('Siguientes'), findsOneWidget);
      expect(find.text('Ver entrega'), findsOneWidget);
      // La actual es la 10 (primera pendiente): su tarjeta está dentro del recuadro resaltado.
      expect(
        find.descendant(
          of: find.ancestor(of: find.text('Entrega actual'), matching: find.byType(Container)).first,
          matching: find.byKey(const ValueKey('entrega-10')),
        ),
        findsOneWidget,
      );
      // Sin app de mapas en la prueba: avisa en vez de fallar.
      await t.tap(find.text('Cómo llegar'));
      // El canal de la plataforma responde fuera del reloj falso de la prueba.
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pumpAndSettle();
      expect(find.text('No se pudo abrir Google Maps.'), findsOneWidget);
      await finalizar(t, e);
    });

    testWidgets('M8-W02: todas entregadas -> sin "Entrega actual"', (t) async {
      final e = await montar(t, entregas: [
        entregaJson(id: 5, estado: 'entregado', entregadoEn: '2026-12-03T15:00:00.000Z'),
      ]);
      expect(find.text('Entrega actual'), findsNothing);
      expect(find.text('Siguientes'), findsNothing);
      await finalizar(t, e);
    });

    testWidgets('M8-W03: Perfil muestra "Mi sueldo", lo pendiente y los pagos recibidos', (t) async {
      final e = await montar(t, h: 1600);
      await t.tap(find.text('Perfil'));
      await t.pumpAndSettle();
      expect(find.text('Mi sueldo'), findsOneWidget);
      expect(find.text(r'$15,00 por día'), findsOneWidget);
      expect(find.text(r'$30,00'), findsOneWidget);
      expect(find.text('2 días con ruta sin pagar (08/12/2026 al 09/12/2026)'), findsOneWidget);
      expect(find.text(r'$60,00 · Efectivo'), findsOneWidget);
      expect(find.textContaining('PR-000001'), findsOneWidget);
      expect(find.text('Cerrar sesión'), findsOneWidget);
      expect(pedidos(e, '/repartidor/sueldo'), hasLength(1));
      // Volver a Pedidos y otra vez a Perfil no vuelve a pedir el sueldo (la pestaña se conserva).
      await t.tap(find.text('Pedidos'));
      await t.pumpAndSettle();
      await t.tap(find.text('Perfil'));
      await t.pumpAndSettle();
      expect(pedidos(e, '/repartidor/sueldo'), hasLength(1));
      await finalizar(t, e);
    });

    testWidgets('M8-W04: sin sueldo configurado lo dice', (t) async {
      final e = await montar(t, sueldo: sueldoJson(tipo: null, monto: null));
      await t.tap(find.text('Perfil'));
      await t.pumpAndSettle();
      expect(find.text('Sin sueldo configurado'), findsOneWidget);
      expect(find.text('El administrador todavía no configura su sueldo.'), findsOneWidget);
      expect(find.textContaining('sin pagar'), findsNothing);
      await finalizar(t, e);
    });

    testWidgets('M8-W05: Historial pide los últimos 7 días y muestra entregas y totales', (t) async {
      final e = await montar(t);
      await t.tap(find.text('Historial'));
      await t.pumpAndSettle();
      final q = pedidos(e, '/repartidor/historial').single.url.queryParameters;
      expect(q.keys, containsAll(['desde', 'hasta']));
      expect(find.text('2 entregas'), findsOneWidget);
      expect(find.text('Tienda Gemita'), findsOneWidget);
      expect(find.text(r'Contado · Cobró $40,50 · Transferencia'), findsOneWidget);
      expect(find.text('Crédito · Sin cobro'), findsOneWidget);

      await t.tap(find.text('Hoy'));
      await t.pumpAndSettle();
      final q2 = pedidos(e, '/repartidor/historial').last.url.queryParameters;
      expect(q2['desde'], q2['hasta'], reason: '"Hoy" pide un solo día');
      await finalizar(t, e);
    });
  });
}
