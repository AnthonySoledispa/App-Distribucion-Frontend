import 'package:url_launcher/url_launcher.dart';

/// Modulo 8: abre la app de Google Maps (o el navegador) con la ruta hasta la tienda.
/// No necesita clave de Google: es un enlace universal de Maps.
abstract final class Navegacion {
  /// Enlace de "Cómo llegar" en modo conducción hasta [lat],[lng].
  static Uri enlaceComoLlegar(double lat, double lng) => Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': '$lat,$lng',
    'travelmode': 'driving',
  });

  /// Enlace de búsqueda por dirección (tienda sin coordenadas).
  static Uri enlaceDireccion(String direccion) =>
      Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': direccion});

  /// Abre el enlace fuera de la app. Devuelve false si no se pudo.
  static Future<bool> abrir(Uri enlace) async {
    try {
      return await launchUrl(enlace, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
