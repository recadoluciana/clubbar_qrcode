import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/services/api_service.dart';
import '../../core/services/cargo_operacional.dart';
import '../../core/services/storage_service.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import 'entregas_pendentes_page.dart';
import 'leitor_qr_retirada_page.dart';
import 'produtos_em_producao_page.dart';

class BarmanHomePage extends StatefulWidget {
  const BarmanHomePage({super.key, this.onAtualizarLoja});

  final Future<void> Function()? onAtualizarLoja;

  @override
  State<BarmanHomePage> createState() => _BarmanHomePageState();
}

class _BarmanHomePageState extends State<BarmanHomePage> {
  static const _fundoBar = Color(0xFFF7F4F0);
  static const _textoBar = Color(0xFF282019);

  bool get _fazEntregas => cargoUsuario == CargoOperacional.motoboy;

  String nomeUsuario = '';
  CargoOperacional cargoUsuario = CargoOperacional.barman;
  String dataHoraAtual = '';
  Map<String, dynamic> resumo = const {};

  bool carregando = true;
  String? erro;

  Timer? _relogioTimer;
  Timer? _resumoTimer;

  @override
  void initState() {
    super.initState();

    carregarDados();
    iniciarRelogio();
    iniciarAtualizacaoResumo();
  }

  @override
  void dispose() {
    _relogioTimer?.cancel();
    _resumoTimer?.cancel();
    super.dispose();
  }

  void iniciarRelogio() {
    _atualizarRelogio();

    _relogioTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;

      setState(_atualizarRelogio);
    });
  }

  void _atualizarRelogio() {
    dataHoraAtual = DateFormat(
      'dd/MM/yyyy HH:mm:ss',
    ).format(HorarioBrasil.agora());
  }

  void iniciarAtualizacaoResumo() {
    _resumoTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _atualizarResumoSilenciosamente();
    });
  }

  Future<void> _atualizarResumoSilenciosamente() async {
    if (!mounted || carregando || cargoUsuario == CargoOperacional.motoboy) {
      return;
    }

    try {
      final dadosResumo = await ApiService.resumoControleBar();
      if (!mounted) return;
      setState(() => resumo = dadosResumo);
    } catch (_) {
      // Mantém os últimos números exibidos quando a conexão oscilar.
    }
  }

  Future<void> carregarDados() async {
    if (mounted) {
      setState(() {
        carregando = true;
        erro = null;
      });
    }

    try {
      final nome = await StorageService.getNomeUsuario();
      final cargo =
          CargoOperacional.deTexto(await StorageService.getCargo()) ??
          CargoOperacional.barman;
      final usuarioId = await StorageService.getUsuarioId();

      if (usuarioId == null || usuarioId == 0) {
        throw Exception('Usuário não identificado. Faça login novamente.');
      }

      final dadosResumo = cargo == CargoOperacional.motoboy
          ? const <String, dynamic>{}
          : await ApiService.resumoControleBar();

      if (!mounted) return;

      setState(() {
        nomeUsuario = cargo.nomeParaSaudacao(nome);
        cargoUsuario = cargo;

        resumo = dadosResumo;

        carregando = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        erro = e.toString().replaceFirst('Exception: ', '').trim();

        carregando = false;
      });
    }
  }

  Future<void> _atualizarTela() async {
    await Future.wait([
      carregarDados(),
      if (widget.onAtualizarLoja case final atualizarLoja?) atualizarLoja(),
    ]);
  }

  Future<void> abrirLeitorQr() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LeitorQrRetiradaScreen()),
    );
    if (mounted) await _atualizarResumoSilenciosamente();
  }

  Future<void> abrirProdutosControleBar(
    ProdutosControleBarFiltro filtro,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProdutosEmProducaoPage(filtro: filtro)),
    );
    if (mounted) await carregarDados();
  }

  Future<void> abrirEntregasPendentes() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const EntregasPendentesPage()),
    );
  }

  Future<void> sair() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Sair da conta?',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          content: const Text('Deseja realmente encerrar sua sessão?'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text(
                'Cancelar',
                style: TextStyle(color: Colors.black),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Sair'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        );
      },
    );

    if (confirmar != true) return;

    await StorageService.clearToken();
  }

  int _numeroResumo(String campo) {
    return int.tryParse('${resumo[campo] ?? 0}') ?? 0;
  }

  Widget _cardResumo({
    required String titulo,
    required int quantidade,
    required IconData icone,
    required Color cor,
    required VoidCallback onTap,
  }) {
    final borda = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: Color(0xFFE9E1D9)),
    );
    return Expanded(
      child: Semantics(
        button: true,
        child: Material(
          color: Colors.white,
          shape: borda,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: cor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(icone, color: cor, size: 19),
                      ),
                      const Spacer(),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Color(0xFF796E65),
                        size: 20,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '$quantidade',
                    style: TextStyle(
                      color: cor,
                      fontSize: 30,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    titulo,
                    style: const TextStyle(
                      color: _textoBar,
                      fontSize: 13,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _resumoProdutos() {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardResumo(
            titulo: 'Pendentes',
            quantidade: _numeroResumo('pendentes'),
            icone: Icons.shopping_bag_outlined,
            cor: const Color(0xFF125A98),
            onTap: () =>
                abrirProdutosControleBar(ProdutosControleBarFiltro.pendentes),
          ),
          const SizedBox(width: 12),
          _cardResumo(
            titulo: 'Preparando/buscando',
            quantidade: _numeroResumo('em_preparacao'),
            icone: Icons.restaurant_rounded,
            cor: const Color(0xFF97450F),
            onTap: () =>
                abrirProdutosControleBar(ProdutosControleBarFiltro.preparando),
          ),
        ],
      ),
    );
  }

  Widget _boasVindasBar() {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE9DFD4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: ClubbarLogoLoja(
              altura: 88,
              padding: EdgeInsets.symmetric(vertical: 6),
            ),
          ),
          DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFFFDF3E7), Color(0xFFF6E7D7)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border(top: BorderSide(color: Color(0xFFF0E4D7))),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(19, 15, 19, 17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Olá, $nomeUsuario',
                    style: const TextStyle(
                      color: _textoBar,
                      fontSize: 23,
                      height: 1.18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        color: Color(0xFF775640),
                        size: 16,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          dataHoraAtual,
                          style: const TextStyle(
                            color: Color(0xFF59493F),
                            fontSize: 13,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _painelBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _boasVindasBar(),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: abrirLeitorQr,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(58),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: const Text('Ler QR Code do Produto'),
        ),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: const Text(
            'Pedidos do bar',
            style: TextStyle(
              color: _textoBar,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 10),
        _resumoProdutos(),
      ],
    );
  }

  Widget _painelEntregas() {
    final cores = Theme.of(context).colorScheme;
    return Column(
      children: [
        const ClubbarLogoLoja(),
        Text(
          'Olá, $nomeUsuario',
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          dataHoraAtual,
          style: const TextStyle(fontSize: 16, color: Colors.black87),
        ),
        const SizedBox(height: 12),
        const Text(
          'Confirmação de entregas',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: Colors.black54),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: OutlinedButton.icon(
            onPressed: abrirEntregasPendentes,
            icon: const Icon(Icons.delivery_dining_rounded),
            label: const Text(
              'Entregas pendentes',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: cores.primary, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: ElevatedButton.icon(
            onPressed: abrirLeitorQr,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text(
              'Ler QR Code de entrega',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _conteudo() {
    if (carregando) {
      return const Center(child: CircularProgressIndicator());
    }

    if (erro != null) {
      return RefreshIndicator(
        onRefresh: _atualizarTela,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 70),

            Icon(
              Icons.cloud_off_rounded,
              size: 68,
              color: Colors.grey.shade400,
            ),

            const SizedBox(height: 16),

            const Text(
              'Não foi possível carregar a operação',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
            ),

            const SizedBox(height: 8),

            Text(
              erro!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700, height: 1.4),
            ),

            const SizedBox(height: 20),

            ElevatedButton.icon(
              onPressed: _atualizarTela,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Tentar novamente'),
            ),
          ],
        ),
      );
    }

    final margem = _fazEntregas ? 24.0 : 20.0;
    return RefreshIndicator(
      onRefresh: _atualizarTela,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(margem, 16, margem, 28),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: _fazEntregas ? 450 : 510),
            child: _fazEntregas ? _painelEntregas() : _painelBar(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fazEntregas ? Colors.white : _fundoBar,

      appBar: ClubbarAppBar(
        mostrarSair: true,
        mostrarCargo: true,
        onSair: sair,
      ),

      body: _conteudo(),
    );
  }
}
