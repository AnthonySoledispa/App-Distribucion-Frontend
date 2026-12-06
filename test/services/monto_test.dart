import 'package:distrigo_repartidor/services/formato.dart';
import 'package:distrigo_repartidor/services/validaciones.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('U26: parsearMonto y validarMonto (RF-42, D6)', () {
    test('parsearMonto acepta coma o punto; rechaza letras, signos y miles', () {
      expect(Formato.parsearMonto('12,50'), 12.5);
      expect(Formato.parsearMonto('12.505'), 12.505);
      expect(Formato.parsearMonto(' 7 '), 7);
      for (final t in ['', 'abc', '-5', '\$40', '1.234,50', ',5', '12,', '1e3']) {
        expect(Formato.parsearMonto(t), isNull, reason: t);
      }
    });

    test('validarMonto: válido, vacío, texto, 0 y más de 2 decimales', () {
      expect(validarMonto('12,50', 31), isNull);
      expect(validarMonto('12.5', 31), isNull);
      expect(validarMonto('', 31), 'Ingrese un monto válido.');
      expect(validarMonto('abc', 31), 'Ingrese un monto válido.');
      expect(validarMonto('0', 31), 'Ingrese un monto válido.');
      expect(validarMonto('0,00', 31), 'Ingrese un monto válido.');
      expect(validarMonto('12.505', 31), 'Máximo 2 decimales.');
      expect(validarMonto('0,001', 31), 'Máximo 2 decimales.');
    });

    test('validarMonto: hasta el máximo exacto, comparando en centavos', () {
      expect(validarMonto('31', 31), isNull);
      expect(validarMonto('31,01', 31), 'No puede superar \$31,00.');
      expect(validarMonto('1500', 1234.5), 'No puede superar \$1.234,50.');
      expect(0.1 + 0.2 > 0.3, isTrue); // con decimales fallaría
      expect(validarMonto('0,3', 0.1 + 0.2), isNull);
      expect(Formato.centavos(0.1 + 0.2), 30);
    });

    test('validarComprobante', () {
      expect(validarComprobante('TRX-001'), isNull);
      expect(validarComprobante('  '), 'Indique el número de comprobante de la transferencia.');
      expect(validarComprobante('ab'), 'El comprobante debe tener entre 3 y 60 caracteres.');
      expect(validarComprobante('x' * 61), 'El comprobante debe tener entre 3 y 60 caracteres.');
      expect(validarComprobante('TRX;12'), 'El comprobante solo admite letras, números, espacios y - _ / . #');
    });
  });
}
