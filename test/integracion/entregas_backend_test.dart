@Tags(['integracion'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:distrigo_repartidor/models/api_error.dart';
import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/models/foto_comprobante.dart';
import 'package:distrigo_repartidor/services/api_cliente.dart';
import 'package:distrigo_repartidor/services/auth_servicio.dart';
import 'package:distrigo_repartidor/services/dispositivo_servicio.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/mensajes.dart';
import 'package:distrigo_repartidor/services/ruta_controlador.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'credenciales_prueba.dart';

/// Módulos 5 y 6 contra el backend real (I06 a I10 y TP-05 punta a punta).
///
/// QUÉ CREA (todo por la API, con el administrador de prueba, y con nombres
/// que empiezan por "E2E Flutter" más una marca de tiempo):
///   unidad de medida, categoría, producto con stock inicial 5 (y su movimiento
///   de entrada), ruta, tienda en esa ruta, asignación de HOY de esa ruta al
///   repartidor de prueba, un pedido de 2 unidades y su despacho (movimiento de
///   salida). La prueba confirma la entrega desde el servicio de la app.
///   I10 (M6) crea además un pedido AL CONTADO de 1 unidad en la misma tienda,
///   lo despacha y lo confirma con su cobro por el total (registra un pago de
///   tipo contado).
///   I11 (plan R2) crea otro pedido AL CONTADO de 1 unidad, lo despacha y lo
///   confirma por transferencia con una foto del comprobante. Para eso levanta
///   un R2 SIMULADO (servidor HTTP local en un puerto libre) y un segundo backend
///   en el puerto 3122 apuntado a él (`R2_ENDPOINT`), con la misma base. Al
///   terminar detiene los dos. El registro del archivo lo borra la limpieza.
///   No crea usuarios: usa el administrador y el repartidor de prueba.
///
/// CÓMO LO LIMPIA: al final ejecuta el script del backend
/// `node scripts/limpiar-datos-e2e.js` (el mismo que usa el panel), que en una
/// sola transacción borra pagos, movimientos, estados, detalle y pedidos de tiendas
/// "E2E ", asignaciones de rutas "E2E ", tiendas, rutas, productos,
/// categorías y unidades "E2E ". Después comprueba por la API que el pedido y
/// la ruta ya no existen. Si una prueba falla a mitad, la limpieza corre igual
/// (tearDownAll). Las sesiones de login se cierran con logout.
void main() {
  final c = CredencialesPrueba.cargar();
  final marca = 'E2E Flutter ${DateTime.now().millisecondsSinceEpoch}';

  late http.Client cliente;
  late bool backendVivo;
  String? tokenAdmin;
  String? tokenRep;
  late ApiCliente apiAdmin;
  late ApiCliente apiRep;
  late EntregasServicio entregas;
  late AuthServicio authRep;
  int? repartidorId;

  // Ids creados (para comprobar la limpieza).
  int? pedidoId;
  int? rutaId;
  int? tiendaId;
  int? productoId;
  int? pedidoContadoId;
  var limpio = false;

  Future<dynamic> admin(String metodo, String ruta, [Map<String, dynamic>? cuerpo]) =>
      apiAdmin.solicitar(metodo, ruta, cuerpo: cuerpo);

  Future<String> limpiar() async {
    final r = await Process.run(
      'node',
      ['scripts/limpiar-datos-e2e.js'],
      workingDirectory: '../App_DistriGo_Backen',
      runInShell: true,
    );
    if (r.exitCode != 0) {
      throw StateError('La limpieza E2E terminó con código ${r.exitCode}: ${r.stderr}');
    }
    limpio = true;
    return '${r.stdout}'.trim(); // Solo conteos por tabla.
  }

  setUpAll(() async {
    cliente = http.Client();
    try {
      final r = await cliente.get(Uri.parse('${c.base}/salud')).timeout(const Duration(seconds: 5));
      backendVivo = r.statusCode == 200;
    } catch (_) {
      backendVivo = false;
    }
    apiAdmin = ApiCliente(cliente: cliente, baseUrl: c.base, tokenProvider: () => tokenAdmin);
    apiRep = ApiCliente(cliente: cliente, baseUrl: c.base, tokenProvider: () => tokenRep);
    entregas = EntregasServicio(apiRep);
    authRep = AuthServicio(apiRep);
    if (!backendVivo || !c.hayAdmin || !c.hayRepartidor) return;

    final a = await apiAdmin.solicitar(
      'POST',
      '/auth/login',
      cuerpo: {'correo': c.admCorreo, 'contrasena': c.admClave, 'cliente': 'web'},
      autenticado: false,
    );
    tokenAdmin = (a as Map)['token'] as String;
    final s = await authRep.login(c.repCorreo!, c.repClave!);
    tokenRep = s.token;
    repartidorId = s.usuario.id;
  });

  tearDownAll(() async {
    try {
      // Si una prueba falló antes de limpiar, se limpia igual.
      if (backendVivo && !limpio && tokenAdmin != null) await limpiar();
    } finally {
      for (final api in [apiRep, apiAdmin]) {
        try {
          await api.solicitar('POST', '/auth/logout');
        } catch (_) {}
      }
      cliente.close();
    }
  });

  bool omitir() {
    if (!backendVivo) {
      markTestSkipped('El backend no responde en /salud.');
      return true;
    }
    if (!c.hayAdmin || !c.hayRepartidor || tokenAdmin == null || tokenRep == null) {
      markTestSkipped('Faltan credenciales de prueba (administrador y repartidor).');
      return true;
    }
    return false;
  }

  test('preparar: pedido E2E despachado HOY en una ruta asignada al repartidor', () async {
    if (omitir()) return;
    // "Hoy" lo decide el backend (zona del negocio), no el reloj de la PC.
    final hoy = (await entregas.rutaDeHoy()).fecha;
    final sufijo = '${DateTime.now().millisecondsSinceEpoch}'.substring(7);

    final unidad = await admin('POST', '/unidades-medida', {
      'nombre': '$marca Unidad',
      'abreviatura': 'f$sufijo',
      'permite_decimales': false,
    }) as Map;
    final categoria = await admin('POST', '/categorias', {
      'nombre': '$marca Categoria',
      'controla_lotes': false,
    }) as Map;
    final producto = await admin('POST', '/productos', {
      'nombre': '$marca Producto',
      'categoria_id': categoria['id'],
      'unidad_id': unidad['id'],
      'precio_venta': 7.25,
      'stock_minimo': 0,
      'stock_inicial': 5,
    }) as Map;
    final ruta = await admin('POST', '/rutas', {'nombre': '$marca Ruta'}) as Map;
    rutaId = ruta['id'] as int;
    productoId = producto['id'] as int;
    final tienda = await admin('POST', '/clientes', {
      'nombre': '$marca Tienda',
      'contacto': 'Contacto Flutter',
      'telefono': '0991234567',
      'direccion': 'Calle de Prueba 123',
      'limite_credito': 100,
      'ruta_id': rutaId,
    }) as Map;
    tiendaId = tienda['id'] as int;
    await admin('POST', '/asignaciones', {
      'ruta_id': rutaId,
      'repartidor_id': repartidorId,
      'fecha': hoy,
    });
    final pedido = await admin('POST', '/pedidos', {
      'cliente_id': tienda['id'],
      'tipo_pago': 'credito',
      'lineas': [
        {'producto_id': producto['id'], 'cantidad': 2},
      ],
    }) as Map;
    pedidoId = pedido['id'] as int;
    await admin('POST', '/pedidos/$pedidoId/despachar', {'ruta_id': rutaId, 'fecha_entrega': hoy});
  });

  test('I06 (RF-36): ruta-hoy real se lee con los modelos de la app e incluye el pedido', () async {
    if (omitir()) return;
    if (pedidoId == null) return markTestSkipped('No se preparó el pedido.');
    final r = await entregas.rutaDeHoy();
    expect(r.fecha, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    expect(r.total, r.entregas.length);
    expect(r.pendientes + r.entregadas, r.total);
    expect(r.asignaciones.map((a) => a.rutaNombre), contains('$marca Ruta'));

    final e = r.entregas.singleWhere((x) => x.pedidoId == pedidoId);
    expect(e.numero, 'PED-${pedidoId.toString().padLeft(6, '0')}');
    expect(e.notaNumero, 'NE-${pedidoId.toString().padLeft(6, '0')}');
    expect(e.clienteNombre, '$marca Tienda');
    expect(e.direccion, 'Calle de Prueba 123');
    expect(e.rutaNombre, '$marca Ruta');
    expect(e.fechaEntrega, r.fecha);
    expect(e.estado, EstadoEntrega.despachado);
    expect(e.atrasada, isFalse);
    expect(e.total, 14.5);
    expect(e.totalLineas, 1);
  });

  test('RF-38: el detalle real trae la nota completa y ningún dato de saldo o crédito', () async {
    if (omitir()) return;
    if (pedidoId == null) return markTestSkipped('No se preparó el pedido.');
    final n = await entregas.detalle(pedidoId!);
    expect(n.clienteNombre, '$marca Tienda');
    expect(n.contacto, 'Contacto Flutter');
    expect(n.telefono, '0991234567');
    expect(n.tipoPago, 'credito');
    expect(n.total, 14.5);
    expect(n.confirmable, isTrue);
    expect(n.lineas.single.productoNombre, '$marca Producto');
    expect(n.lineas.single.cantidad, 2);
    expect(n.lineas.single.precioUnitario, 7.25);
    expect(n.lineas.single.subtotal, 14.5);

    // La respuesta cruda tampoco trae saldo, límite ni crédito de la tienda.
    final crudo = await apiRep.solicitar('GET', '/repartidor/entregas/$pedidoId') as Map;
    final claves = <String>{
      ...(crudo['cabecera'] as Map).keys.cast<String>(),
      ...(crudo['cliente'] as Map).keys.cast<String>(),
    };
    expect(claves.where((k) => RegExp('saldo|credito|limite').hasMatch(k)), isEmpty);
  });

  test('I08 (D4): el contrato real de entregas/:id trae "cobro" y ninguna clave con saldo, límite o crédito', () async {
    if (omitir()) return;
    if (pedidoId == null) return markTestSkipped('No se preparó el pedido.');
    final crudo = await apiRep.solicitar('GET', '/repartidor/entregas/$pedidoId') as Map;

    // Forma del cobro que usa la app (M6).
    final cobro = crudo['cobro'] as Map;
    expect(cobro.keys.toSet(), {'tipo_pago', 'total', 'cobrado', 'por_cobrar', 'cobrable', 'metodos', 'pagos'});
    expect(cobro['metodos'], containsAll(['efectivo', 'transferencia']));

    // Se lee con los modelos de la app: pedido a crédito despachado, sin pagos.
    final n = await entregas.detalle(pedidoId!);
    expect(n.cobro, isNotNull);
    expect(n.cobro!.tipoPago, 'credito');
    expect(n.cobro!.total, 14.5);
    expect(n.cobro!.cobrado, 0);
    expect(n.cobro!.porCobrar, 14.5);
    expect(n.cobro!.pagos, isEmpty);

    // En TODA la respuesta (a cualquier profundidad) no hay claves de saldo,
    // límite ni crédito de la tienda.
    final claves = <String>[];
    void recorrer(Object? v) {
      if (v is Map) {
        for (final e in v.entries) {
          claves.add('${e.key}');
          recorrer(e.value);
        }
      } else if (v is List) {
        v.forEach(recorrer);
      }
    }

    recorrer(crudo);
    expect(claves.where((k) => RegExp('saldo|credito|limite|disponible').hasMatch(k)), isEmpty);
  });

  test('I09 (CA-02): con token de repartidor, /pagos y /cuentas-por-cobrar -> 403 ACCESO_DENEGADO', () async {
    if (omitir()) return;
    final intentos = <(String, String, Map<String, dynamic>?)>[
      ('GET', '/pagos', null),
      ('GET', '/cuentas-por-cobrar', null),
      ('POST', '/pagos', {'pedido_id': pedidoId ?? 1, 'monto': 1}),
    ];
    for (final (metodo, ruta, cuerpo) in intentos) {
      try {
        await apiRep.solicitar(metodo, ruta, cuerpo: cuerpo);
        fail('$metodo $ruta debió responder 403');
      } on ApiError catch (e) {
        expect(e.estado, 403, reason: '$metodo $ruta');
        expect(e.codigo, 'ACCESO_DENEGADO', reason: '$metodo $ruta');
      }
    }
  });

  test('I07 (CA-02): con token de repartidor, /asignaciones -> 403 ACCESO_DENEGADO', () async {
    if (omitir()) return;
    try {
      await apiRep.solicitar('GET', '/asignaciones');
      fail('Debió responder 403');
    } on ApiError catch (e) {
      expect(e.estado, 403);
      expect(e.codigo, 'ACCESO_DENEGADO');
      expect(Mensajes.deError(e), 'No tiene permiso para realizar esta acción.');
    }
  });

  test('una entrega inexistente o ajena -> 404 ENTREGA_NO_ENCONTRADA', () async {
    if (omitir()) return;
    try {
      await entregas.detalle(2147483000);
      fail('Debió responder 404');
    } on ApiError catch (e) {
      expect(e.estado, 404);
      expect(e.codigo, 'ENTREGA_NO_ENCONTRADA');
      expect(Mensajes.deError(e), 'Esta entrega ya no está asignada a usted.');
    }
  });

  test('TP-05 / CA-06 punta a punta: el repartidor confirma y el administrador ve Entregado', () async {
    if (omitir()) return;
    if (pedidoId == null) return markTestSkipped('No se preparó el pedido.');

    final n = await entregas.confirmar(pedidoId!, observacion: '  $marca recibido  ');
    expect(n.entregada, isTrue);
    expect(n.confirmable, isFalse);
    expect(n.entregadoEn, isNotNull);

    // La lista del repartidor ya lo muestra entregado.
    final r = await entregas.rutaDeHoy();
    expect(r.entregas.singleWhere((x) => x.pedidoId == pedidoId).entregada, isTrue);

    // El administrador lo ve entregado, por el repartidor, con la observación.
    final p = await admin('GET', '/pedidos/$pedidoId') as Map;
    expect(p['estado'], 'entregado');
    final ultimo = (p['historial'] as List).cast<Map>().last;
    expect(ultimo['estado_nuevo'] ?? ultimo['estado'], 'entregado');
    expect(ultimo['motivo'], '$marca recibido');
    expect(ultimo['usuario_id'], repartidorId, reason: 'lo confirmó el repartidor');

    // Confirmar otra vez -> 409 "ya estaba confirmada".
    try {
      await entregas.confirmar(pedidoId!);
      fail('Debió responder 409');
    } on ApiError catch (e) {
      expect(e.estado, 409);
      expect(e.codigo, 'ENTREGA_NO_CONFIRMABLE');
      expect(Mensajes.deError(e), 'Esta entrega ya estaba confirmada.');
    }
  });

  test('I10 (M6, RF-44): confirmar al contado con cobro por el total -> entregado con un pago contado por ese monto', () async {
    if (omitir()) return;
    if (tiendaId == null || productoId == null) return markTestSkipped('No se preparó la tienda.');
    final hoy = (await entregas.rutaDeHoy()).fecha;
    final pedido = await admin('POST', '/pedidos', {
      'cliente_id': tiendaId,
      'tipo_pago': 'contado',
      'lineas': [
        {'producto_id': productoId, 'cantidad': 1},
      ],
    }) as Map;
    pedidoContadoId = pedido['id'] as int;
    await admin('POST', '/pedidos/$pedidoContadoId/despachar', {'ruta_id': rutaId, 'fecha_entrega': hoy});

    // El total sale del pedido (la nota del repartidor), no de la tienda.
    final antes = await entregas.detalle(pedidoContadoId!);
    expect(antes.tipoPago, 'contado');
    final total = antes.total;
    expect(total, 7.25);
    expect(antes.cobro, isNotNull);
    expect(antes.cobro!.porCobrar, total);
    expect(antes.cobro!.pagos, isEmpty);

    // Confirma con el controlador de la app (como la pantalla), que recarga la
    // ruta: "Cobrado hoy" lo da el backend y sube exactamente el total.
    final ctrl = RutaControlador(servicio: entregas, observarCicloVida: false);
    addTearDown(ctrl.dispose);
    await ctrl.cargar();
    final cobradoAntes = ctrl.cobradoHoy;
    final r = await ctrl.confirmar(pedidoContadoId!, montoCobro: total, metodo: 'efectivo');
    expect(r.exito, isTrue, reason: r.mensaje);
    expect(r.montoCobrado, total);
    expect(r.mensaje, Mensajes.entregaYCobro(total));
    expect(r.nota!.entregada, isTrue);
    expect(r.nota!.cobro!.cobrado, total);
    expect(r.nota!.cobro!.porCobrar, 0);
    expect(r.nota!.cobro!.pagos.single.tipo, TipoPago.contado);
    expect(r.nota!.cobro!.pagos.single.monto, total);
    await ctrl.cargar();
    expect(ctrl.entregas.singleWhere((x) => x.pedidoId == pedidoContadoId).entregada, isTrue);
    expect((ctrl.cobradoHoy * 100).round() - (cobradoAntes * 100).round(), (total * 100).round());

    // El administrador lo ve entregado con un pago contado válido por el total,
    // cobrado por el repartidor.
    final p = await admin('GET', '/pedidos/$pedidoContadoId') as Map;
    expect(p['estado'], 'entregado');
    final pagos = ((p['cobro'] as Map)['pagos'] as List).cast<Map>();
    expect(pagos, hasLength(1));
    expect(pagos.single['tipo'], 'contado');
    expect(num.parse('${pagos.single['monto']}'), total);
    expect(pagos.single['metodo'], 'efectivo');
    expect(pagos.single['estado'], 'valido');
    expect(pagos.single['cobrado_por'], repartidorId);

    // D4: el cobro que recibe el repartidor no trae saldo, límite ni crédito de la tienda.
    final crudo = await apiRep.solicitar('GET', '/repartidor/entregas/$pedidoContadoId') as Map;
    final claves = (crudo['cobro'] as Map).keys.cast<String>();
    expect(claves.where((k) => RegExp('saldo|credito|limite').hasMatch(k)), isEmpty);
  });

  test('I11 (plan R2): transferencia con foto -> se sube a R2 (simulado), el backend la verifica y el pago queda con archivo', () async {
    if (omitir()) return;
    if (tiendaId == null || productoId == null) return markTestSkipped('No se preparó la tienda.');

    // ---- R2 simulado: PUT de la app; HEAD, GET con Range y GET de lectura del backend ----
    const bucket = 'distrigo-comprobantes-flutter';
    final objetos = <String, (Uint8List, String?)>{};
    final llamadas = <String>[];
    final r2 = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => r2.close(force: true));
    r2.listen((req) async {
      final partes = await req.fold<BytesBuilder>(BytesBuilder(), (b, d) => b..add(d));
      final llave = Uri.decodeComponent(req.uri.path.replaceFirst('/$bucket/', ''));
      llamadas.add('${req.method} $llave');
      final res = req.response;
      final o = objetos[llave];
      if (req.method == 'PUT') {
        objetos[llave] = (partes.takeBytes(), req.headers.contentType?.mimeType);
        res.statusCode = 200;
      } else if (req.method == 'DELETE') {
        objetos.remove(llave);
        res.statusCode = 204;
      } else if (o == null) {
        res.statusCode = 404;
      } else if (req.method == 'HEAD') {
        res.headers.set('content-type', o.$2 ?? 'application/octet-stream');
        res.contentLength = o.$1.length;
      } else {
        res.headers.set('content-type', o.$2 ?? 'application/octet-stream');
        final m = RegExp(r'^bytes=(\d+)-(\d+)$').firstMatch(req.headers.value('range') ?? '');
        if (m == null) {
          res.add(o.$1);
        } else {
          final desde = int.parse(m[1]!);
          final hasta = (int.parse(m[2]!) + 1).clamp(0, o.$1.length);
          res.statusCode = 206;
          res.headers.set('content-range', 'bytes $desde-${hasta - 1}/${o.$1.length}');
          res.add(o.$1.sublist(desde, hasta));
        }
      }
      await res.close();
    });

    // ---- Segundo backend (3122) con R2 apuntado al simulado; misma base y mismo .env ----
    const puerto = 3122;
    final backend = await Process.start(
      'node',
      ['src/server.js'],
      workingDirectory: '../App_DistriGo_Backen',
      environment: {
        'PUERTO': '$puerto',
        'HOST': '127.0.0.1',
        'R2_ACCOUNT_ID': '0123456789abcdef0123456789abcdef',
        'R2_ACCESS_KEY_ID': 'AKPRUEBAFLUTTER',
        'R2_SECRET_ACCESS_KEY': 'secreto-de-prueba-no-real',
        'R2_BUCKET': bucket,
        'R2_ENDPOINT': 'http://127.0.0.1:${r2.port}',
      },
    );
    addTearDown(backend.kill);
    unawaited(backend.stdout.drain<void>());
    unawaited(backend.stderr.drain<void>());
    final baseR2 = 'http://127.0.0.1:$puerto/api';
    var arranco = false;
    for (var i = 0; i < 60 && !arranco; i++) {
      try {
        arranco = (await cliente.get(Uri.parse('$baseR2/salud'))).statusCode == 200;
      } catch (_) {}
      if (!arranco) await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    expect(arranco, isTrue, reason: 'el backend de prueba con R2 no arrancó en $puerto');
    final apiRepR2 = ApiCliente(cliente: cliente, baseUrl: baseR2, tokenProvider: () => tokenRep);
    final apiAdminR2 = ApiCliente(cliente: cliente, baseUrl: baseR2, tokenProvider: () => tokenAdmin);

    // ---- Pedido al contado despachado hoy ----
    final hoy = (await entregas.rutaDeHoy()).fecha;
    final pedido = await admin('POST', '/pedidos', {
      'cliente_id': tiendaId,
      'tipo_pago': 'contado',
      'lineas': [
        {'producto_id': productoId, 'cantidad': 1},
      ],
    }) as Map;
    final pedidoR2Id = pedido['id'] as int;
    await admin('POST', '/pedidos/$pedidoR2Id/despachar', {'ruta_id': rutaId, 'fecha_entrega': hoy});

    // ---- La app confirma por transferencia con la foto (como la pantalla) ----
    final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(2996, 0x41)]);
    final foto = FotoComprobante.revisar(bytes, nombre: 'comprobante.jpg').foto!;
    final ctrl = RutaControlador(servicio: EntregasServicio(apiRepR2), observarCicloVida: false);
    addTearDown(ctrl.dispose);
    final r = await ctrl.confirmar(pedidoR2Id, montoCobro: 7.25, metodo: 'transferencia', comprobante: 'TRX-E2E-R2', foto: foto);
    expect(r.exito, isTrue, reason: r.mensaje);
    expect(r.nota!.entregada, isTrue);

    // R2 recibió la foto tal cual y el backend la verificó (HEAD y GET con Range) antes de vincularla.
    expect(objetos, hasLength(1));
    final llave = objetos.keys.single;
    expect(llave, matches(RegExp(r'^comprobantes/\d{4}/\d{2}/[0-9a-f-]{36}\.jpg$')));
    expect(objetos[llave]!.$1, bytes);
    expect(objetos[llave]!.$2, 'image/jpeg');
    expect(llamadas, containsAllInOrder(['PUT $llave', 'HEAD $llave', 'GET $llave']));

    // El administrador ve el pago por transferencia con archivo y puede abrirlo.
    final p = await admin('GET', '/pedidos/$pedidoR2Id') as Map;
    expect(p['estado'], 'entregado');
    final pago = ((p['cobro'] as Map)['pagos'] as List).cast<Map>().single;
    expect(pago['metodo'], 'transferencia');
    expect(pago['comprobante'], 'TRX-E2E-R2');
    expect(pago['tiene_archivo'], isTrue);
    final lectura = await apiAdminR2.solicitar('GET', '/pagos/${pago['id']}/comprobante') as Map;
    final archivo = await cliente.get(Uri.parse(lectura['url_lectura'] as String));
    expect(archivo.statusCode, 200);
    expect(archivo.bodyBytes, bytes);

    // La misma llave no se puede usar otra vez (ya está vinculada a ese pago).
    try {
      await apiRepR2.solicitar('PATCH', '/repartidor/entregas/$pedidoR2Id/confirmar', cuerpo: {
        'cobro': {'monto': 7.25, 'metodo': 'transferencia', 'comprobante': 'TRX-E2E-R2', 'archivo': llave},
      });
      fail('Debió rechazar la segunda confirmación');
    } on ApiError catch (e) {
      expect(e.estado, 409);
    }
  });

  test('I12 (plan Firebase): PUT y DELETE /repartidor/dispositivo con el backend real', () async {
    if (omitir()) return;
    final dispositivo = DispositivoServicio(apiRep);
    final token = 'i12-flutter-${DateTime.now().millisecondsSinceEpoch}:APA91b_prueba';
    await dispositivo.registrar(token); // 200 (lanza ApiError si no)
    await dispositivo.registrar(token); // repetirlo no falla
    // Token con caracteres no permitidos -> 400 VALIDACION en el campo token.
    try {
      await dispositivo.registrar('token con espacios');
      fail('Debió responder 400');
    } on ApiError catch (e) {
      expect(e.estado, 400);
      expect(e.codigo, 'VALIDACION');
    }
    // El administrador no puede registrar un dispositivo.
    try {
      await DispositivoServicio(apiAdmin).registrar(token);
      fail('Debió responder 403');
    } on ApiError catch (e) {
      expect(e.estado, 403);
    }
    expect(await apiRep.solicitar('DELETE', '/repartidor/dispositivo'), {'borrado': true});
    expect(await apiRep.solicitar('DELETE', '/repartidor/dispositivo'), {'borrado': false});
  });

  test('limpieza: borra todo lo creado y deja la base como estaba', () async {
    if (omitir()) return;
    final conteos = await limpiar();
    // ignore: avoid_print
    print('Limpieza E2E (filas borradas por tabla): $conteos');
    if (pedidoId != null) {
      try {
        await admin('GET', '/pedidos/$pedidoId');
        fail('El pedido E2E sigue existiendo');
      } on ApiError catch (e) {
        expect(e.estado, 404);
      }
    }
    if (rutaId != null) {
      try {
        await admin('GET', '/rutas/$rutaId');
        fail('La ruta E2E sigue existiendo');
      } on ApiError catch (e) {
        expect(e.estado, 404);
      }
    }
    if (pedidoContadoId != null) {
      try {
        await admin('GET', '/pedidos/$pedidoContadoId');
        fail('El pedido al contado E2E sigue existiendo (y su pago)');
      } on ApiError catch (e) {
        expect(e.estado, 404);
      }
    }
    final r = await entregas.rutaDeHoy();
    expect(r.entregas.where((x) => x.pedidoId == pedidoId || x.pedidoId == pedidoContadoId), isEmpty);
    expect(r.asignaciones.where((a) => a.rutaNombre.startsWith(marca)), isEmpty);
  });
}
