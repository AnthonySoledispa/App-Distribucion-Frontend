import 'formato.dart';

/// Validaciones locales del login y del cobro (no sustituyen al backend).
final RegExp _formatoCorreo = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

String? validarCorreoLogin(String? valor) {
  final correo = (valor ?? '').trim();
  if (correo.isEmpty) return 'Ingrese su correo.';
  if (correo.length > 150 || !_formatoCorreo.hasMatch(correo)) {
    return 'Ingrese un correo válido.';
  }
  return null;
}

/// No se valida longitud ni composición: no se revela la política en el login.
String? validarContrasenaLogin(String? valor) {
  if (valor == null || valor.isEmpty) return 'Ingrese su contraseña.';
  return null;
}

/// Monto del cobro (RF-42): coma o punto decimal, mayor que 0, 2 decimales como
/// máximo y hasta [maximo] (lo pendiente de este pedido). Compara en centavos.
/// Devuelve el mensaje de error o null si es válido.
String? validarMonto(String texto, double maximo) {
  final t = texto.trim();
  final monto = Formato.parsearMonto(t);
  if (monto == null) return 'Ingrese un monto válido.';
  if (!RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(t)) return 'Máximo 2 decimales.';
  if (Formato.centavos(monto) <= 0) return 'Ingrese un monto válido.';
  if (Formato.centavos(monto) > Formato.centavos(maximo)) {
    return 'No puede superar ${Formato.dinero(maximo)}.';
  }
  return null;
}

/// Comprobante de una transferencia: obligatorio, de 3 a 60 caracteres, solo
/// letras, números, espacio y - _ / . # (mismas reglas que el backend).
String? validarComprobante(String? texto) {
  final t = (texto ?? '').trim();
  if (t.isEmpty) return 'Indique el número de comprobante de la transferencia.';
  if (t.length < 3 || t.length > 60) return 'El comprobante debe tener entre 3 y 60 caracteres.';
  if (!RegExp(r'^[A-Za-z0-9 _./#-]+$').hasMatch(t)) {
    return 'El comprobante solo admite letras, números, espacios y - _ / . #';
  }
  return null;
}
