import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/entregas_json.dart';

void main() {
  group('U19: fromJson de ruta y nota (RF-36)', () {
    test('RutaDeHoy con resumen, asignaciones y entregas', () {
      final r = RutaDeHoy.fromJson(rutaHoyJson());
      expect(r.fecha, '2026-12-03');
      expect(r.total, 3);
      expect(r.pendientes, 2);
      expect(r.entregadas, 1);
      expect(r.vacia, isFalse);
      expect(r.asignaciones.single.rutaNombre, 'Ruta Norte');

      final atrasada = r.entregas[0];
      expect(atrasada.pedidoId, 10);
      expect(atrasada.numero, 'PED-000010');
      expect(atrasada.notaNumero, 'NE-000010');
      expect(atrasada.atrasada, isTrue);
      expect(atrasada.pendiente, isTrue);
      expect(atrasada.entregadoEn, isNull);
      expect(atrasada.total, 25.5);
      expect(atrasada.totalLineas, 2);

      final entregada = r.entregas[2];
      expect(entregada.entregada, isTrue);
      expect(entregada.entregadoEn, DateTime.utc(2026, 12, 3, 15, 30));
    });

    test('ruta vacía', () {
      final r = RutaDeHoy.fromJson(rutaHoyJson(entregas: []));
      expect(r.vacia, isTrue);
      expect(r.total, 0);
    });

    test('montos enteros se leen como double', () {
      final e = EntregaResumen.fromJson(entregaJson(total: 30));
      expect(e.total, 30.0);
      expect(e.total, isA<double>());
    });

    test('NotaEntrega completa', () {
      final n = NotaEntrega.fromJson(notaJson());
      expect(n.pedidoId, 12);
      expect(n.notaNumero, 'NE-000012');
      expect(n.tipoPago, 'credito');
      expect(n.total, 31.0);
      expect(n.fechaEntrega, '2026-12-03');
      expect(n.despachadoEn, DateTime.utc(2026, 12, 3, 13, 5));
      expect(n.entregadoEn, isNull);
      expect(n.clienteNombre, 'Tienda Don Lucho');
      expect(n.telefono, '0991234567');
      expect(n.direccion, 'Av. 10 de Agosto y Bolívar');
      expect(n.confirmable, isTrue);
      expect(n.entregada, isFalse);
      expect(n.lineas, hasLength(2));
      expect(n.lineas[1].productoNombre, 'Azúcar');
      expect(n.lineas[1].unidadAbreviatura, 'kg');
      expect(n.lineas[1].cantidad, 2.5);
      expect(n.lineas[1].precioUnitario, 10.4);
      expect(n.lineas[0].subtotal, 5.0);
    });

    test('nota entregada', () {
      final n = NotaEntrega.fromJson(notaJson(
        estado: 'entregado',
        confirmable: false,
        entregadoEn: '2026-12-03T20:10:00.000Z',
      ));
      expect(n.entregada, isTrue);
      expect(n.confirmable, isFalse);
      expect(n.entregadoEn, DateTime.utc(2026, 12, 3, 20, 10));
    });

    test('contacto, teléfono y dirección vacíos o nulos quedan en null', () {
      final j = notaJson()
        ..['cliente'] = <String, dynamic>{
          'nombre': 'Tienda Don Lucho',
          'contacto': null,
          'telefono': '',
        };
      final n = NotaEntrega.fromJson(j);
      expect(n.contacto, isNull);
      expect(n.telefono, isNull);
      expect(n.direccion, isNull);
    });

    test('datos mal formados lanzan FormatException', () {
      final sinTotal = entregaJson()..remove('total');
      expect(() => EntregaResumen.fromJson(sinTotal), throwsFormatException);
      final sinResumen = rutaHoyJson()..remove('resumen');
      expect(() => RutaDeHoy.fromJson(sinResumen), throwsFormatException);
      final sinLineas = notaJson()..['lineas'] = 'x';
      expect(() => NotaEntrega.fromJson(sinLineas), throwsFormatException);
    });
  });
}
