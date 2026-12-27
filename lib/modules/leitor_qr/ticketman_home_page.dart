import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/services/storage_service.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import 'ticketman_eventos_page.dart';

class TicketmanHomePage extends StatefulWidget {
  const TicketmanHomePage({super.key});

  @override
  State<TicketmanHomePage> createState() => _TicketmanHomePageState();
}

class _TicketmanHomePageState extends State<TicketmanHomePage> {
  String nomeUsuario = 'Ticketman';
  String dataHoraAtual = '';

  Timer? _timer;

  @override
  void initState() {
    super.initState();

    carregarDados();
    iniciarRelogio();
  }

  Future<void> carregarDados() async {
    final nome = await StorageService.getNomeUsuario();
    if (!mounted || nome == null || nome.trim().isEmpty) return;
    setState(() => nomeUsuario = nome.trim());
  }

  void iniciarRelogio() {
    dataHoraAtual = DateFormat(
      'dd/MM/yyyy HH:mm:ss',
    ).format(HorarioBrasil.agora());

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;

      setState(() {
        dataHoraAtual = DateFormat(
          'dd/MM/yyyy HH:mm:ss',
        ).format(HorarioBrasil.agora());
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      appBar: const ClubbarAppBar(
        mostrarSair: true,
        onSair: StorageService.clearToken,
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450),
            child: Column(
              children: [
                Text(
                  'Ticketman',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),

                const SizedBox(height: 28),

                Text(
                  'Olá, $nomeUsuario',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  dataHoraAtual,
                  style: const TextStyle(fontSize: 16, color: Colors.black87),
                ),

                const SizedBox(height: 20),

                const Text(
                  'Validação de ingressos e controle de acesso',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: Colors.black54),
                ),

                const SizedBox(height: 40),

                SizedBox(
                  width: double.infinity,
                  height: 60,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const TicketmanEventosHojePage(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.event_available_rounded),
                    label: const Text(
                      'Selecionar evento',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
