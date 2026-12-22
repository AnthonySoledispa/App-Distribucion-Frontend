import 'package:distrigo_repartidor/models/entrega.dart';
import 'package:distrigo_repartidor/widgets/seguimiento_entrega.dart';
import 'package:flutter_test/flutter_test.dart';

NotaEntrega _nota({
  String estado = 'despachado',
  String tipoPago = 'contado',
  bool confirmable = false,
  String? despachado = '2026-12-21T14:05:00Z',
  String? entregado,
  Map<String, dynamic>? cobro,
}) => NotaEntrega.fromJson({
  'cabecera': {
    'pedido_id': 7,
    'numero': 'P-0007',
    'nota_numero': 'NE-0007',
    'estado': estado,
    'tipo_pago': tipoPago,
    'total': 25.5,
    'fecha_entrega': '2026-12-21',
    'despachado_en': despachado,
    'entregado_en': entregado,
    'ruta_nombre': 'Ruta Norte',
    'atrasada': false,
  },
  'cliente': {'nombre': 'Tienda Don Pepe'},
  'lineas': [],
  'confirmable': confirmable,
  'cobro': cobro,
});

List<bool> _hechos(NotaEntrega n) => [for (final p in pasosDeEntrega(n)) p.hecho];

void main() {
  test('despachado para otro día: solo el despacho, con su hora de negocio', () {
    final pasos = pasosDeEntrega(_nota());
    expect([for (final p in pasos) p.hecho], [true, false, false, false]);
    expect(pasos[0].cuando, '09:05'); // 14:05 UTC = 09:05 en Ecuador.
  });

  test('día de entrega: despacho y en ruta', () {
    expect(_hechos(_nota(confirmable: true)), [true, true, false, false]);
  });

  test('entregado al contado: los 4 pasos, cobrado a la hora de la entrega', () {
    final pasos = pasosDeEntrega(_nota(estado: 'entregado', entregado: '2026-12-22T00:24:00Z'));
    expect([for (final p in pasos) p.hecho], [true, true, true, true]);
    expect(pasos[3].cuando, '19:24');
    expect(pasos[3].titulo, 'DistriGO completo');
  });

  test('entregado a crédito con saldo: falta el cobro', () {
    final n = _nota(
      estado: 'entregado',
      tipoPago: 'credito',
      entregado: '2026-12-21T18:00:00Z',
      cobro: {'tipo_pago': 'credito', 'total': 25.5, 'cobrado': 10, 'por_cobrar': 15.5, 'cobrable': false},
    );
    expect(_hechos(n), [true, true, true, false]);
  });

  test('crédito pagado del todo: cobrado el día del último pago', () {
    final n = _nota(
      estado: 'entregado',
      tipoPago: 'credito',
      entregado: '2026-12-21T18:00:00Z',
      cobro: {
        'tipo_pago': 'credito',
        'total': 25.5,
        'cobrado': 25.5,
        'por_cobrar': 0,
        'cobrable': false,
        'pagos': [
          {'numero': 'PG-1', 'tipo': 'abono', 'monto': 10, 'metodo': 'efectivo', 'fecha_pago': '2026-12-21'},
          {'numero': 'PG-2', 'tipo': 'abono', 'monto': 15.5, 'metodo': 'efectivo', 'fecha_pago': '2026-12-28'},
        ],
      },
    );
    final pasos = pasosDeEntrega(n);
    expect([for (final p in pasos) p.hecho], [true, true, true, true]);
    expect(pasos[3].cuando, '28/12');
  });
}
