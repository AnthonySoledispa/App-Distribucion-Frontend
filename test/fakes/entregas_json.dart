// Respuestas de ejemplo del backend del Módulo 5 (mismas claves que despachos.service.js).

Map<String, dynamic> entregaJson({
  int id = 12,
  String estado = 'despachado',
  bool atrasada = false,
  String fecha = '2026-12-03',
  Object total = 25.5,
  String? entregadoEn,
}) => {
  'pedido_id': id,
  'numero': 'PED-${id.toString().padLeft(6, '0')}',
  'nota_numero': 'NE-${id.toString().padLeft(6, '0')}',
  'cliente_nombre': 'Tienda Don Lucho $id',
  'contacto': 'Lucho',
  'telefono': '0991234567',
  'direccion': 'Av. 10 de Agosto y Bolívar',
  'ruta_nombre': 'Ruta Norte',
  'fecha_entrega': fecha,
  'atrasada': atrasada,
  'estado': estado,
  'tipo_pago': 'contado',
  'total': total,
  'total_lineas': 2,
  'entregado_en': entregadoEn,
};

Map<String, dynamic> rutaHoyJson({List<Map<String, dynamic>>? entregas}) {
  final lista = entregas ??
      [
        entregaJson(id: 10, atrasada: true, fecha: '2026-12-02'),
        entregaJson(id: 11),
        entregaJson(id: 12, estado: 'entregado', entregadoEn: '2026-12-03T15:30:00.000Z'),
      ];
  return {
    'fecha': '2026-12-03',
    'asignaciones': [
      {'id': 4, 'ruta_id': 2, 'ruta_nombre': 'Ruta Norte'},
    ],
    'entregas': lista,
    'resumen': {
      'total': lista.length,
      'pendientes': lista.where((e) => e['estado'] == 'despachado').length,
      'entregadas': lista.where((e) => e['estado'] == 'entregado').length,
    },
  };
}

Map<String, dynamic> notaJson({
  int id = 12,
  String estado = 'despachado',
  bool confirmable = true,
  String? entregadoEn,
}) => {
  'cabecera': {
    'pedido_id': id,
    'numero': 'PED-${id.toString().padLeft(6, '0')}',
    'nota_numero': 'NE-${id.toString().padLeft(6, '0')}',
    'estado': estado,
    'tipo_pago': 'credito',
    'total': 31,
    'fecha_entrega': '2026-12-03',
    'despachado_en': '2026-12-03T13:05:00.000Z',
    'entregado_en': entregadoEn,
    'ruta_nombre': 'Ruta Norte',
    'atrasada': false,
  },
  'cliente': {
    'nombre': 'Tienda Don Lucho',
    'contacto': 'Lucho',
    'telefono': '0991234567',
    'direccion': 'Av. 10 de Agosto y Bolívar',
  },
  'lineas': [
    {
      'producto_nombre': 'Arroz 1 kg',
      'unidad_abreviatura': 'u',
      'cantidad': 4,
      'precio_unitario': 1.25,
      'subtotal': 5,
    },
    {
      'producto_nombre': 'Azúcar',
      'unidad_abreviatura': 'kg',
      'cantidad': 2.5,
      'precio_unitario': 10.4,
      'subtotal': 26,
    },
  ],
  'confirmable': confirmable,
};
