import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config/tema.dart';
import '../models/entrega.dart';
import '../services/formato.dart';
import '../services/ruta_controlador.dart';
import '../services/ubicacion_servicio.dart';
import '../widgets/boton_como_llegar.dart';
import '../widgets/fila_botones.dart';
import '../widgets/mapa_entregas.dart';

/// Modulo 8, pestaña "Mapa": las entregas de hoy en OpenStreetMap, numeradas en el
/// orden de la lista, la entrega actual resaltada y (si el repartidor da permiso) su
/// posición. Usa el mismo [RutaControlador] que "Pedidos".
class MapaPestana extends StatefulWidget {
  const MapaPestana({super.key, required this.alVerEntrega});

  final void Function(int pedidoId) alVerEntrega;

  /// Paradas con ubicación, numeradas según su posición en la lista del backend.
  /// La entrega actual es la primera pendiente.
  static List<ParadaMapa> paradas(List<EntregaResumen> entregas) {
    final actual = entregaActual(entregas);
    return [
      for (var i = 0; i < entregas.length; i++)
        if (entregas[i].tieneUbicacion)
          ParadaMapa(
            clave: entregas[i].pedidoId,
            numero: i + 1,
            punto: LatLng(entregas[i].latitud!, entregas[i].longitud!),
            titulo: entregas[i].clienteNombre,
            entregada: entregas[i].entregada,
            destacada: identical(entregas[i], actual),
          ),
    ];
  }

  /// Primera entrega pendiente (la que toca ahora), o null si ya no hay.
  static EntregaResumen? entregaActual(List<EntregaResumen> entregas) {
    for (final e in entregas) {
      if (e.pendiente) return e;
    }
    return null;
  }

  @override
  State<MapaPestana> createState() => _MapaPestanaState();
}

class _MapaPestanaState extends State<MapaPestana> {
  LatLng? _miPosicion;
  bool _buscando = false;
  int? _seleccion;

  @override
  void initState() {
    super.initState();
    _ubicar();
  }

  Future<void> _ubicar() async {
    final servicio = Provider.of<UbicacionServicio?>(context, listen: false);
    if (servicio == null || _buscando) return;
    setState(() => _buscando = true);
    final p = await servicio.posicionActual();
    if (!mounted) return;
    setState(() {
      _miPosicion = p;
      _buscando = false;
    });
    if (p == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('No se pudo obtener su ubicación. Revise el GPS y el permiso de ubicación.'),
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<RutaControlador>();
    final entregas = c.ruta?.entregas ?? const <EntregaResumen>[];
    final paradas = MapaPestana.paradas(entregas);
    final sinUbicacion = entregas.where((e) => !e.tieneUbicacion).length;
    final actual = MapaPestana.entregaActual(entregas);
    final elegida = entregas.where((e) => e.pedidoId == (_seleccion ?? actual?.pedidoId)).firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mapa de entregas'),
        actions: [
          IconButton(
            tooltip: 'Mi ubicación',
            onPressed: _buscando ? null : _ubicar,
            icon: _buscando
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.my_location),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: MapaEntregas(
                    // Se rehace al cambiar las paradas o la posición para encuadrarlas otra vez.
                    key: ValueKey('${paradas.map((p) => p.clave).join(',')}|${_miPosicion != null}'),
                    paradas: paradas,
                    miPosicion: _miPosicion,
                    alTocarParada: (p) => setState(() => _seleccion = p.clave),
                  ),
                ),
                if (paradas.isEmpty)
                  Positioned(
                    left: 16,
                    right: 16,
                    top: 16,
                    child: _Aviso(
                      texto: entregas.isEmpty
                          ? 'No tiene entregas para hoy.'
                          : 'Ninguna tienda de hoy tiene ubicación en el mapa. Use "Cómo llegar" con la dirección.',
                    ),
                  )
                else if (sinUbicacion > 0)
                  Positioned(
                    left: 16,
                    right: 16,
                    top: 16,
                    child: _Aviso(
                      texto: sinUbicacion == 1
                          ? '1 tienda no tiene ubicación en el mapa.'
                          : '$sinUbicacion tiendas no tienen ubicación en el mapa.',
                    ),
                  ),
              ],
            ),
          ),
          if (elegida != null)
            _PanelParada(
              entrega: elegida,
              numero: entregas.indexOf(elegida) + 1,
              esActual: identical(elegida, actual),
              miPosicion: _miPosicion,
              alVer: () => widget.alVerEntrega(elegida.pedidoId),
            ),
        ],
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 3,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: ColoresDistriGO.secundario),
            const SizedBox(width: 10),
            Expanded(child: Text(texto, style: EstilosTexto.cuerpo(tamano: 14))),
          ],
        ),
      ),
    );
  }
}

/// Datos de la parada tocada (por defecto la actual) con "Cómo llegar" y "Ver entrega".
class _PanelParada extends StatelessWidget {
  const _PanelParada({
    required this.entrega,
    required this.numero,
    required this.esActual,
    required this.alVer,
    this.miPosicion,
  });

  final EntregaResumen entrega;
  final int numero;
  final bool esActual;
  final LatLng? miPosicion;
  final VoidCallback alVer;

  @override
  Widget build(BuildContext context) {
    final e = entrega;
    final distancia = miPosicion != null && e.tieneUbicacion
        ? UbicacionServicio.textoDistancia(UbicacionServicio.metros(miPosicion!, LatLng(e.latitud!, e.longitud!)))
        : null;
    final estado = e.entregada ? 'Entregada' : (esActual ? 'Entrega actual' : 'Pendiente');
    return Material(
      color: Colors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$numero · $estado${distancia == null ? '' : ' · a $distancia'}',
                style: EstilosTexto.cuerpo(tamano: 13, negrita: true, color: ColoresDistriGO.secundario),
              ),
              const SizedBox(height: 2),
              Text(e.clienteNombre, style: EstilosTexto.titulo(tamano: 20)),
              if (e.direccion != null) Text(e.direccion!, style: EstilosTexto.cuerpo(tamano: 14)),
              Text('${e.numero} · ${Formato.dinero(e.total)}', style: EstilosTexto.cuerpo(tamano: 14)),
              const SizedBox(height: 10),
              FilaBotones(
                botones: [
                  if (!e.entregada &&
                      BotonComoLlegar.enlace(latitud: e.latitud, longitud: e.longitud, direccion: e.direccion) != null)
                    BotonComoLlegar(latitud: e.latitud, longitud: e.longitud, direccion: e.direccion),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: alVer,
                    child: const Text('Ver entrega'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
