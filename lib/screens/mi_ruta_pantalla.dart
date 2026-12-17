import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config/tema.dart';
import '../models/entrega.dart';
import '../services/avisos_controlador.dart';
import '../services/entregas_servicio.dart';
import '../services/formato.dart';
import '../services/mensajes.dart';
import '../services/ruta_controlador.dart';
import '../services/sesion_controlador.dart';
import '../widgets/boton_como_llegar.dart';
import '../widgets/fila_botones.dart';
import '../widgets/mensaje_alerta.dart';
import '../widgets/tarjeta_entrega.dart';
import 'entrega_detalle_pantalla.dart';
import 'historial_pestana.dart';
import 'mapa_pestana.dart';
import 'perfil_pestana.dart';

/// "Mi ruta de hoy" (RF-36): entregas de hoy y atrasadas, tal como las envía el
/// backend. El controlador vive con la pantalla: al cerrar sesión se descarta
/// y al volver a entrar se crea otro (sin datos del repartidor anterior).
class MiRutaPantalla extends StatelessWidget {
  const MiRutaPantalla({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<RutaControlador>(
      create: (ctx) =>
          RutaControlador(servicio: ctx.read<EntregasServicio>())..cargar(),
      child: const _EscuchaAvisos(child: _Pestanas()),
    );
  }
}

/// Plan Firebase (D-F4): aviso con la app abierta -> SnackBar y recarga de la lista;
/// aviso tocado con la app en segundo plano -> vuelve a "Mi ruta de hoy" y recarga.
/// Sin [AvisosControlador] (pruebas antiguas, web) no hace nada.
class _EscuchaAvisos extends StatefulWidget {
  const _EscuchaAvisos({required this.child});

  final Widget child;

  @override
  State<_EscuchaAvisos> createState() => _EscuchaAvisosState();
}

class _EscuchaAvisosState extends State<_EscuchaAvisos> {
  AvisosControlador? _avisos;
  int _avisoVisto = 0;
  int _abrirVisto = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final a = Provider.of<AvisosControlador?>(context, listen: false);
    if (identical(a, _avisos)) return;
    _avisos?.removeListener(_alCambiar);
    _avisos = a;
    if (a == null) return;
    // Lo anterior a esta pantalla ya no hace falta: al abrirse carga la ruta.
    _avisoVisto = a.versionAviso;
    _abrirVisto = a.versionAbrirRuta;
    a.addListener(_alCambiar);
  }

  @override
  void dispose() {
    _avisos?.removeListener(_alCambiar);
    super.dispose();
  }

  void _alCambiar() {
    final a = _avisos;
    if (a == null || !mounted) return;
    final ruta = context.read<RutaControlador>();
    if (a.versionAbrirRuta != _abrirVisto) {
      _abrirVisto = a.versionAbrirRuta;
      // Cierra el detalle de una entrega si estaba abierto (no los diálogos, como el de inactividad).
      Navigator.of(context).popUntil((r) => r.isFirst || r is PopupRoute);
      ruta.refrescar();
    }
    if (a.versionAviso != _avisoVisto) {
      _avisoVisto = a.versionAviso;
      final texto = a.ultimoAviso?.textoCorto ?? '';
      if (texto.isNotEmpty) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(texto), duration: const Duration(seconds: 6)));
      }
      ruta.refrescar();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Modulo 8: pestañas de abajo Pedidos · Mapa · Historial · Perfil (diseño de referencia).
/// Cada pestaña se construye la primera vez que se abre y luego se conserva (no vuelve
/// a cargar al cambiar de pestaña). Pedidos y Mapa comparten el mismo RutaControlador.
class _Pestanas extends StatefulWidget {
  const _Pestanas();

  @override
  State<_Pestanas> createState() => _PestanasState();
}

class _PestanasState extends State<_Pestanas> {
  int _actual = 0;
  final _abiertas = <int>{0};

  void _ir(int i) => setState(() {
    _actual = i;
    _abiertas.add(i);
  });

  Widget _pestana(int i) => switch (i) {
    0 => const _ContenidoMiRuta(),
    1 => MapaPestana(alVerEntrega: (id) => abrirEntrega(context, id)),
    2 => const HistorialPestana(),
    _ => PerfilPestana(alCerrarSesion: () => confirmarSalida(context)),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _actual,
        children: [
          for (var i = 0; i < 4; i++) _abiertas.contains(i) ? _pestana(i) : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        height: 64,
        selectedIndex: _actual,
        onDestinationSelected: _ir,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Pedidos'),
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Mapa'),
          NavigationDestination(icon: Icon(Icons.history), label: 'Historial'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Perfil'),
        ],
      ),
    );
  }
}

/// Abre el detalle compartiendo el RutaControlador de la pantalla. Si se confirmó,
/// vuelve con el texto de éxito (la lista ya se está recargando).
/// [alConfirmar] se llama si la entrega se confirmó (p. ej. para volver arriba de la lista).
Future<void> abrirEntrega(BuildContext context, int pedidoId, {VoidCallback? alConfirmar}) async {
    final ruta = context.read<RutaControlador>();
    final mensaje = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider<RutaControlador>.value(
          value: ruta,
          child: EntregaDetallePantalla(pedidoId: pedidoId),
        ),
      ),
    );
    if (mensaje == null || !context.mounted) return;
    alConfirmar?.call();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

Future<void> confirmarSalida(BuildContext context) {
  return showDialog<void>(
    context: context,
    useRootNavigator: false,
    builder: (_) => const _DialogoSalida(),
  );
}

class _ContenidoMiRuta extends StatefulWidget {
  const _ContenidoMiRuta();

  @override
  State<_ContenidoMiRuta> createState() => _ContenidoMiRutaState();
}

class _ContenidoMiRutaState extends State<_ContenidoMiRuta> {
  final _lista = ScrollController();

  @override
  void dispose() {
    _lista.dispose();
    super.dispose();
  }

  /// Modulo 8: tras confirmar, vuelve arriba para que se vea el avance ("X de Y entregadas")
  /// y la nueva entrega actual (la tarjeta resaltada es alta y deja la lista desplazada).
  void _volverArriba() {
    if (_lista.hasClients) _lista.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final nombre = context.select<SesionControlador, String>(
      (s) => s.usuario?.nombre ?? '',
    );
    final c = context.watch<RutaControlador>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi ruta de hoy'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => confirmarSalida(context),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: c.refrescar,
          child: ListView(
            controller: _lista,
            // Siempre desplazable para que "deslizar para actualizar" funcione
            // también con la lista vacía o con error.
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              Text('Hola, $nombre', style: EstilosTexto.titulo(tamano: 28)),
              const SizedBox(height: 8),
              const Align(alignment: Alignment.centerLeft, child: _ChipRol()),
              const SizedBox(height: 16),
              ..._cuerpo(context, c),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _cuerpo(BuildContext context, RutaControlador c) {
    switch (c.estado) {
      case EstadoRuta.inicial:
      case EstadoRuta.cargando:
        return const [_Cargando()];
      case EstadoRuta.sesionVencida:
        // La puerta de sesión ya muestra el login.
        return const [];
      case EstadoRuta.error:
        return [
          MensajeAlerta.error(c.error ?? Mensajes.inesperado),
          const SizedBox(height: 16),
          _BotonReintentar(controlador: c),
        ];
      case EstadoRuta.vacio:
      case EstadoRuta.listo:
        final r = c.ruta!;
        final actual = MapaPestana.entregaActual(r.entregas);
        return [
          _Resumen(controlador: c),
          if (c.avisoRefresco != null) ...[
            const SizedBox(height: 12),
            MensajeAlerta.error(c.avisoRefresco!),
          ],
          const SizedBox(height: 16),
          if (r.vacia)
            const _SinEntregas()
          else
            // Modulo 8: la primera pendiente va resaltada como "Entrega actual" con
            // "Cómo llegar"; las demás siguen en el orden del backend bajo "Siguientes".
            for (final e in r.entregas) ...[
              if (identical(e, actual))
                _EntregaActual(entrega: e, alVer: () => abrirEntrega(context, e.pedidoId, alConfirmar: _volverArriba))
              else
                TarjetaEntrega(
                  entrega: e,
                  alTocar: () => abrirEntrega(context, e.pedidoId, alConfirmar: _volverArriba),
                ),
              const SizedBox(height: 12),
              if (identical(e, actual) && r.entregas.last != e) ...[
                Semantics(
                  header: true,
                  child: Text('Siguientes', style: EstilosTexto.titulo(tamano: 18)),
                ),
                const SizedBox(height: 8),
              ],
            ],
        ];
    }
  }
}

/// Modulo 8: la entrega que toca ahora, resaltada en amarillo, con "Cómo llegar"
/// (Google Maps) y "Ver entrega" (detalle y confirmación, sin cambios).
class _EntregaActual extends StatelessWidget {
  const _EntregaActual({required this.entrega, required this.alVer});

  final EntregaResumen entrega;
  final VoidCallback alVer;

  @override
  Widget build(BuildContext context) {
    final e = entrega;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: ColoresDistriGO.amarillo.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ColoresDistriGO.amarillo, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.navigation, size: 18, color: ColoresDistriGO.principal),
              const SizedBox(width: 6),
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Entrega actual',
                    style: EstilosTexto.cuerpo(tamano: 14, negrita: true, color: ColoresDistriGO.principal),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Nodo propio: el lector lee la tarjeta igual que en la lista (sin mezclarla con el título).
          Semantics(container: true, child: TarjetaEntrega(entrega: e, alTocar: alVer)),
          const SizedBox(height: 10),
          FilaBotones(
            botones: [
              if (BotonComoLlegar.enlace(latitud: e.latitud, longitud: e.longitud, direccion: e.direccion) != null)
                BotonComoLlegar(latitud: e.latitud, longitud: e.longitud, direccion: e.direccion),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), backgroundColor: Colors.white),
                onPressed: alVer,
                child: const Text('Ver entrega'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChipRol extends StatelessWidget {
  const _ChipRol();

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(
        'Repartidor',
        style: EstilosTexto.cuerpo(
          tamano: 13,
          negrita: true,
          color: ColoresDistriGO.principal,
        ),
      ),
      backgroundColor: ColoresDistriGO.principal.withValues(alpha: 0.08),
      side: BorderSide.none,
    );
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Semantics(
        label: 'Cargando sus entregas',
        child: const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

/// Fecha del backend, rutas del día y "X de Y entregadas" con barra.
class _Resumen extends StatelessWidget {
  const _Resumen({required this.controlador});

  final RutaControlador controlador;

  @override
  Widget build(BuildContext context) {
    final r = controlador.ruta!;
    final rutas = r.asignaciones.map((a) => a.rutaNombre).join(', ');
    final fraccion = r.total == 0 ? 0.0 : r.entregadas / r.total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Entregas del ${Formato.fechaCorta(r.fecha)}',
          style: EstilosTexto.titulo(tamano: 20),
        ),
        if (rutas.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(rutas, style: EstilosTexto.cuerpo(tamano: 14)),
        ],
        if (!r.vacia) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  controlador.progreso,
                  style: EstilosTexto.cuerpo(negrita: true),
                ),
              ),
              if (controlador.refrescando)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 2),
          // Del resumen del backend (D14): la app no lo calcula.
          Text(controlador.cobradoHoyTexto, style: EstilosTexto.cuerpo(tamano: 14)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: fraccion,
              minHeight: 8,
              // El valor debe ser un porcentaje; el texto "X de Y entregadas"
              // ya se lee arriba.
              semanticsLabel: 'Progreso de entregas',
              semanticsValue: '${(fraccion * 100).round()}%',
              color: ColoresDistriGO.exito,
              backgroundColor: ColoresDistriGO.texto.withValues(alpha: 0.1),
            ),
          ),
        ],
      ],
    );
  }
}

class _SinEntregas extends StatelessWidget {
  const _SinEntregas();

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: ColoresDistriGO.texto.withValues(alpha: 0.12)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.inventory_2_outlined,
              color: ColoresDistriGO.secundario,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(Mensajes.sinEntregasHoy, style: EstilosTexto.cuerpo()),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Reintentar": deshabilitado mientras hay una carga en curso (además el
/// controlador no repite la petición aunque se toque varias veces).
class _BotonReintentar extends StatelessWidget {
  const _BotonReintentar({required this.controlador});

  final RutaControlador controlador;

  @override
  Widget build(BuildContext context) {
    final ocupado = controlador.cargandoAlgo;
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton.icon(
        onPressed: ocupado ? null : controlador.cargar,
        icon: const Icon(Icons.refresh),
        label: Text(ocupado ? 'Cargando…' : 'Reintentar'),
      ),
    );
  }
}

/// Confirmación de salida. Evita el doble envío mientras se cierra la sesión
/// y se cierra sola si la sesión termina por otro motivo.
class _DialogoSalida extends StatefulWidget {
  const _DialogoSalida();

  @override
  State<_DialogoSalida> createState() => _DialogoSalidaState();
}

class _DialogoSalidaState extends State<_DialogoSalida> {
  SesionControlador? _sesion;
  bool _cerrando = false;
  bool _cerrado = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sesion ??= context.read<SesionControlador>()..addListener(_alCambiar);
  }

  @override
  void dispose() {
    _sesion?.removeListener(_alCambiar);
    super.dispose();
  }

  void _alCambiar() {
    if (_sesion!.estado != EstadoSesion.autenticado) _cerrarDialogo();
  }

  void _cerrarDialogo() {
    if (_cerrado || !mounted) return;
    _cerrado = true;
    Navigator.of(context).pop();
  }

  Future<void> _confirmar() async {
    if (_cerrando) return;
    setState(() => _cerrando = true);
    await _sesion!.cerrarSesion();
    _cerrarDialogo();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('¿Desea cerrar sesión?'),
      actions: [
        TextButton(
          onPressed: _cerrando ? null : _cerrarDialogo,
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _cerrando ? null : _confirmar,
          child: _cerrando
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : const Text('Cerrar sesión'),
        ),
      ],
    );
  }
}
