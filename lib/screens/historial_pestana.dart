import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config/tema.dart';
import '../models/api_error.dart';
import '../models/repartidor.dart';
import '../services/formato.dart';
import '../services/mensajes.dart';
import '../services/repartidor_servicio.dart';
import '../widgets/mensaje_alerta.dart';

/// Rango del historial: días hacia atrás contando hoy.
enum RangoHistorial {
  hoy('Hoy', 1),
  semana('7 días', 7),
  mes('30 días', 30);

  const RangoHistorial(this.texto, this.dias);
  final String texto;
  final int dias;
}

/// Modulo 8, pestaña "Historial": entregas que confirmó el repartidor, con totales.
/// Las fechas las calcula el teléfono en hora de Ecuador (UTC-5); el backend valida.
class HistorialPestana extends StatefulWidget {
  const HistorialPestana({super.key, this.reloj = DateTime.now});

  final DateTime Function() reloj;

  /// 'YYYY-MM-DD' de [instante] en hora de Ecuador, menos [restar] días.
  static String diaNegocio(DateTime instante, {int restar = 0}) {
    final d = instante.toUtc().subtract(const Duration(hours: 5)).subtract(Duration(days: restar));
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${dos(d.month)}-${dos(d.day)}';
  }

  @override
  State<HistorialPestana> createState() => _HistorialPestanaState();
}

class _HistorialPestanaState extends State<HistorialPestana> {
  RangoHistorial _rango = RangoHistorial.semana;
  HistorialEntregas? _datos;
  String? _error;
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final servicio = Provider.of<RepartidorServicio?>(context, listen: false);
    if (servicio == null) {
      setState(() => _error = Mensajes.servicioNoDisponible);
      return;
    }
    final ahora = widget.reloj();
    final rango = _rango;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await servicio.historial(
        desde: HistorialPestana.diaNegocio(ahora, restar: rango.dias - 1),
        hasta: HistorialPestana.diaNegocio(ahora),
      );
      if (!mounted || rango != _rango) return;
      setState(() => _datos = r);
    } on ApiError catch (e) {
      if (!mounted || rango != _rango) return;
      setState(() => _error = e.estado == 401 ? null : Mensajes.deError(e));
    } finally {
      if (mounted && rango == _rango) setState(() => _cargando = false);
    }
  }

  void _elegir(RangoHistorial r) {
    if (r == _rango) return;
    setState(() {
      _rango = r;
      _datos = null;
    });
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final d = _datos;
    return Scaffold(
      appBar: AppBar(title: const Text('Historial')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final r in RangoHistorial.values)
                  ChoiceChip(
                    label: Text(r.texto),
                    selected: r == _rango,
                    onSelected: (_) => _elegir(r),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              MensajeAlerta.error(_error!),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: _cargando ? null : _cargar,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ] else if (d == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Semantics(
                  label: 'Cargando historial',
                  child: const Center(child: CircularProgressIndicator()),
                ),
              )
            else ...[
              _ResumenHistorial(datos: d),
              const SizedBox(height: 16),
              if (d.items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No confirmó entregas en este periodo.',
                    textAlign: TextAlign.center,
                    style: EstilosTexto.cuerpo(),
                  ),
                )
              else
                for (final i in d.items) ...[
                  _FilaHistorial(item: i),
                  const SizedBox(height: 10),
                ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ResumenHistorial extends StatelessWidget {
  const _ResumenHistorial({required this.datos});

  final HistorialEntregas datos;

  @override
  Widget build(BuildContext context) {
    final d = datos;
    final periodo = d.desde == d.hasta
        ? Formato.fechaCorta(d.desde)
        : '${Formato.fechaCorta(d.desde)} al ${Formato.fechaCorta(d.hasta)}';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ColoresDistriGO.principal,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(periodo, style: EstilosTexto.cuerpo(tamano: 14, color: Colors.white70)),
          const SizedBox(height: 4),
          Text(
            d.entregas == 1 ? '1 entrega' : '${d.entregas} entregas',
            style: EstilosTexto.titulo(tamano: 26, color: Colors.white),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _Cifra(etiqueta: 'Total entregado', valor: Formato.dinero(d.total))),
              Expanded(child: _Cifra(etiqueta: 'Cobrado por usted', valor: Formato.dinero(d.cobrado))),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _Cifra(etiqueta: 'Contado', valor: Formato.dinero(d.contado))),
              Expanded(child: _Cifra(etiqueta: 'Crédito', valor: Formato.dinero(d.credito))),
            ],
          ),
        ],
      ),
    );
  }
}

class _Cifra extends StatelessWidget {
  const _Cifra({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$etiqueta: $valor',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: EstilosTexto.cuerpo(tamano: 12, color: Colors.white70)),
          Text(valor, style: EstilosTexto.cuerpo(tamano: 17, negrita: true, color: Colors.white)),
        ],
      ),
    );
  }
}

class _FilaHistorial extends StatelessWidget {
  const _FilaHistorial({required this.item});

  final ItemHistorial item;

  static String textoMetodo(String? m) => switch (m) {
    'efectivo' => 'Efectivo',
    'transferencia' => 'Transferencia',
    null => '',
    _ => m,
  };

  @override
  Widget build(BuildContext context) {
    final i = item;
    final forma = i.tipoPago == 'credito' ? 'Crédito' : 'Contado';
    final cobro = i.cobrado > 0
        ? 'Cobró ${Formato.dinero(i.cobrado)}${i.metodo == null ? '' : ' · ${textoMetodo(i.metodo)}'}'
        : 'Sin cobro';
    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: ColoresDistriGO.texto.withValues(alpha: 0.12)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.check_circle, color: ColoresDistriGO.exito),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(i.clienteNombre, style: EstilosTexto.cuerpo(negrita: true)),
                  Text(
                    '${i.numero} · ${Formato.fechaHora(i.entregadoEn)}',
                    style: EstilosTexto.cuerpo(tamano: 13),
                  ),
                  Text('$forma · $cobro', style: EstilosTexto.cuerpo(tamano: 13)),
                ],
              ),
            ),
            Text(Formato.dinero(i.total), style: EstilosTexto.cuerpo(negrita: true)),
          ],
        ),
      ),
    );
  }
}
