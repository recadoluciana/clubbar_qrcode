import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../core/services/api_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';

class CaixaPage extends StatefulWidget {
  const CaixaPage({super.key});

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
  List<Map> get _itens =>
      (_carrinho['itens'] as List? ?? []).whereType<Map>().toList();
  double get _total => double.tryParse('${_carrinho['total']}') ?? 0;

  @override
  void initState() {
    super.initState();
    unawaited(_executar(_carregar));
    _timer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!_ocupado && _pendente) unawaited(_atualizarPagamento());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final loja = await _get('/caixa/contexto');
      final pagamento = await _get('/caixa/checkout/point/ultimo');
      final carrinho = await _get('/caixa/carrinho');
      final produtos = await _corpo(ApiService.get('/caixa/produtos')) as List;
      if (!mounted) return;
      setState(() {
        _loja = loja;
        _carrinho = carrinho;
        _pagamento = pagamento;
        _produtos = produtos
            .map((p) => Map<String, dynamic>.from(p as Map))
            .toList();
        _erroCarregamento = null;
      });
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

  Future<void> _atualizarPagamento() async {
    if (_consultando) return;
    _consultando = true;
    try {
      final id = _pagamento['id'];
      var pagamento = await _get('/caixa/checkout/point/ultimo');
      if (!mounted || _ocupado || _pagamento['id'] != id) return;
      if (pagamento['id'] != id) {
        await _executar(_carregar);
        return;
      }
      if (_valoresPendentes.contains(pagamento['status']) &&
          ++_consultasLocais >= 4) {
        // O webhook atualiza o estado local. Consulte a Point se ele atrasar.
        _consultasLocais = 0;
        pagamento = await _get('/caixa/checkout/point/$id');
        if (!mounted || _ocupado || _pagamento['id'] != id) return;
      }
      if (!_valoresPendentes.contains(pagamento['status'])) {
        await _executar(_carregar);
      } else {
        setState(() => _pagamento = pagamento);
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
      if (!mounted) return;
      _consultasLocais = 0;
      setState(() => _pagamento = Map<String, dynamic>.from(pagamento));
      if (!_pendente) await _carregar();
    });
  }

  Future<void> _consultarNaPoint() => _executar(() async {
    final pagamento = await _get('/caixa/checkout/point/${_pagamento['id']}');
    if (!mounted) return;
    setState(() => _pagamento = pagamento);
    if (!_pendente) await _carregar();
  });

  Widget _statusPagamento() {
    final mensagem = switch (_status) {
      'PAGO' => 'Pagamento aprovado. Venda #${_pagamento['venda_id']}.',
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
            if (_pendente)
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
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final produtos = _produtos.where(
      (p) => '${p['nome']}'.toLowerCase().contains(_busca),
    );
    final podeEditar = !_ocupado && !_pendente && _erroCarregamento == null;
    final podeCobrar =
        podeEditar && _total > 0 && _loja['point_habilitada'] == true;
    return Scaffold(
      appBar: ClubbarAppBar(
        mostrarSair: true,
        onSair: _ocupado ? null : () => StorageService.clearToken(),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _ocupado ? null : () => _executar(_carregar),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_ocupado) const LinearProgressIndicator(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Frente de caixa',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (_loja['nmloja'] != null) Text('${_loja['nmloja']}'),
                if (_erroCarregamento case final erro?)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(erro),
                    trailing: TextButton(
                      onPressed: _ocupado ? null : () => _executar(_carregar),
                      child: const Text('Tentar novamente'),
                    ),
                  ),
                if (_status.isNotEmpty) _statusPagamento(),
                if (_loja.isNotEmpty && _loja['point_habilitada'] != true)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(switch (_loja['estoque_disponivel']) {
                      false =>
                        'O estoque e a Point do caixa ainda precisam ser configurados neste ambiente.',
                      _ when _loja['terminal_vinculado'] == true =>
                        'Cobranças pela Point estão desativadas neste ambiente.',
                      _ =>
                        'Vincule a Point da loja em Recebimentos no Partner.',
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
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Buscar produto',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (valor) =>
                      setState(() => _busca = valor.trim().toLowerCase()),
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
