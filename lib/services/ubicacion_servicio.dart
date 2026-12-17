import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Modulo 8: posición del teléfono (opcional). Si el repartidor niega el permiso o
/// el GPS está apagado, devuelve null y la app sigue sin distancias ni "mi posición".
class UbicacionServicio {
  const UbicacionServicio();

  Future<LatLng?> posicionActual() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) permiso = await Geolocator.requestPermission();
      if (permiso == LocationPermission.denied || permiso == LocationPermission.deniedForever) return null;
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      return LatLng(p.latitude, p.longitude);
    } catch (_) {
      return null;
    }
  }

  /// Distancia en metros entre dos puntos.
  static double metros(LatLng a, LatLng b) => const Distance().as(LengthUnit.Meter, a, b);

  /// 850 -> '850 m'; 2140 -> '2,1 km'.
  static String textoDistancia(double metros) {
    if (metros < 1000) return '${metros.round()} m';
    return '${(metros / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  }
}
