import 'dart:convert';

import 'package:distrigo_repartidor/services/api_cliente.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/entregas_json.dart';
import '../fakes/respuestas.dart';

EntregasServicio servicio(Servidor s) => EntregasServicio(
  ApiCliente(cliente: s.cliente, baseUrl: 'http://x/api', tokenProvider: () => 'jwt-rep'),
);

Future<Map<String, dynamic>> cuerpoDe(Future<void> Function(EntregasServicio) llamada) async {
  final s = Servidor((_) async => okResp(notaJson(estado: 'entregado', confirmable: false)));
  await llamada(servicio(s));
  final p = s.peticiones.single;
  expect('${p.method} ${p.url.path}', 'PATCH /api/repartidor/entregas/12/confirmar');
  return jsonDecode(p.body) as Map<String, dynamic>;
}

void main() {
  group('U25: confirmar con cobro (RF-44)', () {
    test('contado: cobro con el total y el método', () async {
      expect(
        await cuerpoDe((s) => s.confirmar(12, montoCobro: 25.5, metodo: 'efectivo')),
        {'cobro': {'monto': 25.5, 'metodo': 'efectivo'}},
      );
    });

    test('transferencia con comprobante recortado y observación', () async {
      expect(
        await cuerpoDe((s) => s.confirmar(12, observacion: ' Pagó el dueño ', montoCobro: 30, metodo: 'transferencia', comprobante: ' TRX-1 ')),
        {'observacion': 'Pagó el dueño', 'cobro': {'monto': 30, 'metodo': 'transferencia', 'comprobante': 'TRX-1'}},
      );
    });

    test('sin monto no envía cobro (crédito sin abono), aunque venga método', () async {
      expect(await cuerpoDe((s) => s.confirmar(12, metodo: 'efectivo')), <String, dynamic>{});
      expect(await cuerpoDe((s) => s.confirmar(12, observacion: 'ok')), {'observacion': 'ok'});
    });

    test('sin método usa efectivo; comprobante vacío no se envía; el monto va en centavos exactos', () async {
      expect(
        await cuerpoDe((s) => s.confirmar(12, montoCobro: 0.1 + 0.2, comprobante: '   ')),
        {'cobro': {'monto': 0.3, 'metodo': 'efectivo'}},
      );
    });
  });
}
