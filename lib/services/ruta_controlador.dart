// Los parámetros con nombre no pueden ser privados: se asignan en la lista de inicialización.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/api_error.dart';
import '../models/entrega.dart';
import '../models/foto_comprobante.dart';
import 'entregas_servicio.dart';
import 'formato.dart';
import 'mensajes.dart';

enum EstadoRuta {
  /// Aún no se pidió nada.
  inicial,

  /// Primera carga (sin datos que mostrar todavía).
  cargando,

  /// Hay entregas.
  listo,

  /// El backend respondió sin entregas para hoy.
  vacio,

  /// La carga falló y no hay datos: mostrar el error con "Reintentar".
  error,

  /// El backend dijo que la sesión ya no sirve. SesionControlador ya llevó la
  /// app al login; aquí solo se descartan los datos y no se muestra error.
  sesionVencida,
}

/// Resultado de confirmar una entrega, listo para mostrar en un SnackBar.
class ResultadoConfirmacion {
  const ResultadoConfirmacion._({
    required this.exito,
    this.mensaje,
    this.nota,
    this.desactualizada = false,
    this.montoCobrado,
    this.errorFoto = false,
    this.quitarFoto = false,
  });

  /// Confirmada en esta petición.
  final bool exito;

  /// Texto para el usuario (null si la sesión venció: el login ya informa).
  final String? mensaje;

  /// Nota actualizada (solo si [exito]).
  final NotaEntrega? nota;

  /// La entrega cambió en el servidor (ya entregada, ya no asignada o para
  /// otro día): hay que volver a pedir sus datos.
  final bool desactualizada;

  /// Cobro registrado con esta confirmación (solo si [exito] y se envió un
  /// cobro): el monto de este pedido, nunca un saldo de la tienda.
  final double? montoCobrado;

  /// Plan R2: el error es de la foto del comprobante ([mensaje] va junto a la
  /// foto, no abajo del diálogo). No se confirmó la entrega.
  final bool errorFoto;

  /// La foto ya no sirve (rechazada por el backend o el servidor no recibe
  /// fotos): hay que quitarla o elegir otra. Si es false y [errorFoto], se
  /// conserva para reintentar (red o almacenamiento caído).
  final bool quitarFoto;
}

/// Estado de "Mi ruta de hoy".
///
/// - Muestra exactamente lo que devuelve el backend (qué entregas, en qué orden y
///   si están atrasadas): no filtra ni reordena nada por su cuenta.
/// - Una sola petición de carga a la vez: tocar "Reintentar" o refrescar varias
///   veces reutiliza la que está en curso.
/// - Una sola confirmación por entrega a la vez.
/// - Un 401 de sesión inválida lo resuelve SesionControlador (lleva al login);
///   aquí se pasa a [EstadoRuta.sesionVencida] sin mostrar error.
class RutaControlador extends ChangeNotifier {
  RutaControlador({required EntregasServicio servicio, bool observarCicloVida = true})
    : _servicio = servicio {
    if (observarCicloVida) {
      _ciclo = AppLifecycleListener(onResume: alReanudar);
    }
  }

  final EntregasServicio _servicio;
  AppLifecycleListener? _ciclo;
  bool _liberado = false;

  EstadoRuta _estado = EstadoRuta.inicial;
  RutaDeHoy? _ruta;
  String? _error;
  String? _avisoRefresco;
  bool _refrescando = false;

  Future<void>? _cargaEnCurso;
  Future<void>? _recargaEncolada;
  final Map<int, Future<ResultadoConfirmacion>> _confirmaciones = {};
  final Set<int> _subiendo = {};

  EstadoRuta get estado => _estado;

  /// Datos tal como los devolvió el backend (null si no hay).
  RutaDeHoy? get ruta => _ruta;

  /// Entregas en el orden del backend.
  List<EntregaResumen> get entregas => _ruta?.entregas ?? const [];

  /// Texto del error de la primera carga (estado [EstadoRuta.error]).
  String? get error => _error;

  /// Falló un refresco pero se conservan los datos anteriores.
  String? get avisoRefresco => _avisoRefresco;

  /// Hay un refresco en curso con datos ya visibles.
  bool get refrescando => _refrescando;

  /// Hay una carga en curso (para deshabilitar "Reintentar").
  bool get cargandoAlgo => _cargaEnCurso != null;

  bool estaConfirmando(int pedidoId) => _confirmaciones.containsKey(pedidoId);

  /// Plan R2: se está subiendo la foto del comprobante de esa entrega.
  bool estaSubiendo(int pedidoId) => _subiendo.contains(pedidoId);

  /// "1 de 3 entregadas" según el resumen del backend.
  String get progreso {
    final r = _ruta;
    if (r == null) return '';
    return '${r.entregadas} de ${r.total} entregadas';
  }

  /// Lo cobrado hoy por el repartidor, tal como lo da el resumen del backend
  /// (`resumen.cobrado_hoy`). La app no lo suma por su cuenta.
  double get cobradoHoy => _ruta?.cobradoHoy ?? 0;

  /// "Cobrado hoy: $X" (vacío si aún no hay datos).
  String get cobradoHoyTexto => _ruta == null ? '' : 'Cobrado hoy: ${Formato.dinero(cobradoHoy)}';

  /// Carga la ruta. Si ya hay una carga en curso devuelve esa misma (no
  /// dispara otra petición).
  Future<void> cargar() => _cargaEnCurso ??= _cargar();

  /// Pull to refresh: igual que [cargar] (conserva la lista mientras tanto).
  Future<void> refrescar() => cargar();

  /// Al volver la app a primer plano se refresca, salvo si la sesión venció.
  void alReanudar() {
    if (_liberado || _estado == EstadoRuta.inicial || _estado == EstadoRuta.sesionVencida) return;
    unawaited(cargar());
  }

  /// Carga garantizando que la petición empieza después de ahora (para ver el
  /// resultado de una confirmación). Varias llamadas seguidas comparten una.
  Future<void> _recargarDespues() {
    final enCurso = _cargaEnCurso;
    if (enCurso == null) return cargar();
    return _recargaEncolada ??= enCurso.then((_) {
      _recargaEncolada = null;
      return cargar();
    });
  }

  Future<void> _cargar() async {
    _avisoRefresco = null;
    if (_ruta == null) {
      _estado = EstadoRuta.cargando;
      _error = null;
    } else {
      _refrescando = true;
    }
    _avisar();

    try {
      final r = await _servicio.rutaDeHoy();
      if (_liberado) return;
      _ruta = r;
      _error = null;
      _estado = r.vacia ? EstadoRuta.vacio : EstadoRuta.listo;
    } on ApiError catch (e) {
      if (_liberado) return;
      if (e.esSesionInvalida) {
        _descartarPorSesion();
      } else if (_ruta != null) {
        _avisoRefresco = Mensajes.deError(e);
      } else {
        _error = Mensajes.deError(e);
        _estado = EstadoRuta.error;
      }
    } catch (_) {
      if (_liberado) return;
      if (_ruta != null) {
        _avisoRefresco = Mensajes.inesperado;
      } else {
        _error = Mensajes.inesperado;
        _estado = EstadoRuta.error;
      }
    } finally {
      _refrescando = false;
      _cargaEnCurso = null;
      _avisar();
    }
  }

  /// Confirma una entrega y, si se indica [montoCobro], registra su cobro
  /// (RF-44): al contado, el total del pedido; a crédito, un abono opcional.
  /// Si ya se está confirmando esa misma entrega, devuelve el resultado de la
  /// petición en curso (no envía otra).
  ///
  /// Plan R2: con [foto] y cobro por transferencia, primero se sube la foto
  /// (pedir URL y subir) y después se confirma con su llave en `cobro.archivo`.
  /// Si la subida falla, la entrega NO se confirma.
  Future<ResultadoConfirmacion> confirmar(
    int pedidoId, {
    String? observacion,
    double? montoCobro,
    String? metodo,
    String? comprobante,
    FotoComprobante? foto,
  }) {
    final enCurso = _confirmaciones[pedidoId];
    if (enCurso != null) return enCurso;
    final f = _confirmar(
      pedidoId,
      observacion: observacion,
      montoCobro: montoCobro,
      metodo: metodo,
      comprobante: comprobante,
      foto: foto,
    ).whenComplete(() {
      _confirmaciones.remove(pedidoId);
      _avisar();
    });
    _confirmaciones[pedidoId] = f;
    _avisar();
    return f;
  }

  Future<ResultadoConfirmacion> _confirmar(
    int pedidoId, {
    String? observacion,
    double? montoCobro,
    String? metodo,
    String? comprobante,
    FotoComprobante? foto,
  }) async {
    try {
      String? archivo;
      if (foto != null && montoCobro != null && metodo == MetodoPago.transferencia) {
        _subiendo.add(pedidoId);
        _avisar();
        try {
          archivo = await _servicio.subirComprobante(pedidoId, foto);
        } finally {
          _subiendo.remove(pedidoId);
          _avisar();
        }
      }
      final nota = await _servicio.confirmar(
        pedidoId,
        observacion: observacion,
        montoCobro: montoCobro,
        metodo: metodo,
        comprobante: comprobante,
        archivo: archivo,
      );
      // Se recarga la lista: trae el estado nuevo y "Cobrado hoy" del backend.
      unawaited(_recargarDespues());
      return ResultadoConfirmacion._(
        exito: true,
        mensaje: montoCobro == null ? Mensajes.entregaConfirmada : Mensajes.entregaYCobro(montoCobro),
        nota: nota,
        montoCobrado: montoCobro,
      );
    } on ApiError catch (e) {
      if (e.esSesionInvalida) {
        _descartarPorSesion();
        return const ResultadoConfirmacion._(exito: false);
      }
      // Ya entregada, ya no asignada o fuera de fecha: la lista está
      // desactualizada, se recarga para mostrar el estado real. Un 409
      // ABONO_EXCEDE_SALDO o un 400 del cobro NO: el pedido sigue igual y el
      // diálogo queda abierto con el error y lo escrito.
      final desactualizada = e.codigo == 'ENTREGA_NO_CONFIRMABLE' ||
          e.codigo == 'ENTREGA_NO_ENCONTRADA' ||
          e.codigo == 'ENTREGA_FUTURA' ||
          e.codigo == 'COMPROBANTE_NO_PERMITIDO';
      if (desactualizada) unawaited(_recargarDespues());
      final foto = _errorDeFoto(e);
      return ResultadoConfirmacion._(
        exito: false,
        mensaje: foto?.mensaje ?? Mensajes.deError(e),
        desactualizada: desactualizada,
        errorFoto: foto != null,
        quitarFoto: foto?.quitar ?? false,
      );
    } catch (_) {
      return const ResultadoConfirmacion._(exito: false, mensaje: Mensajes.inesperado);
    }
  }

  /// Plan R2: si el error es de la foto, su texto y si hay que quitarla.
  /// Se conserva para reintentar si la subida falló o el almacenamiento está
  /// caído; si el backend la rechazó (400 en `cobro.archivo`), ya estaba usada
  /// o el servidor no recibe fotos, se quita.
  static ({String mensaje, bool quitar})? _errorDeFoto(ApiError e) {
    switch (e.codigo) {
      case 'SUBIDA_FALLIDA':
      case 'ALMACENAMIENTO_NO_DISPONIBLE':
        return (mensaje: Mensajes.deError(e), quitar: false);
      case 'ALMACENAMIENTO_NO_CONFIGURADO':
      case 'COMPROBANTE_YA_USADO':
        return (mensaje: Mensajes.deError(e), quitar: true);
      case 'VALIDACION':
        for (final err in e.errores) {
          final campo = err['campo'] ?? '';
          if (campo == 'cobro.archivo' || campo == 'tipo_mime' || campo == 'tamano_bytes') {
            final texto = err['mensaje'] ?? '';
            return (mensaje: texto.isNotEmpty ? texto : Mensajes.validacion, quitar: true);
          }
        }
    }
    return null;
  }

  void _descartarPorSesion() {
    _ruta = null;
    _error = null;
    _avisoRefresco = null;
    _estado = EstadoRuta.sesionVencida;
  }

  void _avisar() {
    if (!_liberado) notifyListeners();
  }

  @override
  void dispose() {
    _liberado = true;
    _ciclo?.dispose();
    super.dispose();
  }

  // ---- Textos de las etiquetas (no dependen solo del color) ----

  /// Etiquetas de una entrega en el orden en que se muestran. "Atrasada" es
  /// texto con la fecha original, no solo un color.
  static List<String> etiquetas(EntregaResumen e) => [
    if (e.entregada) 'Entregado' else if (e.pendiente) 'Despachado' else e.estado,
    if (e.atrasada && !e.entregada) 'Atrasada · del ${Formato.fechaCorta(e.fechaEntrega)}',
  ];
}
