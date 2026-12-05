// Modelos de "Mi ruta de hoy" y de la nota de entrega (Módulo 5).
// Los montos llegan como número JSON (int o double) y se guardan como double.
// Las fechas de entrega llegan como 'YYYY-MM-DD' (día del negocio) y se guardan
// como texto; los instantes (despachado_en, entregado_en) llegan en UTC (ISO 8601).

double _dbl(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) {
    final n = double.tryParse(v);
    if (n != null) return n;
  }
  throw const FormatException('número inválido');
}

int _int(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  throw const FormatException('entero inválido');
}

String _txt(Object? v) {
  if (v is String) return v;
  throw const FormatException('texto inválido');
}

String? _txtOpc(Object? v) => v is String && v.isNotEmpty ? v : null;

bool _bool(Object? v) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  return false;
}

DateTime? _instante(Object? v) {
  if (v is! String || v.isEmpty) return null;
  final d = DateTime.tryParse(v);
  if (d == null) throw const FormatException('fecha inválida');
  return d.toUtc();
}

Map<String, dynamic> _mapa(Object? v) {
  if (v is Map<String, dynamic>) return v;
  throw const FormatException('objeto inválido');
}

List<dynamic> _lista(Object? v) {
  if (v is List) return v;
  throw const FormatException('lista inválida');
}

/// Estados de un pedido que ve el repartidor.
abstract final class EstadoEntrega {
  static const despachado = 'despachado';
  static const entregado = 'entregado';
}

/// Una entrega en la lista de "Mi ruta de hoy".
class EntregaResumen {
  const EntregaResumen({
    required this.pedidoId,
    required this.numero,
    required this.notaNumero,
    required this.clienteNombre,
    required this.rutaNombre,
    required this.fechaEntrega,
    required this.atrasada,
    required this.estado,
    required this.tipoPago,
    required this.total,
    required this.totalLineas,
    this.contacto,
    this.telefono,
    this.direccion,
    this.entregadoEn,
  });

  final int pedidoId;
  final String numero;
  final String notaNumero;
  final String clienteNombre;
  final String? contacto;
  final String? telefono;
  final String? direccion;
  final String rutaNombre;

  /// 'YYYY-MM-DD'
  final String fechaEntrega;
  final bool atrasada;
  final String estado;
  final String tipoPago;
  final double total;
  final int totalLineas;
  final DateTime? entregadoEn;

  bool get entregada => estado == EstadoEntrega.entregado;
  bool get pendiente => estado == EstadoEntrega.despachado;

  factory EntregaResumen.fromJson(Map<String, dynamic> j) => EntregaResumen(
    pedidoId: _int(j['pedido_id']),
    numero: _txt(j['numero']),
    notaNumero: _txt(j['nota_numero']),
    clienteNombre: _txt(j['cliente_nombre']),
    contacto: _txtOpc(j['contacto']),
    telefono: _txtOpc(j['telefono']),
    direccion: _txtOpc(j['direccion']),
    rutaNombre: _txt(j['ruta_nombre']),
    fechaEntrega: _txt(j['fecha_entrega']),
    atrasada: _bool(j['atrasada']),
    estado: _txt(j['estado']),
    tipoPago: _txt(j['tipo_pago']),
    total: _dbl(j['total']),
    totalLineas: j['total_lineas'] == null ? 0 : _int(j['total_lineas']),
    entregadoEn: _instante(j['entregado_en']),
  );
}

/// Ruta asignada al repartidor en el día.
class AsignacionHoy {
  const AsignacionHoy({required this.id, required this.rutaId, required this.rutaNombre});

  final int id;
  final int rutaId;
  final String rutaNombre;

  factory AsignacionHoy.fromJson(Map<String, dynamic> j) => AsignacionHoy(
    id: _int(j['id']),
    rutaId: _int(j['ruta_id']),
    rutaNombre: _txt(j['ruta_nombre']),
  );
}

/// Respuesta de GET /repartidor/ruta-hoy.
class RutaDeHoy {
  const RutaDeHoy({
    required this.fecha,
    required this.asignaciones,
    required this.entregas,
    required this.total,
    required this.pendientes,
    required this.entregadas,
  });

  /// Día del negocio ('YYYY-MM-DD'), decidido por el backend.
  final String fecha;
  final List<AsignacionHoy> asignaciones;
  final List<EntregaResumen> entregas;
  final int total;
  final int pendientes;
  final int entregadas;

  bool get vacia => entregas.isEmpty;

  factory RutaDeHoy.fromJson(Map<String, dynamic> j) {
    final resumen = _mapa(j['resumen']);
    return RutaDeHoy(
      fecha: _txt(j['fecha']),
      asignaciones: [
        for (final a in _lista(j['asignaciones'])) AsignacionHoy.fromJson(_mapa(a)),
      ],
      entregas: [
        for (final e in _lista(j['entregas'])) EntregaResumen.fromJson(_mapa(e)),
      ],
      total: _int(resumen['total']),
      pendientes: _int(resumen['pendientes']),
      entregadas: _int(resumen['entregadas']),
    );
  }
}

/// Línea de la nota de entrega.
class LineaNota {
  const LineaNota({
    required this.productoNombre,
    required this.unidadAbreviatura,
    required this.cantidad,
    required this.precioUnitario,
    required this.subtotal,
  });

  final String productoNombre;
  final String unidadAbreviatura;
  final double cantidad;
  final double precioUnitario;
  final double subtotal;

  factory LineaNota.fromJson(Map<String, dynamic> j) => LineaNota(
    productoNombre: _txt(j['producto_nombre']),
    unidadAbreviatura: _txtOpc(j['unidad_abreviatura']) ?? '',
    cantidad: _dbl(j['cantidad']),
    precioUnitario: _dbl(j['precio_unitario']),
    subtotal: _dbl(j['subtotal']),
  );
}

/// Respuesta de GET /repartidor/entregas/:id y de PATCH .../confirmar.
class NotaEntrega {
  const NotaEntrega({
    required this.pedidoId,
    required this.numero,
    required this.notaNumero,
    required this.estado,
    required this.tipoPago,
    required this.total,
    required this.fechaEntrega,
    required this.rutaNombre,
    required this.atrasada,
    required this.clienteNombre,
    required this.lineas,
    required this.confirmable,
    this.despachadoEn,
    this.entregadoEn,
    this.contacto,
    this.telefono,
    this.direccion,
  });

  final int pedidoId;
  final String numero;
  final String notaNumero;
  final String estado;
  final String tipoPago;
  final double total;

  /// 'YYYY-MM-DD'
  final String fechaEntrega;
  final DateTime? despachadoEn;
  final DateTime? entregadoEn;
  final String rutaNombre;
  final bool atrasada;
  final String clienteNombre;
  final String? contacto;
  final String? telefono;
  final String? direccion;
  final List<LineaNota> lineas;

  /// Lo decide el backend: despachada y con fecha de entrega hasta hoy.
  final bool confirmable;

  bool get entregada => estado == EstadoEntrega.entregado;

  factory NotaEntrega.fromJson(Map<String, dynamic> j) {
    final c = _mapa(j['cabecera']);
    final cli = _mapa(j['cliente']);
    return NotaEntrega(
      pedidoId: _int(c['pedido_id']),
      numero: _txt(c['numero']),
      notaNumero: _txt(c['nota_numero']),
      estado: _txt(c['estado']),
      tipoPago: _txt(c['tipo_pago']),
      total: _dbl(c['total']),
      fechaEntrega: _txt(c['fecha_entrega']),
      despachadoEn: _instante(c['despachado_en']),
      entregadoEn: _instante(c['entregado_en']),
      rutaNombre: _txt(c['ruta_nombre']),
      atrasada: _bool(c['atrasada']),
      clienteNombre: _txt(cli['nombre']),
      contacto: _txtOpc(cli['contacto']),
      telefono: _txtOpc(cli['telefono']),
      direccion: _txtOpc(cli['direccion']),
      lineas: [for (final l in _lista(j['lineas'])) LineaNota.fromJson(_mapa(l))],
      confirmable: _bool(j['confirmable']),
    );
  }
}
