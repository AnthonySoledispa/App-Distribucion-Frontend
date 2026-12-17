// Modelos del Modulo 8: historial de entregas y sueldo del repartidor.
// Solo datos del propio repartidor (el backend los saca del token).

double _dbl(Object? v) {
  if (v is num) return v.toDouble();
  throw const FormatException('número inválido');
}

int _int(Object? v) {
  if (v is num) return v.toInt();
  throw const FormatException('entero inválido');
}

String _txt(Object? v) {
  if (v is String) return v;
  throw const FormatException('texto inválido');
}

String? _txtOpc(Object? v) => v is String && v.isNotEmpty ? v : null;

Map<String, dynamic> _mapa(Object? v) {
  if (v is Map<String, dynamic>) return v;
  throw const FormatException('objeto inválido');
}

List<dynamic> _lista(Object? v) {
  if (v is List) return v;
  throw const FormatException('lista inválida');
}

/// Una entrega confirmada por el repartidor.
class ItemHistorial {
  const ItemHistorial({
    required this.pedidoId,
    required this.numero,
    required this.clienteNombre,
    required this.tipoPago,
    required this.total,
    required this.cobrado,
    required this.entregadoEn,
    this.direccion,
    this.rutaNombre,
    this.metodo,
  });

  final int pedidoId;
  final String numero;
  final String clienteNombre;
  final String? direccion;
  final String? rutaNombre;
  final String tipoPago;
  final double total;

  /// Lo que él cobró de este pedido (pagos válidos suyos).
  final double cobrado;
  final String? metodo;
  final DateTime entregadoEn;

  factory ItemHistorial.fromJson(Map<String, dynamic> j) => ItemHistorial(
    pedidoId: _int(j['pedido_id']),
    numero: _txt(j['numero']),
    clienteNombre: _txt(j['cliente_nombre']),
    direccion: _txtOpc(j['direccion']),
    rutaNombre: _txtOpc(j['ruta_nombre']),
    tipoPago: _txt(j['tipo_pago']),
    total: _dbl(j['total']),
    cobrado: _dbl(j['cobrado']),
    metodo: _txtOpc(j['metodo']),
    entregadoEn: DateTime.parse(_txt(j['entregado_en'])).toUtc(),
  );
}

/// Respuesta de GET /repartidor/historial.
class HistorialEntregas {
  const HistorialEntregas({
    required this.desde,
    required this.hasta,
    required this.items,
    required this.entregas,
    required this.total,
    required this.contado,
    required this.credito,
    required this.cobrado,
  });

  final String desde;
  final String hasta;
  final List<ItemHistorial> items;
  final int entregas;
  final double total;
  final double contado;
  final double credito;
  final double cobrado;

  factory HistorialEntregas.fromJson(Map<String, dynamic> j) {
    final r = _mapa(j['resumen']);
    return HistorialEntregas(
      desde: _txt(j['desde']),
      hasta: _txt(j['hasta']),
      items: [for (final i in _lista(j['items'])) ItemHistorial.fromJson(_mapa(i))],
      entregas: _int(r['entregas']),
      total: _dbl(r['total']),
      contado: _dbl(r['contado']),
      credito: _dbl(r['credito']),
      cobrado: _dbl(r['cobrado']),
    );
  }
}

/// Un pago de sueldo que recibió el repartidor.
class PagoRecibido {
  const PagoRecibido({
    required this.numero,
    required this.periodoDesde,
    required this.periodoHasta,
    required this.monto,
    required this.metodo,
    required this.fechaPago,
  });

  final String numero;
  final String periodoDesde;
  final String periodoHasta;
  final double monto;
  final String metodo;
  final String fechaPago;

  factory PagoRecibido.fromJson(Map<String, dynamic> j) => PagoRecibido(
    numero: _txt(j['numero']),
    periodoDesde: _txt(j['periodo_desde']),
    periodoHasta: _txt(j['periodo_hasta']),
    monto: _dbl(j['monto']),
    metodo: _txt(j['metodo']),
    fechaPago: _txt(j['fecha_pago']),
  );
}

/// Respuesta de GET /repartidor/sueldo.
class MiSueldo {
  const MiSueldo({
    required this.diasPendientes,
    required this.montoPendiente,
    required this.diasMes,
    required this.ganadoMes,
    required this.pagadoMes,
    required this.pagos,
    this.tipo,
    this.monto,
    this.pendienteDesde,
    this.pendienteHasta,
  });

  /// 'diario' | 'semanal' | null (sin sueldo configurado).
  final String? tipo;
  final double? monto;
  final int diasPendientes;
  final double montoPendiente;
  final String? pendienteDesde;
  final String? pendienteHasta;
  final int diasMes;
  final double ganadoMes;
  final double pagadoMes;
  final List<PagoRecibido> pagos;

  bool get configurado => tipo != null && monto != null;

  factory MiSueldo.fromJson(Map<String, dynamic> j) {
    final p = _mapa(j['pendiente']);
    final m = _mapa(j['mes']);
    return MiSueldo(
      tipo: _txtOpc(j['sueldo_tipo']),
      monto: j['sueldo_monto'] is num ? (j['sueldo_monto'] as num).toDouble() : null,
      diasPendientes: _int(p['dias']),
      montoPendiente: _dbl(p['monto']),
      pendienteDesde: _txtOpc(p['desde']),
      pendienteHasta: _txtOpc(p['hasta']),
      diasMes: _int(m['dias_trabajados']),
      ganadoMes: _dbl(m['devengado']),
      pagadoMes: _dbl(m['pagado']),
      pagos: [for (final x in _lista(j['pagos'])) PagoRecibido.fromJson(_mapa(x))],
    );
  }
}
