import 'package:image_picker/image_picker.dart';

import '../models/foto_comprobante.dart';

enum OrigenFoto { camara, galeria }

/// Resultado de elegir una foto: la foto, un error para mostrar, o nada si el
/// usuario canceló.
typedef FotoElegida = ({FotoComprobante? foto, String? error});

/// Plan R2: elige la foto del comprobante. Las pruebas ponen uno falso con
/// `Provider<SelectorFotos>`; si no hay ninguno en el árbol se usa
/// [SelectorFotosImagePicker].
abstract class SelectorFotos {
  Future<FotoElegida> elegir(OrigenFoto origen);
}

/// Con `image_picker`: la cámara usa la app de cámara del teléfono; la galería,
/// en Android 13 o más, el selector de fotos del sistema (sin permiso de
/// almacenamiento). La foto se reduce (1600 px de ancho, calidad 80) para que
/// quede muy por debajo de 5 MB y suba rápido con datos móviles.
class SelectorFotosImagePicker implements SelectorFotos {
  SelectorFotosImagePicker([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  static const msjNoAbre = 'No se pudo abrir la cámara o la galería. Intente de nuevo.';

  @override
  Future<FotoElegida> elegir(OrigenFoto origen) async {
    try {
      final x = await _picker.pickImage(
        source: origen == OrigenFoto.camara ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 80,
        requestFullMetadata: false,
      );
      if (x == null) return (foto: null, error: null); // canceló
      return FotoComprobante.revisar(await x.readAsBytes(), nombre: x.name);
    } catch (_) {
      return (foto: null, error: msjNoAbre);
    }
  }
}
