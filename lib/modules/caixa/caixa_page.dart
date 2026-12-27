import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../core/services/api_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/utils/text_normalizer.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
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
  Map<String, dynamic> _carrinho = {};
  Map<String, dynamic> _pagamento = {};
  List<Map<String, dynamic>> _produtos = [];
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
  List<Map> get _itens =>
      (_carrinho['itens'] as List? ?? []).whereType<Map>().toList();
  double get _total => double.tryParse('${_carrinho['total']}') ?? 0;

  @override
  void initState() {
    super.initState();
    unawaited(_executar(_carregar));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _segundosRestantes.dispose();
    super.dispose();
  }

  void _receberPagamento(Map<String, dynamic> pagamento) {
    final mudouCheckout = pagamento['id'] != _checkoutId;
    _pagamento = pagamento;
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
      await _carregarPedidoECatalogo();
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

  Future<void> _carregarPedidoECatalogo() async {
    final carrinho = await _get('/caixa/carrinho');
    final produtos = await _corpo(ApiService.get('/caixa/produtos')) as List;
    if (!mounted) return;
    setState(() {
      _carrinho = carrinho;
      _produtos = produtos
          .map((p) => Map<String, dynamic>.from(p as Map))
          .toList();
      _erroCarregamento = null;
    });
  }

  Future<void> _aplicarResultado(Map<String, dynamic> pagamento) async {
    if (!mounted) return;
    setState(() => _receberPagamento(pagamento));
    if (!_pendente) {
      try {
        await _carregarPedidoECatalogo();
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

  Future<void> _mudarItem(
    int id, {
    int? cardapioItemId,
    String? retirarComObservacao,
  }) => _executar(() async {
    if (retirarComObservacao == null) {
      await _corpo(
        ApiService.post('/caixa/carrinho/itens', {
          'produto_id': id,
          'cardapioitem_id': ?cardapioItemId,
        }),
      );
    } else {
      final obs = Uri.encodeQueryComponent(retirarComObservacao);
      await _corpo(
        ApiService.delete('/caixa/carrinho/itens/$id/um?observacao=$obs'),
      );
    }
    final carrinho = await _get('/caixa/carrinho');
    if (mounted) setState(() => _carrinho = carrinho);
  });

  Future<void> _cobrar({bool pix = false}) async {
    if (_ocupado) return;
    await _executar(() async {
      Map pagamento;
      try {
        pagamento =
            await _corpo(
                  ApiService.post('/caixa/checkout/point', {
                    'valor': _total.toStringAsFixed(2),
                    if (pix) 'meio': 'PIX',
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
        _busca = '';
      });
      await _carregar();
    });
  }

  Widget _statusPagamento() {
    final mensagem = switch (_status) {
      'PAGO' => 'Pagamento aprovado.',
      'RECUSADO' =>
        'Pagamento recusado. Confira a Point antes de cobrar novamente.',
      'CANCELADO' =>
        'Pagamento cancelado. O pedido está disponível para edição.',
      'EXPIRADO' => 'A cobrança expirou. O pedido está disponível para edição.',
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
                      onPressed: _ocupado ? null : _cobrar,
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

    final produtos = _produtos.where(
      (p) => normalizarTextoBusca('${p['nome']}').contains(_busca),
    );
    final podeEditar = !_ocupado && !_pendente && _erroCarregamento == null;
    final podeCobrar =
        podeEditar && _total > 0 && _loja['point_habilitada'] == true;
    return Scaffold(
      appBar: appBar,
      body: Column(
        children: [
          if (_ocupado) const LinearProgressIndicator(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Center(child: ClubbarLogoLoja()),
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: ClubbarPageHeader(titulo: 'Frente de caixa'),
                ),
                if (_erroCarregamento case final erro?)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(erro),
                    trailing: TextButton(
                      onPressed: _ocupado ? null : () => _executar(_carregar),
                      child: const Text('Tentar novamente'),
                    ),
                  ),
                if (_status.isNotEmpty && _status != 'PAGO') _statusPagamento(),
                if (_loja.isNotEmpty && _loja['point_habilitada'] != true)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(switch (_loja['estoque_disponivel']) {
                      false =>
                        'O estoque e a Point do caixa ainda precisam ser configurados neste ambiente.',
                      _ when _loja['terminal_vinculado'] == true =>
                        'Cobranças pela Point estão desativadas neste ambiente.',
                      _ =>
                        'Vincule a Point no menu Frente de caixa da loja, no Partner.',
                    }),
                  ),
                if (_itens.isNotEmpty) ...[
                  Text(
                    'Pedido',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final item in _itens)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${item['qtitcarrinho']} × ${item['nmproduto']}',
                      ),
                      subtitle: Text(_moeda.format(item['subtotal'])),
                      trailing: IconButton(
                        tooltip: 'Retirar uma unidade',
                        onPressed: podeEditar
                            ? () => _mudarItem(
                                item['produto_id'] as int,
                                retirarComObservacao:
                                    item['dsobsitcar']?.toString() ?? '',
                              )
                            : null,
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                    ),
                  const Divider(),
                ],
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Buscar produto',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (valor) =>
                      setState(() => _busca = normalizarTextoBusca(valor)),
                ),
                if (!_ocupado && _erroCarregamento == null && produtos.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Nenhum produto encontrado.'),
                  ),
                for (final produto in produtos)
                  Builder(
                    builder: (context) {
                      final estoque =
                          (produto['saldo'] as int? ?? 0) -
                          (produto['reservado'] as int? ?? 0);
                      final disponibilidade = produto['saldo'] == null
                          ? 'Estoque não cadastrado'
                          : estoque > 0
                          ? '$estoque disponíveis'
                          : 'Sem estoque no caixa';
                      final noPedido = _itens
                          .where(
                            (i) => i['produto_id'] == produto['produto_id'],
                          )
                          .fold<int>(
                            0,
                            (qtd, item) => qtd + (item['qtitcarrinho'] as int),
                          );
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${produto['nome']}'),
                        subtitle: Text(
                          '${_moeda.format(produto['preco'])} · $disponibilidade',
                        ),
                        trailing: IconButton(
                          tooltip: 'Adicionar ao pedido',
                          onPressed: podeEditar && estoque > noPedido
                              ? () => _mudarItem(
                                  produto['produto_id'] as int,
                                  cardapioItemId:
                                      produto['cardapioitem_id'] as int?,
                                )
                              : null,
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      );
                    },
                  ),
              ],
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
