import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class ClubbarAppBar extends StatelessWidget implements PreferredSizeWidget {
  static const double _altura = 90;
  static const double _tamanhoCoruja = 76;

  final bool mostrarVoltar;
  final bool mostrarSair;
  final bool mostrarCargo;
  final VoidCallback? onVoltar;
  final VoidCallback? onSair;
  final List<Widget>? actions;

  const ClubbarAppBar({
    super.key,
    this.mostrarVoltar = false,
    this.mostrarSair = false,
    this.mostrarCargo = false,
    this.onVoltar,
    this.onSair,
    this.actions,
  });

  @override
  Size get preferredSize => const Size.fromHeight(_altura);

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final marca = tema.extension<MarcaOperacional>();
    final corCargo = tema.colorScheme.primary;
    final coruja = Image.asset(
      marca?.coruja ?? 'assets/images/coruja.png',
      width: _tamanhoCoruja,
      height: _tamanhoCoruja,
      excludeFromSemantics: true,
      fit: BoxFit.contain,
    );
    final nomeCargo = mostrarCargo ? marca?.cargo.nome : null;

    return AppBar(
      elevation: 0,
      backgroundColor: Colors.white,
      foregroundColor: corCargo,
      shape: mostrarCargo
          ? null
          : RoundedRectangleBorder(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(16),
              ),
              side: BorderSide(color: corCargo, width: 2),
            ),
      centerTitle: false,
      toolbarHeight: _altura,
      automaticallyImplyLeading: false,
      titleSpacing: mostrarVoltar ? 4 : 16,

      leading: mostrarVoltar
          ? IconButton(
              tooltip: 'Voltar',
              icon: const Icon(Icons.arrow_back_rounded, size: 25),
              onPressed:
                  onVoltar ??
                  () {
                    Navigator.maybePop(context);
                  },
            )
          : null,

      title: nomeCargo == null
          ? coruja
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                coruja,
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    nomeCargo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: corCargo,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),

      actions: [
        ...?actions,
        if (!mostrarCargo && marca != null)
          ClubbarLogoLoja(
            largura: 88,
            altura: 56,
            padding: EdgeInsets.only(right: mostrarSair ? 6 : 16),
          ),

        if (mostrarSair)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Sair',
              icon: const Icon(Icons.logout_rounded, size: 24),
              onPressed: onSair,
            ),
          ),
      ],
    );
  }
}

class ClubbarLogoLoja extends StatelessWidget {
  const ClubbarLogoLoja({
    super.key,
    this.largura = 248,
    this.altura = 128,
    this.padding = const EdgeInsets.only(bottom: 16),
  });

  final double largura;
  final double altura;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final marca = Theme.of(context).extension<MarcaOperacional>();
    final nome = marca?.nomeLoja ?? '';
    final url = marca?.logoLoja ?? '';
    if (nome.isEmpty && url.isEmpty) return const SizedBox.shrink();

    final nomeSemImagem = Center(
      child: Text(
        nome,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    );

    return Padding(
      padding: padding,
      child: SizedBox(
        width: largura,
        height: altura,
        child: url.isEmpty
            ? nomeSemImagem
            : Image.network(
                url,
                fit: BoxFit.contain,
                semanticLabel: nome.isEmpty ? 'Logo do estabelecimento' : nome,
                errorBuilder: (_, _, _) => nomeSemImagem,
              ),
      ),
    );
  }
}
