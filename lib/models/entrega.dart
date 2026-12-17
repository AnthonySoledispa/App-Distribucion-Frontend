// Modelos de "Mi ruta de hoy" y de la nota de entrega (Módulo 5), con el cobro
// de cada entrega (Módulo 6). La app nunca recibe ni muestra el saldo, el límite
// ni el crédito de la tienda (D4): solo los montos de cada pedido.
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

/// Coordenada de la tienda (Modulo 8): number o null (sin ubicacion o backend anterior).
double? _coord(Object? v) => v is num ? v.toDouble() : null;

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

/// Tipo de pago de un pedido.
abstract final class TipoPago {
  static const contado = 'contado';
  static const credito = 'credito';
}

/// Métodos de pago que acepta el backend (M6).
abstract final class MetodoPago {
  static const efectivo = 'efectivo';
  static const transferencia = 'transferencia';
  static const todos = [efectivo, transferencia];
}

/// Un pago válido de la entrega (contado al confirmar o abono).
class PagoEntrega {
  const PagoEntrega({
    required this.numero,
    required this.tipo,
    required this.monto,
    required this.metodo,
    required this.fechaPago,
  });

  final String numero;

  /// 'contado' o 'abono'.
  final String tipo;
  final double monto;
  final String metodo;

  /// 'YYYY-MM-DD' (día del negocio).
  final String fechaPago;

  factory PagoEntrega.fromJson(Map<String, dynamic> j) => PagoEntrega(
    numero: _txt(j['numero']),
    tipo: _txt(j['tipo']),
    monto: _dbl(j['monto']),
    metodo: _txt(j['metodo']),
    fechaPago: _txt(j['fecha_pago']),
  );
}

/// Cobro de UNA entrega (RF-44): solo montos de este pedido, nunca de la tienda.
class CobroEntrega {
  const CobroEntrega({
    required this.tipoPago,
    required this.total,
    required this.cobrado,
    required this.porCobrar,
    required this.cobrable,
    required this.metodos,
    required this.pagos,
  });

  final String tipoPago;
  final double total;

  /// Suma de los pagos válidos de este pedido.
  final double cobrado;

  /// Despachado: el total. Entregado: lo pendiente de este pedido en crédito, 0 en contado.
  final double porCobrar;

  /// Se puede cobrar al confirmar (lo decide el backend).
  final bool cobrable;
  final List<String> metodos;
  final List<PagoEntrega> pagos;

  bool get esContado => tipoPago == TipoPago.contado;

  factory CobroEntrega.fromJson(Map<String, dynamic> j) => CobroEntrega(
    tipoPago: _txt(j['tipo_pago']),
    total: _dbl(j['total']),
    cobrado: j['cobrado'] == null ? 0 : _dbl(j['cobrado']),
    porCobrar: j['por_cobrar'] == null ? 0 : _dbl(j['por_cobrar']),
    cobrable: _bool(j['cobrable']),
    metodos: j['metodos'] == null
        ? MetodoPago.todos
        : [for (final m in _lista(j['metodos'])) _txt(m)],
    pagos: j['pagos'] == null
        ? const []
        : [for (final p in _lista(j['pagos'])) PagoEntrega.fromJson(_mapa(p))],
  );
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
    this.latitud,
    this.longitud,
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

  /// Ubicacion de la tienda (Modulo 8); null si el administrador no la marco.
  final double? latitud;
  final double? longitud;

  bool get entregada => estado == EstadoEntrega.entregado;
  bool get pendiente => estado == EstadoEntrega.despachado;
  bool get tieneUbicacion => latitud != null && longitud != null;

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
    latitud: _coord(j['latitud']),
    longitud: _coord(j['longitud']),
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
    this.cobradoHoy = 0,
  });

  /// Día del negocio ('YYYY-MM-DD'), decidido por el backend.
  final String fecha;
  final List<AsignacionHoy> asignaciones;
  final List<EntregaResumen> entregas;
  final int total;
  final int pendientes;
  final int entregadas;

  /// Lo que cobró hoy este repartidor (solo sus pagos válidos, D14); 0 si no viene.
  final double cobradoHoy;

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
      cobradoHoy: resumen['cobrado_hoy'] == null ? 0 : _dbl(resumen['cobrado_hoy']),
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
    this.cobro,
    this.latitud,
    this.longitud,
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

  /// Cobro de esta entrega (M6). null = sin datos de cobro (backend anterior al M6).
  final CobroEntrega? cobro;

  /// Ubicacion de la tienda (Modulo 8); null si no tiene.
  final double? latitud;
  final double? longitud;

  bool get entregada => estado == EstadoEntrega.entregado;
  bool get tieneUbicacion => latitud != null && longitud != null;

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
      cobro: j['cobro'] == null ? null : CobroEntrega.fromJson(_mapa(j['cobro'])),
      latitud: _coord(cli['latitud']),
      longitud: _coord(cli['longitud']),
    );
  }
}
