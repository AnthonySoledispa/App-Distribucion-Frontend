import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'config/config_api.dart';
import 'services/almacen_sesion.dart';
import 'services/api_cliente.dart';
import 'services/auth_servicio.dart';
import 'services/avisos_controlador.dart';
import 'services/dispositivo_servicio.dart';
import 'services/entregas_servicio.dart';
import 'services/notificaciones_firebase.dart';
import 'services/repartidor_servicio.dart';
import 'services/sesion_controlador.dart';
import 'services/ubicacion_servicio.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  late final SesionControlador sesion;
  final api = ApiCliente(
    cliente: http.Client(),
    baseUrl: apiUrl,
    tokenProvider: () => sesion.token,
    tiempoMaximo: tiempoMaximo,
  );
  sesion = SesionControlador(
    api: api,
    auth: AuthServicio(api),
    almacen: AlmacenSesionSeguro(),
  )..iniciar();

  // Plan Firebase: avisos push (solo Android con google-services.json; en web y Windows no hace nada).
  final avisos = AvisosControlador(
    sesion: sesion,
    notificaciones: NotificacionesFirebase(),
    dispositivo: DispositivoServicio(api),
  );
  sesion.antesDeCerrarSesion = avisos.antesDeCerrarSesion;
  avisos.iniciar();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SesionControlador>.value(value: sesion),
        ChangeNotifierProvider<AvisosControlador>.value(value: avisos),
        // Usa el mismo ApiCliente: un 401 de sesión inválida lo resuelve SesionControlador.
        Provider<EntregasServicio>.value(value: EntregasServicio(api)),
        // Modulo 8: historial y sueldo del repartidor, y GPS del telefono (opcional).
        Provider<RepartidorServicio>.value(value: RepartidorServicio(api)),
        Provider<UbicacionServicio>.value(value: const UbicacionServicio()),
      ],
      child: const DistriGoApp(),
    ),
  );
}
