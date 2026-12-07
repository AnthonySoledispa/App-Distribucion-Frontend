import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:distrigo_repartidor/models/api_error.dart';
import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/models/foto_comprobante.dart';
import 'package:distrigo_repartidor/services/api_cliente.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/mensajes.dart';
import 'package:distrigo_repartidor/services/ruta_controlador.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../fakes/entregas_falsas.dart';
import '../fakes/entregas_json.dart';
import '../fakes/respuestas.dart';

// Plan R2 (fase R2-5): foto del comprobante de una transferencia en la app.

final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(1996, 0x41)]);
final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2]);
FotoComprobante foto([Uint8List? b]) => FotoComprobante.revisar(b ?? jpeg).foto!;

const urlR2 = 'https://cuenta.r2.cloudflarestorage.com/distrigo/comprobantes/2026/12/abc.jpg?X-Amz-Signature=f1';
Map<String, dynamic> subidaJson() => {
  'llave': 'comprobantes/2026/12/abc.jpg',
  'url_subida': urlR2,
  'metodo': 'PUT',
  'cabeceras': {'Content-Type': 'image/jpeg'},
  'expira_en': '2026-12-06T15:05:00.000Z',
  'tipo_mime': 'image/jpeg',
  'tamano_bytes': 2000,
};

EntregasServicio servicio(Servidor s) => EntregasServicio(
  ApiCliente(cliente: s.cliente, baseUrl: 'http://x/api', tokenProvider: () => 'jwt-rep'),
);

void main() {
  group('U30: foto del comprobante (tipo por los primeros bytes y tamaño)', () {
    test('JPEG FF D8 FF y PNG 89 50 4E 47 0D 0A 1A 0A; lo demás no', () {
      expect(FotoComprobante.tipoDe(jpeg), 'image/jpeg');
      expect(FotoComprobante.tipoDe(png), 'image/png');
      expect(FotoComprobante.tipoDe(png.sublist(0, 4)), isNull);
      expect(FotoComprobante.tipoDe(utf8.encode('GIF89a')), isNull);
      expect(FotoComprobante.tipoDe(utf8.encode('%PDF-1.7')), isNull); // PDF solo desde el panel (D-R2)
      expect(FotoComprobante.tipoDe(const []), isNull);
    });

    test('revisar: vacía, otro tipo o más de 5 MB dan error; si sirve, tipo y descripción', () {
      expect(FotoComprobante.revisar(Uint8List(0)).error, FotoComprobante.msjVacia);
      expect(FotoComprobante.revisar(Uint8List.fromList(utf8.encode('no es foto'))).error, FotoComprobante.msjTipo);
      final grande = Uint8List(FotoComprobante.maxBytes + 1)..setAll(0, [0xFF, 0xD8, 0xFF]);
      expect(FotoComprobante.revisar(grande).error, FotoComprobante.msjGrande);
      final justa = Uint8List(FotoComprobante.maxBytes)..setAll(0, [0xFF, 0xD8, 0xFF]);
      expect(FotoComprobante.revisar(justa).foto?.tamano, FotoComprobante.maxBytes);
      final f = FotoComprobante.revisar(png, nombre: 'IMG_1.png').foto!;
      expect((f.tipoMime, f.nombre, f.descripcion), ('image/png', 'IMG_1.png', 'Foto del comprobante · 10 B'));
    });

    test('tamanoLegible', () {
      expect(FotoComprobante.tamanoLegible(512), '512 B');
      expect(FotoComprobante.tamanoLegible(812345), '793 KB');
      expect(FotoComprobante.tamanoLegible(5 * 1024 * 1024), '5 MB');
      expect(FotoComprobante.tamanoLegible((2.5 * 1024 * 1024).round()), '2,5 MB');
    });
  });

  group('U31: servicio: pedir URL, subir sin token y confirmar con cobro.archivo', () {
    test('POST con tipo y tamaño; PUT a la URL firmada con sus cabeceras y los bytes, sin Authorization', () async {
      final s = Servidor((p) async => p.method == 'PUT' ? http.Response('', 200) : jsonResp(201, {'ok': true, 'data': subidaJson()}));
      expect(await servicio(s).subirComprobante(11, foto()), 'comprobantes/2026/12/abc.jpg');
      final [pedir, subir] = s.peticiones;
      expect('${pedir.method} ${pedir.url.path}', 'POST /api/repartidor/entregas/11/comprobante');
      expect(jsonDecode(pedir.body), {'tipo_mime': 'image/jpeg', 'tamano_bytes': 2000});
      expect(pedir.headers['Authorization'], 'Bearer jwt-rep');
      expect('${subir.method} ${subir.url}', 'PUT $urlR2');
      expect(subir.headers['Content-Type'], 'image/jpeg');
      expect(subir.headers.containsKey('Authorization'), isFalse);
      expect(subir.bodyBytes, jpeg);
    });

    test('R2 responde 403, falla la red o se agota el tiempo -> SUBIDA_FALLIDA', () async {
      for (final responder in <Future<http.Response> Function()>[
        () async => http.Response('<Error><Code>SignatureDoesNotMatch</Code></Error>', 403),
        () async => throw http.ClientException('sin red'),
      ]) {
        final s = Servidor((p) async => p.method == 'PUT' ? responder() : okResp(subidaJson()));
        await expectLater(servicio(s).subirComprobante(11, foto()), throwsA(isA<ApiError>().having((e) => e.codigo, 'codigo', 'SUBIDA_FALLIDA')));
      }
      final lento = Servidor((p) async {
        if (p.method == 'PUT') await Future<void>.delayed(const Duration(milliseconds: 200));
        return p.method == 'PUT' ? http.Response('', 200) : okResp(subidaJson());
      });
      final api = ApiCliente(cliente: lento.cliente, baseUrl: 'http://x/api', tiempoMaximo: const Duration(milliseconds: 20));
      await expectLater(EntregasServicio(api).subirComprobante(11, foto()), throwsA(isA<ApiError>().having((e) => e.codigo, 'codigo', 'SUBIDA_FALLIDA')));
    });

    test('un error del backend al pedir la URL se propaga sin subir nada', () async {
      final s = Servidor((_) async => errResp(503, 'ALMACENAMIENTO_NO_CONFIGURADO'));
      await expectLater(servicio(s).subirComprobante(11, foto()), throwsA(isA<ApiError>().having((e) => e.codigo, 'codigo', 'ALMACENAMIENTO_NO_CONFIGURADO')));
      expect(s.peticiones.where((p) => p.method == 'PUT'), isEmpty);
    });

    test('confirmar: la llave va en cobro.archivo; vacía o null no se envía', () async {
      Future<Map<String, dynamic>> cuerpo(String? archivo) async {
        final s = Servidor((_) async => okResp(notaJson(estado: 'entregado', confirmable: false)));
        await servicio(s).confirmar(12, montoCobro: 30, metodo: 'transferencia', comprobante: 'TRX-1', archivo: archivo);
        return jsonDecode(s.peticiones.single.body) as Map<String, dynamic>;
      }

      expect((await cuerpo('comprobantes/2026/12/abc.jpg'))['cobro'],
          {'monto': 30, 'metodo': 'transferencia', 'comprobante': 'TRX-1', 'archivo': 'comprobantes/2026/12/abc.jpg'});
      expect((await cuerpo(null))['cobro'], {'monto': 30, 'metodo': 'transferencia', 'comprobante': 'TRX-1'});
      expect((await cuerpo(''))['cobro'], {'monto': 30, 'metodo': 'transferencia', 'comprobante': 'TRX-1'});
    });
  });

  group('U32: controlador: subir la foto antes de confirmar', () {
    late EntregasFalsas srv;
    late RutaControlador c;
    NotaEntrega entregada(int id) => NotaEntrega.fromJson(notaJson(id: id, estado: 'entregado', confirmable: false));

    setUp(() async {
      srv = EntregasFalsas()..respuestaRuta = () => RutaDeHoy.fromJson(rutaHoyJson());
      c = RutaControlador(servicio: srv, observarCicloVida: false);
      await c.cargar();
      srv.respuestaConfirmar = entregada;
    });
    tearDown(() => c.dispose());

    test('con transferencia: subir -> confirmar con la llave; estaSubiendo mientras sube', () async {
      final subida = Completer<String>();
      srv.respuestaSubir = (_, _) => subida.future;
      final f = c.confirmar(11, montoCobro: 31, metodo: 'transferencia', comprobante: 'TRX-9', foto: foto());
      await Future<void>.delayed(Duration.zero);
      expect(c.estaSubiendo(11), isTrue);
      expect(srv.llamadasConfirmar, 0);
      subida.complete('comprobantes/2026/12/x.jpg');
      final r = await f;
      expect(r.exito, isTrue);
      expect(c.estaSubiendo(11), isFalse);
      expect(srv.orden, ['subir 11', 'confirmar 11']);
      expect(srv.archivos, ['comprobantes/2026/12/x.jpg']);
      expect(srv.cobros.single, {'montoCobro': 31.0, 'metodo': 'transferencia', 'comprobante': 'TRX-9'});
    });

    test('con efectivo o sin cobro, la foto no se sube', () async {
      await c.confirmar(11, montoCobro: 31, metodo: 'efectivo', foto: foto());
      await c.confirmar(12, foto: foto());
      expect(srv.orden, ['confirmar 11', 'confirmar 12']);
      expect(srv.archivos, [null, null]);
    });

    test('la subida falla (red o almacenamiento caído): NO se confirma y la foto se conserva', () async {
      for (final codigo in ['SUBIDA_FALLIDA', 'ALMACENAMIENTO_NO_DISPONIBLE']) {
        srv.respuestaSubir = (_, _) => throw ApiError(estado: codigo == 'SUBIDA_FALLIDA' ? 0 : 503, codigo: codigo);
        final r = await c.confirmar(11, montoCobro: 31, metodo: 'transferencia', comprobante: 'TRX-9', foto: foto());
        expect((r.exito, r.errorFoto, r.quitarFoto, r.desactualizada), (false, true, false, false));
        expect(r.mensaje, Mensajes.deError(ApiError(estado: 0, codigo: codigo)));
      }
      expect(srv.llamadasConfirmar, 0);
      expect(c.estaSubiendo(11), isFalse);
    });

    test('servidor sin almacenamiento o foto rechazada al confirmar (400 cobro.archivo): error en la foto y se quita', () async {
      srv.respuestaSubir = (_, _) => throw const ApiError(estado: 503, codigo: 'ALMACENAMIENTO_NO_CONFIGURADO');
      var r = await c.confirmar(11, montoCobro: 31, metodo: 'transferencia', comprobante: 'TRX-9', foto: foto());
      expect((r.errorFoto, r.quitarFoto, r.mensaje), (true, true, Mensajes.almacenamientoNoConfigurado));
      expect(srv.llamadasConfirmar, 0);

      srv.respuestaSubir = null;
      srv.respuestaConfirmar = (_) => throw const ApiError(estado: 400, codigo: 'VALIDACION', errores: [
        {'campo': 'cobro.archivo', 'mensaje': 'El archivo del comprobante no se subió. Vuelva a adjuntarlo.'},
      ]);
      r = await c.confirmar(11, montoCobro: 31, metodo: 'transferencia', comprobante: 'TRX-9', foto: foto());
      expect((r.exito, r.errorFoto, r.quitarFoto), (false, true, true));
      expect(r.mensaje, 'El archivo del comprobante no se subió. Vuelva a adjuntarlo.');
    });

    test('otro error del cobro (409 abono) no es de la foto; COMPROBANTE_NO_PERMITIDO recarga la entrega', () async {
      srv.respuestaConfirmar = (_) => throw const ApiError(estado: 409, codigo: 'ABONO_EXCEDE_SALDO');
      var r = await c.confirmar(11, montoCobro: 31, metodo: 'transferencia', comprobante: 'TRX-9', foto: foto());
      expect((r.errorFoto, r.mensaje), (false, Mensajes.abonoExcedeSaldo));

      srv.respuestaSubir = (_, _) => throw const ApiError(estado: 409, codigo: 'COMPROBANTE_NO_PERMITIDO');
      r = await c.confirmar(11, montoCobro: 31, metodo: 'transferencia', comprobante: 'TRX-9', foto: foto());
      expect((r.desactualizada, r.errorFoto, r.mensaje), (true, false, Mensajes.comprobanteNoPermitido));
    });
  });
}
