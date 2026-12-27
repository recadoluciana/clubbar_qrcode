import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/services/cargo_operacional.dart';
import '../../core/services/storage_service.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_painel_operacional.dart';
import 'ticketman_eventos_page.dart';

class TicketmanHomePage extends StatefulWidget {
  const TicketmanHomePage({super.key});

  @override
  State<TicketmanHomePage> createState() => _TicketmanHomePageState();
}

class _TicketmanHomePageState extends State<TicketmanHomePage> {
  String nomeUsuario = CargoOperacional.ticketman.nome;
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
    if (!mounted) return;
    setState(
      () => nomeUsuario = CargoOperacional.ticketman.nomeParaSaudacao(nome),
    );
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
      backgroundColor: ClubbarPainelOperacional.corDeFundo(context),

      appBar: const ClubbarAppBar(
        mostrarSair: true,
        mostrarCargo: true,
        onSair: StorageService.clearToken,
      ),

      body: ClubbarPainelOperacional(
        nomeUsuario: nomeUsuario,
        dataHora: dataHoraAtual,
        acaoPrincipal: 'Selecionar evento',
        iconePrincipal: Icons.event_available_rounded,
        onAcaoPrincipal: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const TicketmanEventosHojePage()),
          );
        },
      ),
    );
  }
}
