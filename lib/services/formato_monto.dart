import 'package:flutter/services.dart';

/// Campo de monto sin letras (M6, pedido del usuario del 05/12). Sin paquetes
/// nuevos.
///
/// - Solo números y **un** separador decimal (coma o punto), que no puede ir
///   primero.
/// - Como máximo 2 decimales: si se escriben o pegan más, se queda con 2
///   ("12,505" → "12,50").
/// - Como máximo [maxCaracteres] caracteres.
/// - Cualquier otra tecla o texto pegado con letras, signos, "$" o "-" no
///   cambia el campo.
/// - Vacío se permite (lo avisa `validarMonto` al confirmar).
class MontoInputFormatter extends TextInputFormatter {
  MontoInputFormatter({this.maxCaracteres = 13});

  final int maxCaracteres;

  static final _forma = RegExp(r'^\d+([.,]\d*)?$');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) {
    final texto = nuevo.text;
    if (texto.isEmpty) return nuevo;
    if (!_forma.hasMatch(texto)) return anterior;

    var limpio = texto;
    final sep = limpio.indexOf(RegExp('[.,]'));
    if (sep >= 0 && limpio.length - sep - 1 > 2) {
      limpio = limpio.substring(0, sep + 3);
    }
    if (limpio.length > maxCaracteres) return anterior;
    if (limpio == texto) return nuevo;
    return TextEditingValue(
      text: limpio,
      selection: TextSelection.collapsed(offset: limpio.length),
    );
  }
}

/// Comprobante de transferencia: letras, números, espacio y `- _ / . #`, hasta
/// 60 caracteres (mismas reglas que `validarComprobante` y el backend).
final List<TextInputFormatter> formateadoresComprobante = [
  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 _./#-]')),
  LengthLimitingTextInputFormatter(60),
];
