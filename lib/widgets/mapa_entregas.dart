import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../config/tema.dart';

/// Una parada en el mapa (Modulo 8).
class ParadaMapa {
  const ParadaMapa({
    required this.clave,
    required this.numero,
    required this.punto,
    required this.titulo,
    this.entregada = false,
    this.destacada = false,
  });

  final int clave;
  final int numero;
  final LatLng punto;
  final String titulo;
  final bool entregada;

  /// La entrega actual (la siguiente por hacer): pin más grande y amarillo.
  final bool destacada;
}

/// Centro por defecto (Chone, Manabí) cuando no hay paradas ni posición.
const centroDefecto = LatLng(-0.6979, -80.0936);

/// Mapa de OpenStreetMap con paradas numeradas y, si se conoce, la posición del repartidor.
/// Gratis y sin clave; la atribución "© OpenStreetMap" es obligatoria por su política de uso.
class MapaEntregas extends StatelessWidget {
  const MapaEntregas({
    super.key,
    required this.paradas,
    this.miPosicion,
    this.alTocarParada,
    this.interactivo = true,
    this.controlador,
  });

  final List<ParadaMapa> paradas;
  final LatLng? miPosicion;
  final void Function(ParadaMapa parada)? alTocarParada;
  final bool interactivo;
  final MapController? controlador;

  @override
  Widget build(BuildContext context) {
    final puntos = [for (final p in paradas) p.punto, ?miPosicion];
    final opciones = MapOptions(
      initialCenter: puntos.length == 1 ? puntos.first : centroDefecto,
      initialZoom: puntos.length == 1 ? 16 : 14,
      initialCameraFit: puntos.length > 1
          ? CameraFit.coordinates(coordinates: puntos, padding: const EdgeInsets.all(48), maxZoom: 17)
          : null,
      interactionOptions: InteractionOptions(
        flags: interactivo ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none,
      ),
    );
    return Semantics(
      label: 'Mapa con ${paradas.length} ${paradas.length == 1 ? 'parada' : 'paradas'}',
      child: FlutterMap(
        mapController: controlador,
        options: opciones,
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'ec.edu.espam.distrigo_repartidor',
            maxZoom: 19,
          ),
          MarkerLayer(
            markers: [
              for (final p in paradas)
                Marker(
                  point: p.punto,
                  width: p.destacada ? 46 : 38,
                  height: p.destacada ? 46 : 38,
                  child: GestureDetector(
                    onTap: alTocarParada == null ? null : () => alTocarParada!(p),
                    child: _Pin(parada: p),
                  ),
                ),
              if (miPosicion != null)
                Marker(point: miPosicion!, width: 26, height: 26, child: const _MiPosicion()),
            ],
          ),
          const SimpleAttributionWidget(source: Text('OpenStreetMap')),
        ],
      ),
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.parada});

  final ParadaMapa parada;

  @override
  Widget build(BuildContext context) {
    final fondo = parada.entregada
        ? ColoresDistriGO.exito
        : parada.destacada
        ? ColoresDistriGO.amarillo
        : ColoresDistriGO.principal;
    final texto = parada.destacada ? ColoresDistriGO.principal : Colors.white;
    return Semantics(
      button: true,
      label: 'Parada ${parada.numero}: ${parada.titulo}',
      child: Container(
        decoration: BoxDecoration(
          color: fondo,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        alignment: Alignment.center,
        child: parada.entregada
            ? const Icon(Icons.check, color: Colors.white, size: 18)
            : Text('${parada.numero}', style: EstilosTexto.cuerpo(tamano: 14, negrita: true, color: texto)),
      ),
    );
  }
}

class _MiPosicion extends StatelessWidget {
  const _MiPosicion();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Mi posición',
      child: Container(
        decoration: BoxDecoration(
          color: ColoresDistriGO.secundario,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 4),
          boxShadow: const [BoxShadow(color: Color(0x552196F3), blurRadius: 10, spreadRadius: 4)],
        ),
      ),
    );
  }
}
