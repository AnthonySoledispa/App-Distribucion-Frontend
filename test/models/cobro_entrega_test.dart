import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/services/entregas_servicio.dart';
import 'package:distrigo_repartidor/services/api_cliente.dart';
import 'package:distrigo_repartidor/models/api_error.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/entregas_json.dart';
import '../fakes/respuestas.dart';

/// Cobro con las mismas claves que despachos.service.js (cobroDeEntrega).
Map<String, dynamic> cobroJson({
  String tipo = 'credito',
  Object total = 31,
  Object cobrado = 0,
  Object porCobrar = 31,
  bool cobrable = true,
  List<Map<String, dynamic>> pagos = const [],
}) => {
  'tipo_pago': tipo,
  'total': total,
  'cobrado': cobrado,
  'por_cobrar': porCobrar,
  'cobrable': cobrable,
  'metodos': ['efectivo', 'transferencia'],
  'pagos': pagos,
};

void main() {
  group('U24: fromJson del cobro (RF-44)', () {
    test('CobroEntrega y PagoEntrega con montos int o double', () {
      final n = NotaEntrega.fromJson({
        ...notaJson(estado: 'entregado', confirmable: false),
        'cobro': cobroJson(cobrado: 30, porCobrar: 1, cobrable: false, pagos: [
          {'numero': 'PAG-000007', 'tipo': 'abono', 'monto': 30, 'metodo': 'transferencia', 'fecha_pago': '2026-12-03'},
        ]),
      });
      final c = n.cobro!;
      expect(c.tipoPago, 'credito');
      expect(c.esContado, isFalse);
      expect(c.total, 31.0);
      expect(c.cobrado, 30.0);
      expect(c.porCobrar, 1.0);
      expect(c.cobrable, isFalse);
      expect(c.metodos, ['efectivo', 'transferencia']);
      final p = c.pagos.single;
      expect([p.numero, p.tipo, p.monto, p.metodo, p.fechaPago], ['PAG-000007', 'abono', 30.0, 'transferencia', '2026-12-03']);
    });

    test('contado despachado: por cobrar = total y sin pagos', () {
      final c = CobroEntrega.fromJson(cobroJson(tipo: 'contado', total: 25.5, porCobrar: 25.5));
      expect(c.esContado, isTrue);
      expect(c.porCobrar, 25.5);
      expect(c.pagos, isEmpty);
    });

    test('sin "cobro" (backend anterior al M6): cobro null, sin error', () {
      expect(NotaEntrega.fromJson(notaJson()).cobro, isNull);
    });

    test('sin métodos ni pagos usa los valores por defecto', () {
      final c = CobroEntrega.fromJson({'tipo_pago': 'contado', 'total': 10, 'cobrable': true});
      expect(c.metodos, MetodoPago.todos);
      expect(c.pagos, isEmpty);
      expect(c.cobrado, 0);
    });

    test('cobradoHoy de la ruta; 0 si falta', () {
      final j = rutaHoyJson();
      expect(RutaDeHoy.fromJson(j).cobradoHoy, 0);
      j['resumen'] = <String, dynamic>{...(j['resumen'] as Map), 'cobrado_hoy': 55.5};
      expect(RutaDeHoy.fromJson(j).cobradoHoy, 55.5);
    });

    test('un cobro mal formado se trata como respuesta inválida', () async {
      final s = Servidor((_) async => okResp({...notaJson(), 'cobro': {'tipo_pago': 'credito', 'total': 'x'}}));
      final servicio = EntregasServicio(ApiCliente(cliente: s.cliente, baseUrl: 'http://x/api', tokenProvider: () => 't'));
      await expectLater(
        servicio.detalle(12),
        throwsA(isA<ApiError>().having((e) => e.codigo, 'codigo', 'RESPUESTA_INVALIDA')),
      );
    });

  });
}
