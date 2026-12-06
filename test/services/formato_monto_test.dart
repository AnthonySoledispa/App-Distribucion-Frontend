import 'package:distrigo_repartidor/services/formato_monto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// U29 (M6): el campo de monto no admite letras ni signos; un separador y 2
// decimales como máximo.

TextEditingValue v(String t) => TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));

/// Simula teclear [texto] carácter por carácter con el formateador.
String teclear(String texto, {String inicial = ''}) {
  final f = MontoInputFormatter();
  var actual = v(inicial);
  for (final ch in texto.split('')) {
    actual = f.formatEditUpdate(actual, v(actual.text + ch));
  }
  return actual.text;
}

String pegar(String texto, {String inicial = ''}) =>
    MontoInputFormatter().formatEditUpdate(v(inicial), v(inicial + texto)).text;

void main() {
  group('U29: MontoInputFormatter', () {
    test('letras y signos no entran', () {
      expect(teclear('12a'), '12');
      expect(teclear('1a2,5x05'), '12,50');
      expect(teclear(r'$12'), '12');
      expect(teclear('-5'), '5');
      expect(pegar('12abc', inicial: '7'), '7', reason: 'pegar texto con letras no cambia el campo');
      expect(pegar('1.234,50'), '', reason: 'separador de miles: dos separadores, se rechaza');
    });

    test('un solo separador (coma o punto) y nunca primero', () {
      expect(teclear('12,5,0'), '12,50');
      expect(teclear('12.5.'), '12.5');
      expect(teclear(',5'), '5');
      expect(teclear('.'), '');
    });

    test('2 decimales como máximo: "12,505" queda "12,50" al teclear o pegar', () {
      expect(teclear('12,505'), '12,50');
      expect(pegar('12,505'), '12,50');
      expect(pegar('0.999'), '0.99');
    });

    test('vacío se permite y hay un límite de 13 caracteres', () {
      expect(MontoInputFormatter().formatEditUpdate(v('12'), v('')).text, '');
      expect(teclear('1234567890123'), '1234567890123');
      expect(teclear('12345678901234'), '1234567890123');
    });
  });
}
