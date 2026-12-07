import 'package:distrigo_repartidor/models/api_error.dart';
import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/services/mensajes.dart';
import 'package:distrigo_repartidor/services/ruta_controlador.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/entregas_falsas.dart';
import '../fakes/entregas_json.dart';

// U28 (M6, RF-44): el controlador pasa el cobro al servicio, no reintenta ni
// recarga ante un rechazo del cobro, y "Cobrado hoy" sale del resumen del
// backend. Solo datos del pedido: nada de saldo, límite ni crédito de la tienda.

RutaDeHoy ruta({double? cobradoHoy}) {
  final j = rutaHoyJson();
  if (cobradoHoy != null) {
    j['resumen'] = <String, dynamic>{...(j['resumen'] as Map), 'cobrado_hoy': cobradoHoy};
  }
  return RutaDeHoy.fromJson(j);
}

NotaEntrega notaEntregada(int id) =>
    NotaEntrega.fromJson(notaJson(id: id, estado: 'entregado', confirmable: false));

Future<void> vaciar() => Future<void>.delayed(Duration.zero);

void main() {
  late EntregasFalsas srv;
  late RutaControlador c;

  setUp(() async {
    srv = EntregasFalsas()..respuestaRuta = () => ruta();
    c = RutaControlador(servicio: srv, observarCicloVida: false);
    await c.cargar();
  });

  tearDown(() => c.dispose());

  group('U28: confirmar con cobro (RF-44)', () {
    test('contado: envía monto, método y comprobante; el mensaje y montoCobrado son los de este pedido', () async {
      srv.respuestaConfirmar = notaEntregada;
      final r = await c.confirmar(11, montoCobro: 25.5, metodo: 'transferencia', comprobante: 'TRX-12');
      expect(r.exito, isTrue);
      expect(r.montoCobrado, 25.5);
      expect(r.mensaje, Mensajes.entregaYCobro(25.5));
      expect(srv.cobros.single, {'montoCobro': 25.5, 'metodo': 'transferencia', 'comprobante': 'TRX-12'});
    });

    test('crédito sin abono: sin cobro, "Entrega confirmada." y montoCobrado null', () async {
      srv.respuestaConfirmar = notaEntregada;
      final r = await c.confirmar(12, observacion: 'ok');
      expect(r.exito, isTrue);
      expect(r.mensaje, Mensajes.entregaConfirmada);
      expect(r.montoCobrado, isNull);
      expect(srv.cobros.single, {'montoCobro': null, 'metodo': null, 'comprobante': null});
    });

    test('doble toque con cobro = 1 petición', () async {
      final a = c.confirmar(11, montoCobro: 25.5, metodo: 'efectivo');
      final b = c.confirmar(11, montoCobro: 25.5, metodo: 'efectivo');
      expect(identical(a, b), isTrue);
      expect(srv.llamadasConfirmar, 1);
      srv.confirmaciones.single.$3.complete(notaEntregada(11));
      expect((await a).exito, isTrue);
    });

    test('409 ABONO_EXCEDE_SALDO: mensaje, no desactualizada, no recarga y se puede reintentar', () async {
      srv.respuestaConfirmar = (_) => throw const ApiError(
            estado: 409,
            codigo: 'ABONO_EXCEDE_SALDO',
            detalles: {'saldo_pedido': 10},
          );
      final r = await c.confirmar(12, montoCobro: 30, metodo: 'efectivo');
      expect(r.exito, isFalse);
      expect(r.mensaje, Mensajes.abonoExcedeSaldo);
      expect(r.desactualizada, isFalse, reason: 'el diálogo queda abierto con el error');
      expect(r.montoCobrado, isNull);
      await vaciar();
      expect(srv.llamadasRuta, 1, reason: 'no recarga la lista');
      expect(c.estaConfirmando(12), isFalse);
      srv.respuestaConfirmar = notaEntregada;
      expect((await c.confirmar(12, montoCobro: 10, metodo: 'efectivo')).exito, isTrue);
    });

    test('400 del cobro al contado: el texto del backend, sin recargar', () async {
      srv.respuestaConfirmar = (_) => throw const ApiError(
            estado: 400,
            codigo: 'VALIDACION',
            errores: [
              {'campo': 'cobro', 'mensaje': r'Indique el cobro de este pedido al contado: $25.50.'},
            ],
          );
      final r = await c.confirmar(11);
      expect(r.exito, isFalse);
      expect(r.mensaje, r'Indique el cobro de este pedido al contado: $25.50.');
      expect(r.desactualizada, isFalse);
      await vaciar();
      expect(srv.llamadasRuta, 1);
    });
  });

  group('"Cobrado hoy" del resumen del backend (D14)', () {
    test('tras confirmar se recarga y muestra el cobrado_hoy que trae el backend, sin calcularlo', () async {
      expect(c.cobradoHoy, 0);
      expect(c.cobradoHoyTexto, r'Cobrado hoy: $0,00');

      // El backend dice 80 aunque en la lista solo haya un pedido de 25,50:
      // la app muestra el dato del backend, no una suma propia.
      srv.respuestaConfirmar = notaEntregada;
      srv.respuestaRuta = () => ruta(cobradoHoy: 80);
      final r = await c.confirmar(11, montoCobro: 25.5, metodo: 'efectivo');
      expect(r.exito, isTrue);
      await vaciar();
      expect(srv.llamadasRuta, 2, reason: 'recarga tras confirmar');
      expect(c.cobradoHoy, 80);
      expect(c.cobradoHoyTexto, r'Cobrado hoy: $80,00');
    });

    test('sin datos todavía, el texto queda vacío', () {
      final otro = RutaControlador(servicio: EntregasFalsas(), observarCicloVida: false);
      expect(otro.cobradoHoyTexto, '');
      otro.dispose();
    });
  });
}
