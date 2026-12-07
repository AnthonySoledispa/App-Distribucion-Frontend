import 'dart:typed_data';

/// Plan R2: foto del comprobante de una transferencia, lista para subir.
///
/// El tipo se decide por los primeros bytes (no por el nombre): JPEG
/// `FF D8 FF` o PNG `89 50 4E 47 0D 0A 1A 0A`. El backend vuelve a revisar el
/// contenido real al vincularla. En la app solo se aceptan fotos (D-R2: el PDF
/// se sube desde el panel).
class FotoComprobante {
  const FotoComprobante._({required this.bytes, required this.tipoMime, required this.nombre});

  /// Máximo del backend (`R2_COMPROBANTE_MAX_MB`, 5 MB por defecto).
  static const maxBytes = 5 * 1024 * 1024;

  static const msjTipo = 'La foto debe ser una imagen JPG o PNG.';
  static const msjVacia = 'La foto está vacía. Elija otra.';
  static const msjGrande = 'La foto supera el máximo de 5 MB. Elija otra.';

  final Uint8List bytes;
  final String tipoMime;
  final String nombre;

  int get tamano => bytes.length;

  /// "Foto del comprobante · 812 KB".
  String get descripcion => 'Foto del comprobante · ${tamanoLegible(tamano)}';

  /// Tipo según los primeros bytes, o null si no es JPEG ni PNG.
  static String? tipoDe(List<int> b) {
    if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
    const png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    if (b.length >= png.length) {
      for (var i = 0; i < png.length; i++) {
        if (b[i] != png[i]) return null;
      }
      return 'image/png';
    }
    return null;
  }

  /// Revisa la foto elegida. Devuelve la foto o el texto del error.
  static ({FotoComprobante? foto, String? error}) revisar(Uint8List bytes, {String nombre = 'foto'}) {
    if (bytes.isEmpty) return (foto: null, error: msjVacia);
    final tipo = tipoDe(bytes);
    if (tipo == null) return (foto: null, error: msjTipo);
    if (bytes.length > maxBytes) return (foto: null, error: msjGrande);
    return (foto: FotoComprobante._(bytes: bytes, tipoMime: tipo, nombre: nombre), error: null);
  }

  /// 512 B, 793 KB, 2,5 MB (coma decimal, como el resto de la app).
  static String tamanoLegible(int n) {
    if (n < 1024) return '$n B';
    if (n < 1024 * 1024) return '${(n / 1024).round()} KB';
    final mb = n / (1024 * 1024);
    final t = mb == mb.roundToDouble() ? mb.round().toString() : mb.toStringAsFixed(1).replaceAll('.', ',');
    return '$t MB';
  }
}
