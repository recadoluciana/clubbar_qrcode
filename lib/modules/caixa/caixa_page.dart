import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../core/services/api_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/clubbar_colors.dart';
import '../../core/utils/text_normalizer.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import 'caixa_cardapio.dart';
import 'caixa_pagamento_pendente.dart';
import 'caixa_rodape_cobranca.dart';
import 'caixa_venda_sucesso.dart';

class CaixaPage extends StatefulWidget {
  const CaixaPage({super.key, this.onAtualizarLoja});

  final Future<void> Function()? onAtualizarLoja;

  @override
  State<CaixaPage> createState() => _CaixaPageState();
}

class _CaixaPageState extends State<CaixaPage> {
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
  final _valoresPendentes = const {
    'ENVIANDO',
    'INCERTO',
    'PENDENTE',
    'PAGAR_NO_TERMINAL',
    'EM_ANALISE',
  };
  Map<String, dynamic> _loja = {};
  Map<String, dynamic> _pagamento = {};
  List<CategoriaCaixa> _categorias = [];
  List<OfertaCaixa> _ofertas = [];
  Map<String, OpcaoCaixa> _opcoes = {};
  Map<int, int> _estoquePorProduto = {};
  final _quantidades = <String, int>{};
  String? _ofertaSelecionada;
  bool _vendasHabilitadas = true;
  final _buscaController = TextEditingController();
  final _rolagemCardapio = ScrollController();
  int? _categoriaId;
  String? _selecaoId;
  String _busca = '';
  String? _erroCarregamento;
  bool _ocupado = true;
  bool _consultando = false;
  int _consultasLocais = 0;
  Timer? _timer;
  final _segundosRestantes = ValueNotifier<int?>(null);
  int? _segundosNaResposta;
  int _tickDaResposta = 0;
  bool _consultouAoVencer = false;
  int? _ultimaVendaVista;

  Future<dynamic> _corpo(Future<http.Response> pedido) async {
    final resposta = await pedido;
    final dynamic dados = resposta.body.isEmpty
        ? null
        : jsonDecode(resposta.body);
    if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
      throw Exception(
        dados is Map ? dados['detail'] : 'Não foi possível acessar o caixa.',
      );
    }
    return dados;
  }

  Future<Map<String, dynamic>> _get(String caminho) async =>
      Map<String, dynamic>.from(await _corpo(ApiService.get(caminho)) as Map);

  String get _status => _pagamento['status']?.toString() ?? '';
  bool get _pendente => _valoresPendentes.contains(_status);
  int? get _checkoutId => (_pagamento['id'] as num?)?.toInt();
  bool get _mostrarSucesso =>
      _status == 'PAGO' &&
      _pagamento['venda_id'] != null &&
      _checkoutId != _ultimaVendaVista;
  static const _categoriaOfertas = CategoriaCaixa.ofertas();
  Iterable<CategoriaCaixa> get _categoriasMenu sync* {
    if (_ofertas.isNotEmpty) yield _categoriaOfertas;
    yield* _categorias;
  }

  int _quantidade(OpcaoCaixa opcao) => _quantidades[opcao.chave] ?? 0;
  double get _total =>
      _opcoes.values.fold<int>(
        0,
        (soma, opcao) => soma + opcao.preco * _quantidade(opcao),
      ) /
      100;

  Map<int, int> _quantidadesPorProduto() {
    final quantidades = <int, int>{};
    for (final opcao in _opcoes.values) {
      final quantidade = _quantidade(opcao);
      if (quantidade > 0) {
        for (final consumo in opcao.unidadesPorProduto.entries) {
          final unidades = quantidade * consumo.value;
          quantidades.update(
            consumo.key,
            (atual) => atual + unidades,
            ifAbsent: () => unidades,
          );
        }
      }
    }
    return quantidades;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_executar(_carregar));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _segundosRestantes.dispose();
    _buscaController.dispose();
    _rolagemCardapio.dispose();
    super.dispose();
  }

  void _receberPagamento(Map<String, dynamic> pagamento) {
    final mudouCheckout = pagamento['id'] != _checkoutId;
    final mudouStatus = (pagamento['status']?.toString() ?? '') != _status;
    _pagamento = pagamento;
    if (!_pendente && (mudouCheckout || mudouStatus)) {
      _selecaoId = null;
      if (_status == 'PAGO') _quantidades.clear();
    }
    if (mudouCheckout || !_pendente) {
      _timer?.cancel();
      _timer = null;
      _consultasLocais = 0;
      _consultouAoVencer = false;
      _segundosNaResposta = null;
      _segundosRestantes.value = null;
    }
    if (!_pendente) return;
    final segundos = (pagamento['segundos_restantes'] as num?)?.toInt();
    if (segundos != null) {
      _segundosNaResposta = segundos;
      _tickDaResposta = _timer?.tick ?? 0;
      _segundosRestantes.value = segundos;
    }
    _timer ??= Timer.periodic(const Duration(seconds: 1), _atualizarRelogio);
  }

  void _atualizarRelogio(Timer timer) {
    if (_segundosNaResposta case final segundos?) {
      _segundosRestantes.value = (segundos - (timer.tick - _tickDaResposta))
          .clamp(0, segundos)
          .toInt();
    }
    if (_ocupado || _consultando) return;
    final venceu = _segundosRestantes.value == 0 && !_consultouAoVencer;
    if (venceu || timer.tick % 4 == 0) {
      if (venceu) _consultouAoVencer = true;
      unawaited(_atualizarPagamento(conferirNaPoint: venceu));
    }
  }

  Future<void> _carregar() async {
    try {
      final loja = await _get('/caixa/contexto');
      final pagamento = await _get('/caixa/checkout/point/ultimo');
      final ultimaVendaVista = await StorageService.getUltimaVendaCaixaVista();
      if (!mounted) return;
      setState(() {
        _loja = loja;
        _ultimaVendaVista = ultimaVendaVista;
        _receberPagamento(pagamento);
      });
      if (!_pendente) await _carregarCardapio();
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _erroCarregamento =
            erro is http.ClientException || erro is FormatException
            ? 'Não foi possível carregar a Frente de Caixa.'
            : ApiService().mensagemErroAmigavel(erro);
      });
    }
  }

  Future<void> _carregarCardapio() async {
    final cardapio = await _get('/caixa/cardapio');
    final categorias = (cardapio['categorias'] as List? ?? const [])
        .map((c) => CategoriaCaixa.fromJson(c as Map))
        .where((categoria) => categoria.itens.isNotEmpty)
        .toList(growable: false);
    final produtos = {
      for (final categoria in categorias)
        for (final produto in categoria.itens) produto.itemId: produto,
    };
    final ofertas = (cardapio['ofertas'] as List? ?? const [])
        .map((oferta) => OfertaCaixa.fromJson(oferta as Map, produtos))
        .where((oferta) => oferta.itens.isNotEmpty)
        .toList(growable: false);
    final estoque = {
      for (final produto in produtos.values) produto.produtoId: produto.estoque,
    };
    final opcoes = [
      ...produtos.values.map(OpcaoCaixa.normal),
      ...ofertas.expand((oferta) => oferta.itens),
    ];
    for (final opcao in opcoes) {
      if (opcao.brindeId case final id?) {
        estoque.putIfAbsent(id, () => opcao.saldoBrinde ?? 0);
      }
    }
    if (!mounted) return;
    setState(() {
      _categorias = categorias;
      _ofertas = ofertas;
      _estoquePorProduto = estoque;
      _opcoes = {for (final opcao in opcoes) opcao.chave: opcao};
      _vendasHabilitadas = cardapio['vendas_habilitadas'] != false;
      if (!_categoriasMenu.any((c) => c.id == _categoriaId)) {
        _categoriaId = _categoriasMenu.firstOrNull?.id;
      }
      if (!ofertas.any((oferta) => oferta.chave == _ofertaSelecionada))
        _ofertaSelecionada = null;
      final tamanhoAnterior = _quantidades.length;
      _quantidades.removeWhere((id, _) => !_opcoes.containsKey(id));
      if (_quantidades.length != tamanhoAnterior) _selecaoId = null;
      _erroCarregamento = null;
    });
  }

  Future<void> _aplicarResultado(Map<String, dynamic> pagamento) async {
    if (!mounted) return;
    setState(() => _receberPagamento(pagamento));
    if (!_pendente) {
      try {
        await _carregarCardapio();
      } catch (erro) {
        if (mounted) {
          setState(
            () => _erroCarregamento = ApiService().mensagemErroAmigavel(erro),
          );
        }
        rethrow;
      }
    }
  }

  Future<void> _executar(Future<void> Function() operacao) async {
    setState(() => _ocupado = true);
    try {
      await operacao();
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(context, ApiService().mensagemErroAmigavel(erro));
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _atualizarPagamento({bool conferirNaPoint = false}) async {
    if (_consultando || !_pendente) return;
    _consultando = true;
    try {
      final id = _checkoutId;
      var pagamento = await _get('/caixa/checkout/point/ultimo');
      if (!mounted || _ocupado || _checkoutId != id) return;
      if (pagamento['id'] != id) {
        await _executar(_carregar);
        return;
      }
      if (_valoresPendentes.contains(pagamento['status']) &&
          (conferirNaPoint || ++_consultasLocais >= 4)) {
        // O resultado do webhook é consultado com mais frequência que a Point.
        _consultasLocais = 0;
        pagamento = await _get('/caixa/checkout/point/$id');
        if (!mounted || _ocupado || _checkoutId != id) return;
      }
      if (!_valoresPendentes.contains(pagamento['status'])) {
        await _executar(() => _aplicarResultado(pagamento));
      } else {
        setState(() => _receberPagamento(pagamento));
      }
    } catch (_) {
      // A consulta manual continua disponível se a conexão cair.
    } finally {
      _consultando = false;
    }
  }

  void _mudarQuantidade(OpcaoCaixa opcao, int delta) => setState(() {
    final quantidade = _quantidade(opcao) + delta;
    if (quantidade == 0) {
      _quantidades.remove(opcao.chave);
    } else {
      _quantidades[opcao.chave] = quantidade;
    }
    _selecaoId = null;
  });

  Future<void> _cobrar({bool pix = false}) async {
    if (_ocupado || _pendente || _quantidades.isEmpty) return;
    FocusScope.of(context).unfocus();
    final selecaoId = _selecaoId ??= const Uuid().v4();
    final itens = [
      for (final entrada in _quantidades.entries)
        _opcoes[entrada.key]!.selecao(entrada.value),
    ];
    await _executar(() async {
      Map pagamento;
      try {
        pagamento =
            await _corpo(
                  ApiService.post('/caixa/checkout/point', {
                    'valor': _total.toStringAsFixed(2),
                    if (pix) 'meio': 'PIX',
                    'selecao': {'id': selecaoId, 'itens': itens},
                  }),
                )
                as Map;
      } catch (_) {
        // O envio pode ter chegado à Point mesmo sem resposta no navegador.
        if (mounted) await _carregar();
        rethrow;
      }
      await _aplicarResultado(Map<String, dynamic>.from(pagamento));
    });
  }

  Future<void> _reenviarPagamento() async {
    final id = _checkoutId;
    if (_ocupado || !_pendente || id == null) return;
    await _executar(() async {
      final pagamento = await _corpo(
        ApiService.post('/caixa/checkout/point/$id/reenviar', {}),
      );
      await _aplicarResultado(Map<String, dynamic>.from(pagamento as Map));
    });
  }

  Future<void> _consultarNaPoint() async {
    final id = _checkoutId;
    if (_consultando || _ocupado || !_pendente || id == null) return;
    await _executar(() async {
      final pagamento = await _get('/caixa/checkout/point/$id');
      await _aplicarResultado(pagamento);
    });
  }

  Future<void> _iniciarOutraVenda() async {
    final id = _checkoutId;
    if (_ocupado || !_mostrarSucesso || id == null) return;
    await _executar(() async {
      await StorageService.saveUltimaVendaCaixaVista(id);
      if (!mounted) return;
      setState(() {
        _ultimaVendaVista = id;
        _quantidades.clear();
        _selecaoId = null;
        _categoriaId = _categoriasMenu.firstOrNull?.id;
        _ofertaSelecionada = null;
        _buscaController.clear();
        _busca = '';
      });
      await _carregar();
    });
  }

  Future<void> _escolherCategoria() async {
    final id = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Categorias do cardápio',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            for (final categoria in _categoriasMenu)
              ListTile(
                leading: Icon(categoria.iconeVisual),
                title: Text(categoria.nome),
                selected: categoria.id == _categoriaId,
                selectedTileColor: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                trailing: categoria.id == _categoriaId
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(context, categoria.id),
              ),
          ],
        ),
      ),
    );
    if (!mounted || id == null) return;
    _selecionarCategoria(id);
  }

  void _voltarAoTopoDoCardapio() {
    if (_rolagemCardapio.hasClients) _rolagemCardapio.jumpTo(0);
  }

  void _selecionarCategoria(int id) {
    _buscaController.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _categoriaId = id;
      _ofertaSelecionada = null;
      _busca = '';
    });
    _voltarAoTopoDoCardapio();
  }

  void _mostrarOferta(String? chave) {
    setState(() => _ofertaSelecionada = chave);
    _voltarAoTopoDoCardapio();
  }

  String get _mensagemPagamento => switch (_status) {
    'PAGO' => 'Pagamento aprovado.',
    'RECUSADO' =>
      'Pagamento recusado. Confira a Point antes de cobrar novamente.',
    'CANCELADO' =>
      'Pagamento cancelado. Você pode selecionar os produtos e cobrar novamente.',
    'EXPIRADO' => 'A cobrança expirou. Você pode cobrar novamente.',
    'REEMBOLSADO' => 'Pagamento reembolsado.',
    'ENVIANDO' => 'Enviando a cobrança para a Point…',
    'INCERTO' => 'A Point ainda não confirmou o envio.',
    'EM_ANALISE' => 'Confira na Point se o pagamento precisa de confirmação.',
    _ => 'Aguardando pagamento na Point.',
  };

  Widget _vitrineOfertas() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: LayoutBuilder(
          builder: (context, constraints) => GridView.builder(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _ofertas.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent:
                  (constraints.maxWidth - 12) * 0.375 +
                  24 +
                  MediaQuery.textScalerOf(context).scale(15) * 2.4 +
                  MediaQuery.textScalerOf(context).scale(12) * 2.4,
            ),
            itemBuilder: (context, indice) {
              final oferta = _ofertas[indice];
              return CampanhaCardapioCaixa(
                oferta: oferta,
                onTap: () => _mostrarOferta(oferta.chave),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _gradeProdutos(List<Widget> produtos, {required bool produtoUnico}) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final largura = produtoUnico
                ? constraints.maxWidth.clamp(0.0, 340.0).toDouble()
                : (constraints.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                for (final produto in produtos)
                  SizedBox(width: largura, child: produto),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _atualizarCaixa() async {
    await Future.wait([
      _executar(_carregar),
      if (widget.onAtualizarLoja case final atualizarLoja?) atualizarLoja(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final marca = tema.extension<MarcaOperacional>();
    final nomeLoja = _loja['nmloja']?.toString() ?? marca?.nomeLoja ?? '';
    final sair = _ocupado ? null : () => StorageService.clearToken();
    final atualizar = IconButton(
      tooltip: 'Atualizar',
      onPressed: _ocupado ? null : _atualizarCaixa,
      icon: const Icon(Icons.refresh),
      color: tema.colorScheme.primary,
    );
    final appBar = ClubbarAppBar(
      mostrarSair: true,
      mostrarCargo: true,
      onSair: sair,
      actions: [if (!_pendente) atualizar],
    );

    if (_pendente) {
      return Scaffold(
        backgroundColor: ClubbarColors.fundo,
        appBar: appBar,
        body: CaixaPagamentoPendente(
          mensagem: _mensagemPagamento,
          segundosRestantes: _segundosRestantes,
          ocupado: _ocupado,
          mostrarInstrucaoPix:
              _pagamento['meio'] == 'PIX' &&
              (_status == 'PAGAR_NO_TERMINAL' || _status == 'PENDENTE'),
          onConsultar: _consultarNaPoint,
          onReenviar:
              (_status == 'INCERTO' || _status == 'ENVIANDO') &&
                  _loja['point_habilitada'] == true
              ? _reenviarPagamento
              : null,
        ),
      );
    }

    if (_mostrarSucesso) {
      return Scaffold(
        backgroundColor: ClubbarColors.fundo,
        appBar: appBar,
        body: CaixaVendaSucesso(
          loja: nomeLoja,
          vendaId: _pagamento['venda_id'].toString(),
          valor: double.tryParse('${_pagamento['valor']}'),
          itens: (_pagamento['itens'] as List? ?? []).whereType<Map>().toList(),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: ClubbarColors.branco,
            border: Border(top: BorderSide(color: ClubbarColors.divisor)),
          ),
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: CaixaVendaSucesso.larguraMaxima,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _ocupado ? null : _iniciarOutraVenda,
                    icon: const Icon(Icons.add_rounded, size: 22),
                    label: const Text('Iniciar outra venda'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final quantidadesPorProduto = _quantidadesPorProduto();
    final podeEditar =
        !_ocupado &&
        !_pendente &&
        _erroCarregamento == null &&
        _vendasHabilitadas;
    final estoqueInsuficiente = quantidadesPorProduto.entries.any(
      (linha) => linha.value > (_estoquePorProduto[linha.key] ?? 0),
    );
    final quantidadesPorCampanha = <int, int>{};
    for (final escolha in _quantidades.entries) {
      if (_opcoes[escolha.key]?.campanhaId case final id?) {
        quantidadesPorCampanha.update(
          id,
          (atual) => atual + escolha.value,
          ifAbsent: () => escolha.value,
        );
      }
    }
    final campanhaEsgotada = _opcoes.values.any(
      (opcao) =>
          _quantidade(opcao) > 0 &&
          opcao.restantes != null &&
          (quantidadesPorCampanha[opcao.campanhaId] ?? 0) > opcao.restantes!,
    );
    final podeCobrar =
        podeEditar &&
        !estoqueInsuficiente &&
        !campanhaEsgotada &&
        _total > 0 &&
        _loja['point_habilitada'] == true;
    final pesquisando = _busca.isNotEmpty;
    final nomesCategorias = {
      for (final categoria in _categorias)
        for (final produto in categoria.itens) produto.itemId: categoria.nome,
    };
    final vendoOfertas = !pesquisando && _categoriaId == _categoriaOfertas.id;
    final ofertaSelecionada = vendoOfertas
        ? _ofertas
              .where((oferta) => oferta.chave == _ofertaSelecionada)
              .firstOrNull
        : null;
    final produtoUnico = ofertaSelecionada?.itens.length == 1;
    final itens = [
      if (ofertaSelecionada != null)
        for (final opcao in ofertaSelecionada.itens)
          (opcao: opcao, categoria: null as String?),
      if (pesquisando)
        for (final oferta in _ofertas)
          for (final opcao in oferta.itens)
            if (normalizarTextoBusca(
              '${opcao.produto.nome} ${opcao.produto.descricao} ${oferta.nome} ${opcao.nomeBrinde} ${nomesCategorias[opcao.produto.itemId] ?? ''}',
            ).contains(_busca))
              (opcao: opcao, categoria: oferta.nome),
      for (final categoria in _categorias)
        if (pesquisando || categoria.id == _categoriaId)
          for (final produto in categoria.itens)
            if (!pesquisando ||
                normalizarTextoBusca(
                  '${produto.nome} ${categoria.nome} ${produto.descricao}',
                ).contains(_busca))
              (
                categoria: pesquisando ? categoria.nome : null,
                opcao: OpcaoCaixa.normal(produto),
              ),
    ];
    Widget card(({OpcaoCaixa opcao, String? categoria}) item) {
      final opcao = item.opcao;
      final quantidade = _quantidade(opcao);
      final estoqueDisponivel = opcao.unidadesPorProduto.entries.every(
        (consumo) =>
            (quantidadesPorProduto[consumo.key] ?? 0) + consumo.value <=
            (_estoquePorProduto[consumo.key] ?? 0),
      );
      final campanhaDisponivel =
          opcao.restantes == null ||
          (quantidadesPorCampanha[opcao.campanhaId] ?? 0) < opcao.restantes!;
      return ProdutoCardapioCaixa(
        key: ValueKey(opcao.chave),
        opcao: opcao,
        categoria: item.categoria,
        compacto: !pesquisando,
        produtoUnico: produtoUnico,
        quantidade: quantidade,
        onDiminuir: podeEditar && quantidade > 0
            ? () => _mudarQuantidade(opcao, -1)
            : null,
        onAumentar:
            podeEditar &&
                opcao.preco > 0 &&
                estoqueDisponivel &&
                campanhaDisponivel &&
                quantidade < 200 &&
                (quantidade > 0 || _quantidades.length < 200)
            ? () => _mudarQuantidade(opcao, 1)
            : null,
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F6F4),
      body: CustomScrollView(
        controller: _rolagemCardapio,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          PinnedHeaderSliver(
            child: SafeArea(
              bottom: false,
              child: ClubbarPageHeader(
                titulo: nomeLoja.isEmpty ? 'Cashier' : nomeLoja,
                padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                tituloWidget: Row(
                  children: [
                    Image.asset(
                      marca?.coruja ?? 'assets/images/coruja_cashier.png',
                      width: 54,
                      height: 54,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (nomeLoja.isNotEmpty)
                            Text(
                              nomeLoja,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          Text(
                            'Cashier',
                            style: TextStyle(
                              fontSize: nomeLoja.isEmpty ? 17 : 12,
                              color: tema.colorScheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    atualizar,
                    IconButton(
                      tooltip: 'Sair',
                      onPressed: sair,
                      icon: const Icon(Icons.logout_rounded),
                      color: tema.colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Column(
              children: [
                if (_ocupado) const LinearProgressIndicator(),
                if (_status.isNotEmpty && _status != 'PAGO')
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _mensagemPagamento,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                if (_loja.isNotEmpty && _loja['point_habilitada'] != true)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(switch (_loja['estoque_disponivel']) {
                      false =>
                        'Configure o estoque e a Point para cobrar pelo caixa.',
                      _ when _loja['terminal_vinculado'] == true =>
                        'Cobranças pela Point estão desativadas neste ambiente.',
                      _ =>
                        'Vincule a Point da loja em Integração Mercado Pago no Partner.',
                    }),
                  ),
                if (estoqueInsuficiente)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(
                      'Ajuste as quantidades de acordo com o estoque disponível.',
                    ),
                  ),
                if (campanhaEsgotada)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(
                      'Ajuste as quantidades de acordo com o limite da promoção.',
                    ),
                  ),
                if (!_vendasHabilitadas)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text('As vendas deste cardápio estão desativadas.'),
                  ),
                if (_erroCarregamento case final erro?)
                  ListTile(
                    title: Text(erro),
                    trailing: TextButton(
                      onPressed: _ocupado ? null : () => _executar(_carregar),
                      child: const Text('Tentar novamente'),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _buscaController,
                          onChanged: (valor) => setState(
                            () => _busca = normalizarTextoBusca(valor),
                          ),
                          decoration: InputDecoration(
                            hintText: 'Buscar no cardápio',
                            hintStyle: const TextStyle(
                              fontSize: 14,
                              color: ClubbarColors.textoSecundario,
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 22,
                              color: tema.colorScheme.primary,
                            ),
                            suffixIcon: pesquisando
                                ? IconButton(
                                    tooltip: 'Limpar pesquisa',
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 21,
                                    ),
                                    onPressed: () {
                                      _buscaController.clear();
                                      setState(() => _busca = '');
                                      FocusScope.of(context).unfocus();
                                    },
                                  )
                                : null,
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: const BorderSide(
                                color: Color(0xFFEAE4E0),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: tema.colorScheme.primary,
                                width: 1.6,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'Ver todas as categorias',
                        icon: const Icon(Icons.grid_view_rounded, size: 21),
                        onPressed: _categoriasMenu.isEmpty
                            ? null
                            : _escolherCategoria,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          minimumSize: const Size(48, 48),
                          side: const BorderSide(color: Color(0xFFEAE4E0)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!pesquisando && _categoriasMenu.isNotEmpty)
                  SizedBox(
                    height: 36 + MediaQuery.textScalerOf(context).scale(13),
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        for (final categoria in _categoriasMenu)
                          CategoriaCardapioCaixa(
                            categoria: categoria,
                            selecionada: categoria.id == _categoriaId,
                            onTap: () => _selecionarCategoria(categoria.id),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (vendoOfertas && ofertaSelecionada == null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                child: _vitrineOfertas(),
              ),
            )
          else if (itens.isEmpty && !_ocupado && _erroCarregamento == null)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('Nenhum produto encontrado.')),
            )
          else if (pesquisando)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              sliver: SliverList.separated(
                itemCount: itens.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, indice) => card(itens[indice]),
              ),
            )
          else if (itens.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                child: Column(
                  children: [
                    if (ofertaSelecionada != null)
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                IconButton(
                                  tooltip: 'Voltar às promoções',
                                  onPressed: () => _mostrarOferta(null),
                                  icon: const Icon(Icons.arrow_back_rounded),
                                  color: ClubbarColors.info,
                                ),
                                Expanded(
                                  child: Text(
                                    ofertaSelecionada.nome,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: ClubbarColors.info,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    _gradeProdutos(
                      itens.map(card).toList(),
                      produtoUnico: produtoUnico,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: CaixaRodapeCobranca(
        total: _moeda.format(_total),
        quantidade: _quantidades.values.fold(
          0,
          (soma, quantidade) => soma + quantidade,
        ),
        pixDisponivel: _loja['point_pix_disponivel'] == true,
        onCobrar: podeCobrar ? _cobrar : null,
        onPix: podeCobrar ? () => _cobrar(pix: true) : null,
      ),
    );
  }
}
