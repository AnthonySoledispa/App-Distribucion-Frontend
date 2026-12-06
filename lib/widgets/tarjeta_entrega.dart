import 'package:material_ui/material_ui.dart';

import '../config/tema.dart';
import '../models/entrega.dart';
import '../services/formato.dart';
import '../services/ruta_controlador.dart';

/// Tarjeta de una entrega en "Mi ruta de hoy" (toda la tarjeta mide ≥ 48 px y
/// se puede tocar). El estado y "Atrasada" se muestran como texto con icono,
/// además del color. Junto al total, la forma de pago del pedido ("Contado" o
/// "Crédito", RF-39); nunca el saldo ni el crédito de la tienda (D4).
class TarjetaEntrega extends StatelessWidget {
  const TarjetaEntrega({super.key, required this.entrega, this.alTocar});

  final EntregaResumen entrega;
  final VoidCallback? alTocar;

  static Color colorDeEtiqueta(String etiqueta) {
    if (etiqueta.startsWith('Atrasada')) return ColoresDistriGO.alerta;
    if (etiqueta == 'Entregado') return ColoresDistriGO.exito;
    return ColoresDistriGO.secundario;
  }

  static IconData iconoDeEtiqueta(String etiqueta) {
    if (etiqueta.startsWith('Atrasada')) return Icons.schedule;
    if (etiqueta == 'Entregado') return Icons.check_circle_outline;
    return Icons.local_shipping_outlined;
  }

  /// "Contado" o "Crédito" (null si el backend no envió la forma de pago).
  static String? textoFormaPago(String tipoPago) => switch (tipoPago) {
    TipoPago.contado => 'Contado',
    TipoPago.credito => 'Crédito',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final e = entrega;
    final etiquetas = RutaControlador.etiquetas(e);
    final formaPago = textoFormaPago(e.tipoPago);
    final productos = e.totalLineas == 1 ? '1 producto' : '${e.totalLineas} productos';
    final borde = e.atrasada && !e.entregada
        ? ColoresDistriGO.alerta
        : ColoresDistriGO.texto.withValues(alpha: 0.12);

    return Semantics(
      button: alTocar != null,
      // El lector de pantalla oye lo mismo que se ve en la tarjeta.
      label: [
        e.clienteNombre,
        if (e.direccion != null) e.direccion!,
        ...etiquetas,
        e.numero,
        'Total ${Formato.dinero(e.total)}',
        ?formaPago,
        if (e.entregada && e.entregadoEn != null)
          'Entregado el ${Formato.fechaHora(e.entregadoEn!)}',
      ].join(', '),
      excludeSemantics: true,
      // excludeSemantics descarta la acción del InkWell: se repite aquí para
      // que TalkBack pueda abrir la entrega con doble toque.
      onTap: alTocar,
      child: Card(
        key: ValueKey('entrega-${e.pedidoId}'),
        margin: EdgeInsets.zero,
        color: Colors.white,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: borde, width: e.atrasada && !e.entregada ? 1.5 : 1),
        ),
        child: InkWell(
          onTap: alTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // El nombre usa todo el ancho: con letra grande no queda
                  // apretado al lado del total.
                  Text(
                    e.clienteNombre,
                    style: EstilosTexto.cuerpo(tamano: 17, negrita: true),
                  ),
                  if (e.direccion != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.place_outlined,
                          size: 18,
                          color: ColoresDistriGO.texto.withValues(alpha: 0.7),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            e.direccion!,
                            style: EstilosTexto.cuerpo(tamano: 14),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 4),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 2,
                    children: [
                      Text(
                        '${e.numero} · $productos',
                        style: EstilosTexto.cuerpo(
                          tamano: 14,
                          color: ColoresDistriGO.texto.withValues(alpha: 0.75),
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            Formato.dinero(e.total),
                            style: EstilosTexto.cuerpo(tamano: 17, negrita: true),
                          ),
                          if (formaPago != null) ChipFormaPago(texto: formaPago),
                        ],
                      ),
                    ],
                  ),
                  if (e.entregada && e.entregadoEn != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Entregado el ${Formato.fechaHora(e.entregadoEn!)}',
                      style: EstilosTexto.cuerpo(tamano: 14),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final t in etiquetas) EtiquetaEstado(texto: t)],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Chip de estado: icono + texto oscuro sobre fondo del color (el texto no
/// depende del color para leerse ni para entenderse).
class EtiquetaEstado extends StatelessWidget {
  const EtiquetaEstado({super.key, required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    final color = TarjetaEntrega.colorDeEtiqueta(texto);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(TarjetaEntrega.iconoDeEtiqueta(texto), size: 16, color: ColoresDistriGO.texto),
          const SizedBox(width: 4),
          // Flexible: con letra grande (accesibilidad) el texto baja de línea
          // en vez de desbordarse.
          Flexible(
            child: Text(texto, style: EstilosTexto.cuerpo(tamano: 13, negrita: true)),
          ),
        ],
      ),
    );
  }
}

/// Chip "Contado" / "Crédito" con icono y texto (no depende del color).
class ChipFormaPago extends StatelessWidget {
  const ChipFormaPago({super.key, required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    final contado = texto == 'Contado';
    return Container(
      key: ValueKey('forma-pago-$texto'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: ColoresDistriGO.principal.withValues(alpha: contado ? 0.08 : 0.0),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ColoresDistriGO.principal.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            contado ? Icons.payments_outlined : Icons.request_quote_outlined,
            size: 15,
            color: ColoresDistriGO.principal,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              texto,
              style: EstilosTexto.cuerpo(tamano: 13, negrita: true, color: ColoresDistriGO.principal),
            ),
          ),
        ],
      ),
    );
  }
}
