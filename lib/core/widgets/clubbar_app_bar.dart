import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class ClubbarAppBar extends StatelessWidget implements PreferredSizeWidget {
  static const double _altura = 90;
  static const double _tamanhoCoruja = 76;

  final bool mostrarVoltar;
  final bool mostrarSair;
  final VoidCallback? onVoltar;
  final VoidCallback? onSair;
  final List<Widget>? actions;

  const ClubbarAppBar({
    super.key,
    this.mostrarVoltar = false,
    this.mostrarSair = false,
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
    return AppBar(
      elevation: 0,
      backgroundColor: Colors.white,
      foregroundColor: corCargo,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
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

      title: Image.asset(
        marca?.coruja ?? 'assets/images/coruja.png',
        width: _tamanhoCoruja,
        height: _tamanhoCoruja,
        excludeFromSemantics: true,
        fit: BoxFit.contain,
      ),

      actions: [
        if (actions != null) ...actions!,
        if (marca != null)
          Padding(
            padding: EdgeInsets.only(right: mostrarSair ? 6 : 16),
            child: _IdentidadeLoja(marca: marca),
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

class _IdentidadeLoja extends StatelessWidget {
  const _IdentidadeLoja({required this.marca});

  final MarcaOperacional marca;

  @override
  Widget build(BuildContext context) {
    final nome = marca.nomeLoja ?? '';
    final url = marca.logoLoja ?? '';
    final nomeSemImagem = Text(
      nome,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
    );
    if (nome.isEmpty && url.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      width: 88,
      height: 56,
      child: Center(
        child: url.isEmpty
            ? nomeSemImagem
            : Image.network(
                url,
                width: 88,
                height: 56,
                fit: BoxFit.contain,
                semanticLabel: nome.isEmpty ? 'Logo do estabelecimento' : nome,
                errorBuilder: (_, _, _) => nomeSemImagem,
              ),
      ),
    );
  }
}
