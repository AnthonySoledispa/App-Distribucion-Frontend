import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config/tema.dart';
import '../models/api_error.dart';
import '../models/repartidor.dart';
import '../services/formato.dart';
import '../services/mensajes.dart';
import '../services/repartidor_servicio.dart';
import '../services/sesion_controlador.dart';
import '../widgets/mensaje_alerta.dart';

/// Modulo 8, pestaña "Perfil": datos del repartidor, "Mi sueldo" (D8-2) y cerrar sesión.
/// El sueldo lo calcula el backend (días con ruta asignada, D8-1); la app solo lo muestra.
class PerfilPestana extends StatefulWidget {
  const PerfilPestana({super.key, required this.alCerrarSesion});

  final VoidCallback alCerrarSesion;

  static String textoSueldo(MiSueldo s) {
    if (!s.configurado) return 'Sin sueldo configurado';
    return '${Formato.dinero(s.monto!)} ${s.tipo == 'semanal' ? 'por semana' : 'por día'}';
  }

  @override
  State<PerfilPestana> createState() => _PerfilPestanaState();
}

class _PerfilPestanaState extends State<PerfilPestana> {
  MiSueldo? _sueldo;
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
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final s = await servicio.sueldo();
      if (mounted) setState(() => _sueldo = s);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.estado == 401 ? null : Mensajes.deError(e));
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usuario = context.select<SesionControlador, (String, String)>(
      (s) => (s.usuario?.nombre ?? '', s.usuario?.correo ?? ''),
    );
    final iniciales = usuario.$1
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: ColoresDistriGO.principal,
                  child: Text(iniciales, style: EstilosTexto.titulo(tamano: 22, color: Colors.white)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(usuario.$1, style: EstilosTexto.titulo(tamano: 22)),
                      Text(usuario.$2, style: EstilosTexto.cuerpo(tamano: 14)),
                      Text(
                        'Repartidor',
                        style: EstilosTexto.cuerpo(tamano: 13, negrita: true, color: ColoresDistriGO.principal),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Semantics(header: true, child: Text('Mi sueldo', style: EstilosTexto.titulo(tamano: 20))),
            const SizedBox(height: 10),
            if (_error != null) ...[
              MensajeAlerta.error(_error!),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: _cargando ? null : _cargar,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ] else if (_sueldo == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Semantics(
                  label: 'Cargando su sueldo',
                  child: const Center(child: CircularProgressIndicator()),
                ),
              )
            else
              _MiSueldo(sueldo: _sueldo!),
            const SizedBox(height: 28),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: ColoresDistriGO.error,
              ),
              onPressed: widget.alCerrarSesion,
              icon: const Icon(Icons.logout),
              label: const Text('Cerrar sesión'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiSueldo extends StatelessWidget {
  const _MiSueldo({required this.sueldo});

  final MiSueldo sueldo;

  @override
  Widget build(BuildContext context) {
    final s = sueldo;
    final periodo = s.pendienteDesde == null
        ? null
        : s.pendienteDesde == s.pendienteHasta
        ? Formato.fechaCorta(s.pendienteDesde!)
        : '${Formato.fechaCorta(s.pendienteDesde!)} al ${Formato.fechaCorta(s.pendienteHasta!)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: ColoresDistriGO.principal, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(PerfilPestana.textoSueldo(s), style: EstilosTexto.cuerpo(tamano: 14, color: Colors.white70)),
              const SizedBox(height: 6),
              Text('Pendiente de pago', style: EstilosTexto.cuerpo(tamano: 13, color: Colors.white70)),
              Text(
                Formato.dinero(s.montoPendiente),
                style: EstilosTexto.titulo(tamano: 32, color: ColoresDistriGO.amarillo),
              ),
              Text(
                !s.configurado
                    ? 'El administrador todavía no configura su sueldo.'
                    : s.diasPendientes == 0
                    ? 'Está al día.'
                    : '${s.diasPendientes == 1 ? '1 día' : '${s.diasPendientes} días'} con ruta sin pagar'
                          '${periodo == null ? '' : ' ($periodo)'}',
                style: EstilosTexto.cuerpo(tamano: 14, color: Colors.white),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _Dato(etiqueta: 'Días este mes', valor: '${s.diasMes}')),
            const SizedBox(width: 10),
            Expanded(child: _Dato(etiqueta: 'Ganado este mes', valor: Formato.dinero(s.ganadoMes))),
            const SizedBox(width: 10),
            Expanded(child: _Dato(etiqueta: 'Pagado este mes', valor: Formato.dinero(s.pagadoMes))),
          ],
        ),
        const SizedBox(height: 16),
        Text('Últimos pagos recibidos', style: EstilosTexto.cuerpo(negrita: true)),
        const SizedBox(height: 6),
        if (s.pagos.isEmpty)
          Text('Todavía no tiene pagos registrados.', style: EstilosTexto.cuerpo(tamano: 14))
        else
          for (final p in s.pagos)
            Semantics(
              container: true,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.payments_outlined, color: ColoresDistriGO.exito),
                title: Text('${Formato.dinero(p.monto)} · ${p.metodo == 'transferencia' ? 'Transferencia' : 'Efectivo'}'),
                subtitle: Text(
                  '${p.numero} · pagado el ${Formato.fechaCorta(p.fechaPago)}\n'
                  'Periodo ${Formato.fechaCorta(p.periodoDesde)} al ${Formato.fechaCorta(p.periodoHasta)}',
                ),
                isThreeLine: true,
              ),
            ),
      ],
    );
  }
}

class _Dato extends StatelessWidget {
  const _Dato({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ColoresDistriGO.texto.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: EstilosTexto.cuerpo(tamano: 12)),
          Text(valor, style: EstilosTexto.cuerpo(tamano: 16, negrita: true)),
        ],
      ),
    );
  }
}
