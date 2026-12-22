import 'package:material_ui/material_ui.dart';

import '../config/tema.dart';
import '../models/entrega.dart';
import '../services/formato.dart';

/// Un paso del seguimiento: hecho o no, y cuándo (texto corto bajo el visto).
class PasoSeguimiento {
  const PasoSeguimiento({
    required this.nombre,
    required this.titulo,
    required this.hecho,
    this.cuando,
    this.cuandoLargo,
  });

  /// Corto, bajo el ícono ("Despacho").
  final String nombre;

  /// Para el título de la tarjeta ("DistriGO en ruta").
  final String titulo;
  final bool hecho;

  /// Corto, bajo el visto ("14:05" o "21/12").
  final String? cuando;

  /// Para la línea de fecha de la tarjeta.
  final String? cuandoLargo;
}

/// Los 4 pasos de una entrega, con los datos que ya manda el backend:
/// 1. Despachado (nota generada): `despachado_en`.
/// 2. En ruta: llegó el día de entrega (confirmable) o ya se entregó.
/// 3. Entregado: `entregado_en`.
/// 4. Cobrado: contado, al entregar; crédito, cuando no queda nada por cobrar.
List<PasoSeguimiento> pasosDeEntrega(NotaEntrega n) {
  final despachado = n.despachadoEn != null || n.estado == EstadoEntrega.despachado || n.entregada;
  final enRuta = n.entregada || n.confirmable;

  final c = n.cobro;
  final bool cobrado;
  String? cuandoCobro;
  String? cuandoCobroLargo;
  if (!n.entregada) {
    cobrado = false;
  } else if (n.tipoPago == TipoPago.contado) {
    cobrado = true;
    if (n.entregadoEn != null) {
      cuandoCobro = Formato.hora(n.entregadoEn!);
      cuandoCobroLargo = Formato.fechaHoraLarga(n.entregadoEn!);
    }
  } else {
    cobrado = c != null && c.porCobrar <= 0;
    if (cobrado && c.pagos.isNotEmpty) {
      final ultima = c.pagos.map((p) => p.fechaPago).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
      cuandoCobro = Formato.diaMes(ultima);
      cuandoCobroLargo = Formato.fechaLarga(ultima);
    }
  }

  return [
    PasoSeguimiento(
      nombre: 'Despacho',
      titulo: 'DistriGO despachado',
      hecho: despachado,
      cuando: n.despachadoEn == null ? null : Formato.hora(n.despachadoEn!),
      cuandoLargo: n.despachadoEn == null ? null : Formato.fechaHoraLarga(n.despachadoEn!),
    ),
    PasoSeguimiento(
      nombre: 'En ruta',
      titulo: 'DistriGO en ruta',
      hecho: enRuta,
      cuando: Formato.diaMes(n.fechaEntrega),
      cuandoLargo: Formato.fechaLarga(n.fechaEntrega),
    ),
    PasoSeguimiento(
      nombre: 'Entregado',
      titulo: 'DistriGO entregado',
      hecho: n.entregada,
      cuando: n.entregadoEn == null ? null : Formato.hora(n.entregadoEn!),
      cuandoLargo: n.entregadoEn == null ? null : Formato.fechaHoraLarga(n.entregadoEn!),
    ),
    PasoSeguimiento(
      nombre: 'Cobrado',
      titulo: 'DistriGO completo',
      hecho: cobrado,
      cuando: cuandoCobro,
      cuandoLargo: cuandoCobroLargo,
    ),
  ];
}

/// Tarjeta "DistriGO completo": 4 íconos unidos por líneas; cada paso hecho
/// lleva su visto verde y la hora (o el día) en que pasó.
class SeguimientoEntrega extends StatelessWidget {
  const SeguimientoEntrega({super.key, required this.nota});

  final NotaEntrega nota;

  static const _verde = ColoresDistriGO.exito;
  static const _iconos = [
    Icons.receipt_long_outlined,
    Icons.route_outlined,
    Icons.storefront_outlined,
    null, // Casa con visto, dibujada aparte.
  ];

  @override
  Widget build(BuildContext context) {
    final pasos = pasosDeEntrega(nota);
    final hechos = pasos.where((p) => p.hecho).length;
    final ultimo = hechos == 0 ? null : pasos[hechos - 1];
    final completo = hechos == pasos.length;
    final titulo = ultimo?.titulo ?? 'DistriGO por despachar';
    final fecha = ultimo?.cuandoLargo;

    return Semantics(
      container: true,
      label: '$titulo. ${[for (final p in pasos) '${p.nombre}: ${p.hecho ? 'hecho${p.cuando != null ? ' ${p.cuando}' : ''}' : 'pendiente'}'].join('. ')}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: const Color(0xFF15163A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_shipping_outlined, color: completo ? _verde : Colors.white, size: 26),
                const SizedBox(width: 10),
                Expanded(child: Text(titulo, style: EstilosTexto.titulo(tamano: 22, color: Colors.white))),
              ],
            ),
            if (fecha != null) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 36),
                child: Text(
                  fecha,
                  style: EstilosTexto.cuerpo(tamano: 13, color: Colors.white.withValues(alpha: 0.75)),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < pasos.length; i++) ...[
                  _Paso(
                    paso: pasos[i],
                    icono: _iconos[i],
                    // El último paso hecho de todos va en verde, como en el diseño.
                    resaltado: completo && i == pasos.length - 1,
                  ),
                  if (i < pasos.length - 1)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 17),
                        child: Container(
                          height: 2,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          color: pasos[i + 1].hecho ? _verde : Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Paso extends StatelessWidget {
  const _Paso({required this.paso, required this.icono, required this.resaltado});

  final PasoSeguimiento paso;
  final IconData? icono;
  final bool resaltado;

  @override
  Widget build(BuildContext context) {
    final color = resaltado
        ? SeguimientoEntrega._verde
        : paso.hecho
        ? Colors.white
        : Colors.white.withValues(alpha: 0.35);
    final dibujo = icono != null
        ? Icon(icono, color: color, size: 34)
        : SizedBox(
            width: 34,
            height: 34,
            child: Stack(
              alignment: const Alignment(0, 0.45),
              children: [
                Icon(Icons.home_outlined, color: color, size: 34),
                Icon(Icons.check, color: color, size: 13),
              ],
            ),
          );
    return SizedBox(
      width: 62,
      child: Column(
        children: [
          dibujo,
          const SizedBox(height: 4),
          Text(
            paso.nombre,
            textAlign: TextAlign.center,
            style: EstilosTexto.cuerpo(tamano: 11, color: color),
          ),
          const SizedBox(height: 2),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: paso.hecho
                ? Icon(Icons.check, key: const ValueKey('hecho'), color: SeguimientoEntrega._verde, size: 20)
                : Icon(Icons.more_horiz, key: const ValueKey('pendiente'), color: Colors.white.withValues(alpha: 0.3), size: 20),
          ),
          // Siempre un texto (vacío si no hay hora) para que los 4 pasos midan lo mismo.
          Text(
            paso.hecho ? (paso.cuando ?? '') : '',
            style: EstilosTexto.cuerpo(tamano: 11, color: Colors.white.withValues(alpha: 0.7)),
          ),
        ],
      ),
    );
  }
}
