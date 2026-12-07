import 'package:distrigo_repartidor/models/api_error.dart';
import 'package:distrigo_repartidor/services/mensajes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('U27: mensajes del cobro (RNF-05)', () {
    test('ABONO_EXCEDE_SALDO habla del pedido, no de la tienda', () {
      expect(
        Mensajes.deError(const ApiError(estado: 409, codigo: 'ABONO_EXCEDE_SALDO', mensaje: 'x')),
        'El monto supera lo pendiente de este pedido.',
      );
    });

    test('VALIDACION de cobro muestra el texto del backend; otra VALIDACION, el genérico', () {
      expect(
        Mensajes.deError(const ApiError(estado: 400, codigo: 'VALIDACION', errores: [
          {'campo': 'cobro.monto', 'mensaje': 'En un pedido al contado se cobra el total: \$25.50.'},
        ])),
        'En un pedido al contado se cobra el total: \$25.50.',
      );
      expect(
        Mensajes.deError(const ApiError(estado: 400, codigo: 'VALIDACION', errores: [
          {'campo': 'cobro', 'mensaje': 'Indique el cobro de este pedido al contado: \$10.00.'},
        ])),
        'Indique el cobro de este pedido al contado: \$10.00.',
      );
      expect(
        Mensajes.deError(const ApiError(estado: 400, codigo: 'VALIDACION', errores: [
          {'campo': 'observacion', 'mensaje': 'x'},
        ])),
        'Revise los datos ingresados.',
      );
    });

    test('entregaYCobro', () {
      expect(Mensajes.entregaYCobro(25.5), 'Entrega confirmada y cobro de \$25,50 registrado.');
      expect(Mensajes.entregaYCobro(1234.5), 'Entrega confirmada y cobro de \$1.234,50 registrado.');
    });
  });
}
