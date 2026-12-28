import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/config/api_config.dart';
import '../../core/theme/clubbar_colors.dart';
import 'categoria_icon_utils.dart';

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');

class CategoriaCaixa {
  const CategoriaCaixa.ofertas()
    : id = 0,
      nome = 'Promoções/Cortesias',
      icone = null,
      itens = const [];

  CategoriaCaixa.fromJson(Map json)
    : id = json['id'] as int,
      nome = json['nome'] as String,
      icone = json['icone'] as String?,
      itens = (json['itens'] as List)
          .map((item) => ProdutoCaixa.fromJson(item as Map))
          .where((produto) => produto.preco > 0)
          .toList(growable: false);

  final int id;
  final String nome;
  final String? icone;
  final List<ProdutoCaixa> itens;

  bool get ofertas => id == 0;
  IconData get iconeVisual => ofertas
      ? Icons.local_offer_outlined
      : CategoriaIconUtils.porCategoria(nome, icone);
}

class ProdutoCaixa {
  ProdutoCaixa.fromJson(Map json)
    : itemId = json['cardapioitem_id'] as int,
      produtoId = json['produto_id'] as int,
      nome = json['nome'] as String,
      descricao = (json['descricao'] as String? ?? '').trim(),
      foto = (json['foto'] as String? ?? '').trim(),
      preco = _centavos(json['preco']),
      precoOriginal = _centavos(json['preco_original']),
      saldo = json['saldo'] as int?,
      reservado = json['reservado'] as int? ?? 0;

  final int itemId;
  final int produtoId;
  final String nome;
  final String descricao;
  final String foto;
  final int preco;
  final int precoOriginal;
  final int? saldo;
  final int reservado;

  int get estoque => (saldo ?? 0) - reservado;

  static int _centavos(dynamic valor) =>
      ((double.tryParse('$valor') ?? 0) * 100).round();
}

class OfertaCaixa {
  OfertaCaixa.fromJson(Map dados, Map<int, ProdutoCaixa> produtos)
    : chave = dados['chave'] as String,
      nome = (dados['nome'] ?? dados['nmcampanha']) as String,
      tipo = dados['tipo'] as String,
      foto = dados['urlimagem'] as String?,
      itens = [
        for (final item in dados['itens'] as List)
          if (ProdutoCaixa._centavos(item['preco']) > 0)
            if (produtos[item['cardapioitem_id']] case final produto?)
              OpcaoCaixa.oferta(produto, item as Map, dados),
      ];

  final String chave;
  final String nome;
  final String tipo;
  final String? foto;
  final List<OpcaoCaixa> itens;

  String get imagem => ApiConfig.buildUrl(
    foto?.isNotEmpty == true ? foto! : itens.first.produto.foto,
  );
}

class OpcaoCaixa {
  OpcaoCaixa.normal(this.produto)
    : preco = produto.precoOriginal > 0 ? produto.precoOriginal : produto.preco,
      precoNormal =
          produto.precoOriginal > 0 && produto.precoOriginal != produto.preco,
      tipo = '',
      campanhaId = null,
      grupoItemId = null,
      unidades = 1,
      brindeId = null,
      saldoBrinde = null,
      restantes = null,
      nomeBrinde = '';

  OpcaoCaixa.oferta(this.produto, Map item, Map oferta)
    : preco = ProdutoCaixa._centavos(item['preco']),
      precoNormal = false,
      tipo = oferta['tipo'] as String,
      campanhaId = item['campanha_id'] as int?,
      grupoItemId = item['grupoitem_id'] as int?,
      unidades = item['unidades'] as int? ?? 1,
      brindeId = item['produto_brinde_id'] as int?,
      saldoBrinde = item['saldo_brinde'] as int?,
      restantes = oferta['restantes'] as int?,
      nomeBrinde = oferta['nmproduto_brinde'] as String? ?? '';

  final ProdutoCaixa produto;
  final int preco;
  final bool precoNormal;
  final String tipo;
  final int? campanhaId;
  final int? grupoItemId;
  final int unidades;
  final int? brindeId;
  final int? saldoBrinde;
  final int? restantes;
  final String nomeBrinde;

  String get chave => '${produto.itemId}:$campanhaId:$grupoItemId:$precoNormal';
  bool get promocional => tipo.isNotEmpty;
  String get legenda => switch (tipo) {
    'PACOTE' => '$unidades unidades por pacote',
    'COMPRE_GANHE' when brindeId == produto.produtoId =>
      'Compre 1 e ganhe outro',
    'COMPRE_GANHE' => 'Compre 1 e ganhe $nomeBrinde',
    _ => '',
  };

  Map<int, int> get unidadesPorProduto => {
    produto.produtoId: unidades + (brindeId == produto.produtoId ? 1 : 0),
    if (brindeId case final id? when id != produto.produtoId) id: 1,
  };

  Map<String, Object> selecao(int quantidade) => {
    'cardapioitem_id': produto.itemId,
    'quantidade': quantidade,
    if (precoNormal) 'preco_normal': true,
    'campanha_id': ?campanhaId,
    'grupoitem_id': ?grupoItemId,
  };
}

class CampanhaCardapioCaixa extends StatelessWidget {
  const CampanhaCardapioCaixa({
    super.key,
    required this.oferta,
    required this.onTap,
  });

  final OfertaCaixa oferta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final precos = oferta.itens.map((opcao) => opcao.preco).toSet();
    final valor = _moeda.format(precos.reduce(min) / 100);
    final placeholder = ColoredBox(
      color: ClubbarColors.infoClaro,
      child: const Icon(
        Icons.local_offer_outlined,
        size: 40,
        color: ClubbarColors.info,
      ),
    );
    return Material(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFEAE4E0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: oferta.imagem.isEmpty
                  ? placeholder
                  : Image.network(
                      oferta.imagem,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => placeholder,
                    ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            oferta.nome,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            precos.length == 1 ? valor : 'A partir de $valor',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: ClubbarColors.info,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: ClubbarColors.info,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CategoriaCardapioCaixa extends StatelessWidget {
  const CategoriaCardapioCaixa({
    super.key,
    required this.categoria,
    required this.selecionada,
    required this.onTap,
  });

  final CategoriaCaixa categoria;
  final bool selecionada;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borda = BorderRadius.circular(16);
    final destaque = categoria.ofertas
        ? const Color(0xFF20563B)
        : Theme.of(context).colorScheme.primary;
    final primeiroPlano = selecionada
        ? Colors.white
        : categoria.ofertas
        ? destaque
        : ClubbarColors.textoPrincipal;
    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 2, bottom: 2),
      child: Material(
        color: selecionada ? destaque : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: borda,
          side: BorderSide(
            color: selecionada ? destaque : const Color(0xFFEAE4E0),
          ),
        ),
        child: Semantics(
          selected: selecionada,
          button: true,
          child: InkWell(
            borderRadius: borda,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(categoria.iconeVisual, color: primeiroPlano, size: 18),
                  const SizedBox(width: 7),
                  Text(
                    categoria.nome,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: primeiroPlano,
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
}

class ProdutoCardapioCaixa extends StatelessWidget {
  const ProdutoCardapioCaixa({
    super.key,
    required this.opcao,
    required this.quantidade,
    required this.onAumentar,
    required this.onDiminuir,
    this.categoria,
    this.compacto = false,
    this.produtoUnico = false,
  });

  final OpcaoCaixa opcao;
  final int quantidade;
  final VoidCallback? onAumentar;
  final VoidCallback? onDiminuir;
  final String? categoria;
  final bool compacto;
  final bool produtoUnico;

  @override
  Widget build(BuildContext context) {
    final produto = opcao.produto;
    final url = ApiConfig.buildUrl(produto.foto);
    final foto = InkWell(
      onTap: url.isEmpty
          ? null
          : () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text(produto.nome),
                content: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.image_not_supported_outlined),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Fechar'),
                  ),
                ],
              ),
            ),
      child: url.isEmpty
          ? ColoredBox(
              color: Colors.grey.shade100,
              child: const Icon(Icons.fastfood_outlined, size: 48),
            )
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => ColoredBox(
                color: Colors.grey.shade100,
                child: const Icon(Icons.image_not_supported_outlined, size: 48),
              ),
            ),
    );
    final identificacao = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          produto.nome,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compacto ? 16 : 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (categoria case final nome?)
          Text(
            nome,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
        if (produto.descricao.isNotEmpty) ...[
          const SizedBox(height: 4),
          if (compacto)
            Text(
              produto.descricao,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.2,
                color: Colors.grey.shade700,
              ),
            )
          else
            _DescricaoExpansivel(descricao: produto.descricao),
        ],
      ],
    );
    final preco = _precoEQuantidade(context);
    final cor = Theme.of(context).colorScheme.primary;
    return Material(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: quantidade > 0
              ? cor.withValues(alpha: 0.42)
              : const Color(0xFFEAE4E0),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compacto)
            AspectRatio(aspectRatio: produtoUnico ? 1.6 : 1, child: foto),
          Padding(
            padding: EdgeInsets.all(compacto ? 12 : 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                identificacao,
                const SizedBox(height: 8),
                if (compacto)
                  preco
                else
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(width: 80, height: 80, child: foto),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: preco),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _precoEQuantidade(BuildContext context) {
    final produto = opcao.produto;
    final legenda = opcao.legenda;
    final cor = Theme.of(context).colorScheme.primary;
    final preco = Text(
      _moeda.format(opcao.preco / 100),
      style: TextStyle(
        fontSize: 16,
        color: opcao.promocional ? Colors.green.shade800 : Colors.black,
        fontWeight: FontWeight.w900,
      ),
    );
    final quantidadeWidget = DecoratedBox(
      decoration: BoxDecoration(
        color: quantidade > 0
            ? cor.withValues(alpha: 0.12)
            : const Color(0xFFF4F0EE),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Diminuir quantidade',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            color: cor,
            onPressed: onDiminuir,
            icon: const Icon(Icons.remove_rounded, size: 19),
          ),
          Flexible(
            child: Semantics(
              label: 'Quantidade selecionada',
              value: '$quantidade',
              excludeSemantics: true,
              child: Text(
                '$quantidade',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Aumentar quantidade',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            color: cor,
            onPressed: onAumentar,
            icon: const Icon(Icons.add_rounded, size: 19),
          ),
        ],
      ),
    );
    final disponibilidade = produto.saldo == null
        ? 'Estoque não cadastrado'
        : produto.estoque <= 0 || opcao.saldoBrinde == 0
        ? 'Sem estoque no caixa'
        : '${produto.estoque} disponíveis';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (legenda.isNotEmpty)
          Text(
            legenda,
            style: TextStyle(
              color: Colors.green.shade700,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        if (opcao.promocional &&
            opcao.unidades == 1 &&
            produto.precoOriginal > opcao.preco)
          Text(
            _moeda.format(produto.precoOriginal / 100),
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade700,
              decoration: TextDecoration.lineThrough,
            ),
          ),
        Wrap(
          spacing: 5,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [preco, quantidadeWidget],
        ),
        Text(
          disponibilidade,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
        ),
      ],
    );
  }
}

class _DescricaoExpansivel extends StatefulWidget {
  const _DescricaoExpansivel({super.key, required this.descricao});

  final String descricao;

  @override
  State<_DescricaoExpansivel> createState() => _DescricaoExpansivelState();
}

class _DescricaoExpansivelState extends State<_DescricaoExpansivel> {
  bool expandida = false;

  @override
  Widget build(BuildContext context) {
    final estilo = TextStyle(
      fontSize: 13,
      height: 1.2,
      color: Colors.grey.shade700,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final medidor = TextPainter(
          text: TextSpan(text: widget.descricao, style: estilo),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 2,
        )..layout(maxWidth: constraints.maxWidth);
        final precisaExpandir = medidor.didExceedMaxLines;
        medidor.dispose();
        if (!precisaExpandir) return Text(widget.descricao, style: estilo);

        const estiloAcao = TextStyle(
          fontSize: 13,
          height: 1.2,
          color: Colors.black,
          fontWeight: FontWeight.bold,
        );
        var texto = widget.descricao;
        if (!expandida) {
          final caracteres = widget.descricao.runes.toList();
          var inicio = 0;
          var fim = caracteres.length;
          while (inicio < fim) {
            final meio = (inicio + fim + 1) ~/ 2;
            final trecho = String.fromCharCodes(
              caracteres.take(meio),
            ).trimRight();
            final teste = TextPainter(
              text: TextSpan(
                style: estilo,
                children: [
                  TextSpan(text: '$trecho... '),
                  const TextSpan(text: 'Leia mais...', style: estiloAcao),
                ],
              ),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: 2,
            )..layout(maxWidth: constraints.maxWidth);
            final cabe = !teste.didExceedMaxLines;
            teste.dispose();
            if (cabe) {
              inicio = meio;
            } else {
              fim = meio - 1;
            }
          }
          texto =
              '${String.fromCharCodes(caracteres.take(inicio)).trimRight()}...';
        }
        return Text.rich(
          TextSpan(
            style: estilo,
            children: [
              TextSpan(text: '$texto '),
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: InkWell(
                  onTap: () => setState(() => expandida = !expandida),
                  child: Text(
                    expandida ? 'Ler menos' : 'Leia mais...',
                    style: estiloAcao,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
