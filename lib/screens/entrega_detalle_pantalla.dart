import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config/tema.dart';
import '../models/api_error.dart';
import '../models/entrega.dart';
import '../models/foto_comprobante.dart';
import '../services/entregas_servicio.dart';
import '../services/formato.dart';
import '../services/formato_monto.dart';
import '../services/mensajes.dart';
import '../services/ruta_controlador.dart';
import '../services/selector_fotos.dart';
import '../services/validaciones.dart';
import '../widgets/boton_como_llegar.dart';
import '../widgets/mapa_entregas.dart';
import '../widgets/mensaje_alerta.dart';
import '../widgets/seguimiento_entrega.dart';
import '../widgets/tarjeta_entrega.dart';
import 'package:latlong2/latlong.dart';

/// Detalle de una entrega con la nota completa (RF-38) y "Confirmar entrega"
/// (RF-37). Requiere un [RutaControlador] en el árbol (el de Mi ruta de hoy):
/// la confirmación pasa por él para no enviarse dos veces y para recargar la
/// lista. Al confirmar, cierra la pantalla devolviendo el texto de éxito.
///
/// Módulo 6: sección "Cobro" (RF-44) y confirmación con el cobro del pedido.
/// No muestra saldo ni crédito de la tienda; solo el cobro de este pedido
/// (D4: el backend tampoco los envía).
class EntregaDetallePantalla extends StatefulWidget {
  const EntregaDetallePantalla({super.key, required this.pedidoId});

  final int pedidoId;

  @override
  State<EntregaDetallePantalla> createState() => _EntregaDetallePantallaState();
}

class _EntregaDetallePantallaState extends State<EntregaDetallePantalla> {
  // Vive con la pantalla: lo escrito no se pierde si el diálogo se cierra o
  // si la confirmación falla.
  final _observacion = TextEditingController();
  final _desplazamiento = ScrollController();

  NotaEntrega? _nota;
  String? _error;
  bool _errorEsDefinitivo = false;
  String? _aviso;
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _observacion.dispose();
    _desplazamiento.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    if (_cargando) return;
    setState(() => _cargando = true);
    try {
      final n = await context.read<EntregasServicio>().detalle(widget.pedidoId);
      if (!mounted) return;
      setState(() {
        _nota = n;
        _error = null;
      });
    } on ApiError catch (e) {
      if (!mounted || e.esSesionInvalida) return; // La puerta lleva al login.
      setState(() {
        _error = Mensajes.deError(e);
        _errorEsDefinitivo = e.codigo == 'ENTREGA_NO_ENCONTRADA';
        if (_errorEsDefinitivo) {
          // Ya no es suya: no se siguen mostrando sus datos.
          _nota = null;
          _aviso = null;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = Mensajes.inesperado);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _abrirConfirmacion(NotaEntrega n) async {
    final ruta = context.read<RutaControlador>();
    final r = await showDialog<ResultadoConfirmacion>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: false,
      builder: (_) => ChangeNotifierProvider<RutaControlador>.value(
        value: ruta,
        child: DialogoConfirmarEntrega(nota: n, observacion: _observacion),
      ),
    );
    if (!mounted || r == null) return;
    if (r.exito) {
      Navigator.of(context).pop(r.mensaje);
      return;
    }
    if (r.desactualizada) {
      // Ya entregada, ya no asignada o para otro día: se muestra el motivo y
      // se vuelve a pedir la entrega (la lista ya se está recargando).
      setState(() => _aviso = r.mensaje);
      _subirAlInicio();
      await _cargar();
      _subirAlInicio();
    }
  }

  /// El aviso aparece arriba: se sube para que se vea (el usuario estaba
  /// abajo, junto al botón).
  void _subirAlInicio() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _desplazamiento.hasClients) {
        _desplazamiento.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = _nota;
    return Scaffold(
      appBar: AppBar(title: Text(n == null ? 'Entrega' : 'Entrega ${n.numero}')),
      body: SafeArea(child: _cuerpo(n)),
    );
  }

  Widget _cuerpo(NotaEntrega? n) {
    if (n == null && _cargando) {
      return Center(
        child: Semantics(
          label: 'Cargando la entrega',
          child: const CircularProgressIndicator(),
        ),
      );
    }
    if (n == null) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          MensajeAlerta.error(_error ?? Mensajes.inesperado),
          const SizedBox(height: 16),
          if (!_errorEsDefinitivo) ...[
            _BotonAncho(
              texto: 'Reintentar',
              icono: Icons.refresh,
              alPresionar: _cargando ? null : _cargar,
              principal: false,
            ),
            const SizedBox(height: 12),
          ],
          _BotonAncho(
            texto: 'Volver a Mi ruta',
            icono: Icons.arrow_back,
            alPresionar: () => Navigator.of(context).pop(),
            principal: false,
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        controller: _desplazamiento,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          if (_aviso != null) ...[
            MensajeAlerta.error(_aviso!),
            const SizedBox(height: 16),
          ],
          if (_error != null && _error != _aviso) ...[
            MensajeAlerta.error(_error!),
            const SizedBox(height: 16),
          ],
          _Cabecera(nota: n),
          const SizedBox(height: 16),
          SeguimientoEntrega(nota: n),
          const SizedBox(height: 16),
          _Seccion(titulo: 'Tienda', hijos: _datosTienda(n)),
          const SizedBox(height: 16),
          _Seccion(titulo: 'Productos', hijos: [_Lineas(nota: n)]),
          if (_SeccionCobro.seMuestra(n)) ...[
            const SizedBox(height: 16),
            _Seccion(titulo: 'Cobro', hijos: [_SeccionCobro(nota: n)]),
          ],
          const SizedBox(height: 20),
          _Accion(nota: n, alConfirmar: () => _abrirConfirmacion(n)),
        ],
      ),
    );
  }

  List<Widget> _datosTienda(NotaEntrega n) => [
    _Dato(icono: Icons.storefront_outlined, etiqueta: 'Tienda', valor: n.clienteNombre),
    if (n.contacto != null)
      _Dato(icono: Icons.person_outline, etiqueta: 'Contacto', valor: n.contacto!),
    if (n.telefono != null)
      _Dato(icono: Icons.phone_outlined, etiqueta: 'Teléfono', valor: n.telefono!, copiable: true),
    if (n.direccion != null)
      _Dato(icono: Icons.place_outlined, etiqueta: 'Dirección', valor: n.direccion!),
    // Modulo 8: mapa pequeño de la tienda y "Cómo llegar" (solo si falta entregar).
    if (n.tieneUbicacion) ...[
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 160,
          child: MapaEntregas(
            interactivo: false,
            paradas: [
              ParadaMapa(
                clave: n.pedidoId,
                numero: 1,
                punto: LatLng(n.latitud!, n.longitud!),
                titulo: n.clienteNombre,
                entregada: n.entregada,
                destacada: !n.entregada,
              ),
            ],
          ),
        ),
      ),
    ],
    if (!n.entregada && BotonComoLlegar.enlace(latitud: n.latitud, longitud: n.longitud, direccion: n.direccion) != null)
      Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 8),
        child: SizedBox(
          width: double.infinity,
          child: BotonComoLlegar(latitud: n.latitud, longitud: n.longitud, direccion: n.direccion, principal: false),
        ),
      ),
  ];
}

String textoFormaPago(String tipo) => switch (tipo) {
  'contado' => 'Contado',
  'credito' => 'Crédito',
  _ => tipo,
};

/// Número NE, pedido, estado, fecha, ruta y total con forma de pago.
class _Cabecera extends StatelessWidget {
  const _Cabecera({required this.nota});

  final NotaEntrega nota;

  @override
  Widget build(BuildContext context) {
    final n = nota;
    final etiquetas = [
      if (n.entregada) 'Entregado' else if (n.estado == EstadoEntrega.despachado) 'Despachado' else n.estado,
      if (n.atrasada && !n.entregada) 'Atrasada · del ${Formato.fechaCorta(n.fechaEntrega)}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text('Nota de entrega ${n.notaNumero}', style: EstilosTexto.titulo(tamano: 24)),
        ),
        const SizedBox(height: 4),
        Text(
          'Pedido ${n.numero} · Entrega del ${Formato.fechaCorta(n.fechaEntrega)} · ${n.rutaNombre}',
          style: EstilosTexto.cuerpo(tamano: 14),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final t in etiquetas) EtiquetaEstado(texto: t)],
        ),
        const SizedBox(height: 14),
        Semantics(
          container: true,
          label: 'Total ${Formato.dinero(n.total)}, forma de pago ${textoFormaPago(n.tipoPago)}',
          excludeSemantics: true,
          child: Wrap(
            spacing: 16,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text('Total ${Formato.dinero(n.total)}', style: EstilosTexto.titulo(tamano: 26)),
              Text(
                'Forma de pago: ${textoFormaPago(n.tipoPago)}',
                style: EstilosTexto.cuerpo(negrita: true),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion({required this.titulo, required this.hijos});

  final String titulo;
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: ColoresDistriGO.texto.withValues(alpha: 0.12)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text(titulo, style: EstilosTexto.titulo(tamano: 18))),
            const SizedBox(height: 6),
            ...hijos,
          ],
        ),
      ),
    );
  }
}

/// Fila "etiqueta: valor" de al menos 48 dp. El teléfono se puede copiar con
/// un toque largo (sin paquetes nuevos para llamar).
class _Dato extends StatelessWidget {
  const _Dato({
    required this.icono,
    required this.etiqueta,
    required this.valor,
    this.copiable = false,
  });

  final IconData icono;
  final String etiqueta;
  final String valor;
  final bool copiable;

  Future<void> _copiar(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: valor));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Teléfono copiado.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fila = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, size: 22, color: ColoresDistriGO.texto.withValues(alpha: 0.7)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    etiqueta,
                    style: EstilosTexto.cuerpo(
                      tamano: 13,
                      color: ColoresDistriGO.texto.withValues(alpha: 0.75),
                    ),
                  ),
                  Text(valor, style: EstilosTexto.cuerpo(negrita: true)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      container: true,
      label: '$etiqueta: $valor',
      hint: copiable ? 'Mantenga presionado para copiar' : null,
      excludeSemantics: true,
      // excludeSemantics descarta la acción del InkWell: se repite aquí para
      // que el lector de pantalla también pueda copiar.
      onLongPress: copiable ? () => _copiar(context) : null,
      child: copiable
          ? InkWell(onLongPress: () => _copiar(context), child: fila)
          : fila,
    );
  }
}

/// Líneas con cantidad, precio y subtotal, y el total al final.
class _Lineas extends StatelessWidget {
  const _Lineas({required this.nota});

  final NotaEntrega nota;

  @override
  Widget build(BuildContext context) {
    final suave = ColoresDistriGO.texto.withValues(alpha: 0.75);
    return Column(
      children: [
        for (final l in nota.lineas)
          Semantics(
            container: true,
            label: '${l.productoNombre}, ${Formato.cantidad(l.cantidad)} ${l.unidadAbreviatura} '
                'a ${Formato.dinero(l.precioUnitario)}, subtotal ${Formato.dinero(l.subtotal)}',
            excludeSemantics: true,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: ColoresDistriGO.texto.withValues(alpha: 0.08)),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.productoNombre, style: EstilosTexto.cuerpo(negrita: true)),
                        Text(
                          '${Formato.cantidad(l.cantidad)} ${l.unidadAbreviatura} × ${Formato.dinero(l.precioUnitario)}',
                          style: EstilosTexto.cuerpo(tamano: 14, color: suave),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(Formato.dinero(l.subtotal), style: EstilosTexto.cuerpo(negrita: true)),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(child: Text('Total', style: EstilosTexto.cuerpo(negrita: true))),
              Text(Formato.dinero(nota.total), style: EstilosTexto.cuerpo(tamano: 18, negrita: true)),
            ],
          ),
        ),
      ],
    );
  }
}

String textoMetodo(String metodo) => switch (metodo) {
  MetodoPago.efectivo => 'Efectivo',
  MetodoPago.transferencia => 'Transferencia',
  _ => metodo,
};

/// Cobro de ESTE pedido (RF-44, RF-41). Nunca el saldo de la tienda.
/// - Contado y por entregar: "Cobrar al contado: $X".
/// - Crédito y por entregar: el abono es opcional.
/// - Entregado: lo cobrado, los pagos y, a crédito, lo pendiente de este pedido.
class _SeccionCobro extends StatelessWidget {
  const _SeccionCobro({required this.nota});

  final NotaEntrega nota;

  /// Por entregar siempre se muestra; entregado, solo si el backend envió el cobro.
  static bool seMuestra(NotaEntrega n) => !n.entregada || n.cobro != null;

  @override
  Widget build(BuildContext context) {
    final n = nota;
    final c = n.cobro;
    final contado = n.tipoPago == TipoPago.contado;
    final suave = ColoresDistriGO.texto.withValues(alpha: 0.75);

    if (!n.entregada) {
      if (contado) {
        final monto = Formato.dinero(n.total);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Semantics(
            container: true,
            label: 'Cobrar al contado: $monto',
            excludeSemantics: true,
            child: Text.rich(
              TextSpan(
                text: 'Cobrar al contado: ',
                children: [
                  TextSpan(
                    text: monto,
                    style: EstilosTexto.titulo(tamano: 24, color: ColoresDistriGO.principal),
                  ),
                ],
              ),
              style: EstilosTexto.cuerpo(tamano: 18, negrita: true, color: ColoresDistriGO.principal),
            ),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          'Pedido a crédito. Puede registrar un abono (opcional).',
          style: EstilosTexto.cuerpo(),
        ),
      );
    }

    // Entregado (c no es null: lo asegura seMuestra).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Cobrado: ${Formato.dinero(c!.cobrado)}', style: EstilosTexto.cuerpo(tamano: 18, negrita: true)),
        if (!contado) ...[
          const SizedBox(height: 4),
          Text('Pendiente de este pedido: ${Formato.dinero(c.porCobrar)}', style: EstilosTexto.cuerpo()),
        ],
        const SizedBox(height: 6),
        if (c.pagos.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('Sin pagos registrados.', style: EstilosTexto.cuerpo(tamano: 14, color: suave)),
          )
        else
          for (final p in c.pagos)
            Semantics(
              container: true,
              label: 'Pago ${p.numero}, ${Formato.dinero(p.monto)}, ${textoMetodo(p.metodo)}',
              excludeSemantics: true,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: ColoresDistriGO.texto.withValues(alpha: 0.08))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.numero, style: EstilosTexto.cuerpo(negrita: true)),
                          Text(textoMetodo(p.metodo), style: EstilosTexto.cuerpo(tamano: 14, color: suave)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(Formato.dinero(p.monto), style: EstilosTexto.cuerpo(negrita: true)),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

/// "Confirmar entrega" solo si el backend dice que es confirmable; si no, el
/// motivo con los textos de ENTREGA_*. Al contado dice "Confirmar entrega y
/// cobro".
class _Accion extends StatelessWidget {
  const _Accion({required this.nota, required this.alConfirmar});

  final NotaEntrega nota;
  final VoidCallback alConfirmar;

  @override
  Widget build(BuildContext context) {
    final n = nota;
    if (n.confirmable) {
      final enviando = context.select<RutaControlador, bool>((c) => c.estaConfirmando(n.pedidoId));
      final texto = n.tipoPago == TipoPago.contado ? 'Confirmar entrega y cobro' : 'Confirmar entrega';
      return _BotonAncho(
        texto: enviando ? 'Confirmando…' : texto,
        icono: Icons.check_circle_outline,
        alPresionar: enviando ? null : alConfirmar,
      );
    }
    if (n.entregada) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MensajeAlerta.info(Mensajes.entregaYaConfirmada),
          if (n.entregadoEn != null) ...[
            const SizedBox(height: 8),
            Text(
              'Entregado el ${Formato.fechaHora(n.entregadoEn!)}',
              style: EstilosTexto.cuerpo(negrita: true),
            ),
          ],
        ],
      );
    }
    return MensajeAlerta.info(
      n.estado == EstadoEntrega.despachado ? Mensajes.entregaFutura : Mensajes.entregaNoConfirmable,
    );
  }
}

class _BotonAncho extends StatelessWidget {
  const _BotonAncho({
    required this.texto,
    required this.icono,
    required this.alPresionar,
    this.principal = true,
  });

  final String texto;
  final IconData icono;
  final VoidCallback? alPresionar;
  final bool principal;

  @override
  Widget build(BuildContext context) {
    final contenido = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icono),
        const SizedBox(width: 8),
        Flexible(child: Text(texto, textAlign: TextAlign.center)),
      ],
    );
    return ConstrainedBox(
      // 52 px de alto como mínimo; crece si la letra es grande.
      constraints: const BoxConstraints(minHeight: 52, minWidth: double.infinity),
      child: principal
          ? FilledButton(onPressed: alPresionar, child: contenido)
          : OutlinedButton(onPressed: alPresionar, child: contenido),
    );
  }
}

/// Diálogo "¿Confirmar la entrega?" con el cobro de este pedido (M6, RF-44) y
/// observación opcional (≤ 255, con contador).
///
/// - Contado: siempre envía `cobro: {monto: total, metodo, comprobante?}`. Hay
///   que marcar "Recibí $X" para poder confirmar.
/// - Crédito: el abono es opcional ("Registrar abono ahora"); su monto va de
///   0,01 hasta lo pendiente de este pedido.
/// - Transferencia exige el número de comprobante y permite adjuntar una foto
///   opcional (plan R2): se sube antes de confirmar; si la subida falla, la
///   entrega no se confirma y el error sale junto a la foto.
/// - Errores en línea sin enviar nada. Mientras se envía no se puede cerrar ni
///   volver a confirmar. Si falla (red, 409 del abono...) muestra el error y
///   conserva lo escrito.
class DialogoConfirmarEntrega extends StatefulWidget {
  const DialogoConfirmarEntrega({super.key, required this.nota, required this.observacion});

  final NotaEntrega nota;
  final TextEditingController observacion;

  @override
  State<DialogoConfirmarEntrega> createState() => _DialogoConfirmarEntregaState();
}

class _DialogoConfirmarEntregaState extends State<DialogoConfirmarEntrega> {
  final _monto = TextEditingController();
  final _comprobante = TextEditingController();
  final _focoMonto = FocusNode();
  final _focoComprobante = FocusNode();

  bool _enviando = false;
  String? _error;
  bool _recibido = false;
  bool _abonar = false;
  String _metodo = MetodoPago.efectivo;
  String? _errorMonto;
  String? _errorComprobante;
  FotoComprobante? _foto;
  String? _errorFoto;
  bool _eligiendo = false;
  SelectorFotos? _selector;

  /// El de las pruebas (`Provider<SelectorFotos>`) o el de image_picker.
  SelectorFotos get _selectorFotos =>
      _selector ??= Provider.of<SelectorFotos?>(context, listen: false) ?? SelectorFotosImagePicker();

  bool get _contado => widget.nota.tipoPago == TipoPago.contado;

  /// Lo pendiente de ESTE pedido (por cobrar); sin datos de cobro, su total.
  double get _pendiente => widget.nota.cobro?.porCobrar ?? widget.nota.total;

  List<String> get _metodos {
    final m = widget.nota.cobro?.metodos ?? MetodoPago.todos;
    return m.isEmpty ? MetodoPago.todos : m;
  }

  bool get _conCobro => _contado || _abonar;

  @override
  void dispose() {
    _monto.dispose();
    _comprobante.dispose();
    _focoMonto.dispose();
    _focoComprobante.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    if (_enviando) return;
    if (_contado && !_recibido) return;

    // Validación local: sin petición si algo está mal.
    double? monto;
    String? errMonto;
    String? errComp;
    if (_contado) {
      monto = widget.nota.total;
    } else if (_abonar) {
      errMonto = validarMonto(_monto.text, _pendiente);
      if (errMonto == null) monto = Formato.parsearMonto(_monto.text);
    }
    final transferencia = _conCobro && _metodo == MetodoPago.transferencia;
    if (transferencia) errComp = validarComprobante(_comprobante.text);
    if (errMonto != null || errComp != null) {
      setState(() {
        _errorMonto = errMonto;
        _errorComprobante = errComp;
      });
      (errMonto != null ? _focoMonto : _focoComprobante).requestFocus();
      return;
    }

    setState(() {
      _enviando = true;
      _error = null;
      _errorMonto = null;
      _errorComprobante = null;
    });
    final r = await context.read<RutaControlador>().confirmar(
      widget.nota.pedidoId,
      observacion: widget.observacion.text,
      montoCobro: monto,
      metodo: monto == null ? null : _metodo,
      comprobante: transferencia ? _comprobante.text.trim() : null,
      foto: transferencia ? _foto : null,
    );
    if (!mounted) return;
    // Éxito, datos desactualizados o sesión vencida (mensaje null): lo
    // resuelve la pantalla. Otro error: se queda abierto con el texto.
    if (r.exito || r.desactualizada || r.mensaje == null) {
      Navigator.of(context).pop(r);
      return;
    }
    setState(() {
      _enviando = false;
      if (r.errorFoto) {
        _errorFoto = r.mensaje;
        if (r.quitarFoto) _foto = null;
      } else {
        _error = r.mensaje;
      }
    });
  }

  /// Plan R2: "Adjuntar foto (opcional)": Cámara o Galería.
  Future<void> _adjuntarFoto() async {
    if (_enviando || _eligiendo) return;
    final origen = await showModalBottomSheet<OrigenFoto>(
      context: context,
      builder: (hoja) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Cámara'),
              onTap: () => Navigator.of(hoja).pop(OrigenFoto.camara),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galería'),
              onTap: () => Navigator.of(hoja).pop(OrigenFoto.galeria),
            ),
          ],
        ),
      ),
    );
    if (origen == null || !mounted) return;
    setState(() => _eligiendo = true);
    final r = await _selectorFotos.elegir(origen);
    if (!mounted) return;
    setState(() {
      _eligiendo = false;
      if (r.foto != null) {
        _foto = r.foto;
        _errorFoto = null;
      } else if (r.error != null) {
        _errorFoto = r.error;
      }
    });
  }

  void _quitarFoto() => setState(() {
        _foto = null;
        _errorFoto = null;
      });

  Widget _campoFoto() {
    final foto = _foto;
    final error = _errorFoto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        if (foto == null)
          OutlinedButton.icon(
            key: const ValueKey('boton-adjuntar-foto'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _enviando || _eligiendo ? null : _adjuntarFoto,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Adjuntar foto (opcional)'),
          )
        else
          Row(
            key: const ValueKey('foto-elegida'),
            children: [
              // La etiqueta va afuera: se conserva aunque la imagen no se pueda dibujar.
              Semantics(
                image: true,
                label: 'Miniatura de la foto del comprobante',
                excludeSemantics: true,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.memory(
                    foto.bytes,
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(
                      width: 64,
                      height: 64,
                      child: Icon(Icons.image_outlined),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Texto y "Quitar" uno debajo del otro: caben con letra grande.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(foto.descripcion, style: EstilosTexto.cuerpo(tamano: 14)),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _enviando ? null : _quitarFoto,
                      child: Semantics(
                        label: 'Quitar la foto del comprobante',
                        excludeSemantics: true,
                        child: const Text('Quitar'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(
            error,
            key: const ValueKey('error-foto'),
            style: EstilosTexto.cuerpo(tamano: 14, color: ColoresDistriGO.error),
          ),
        ],
      ],
    );
  }

  Widget _metodosPago() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text('Método de pago', style: EstilosTexto.cuerpo(negrita: true)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in _metodos)
              ChoiceChip(
                label: Text(textoMetodo(m)),
                selected: _metodo == m,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                labelPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                onSelected: _enviando
                    ? null
                    : (_) => setState(() {
                          _metodo = m;
                          _errorComprobante = null;
                          if (m != MetodoPago.transferencia) {
                            _foto = null;
                            _errorFoto = null;
                          }
                        }),
              ),
          ],
        ),
        if (_metodo == MetodoPago.transferencia) ...[
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('campo-comprobante'),
            controller: _comprobante,
            focusNode: _focoComprobante,
            enabled: !_enviando,
            inputFormatters: formateadoresComprobante,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'N.º de comprobante',
              errorText: _errorComprobante,
              errorMaxLines: 3,
            ),
            onChanged: (_) {
              if (_errorComprobante != null) setState(() => _errorComprobante = null);
            },
          ),
          _campoFoto(),
        ],
      ],
    );
  }

  List<Widget> _cobroContado() {
    final total = Formato.dinero(widget.nota.total);
    return [
      Text('Se registrará el cobro de $total al contado.', style: EstilosTexto.cuerpo()),
      const SizedBox(height: 4),
      CheckboxListTile(
        key: const ValueKey('casilla-recibi'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _recibido,
        onChanged: _enviando ? null : (v) => setState(() => _recibido = v ?? false),
        title: Text('Recibí $total', style: EstilosTexto.cuerpo(negrita: true)),
      ),
      _metodosPago(),
    ];
  }

  List<Widget> _cobroCredito() {
    return [
      SwitchListTile(
        key: const ValueKey('interruptor-abono'),
        contentPadding: EdgeInsets.zero,
        value: _abonar,
        onChanged: _enviando
            ? null
            : (v) => setState(() {
                  _abonar = v;
                  _errorMonto = null;
                  _errorComprobante = null;
                  if (!v) {
                    _foto = null;
                    _errorFoto = null;
                  }
                }),
        title: Text('Registrar abono ahora', style: EstilosTexto.cuerpo(negrita: true)),
      ),
      if (_abonar) ...[
        const SizedBox(height: 4),
        TextField(
          key: const ValueKey('campo-monto'),
          controller: _monto,
          focusNode: _focoMonto,
          enabled: !_enviando,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [MontoInputFormatter()],
          decoration: InputDecoration(
            labelText: 'Monto del abono (\$)',
            helperText: 'Hasta ${Formato.dinero(_pendiente)} (pendiente de este pedido)',
            helperMaxLines: 2,
            errorText: _errorMonto,
            errorMaxLines: 2,
          ),
          onChanged: (_) {
            if (_errorMonto != null) setState(() => _errorMonto = null);
          },
        ),
        _metodosPago(),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.nota;
    final subiendo = context.watch<RutaControlador>().estaSubiendo(n.pedidoId);
    final puedeConfirmar = !_enviando && !_eligiendo && (!_contado || _recibido);
    return PopScope(
      canPop: !_enviando,
      child: AlertDialog(
        title: const Text('¿Confirmar la entrega?'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${n.clienteNombre} · ${n.numero} · ${Formato.dinero(n.total)}',
              style: EstilosTexto.cuerpo(negrita: true),
            ),
            const SizedBox(height: 12),
            ...(_contado ? _cobroContado() : _cobroCredito()),
            const SizedBox(height: 16),
            TextField(
              controller: widget.observacion,
              enabled: !_enviando,
              maxLength: EntregasServicio.maxObservacion,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Observación (opcional)',
                hintText: 'Ej.: recibió el encargado',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              MensajeAlerta.error(_error!),
            ],
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _enviando ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: puedeConfirmar ? _confirmar : null,
            child: subiendo
                ? const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      ),
                      SizedBox(width: 8),
                      // En un teléfono angosto o con letra grande pasa a dos líneas.
                      Flexible(child: Text('Subiendo comprobante…', textAlign: TextAlign.center)),
                    ],
                  )
                : _enviando
                ? Semantics(
                    label: 'Enviando confirmación',
                    child: const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    ),
                  )
                : const Text('Confirmar'),
          ),
        ],
      ),
    );
  }
}
