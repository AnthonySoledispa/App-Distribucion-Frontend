import 'package:distrigo_repartidor/services/formato.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('U21: formato (RNF-05)', () {
    test('fechaCorta', () {
      expect(Formato.fechaCorta('2026-12-03'), '03/12/2026');
      expect(Formato.fechaCorta('2026-01-09'), '09/01/2026');
      expect(Formato.fechaCorta('no-es-fecha'), 'no-es-fecha');
    });

    test('fechaHora en la hora del negocio (UTC-5)', () {
      expect(Formato.fechaHora(DateTime.utc(2026, 12, 3, 15, 30)), '03/12/2026 10:30');
      // Antes de las 05:00 UTC todavía es el día anterior en Ecuador.
      expect(Formato.fechaHora(DateTime.utc(2026, 12, 4, 2, 5)), '03/12/2026 21:05');
      expect(Formato.fechaHora(DateTime.utc(2027, 1, 1, 4, 59)), '31/12/2026 23:59');
    });

    test('dinero', () {
      expect(Formato.dinero(12.5), r'$12,50');
      expect(Formato.dinero(0), r'$0,00');
      expect(Formato.dinero(31), r'$31,00');
      expect(Formato.dinero(1234.5), r'$1.234,50');
      expect(Formato.dinero(1234567.891), r'$1.234.567,89');
      expect(Formato.dinero(0.005), r'$0,01');
      expect(Formato.dinero(-3), r'-$3,00');
    });

    test('cantidad', () {
      expect(Formato.cantidad(2), '2');
      expect(Formato.cantidad(2.5), '2,5');
      expect(Formato.cantidad(2.125), '2,125');
      expect(Formato.cantidad(0.1 + 0.2), '0,3');
      expect(Formato.cantidad(1500), '1.500');
      expect(Formato.cantidad(0), '0');
    });
  });
}
