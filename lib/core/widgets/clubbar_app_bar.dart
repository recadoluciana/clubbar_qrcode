import 'package:flutter/material.dart';

import '../config/api_config.dart';
import '../theme/app_theme.dart';

class ClubbarAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String titulo;
  final bool centralizarTitulo;
  final bool mostrarVoltar;
  final bool mostrarSair;
  final VoidCallback? onVoltar;
  final VoidCallback? onSair;
  final List<Widget>? actions;

  const ClubbarAppBar({
    super.key,
    this.titulo = ApiConfig.nomeApp,
    this.centralizarTitulo = true,
    this.mostrarVoltar = false,
    this.mostrarSair = false,
    this.onVoltar,
    this.onSair,
    this.actions,
  });

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    final marca = Theme.of(context).extension<MarcaOperacional>();
    return AppBar(
      elevation: 0,
      centerTitle: centralizarTitulo,
      toolbarHeight: 60,
      automaticallyImplyLeading: false,
      titleSpacing: centralizarTitulo ? 8 : 16,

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

      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            marca?.coruja ?? 'assets/images/coruja.png',
            width: marca == null ? 29 : 44,
            height: marca == null ? 33 : 44,
            excludeFromSemantics: true,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),

      actions: [
        if (actions != null) ...actions!,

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
