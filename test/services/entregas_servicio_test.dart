import 'dart:convert';

import 'package:distrigo_repartidor/models/api_error.dart';
import 'package:distrigo_repartidor/services/api_cliente.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/entregas_json.dart';
import '../fakes/respuestas.dart';

EntregasServicio servicio(Servidor s, {String? token = 'jwt-rep'}) => EntregasServicio(
  ApiCliente(cliente: s.cliente, baseUrl: 'http://x/api', tokenProvider: () => token),
);

void main() {
  group('U20: EntregasServicio (RF-06)', () {
    test('rutaDeHoy: GET /repartidor/ruta-hoy con Bearer', () async {
      final s = Servidor((_) async => okResp(rutaHoyJson()));
      final r = await servicio(s).rutaDeHoy();
      final p = s.peticiones.single;
      expect('${p.method} ${p.url.path}', 'GET /api/repartidor/ruta-hoy');
      expect(p.headers['Authorization'], 'Bearer jwt-rep');
      expect(r.total, 3);
    });

    test('detalle: GET /repartidor/entregas/:id', () async {
      final s = Servidor((_) async => okResp(notaJson(id: 12)));
      final n = await servicio(s).detalle(12);
      final p = s.peticiones.single;
      expect('${p.method} ${p.url.path}', 'GET /api/repartidor/entregas/12');
      expect(p.headers['Authorization'], 'Bearer jwt-rep');
      expect(n.notaNumero, 'NE-000012');
    });

    test('confirmar: PATCH con observación recortada', () async {
      final s = Servidor((_) async => okResp(notaJson(estado: 'entregado', confirmable: false)));
      final n = await servicio(s).confirmar(12, observacion: '  Recibió el dueño  ');
      final p = s.peticiones.single;
      expect('${p.method} ${p.url.path}', 'PATCH /api/repartidor/entregas/12/confirmar');
      expect(p.headers['Authorization'], 'Bearer jwt-rep');
      expect(jsonDecode(p.body), {'observacion': 'Recibió el dueño'});
      expect(n.entregada, isTrue);
    });

    test('confirmar sin observación (o solo espacios) envía cuerpo vacío', () async {
      for (final obs in [null, '', '   ']) {
        final s = Servidor((_) async => okResp(notaJson(estado: 'entregado')));
        await servicio(s).confirmar(5, observacion: obs);
        expect(jsonDecode(s.peticiones.single.body), <String, dynamic>{});
      }
    });

    test('409 ENTREGA_NO_CONFIRMABLE conserva detalles.estado', () async {
      final s = Servidor((_) async => jsonResp(409, {
        'ok': false,
        'codigo': 'ENTREGA_NO_CONFIRMABLE',
        'mensaje': 'x',
        'detalles': {'estado': 'entregado'},
      }));
      await expectLater(
        servicio(s).confirmar(12),
        throwsA(isA<ApiError>()
            .having((e) => e.estado, 'estado', 409)
            .having((e) => e.detalles['estado'], 'detalles.estado', 'entregado')),
      );
    });

    test('404 ENTREGA_NO_ENCONTRADA se propaga como ApiError', () async {
      final s = Servidor((_) async => errResp(404, 'ENTREGA_NO_ENCONTRADA'));
      await expectLater(
        servicio(s).detalle(99),
        throwsA(isA<ApiError>().having((e) => e.codigo, 'codigo', 'ENTREGA_NO_ENCONTRADA')),
      );
    });

    test('ok:true con data mal formado -> RESPUESTA_INVALIDA', () async {
      final s = Servidor((_) async => jsonResp(200, {'ok': true, 'data': {'fecha': 1}}));
      final srv = servicio(s);
      for (final f in [srv.rutaDeHoy, () => srv.detalle(1), () => srv.confirmar(1)]) {
        await expectLater(
          f(),
          throwsA(isA<ApiError>().having((e) => e.codigo, 'codigo', 'RESPUESTA_INVALIDA')),
        );
      }
    });
  });
}
