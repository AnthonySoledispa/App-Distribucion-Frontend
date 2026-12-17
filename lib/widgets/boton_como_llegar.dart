import 'package:material_ui/material_ui.dart';

import '../services/navegacion.dart';

/// Modulo 8: "Cómo llegar" abre Google Maps con la ruta hasta la tienda.
/// Con coordenadas va directo al punto; sin ellas busca la dirección.
/// Sin coordenadas ni dirección no se muestra.
class BotonComoLlegar extends StatelessWidget {
  const BotonComoLlegar({
    super.key,
    this.latitud,
    this.longitud,
    this.direccion,
    this.principal = true,
    this.abrir = Navegacion.abrir,
  });

  final double? latitud;
  final double? longitud;
  final String? direccion;
  final bool principal;

  /// Se puede cambiar en pruebas para no salir de la app.
  final Future<bool> Function(Uri enlace) abrir;

  static Uri? enlace({double? latitud, double? longitud, String? direccion}) {
    if (latitud != null && longitud != null) return Navegacion.enlaceComoLlegar(latitud, longitud);
    if (direccion != null && direccion.trim().isNotEmpty) return Navegacion.enlaceDireccion(direccion.trim());
    return null;
  }

  Future<void> _abrir(BuildContext context, Uri destino) async {
    final ok = await abrir(destino);
    if (ok || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('No se pudo abrir Google Maps.')));
  }

  @override
  Widget build(BuildContext context) {
    final destino = enlace(latitud: latitud, longitud: longitud, direccion: direccion);
    if (destino == null) return const SizedBox.shrink();
    final estilo = const Size(48, 48);
    const icono = Icon(Icons.directions);
    const texto = Text('Cómo llegar');
    return principal
        ? FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: estilo),
            onPressed: () => _abrir(context, destino),
            icon: icono,
            label: texto,
          )
        : OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: estilo),
            onPressed: () => _abrir(context, destino),
            icon: icono,
            label: texto,
          );
  }
}
