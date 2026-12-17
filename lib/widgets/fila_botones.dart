import 'package:material_ui/material_ui.dart';

/// Modulo 8: botones lado a lado; con letra grande (o pantalla angosta) van uno debajo
/// del otro a todo el ancho para que el texto no se corte.
class FilaBotones extends StatelessWidget {
  const FilaBotones({super.key, required this.botones});

  final List<Widget> botones;

  @override
  Widget build(BuildContext context) {
    final grande = MediaQuery.textScalerOf(context).scale(16) > 20;
    return LayoutBuilder(
      builder: (context, c) {
        if (grande || c.maxWidth < 300 || botones.length == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < botones.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                botones[i],
              ],
            ],
          );
        }
        return Row(
          children: [
            for (var i = 0; i < botones.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: botones[i]),
            ],
          ],
        );
      },
    );
  }
}
