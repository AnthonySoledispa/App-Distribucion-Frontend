@Tags(['integracion'])
library;

import 'dart:io';

import 'package:distrigo_repartidor/models/api_error.dart';
import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/services/api_cliente.dart';
import 'package:distrigo_repartidor/services/auth_servicio.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/mensajes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'credenciales_prueba.dart';

/// Módulo 5 contra el backend real (I06, I07 y TP-05 punta a punta).
///
/// QUÉ CREA (todo por la API, con el administrador de prueba, y con nombres
/// que empiezan por "E2E Flutter" más una marca de tiempo):
///   unidad de medida, categoría, producto con stock inicial 5 (y su movimiento
///   de entrada), ruta, tienda en esa ruta, asignación de HOY de esa ruta al
///   repartidor de prueba, un pedido de 2 unidades y su despacho (movimiento de
///   salida). La prueba confirma la entrega desde el servicio de la app.
///   No crea usuarios: usa el administrador y el repartidor de prueba.
///
/// CÓMO LO LIMPIA: al final ejecuta el script del backend
/// `node scripts/limpiar-datos-e2e.js` (el mismo que usa el panel), que en una
/// sola transacción borra movimientos, estados, detalle y pedidos de tiendas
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
    final tienda = await admin('POST', '/clientes', {
      'nombre': '$marca Tienda',
      'contacto': 'Contacto Flutter',
      'telefono': '0991234567',
      'direccion': 'Calle de Prueba 123',
      'limite_credito': 100,
      'ruta_id': rutaId,
    }) as Map;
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
    final r = await entregas.rutaDeHoy();
    expect(r.entregas.where((x) => x.pedidoId == pedidoId), isEmpty);
    expect(r.asignaciones.where((a) => a.rutaNombre.startsWith(marca)), isEmpty);
  });
}
