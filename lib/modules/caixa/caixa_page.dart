import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../core/services/api_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/text_normalizer.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import 'caixa_cardapio.dart';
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
  final _quantidades = <int, int>{};
  final _buscaController = TextEditingController();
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
  Iterable<ProdutoCaixa> get _produtos => _categorias.expand((c) => c.itens);
  int _quantidade(ProdutoCaixa produto) => _quantidades[produto.itemId] ?? 0;
  double get _total =>
      _produtos.fold<int>(0, (soma, p) => soma + p.preco * _quantidade(p)) /
      100;

  Map<int, int> _quantidadesPorProduto() {
    final quantidades = <int, int>{};
    for (final produto in _produtos) {
      final quantidade = _quantidade(produto);
      if (quantidade > 0) {
        quantidades.update(
          produto.produtoId,
          (atual) => atual + quantidade,
          ifAbsent: () => quantidade,
        );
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
      await _carregarCardapio();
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
        .toList(growable: false);
    if (!mounted) return;
    setState(() {
      _categorias = categorias;
      if (!categorias.any((c) => c.id == _categoriaId)) {
        _categoriaId = categorias.firstOrNull?.id;
      }
      final ids = _produtos.map((p) => p.itemId).toSet();
      final tamanhoAnterior = _quantidades.length;
      _quantidades.removeWhere((id, _) => !ids.contains(id));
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

  void _mudarQuantidade(ProdutoCaixa produto, int delta) => setState(() {
    final quantidade = _quantidade(produto) + delta;
    if (quantidade == 0) {
      _quantidades.remove(produto.itemId);
    } else {
      _quantidades[produto.itemId] = quantidade;
    }
    _selecaoId = null;
  });

  Future<void> _cobrar({bool pix = false}) async {
    if (_ocupado || _pendente || _quantidades.isEmpty) return;
    FocusScope.of(context).unfocus();
    final selecaoId = _selecaoId ??= const Uuid().v4();
    final itens = [
      for (final entrada in _quantidades.entries)
        {'cardapioitem_id': entrada.key, 'quantidade': entrada.value},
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
    if (_consultando || _ocupado) return;
    final id = _checkoutId;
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
        _categoriaId = _categorias.firstOrNull?.id;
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
          children: [
            for (final categoria in _categorias)
              ListTile(
                title: Text(categoria.nome),
                selected: categoria.id == _categoriaId,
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
    _buscaController.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _categoriaId = id;
      _busca = '';
    });
  }

  Widget _statusPagamento() {
    final mensagem = switch (_status) {
      'PAGO' => 'Pagamento aprovado.',
      'RECUSADO' =>
        'Pagamento recusado. Confira a Point antes de cobrar novamente.',
      'CANCELADO' =>
        'Pagamento cancelado. Você pode selecionar os produtos e cobrar novamente.',
      'EXPIRADO' => 'A cobrança expirou. Você pode cobrar novamente.',
      'REEMBOLSADO' => 'Pagamento reembolsado.',
      'INCERTO' => 'A Point ainda não confirmou o envio.',
      'EM_ANALISE' => 'Confira na Point se o pagamento precisa de confirmação.',
      _ => 'Aguardando pagamento na Point.',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(mensagem, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (_pagamento['meio'] == 'PIX' &&
                (_status == 'PAGAR_NO_TERMINAL' || _status == 'PENDENTE'))
              const Text('Use o QR Code desta cobrança exibido na Point.'),
            if (_pendente) ...[
              ValueListenableBuilder<int?>(
                valueListenable: _segundosRestantes,
                builder: (context, segundos, _) {
                  if (segundos == null) return const SizedBox.shrink();
                  final minutos = (segundos ~/ 60).toString().padLeft(2, '0');
                  final segundosDoMinuto = (segundos % 60).toString().padLeft(
                    2,
                    '0',
                  );
                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        const Icon(Icons.timer_outlined, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            segundos == 0
                                ? 'Conferindo o resultado na Point…'
                                : 'Tempo para pagar · $minutos:$segundosDoMinuto',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _ocupado ? null : _consultarNaPoint,
                    child: const Text('Consultar pagamento'),
                  ),
                  if ((_status == 'INCERTO' || _status == 'ENVIANDO') &&
                      _loja['point_habilitada'] == true)
                    TextButton(
                      onPressed: _ocupado ? null : _reenviarPagamento,
                      child: const Text('Reenviar a mesma ordem'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nomeLoja = _loja['nmloja']?.toString() ?? '';
    final appBar = ClubbarAppBar(
      mostrarSair: true,
      mostrarCargo: true,
      onSair: _ocupado ? null : () => StorageService.clearToken(),
      actions: [
        IconButton(
          tooltip: 'Atualizar',
          onPressed: _ocupado
              ? null
              : () async {
                  await Future.wait([
                    _executar(_carregar),
                    if (widget.onAtualizarLoja case final atualizarLoja?)
                      atualizarLoja(),
                  ]);
                },
          icon: const Icon(Icons.refresh),
        ),
      ],
    );

    if (_mostrarSucesso) {
      return Scaffold(
        appBar: appBar,
        body: CaixaVendaSucesso(
          loja: nomeLoja,
          vendaId: _pagamento['venda_id'].toString(),
          valor: double.tryParse('${_pagamento['valor']}'),
          itens: (_pagamento['itens'] as List? ?? []).whereType<Map>().toList(),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: _ocupado ? null : _iniciarOutraVenda,
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('Iniciar outra venda'),
          ),
        ),
      );
    }

    final quantidadesPorProduto = _quantidadesPorProduto();
    final podeEditar = !_ocupado && !_pendente && _erroCarregamento == null;
    final estoqueInsuficiente = _produtos.any(
      (produto) =>
          _quantidade(produto) > 0 &&
          quantidadesPorProduto[produto.produtoId]! > produto.estoque,
    );
    final podeCobrar =
        podeEditar &&
        !estoqueInsuficiente &&
        _total > 0 &&
        _loja['point_habilitada'] == true;
    final pesquisando = _busca.isNotEmpty;
    final itens = [
      for (final categoria in _categorias)
        if (pesquisando || categoria.id == _categoriaId)
          for (final produto in categoria.itens)
            if (!pesquisando ||
                normalizarTextoBusca(
                  '${produto.nome} ${categoria.nome} ${produto.descricao}',
                ).contains(_busca))
              (categoria: categoria, produto: produto),
    ];
    final logo = Theme.of(context).extension<MarcaOperacional>()?.logoLoja;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F6F6),
      appBar: appBar,
      body: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                if (_ocupado) const LinearProgressIndicator(),
                ClubbarPageHeader(
                  titulo: 'Frente de caixa',
                  tituloWidget: Row(
                    children: [
                      if (logo?.isNotEmpty == true)
                        const ClubbarLogoLoja(
                          largura: 42,
                          altura: 42,
                          padding: EdgeInsets.only(right: 10),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nomeLoja.isEmpty ? 'Frente de caixa' : nomeLoja,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (nomeLoja.isNotEmpty)
                              const Text(
                                'Frente de caixa',
                                style: TextStyle(fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_status.isNotEmpty && _status != 'PAGO') _statusPagamento(),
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
                if (_erroCarregamento case final erro?)
                  ListTile(
                    title: Text(erro),
                    trailing: TextButton(
                      onPressed: _ocupado ? null : () => _executar(_carregar),
                      child: const Text('Tentar novamente'),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _buscaController,
                          onChanged: (valor) => setState(
                            () => _busca = normalizarTextoBusca(valor),
                          ),
                          decoration: InputDecoration(
                            hintText: 'produto, categoria, descrição',
                            hintStyle: TextStyle(
                              fontSize: 14,
                              color: Colors.grey.shade500,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 22,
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
                              borderSide: BorderSide(
                                color: Colors.grey.shade300,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: const BorderSide(
                                color: Colors.amber,
                                width: 1.6,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'Ver todas as categorias',
                        icon: const Icon(Icons.list_rounded),
                        onPressed: _categorias.isEmpty
                            ? null
                            : _escolherCategoria,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          side: BorderSide(color: Colors.grey.shade300),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!pesquisando && _categorias.isNotEmpty)
                  SizedBox(
                    height: 60 + MediaQuery.textScalerOf(context).scale(12),
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      children: [
                        for (final categoria in _categorias)
                          CategoriaCardapioCaixa(
                            categoria: categoria,
                            selecionada: categoria.id == _categoriaId,
                            onTap: () =>
                                setState(() => _categoriaId = categoria.id),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (itens.isEmpty && !_ocupado && _erroCarregamento == null)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('Nenhum produto encontrado.')),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              sliver: SliverList.separated(
                itemCount: itens.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, indice) {
                  final (:categoria, :produto) = itens[indice];
                  final quantidade = _quantidade(produto);
                  final selecionadas =
                      quantidadesPorProduto[produto.produtoId] ?? 0;
                  return ProdutoCardapioCaixa(
                    key: ValueKey(produto.itemId),
                    produto: produto,
                    categoria: pesquisando ? categoria.nome : null,
                    quantidade: quantidade,
                    onDiminuir: podeEditar && quantidade > 0
                        ? () => _mudarQuantidade(produto, -1)
                        : null,
                    onAumentar:
                        podeEditar &&
                            produto.preco > 0 &&
                            selecionadas < produto.estoque &&
                            quantidade < 200 &&
                            (quantidade > 0 || _quantidades.length < 200)
                        ? () => _mudarQuantidade(produto, 1)
                        : null,
                  );
                },
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: podeCobrar ? _cobrar : null,
              icon: const Icon(Icons.point_of_sale),
              label: Text('Cobrar na Point · ${_moeda.format(_total)}'),
            ),
            if (_loja['point_pix_disponivel'] == true)
              OutlinedButton.icon(
                onPressed: podeCobrar ? () => _cobrar(pix: true) : null,
                icon: const Icon(Icons.pix),
                label: const Text('Pix na Point'),
              ),
          ],
        ),
      ),
    );
  }
}
