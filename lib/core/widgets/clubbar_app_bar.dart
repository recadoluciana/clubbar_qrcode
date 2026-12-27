import 'package:flutter/material.dart';

import '../config/api_config.dart';
import '../theme/app_theme.dart';

class ClubbarAppBar extends StatelessWidget implements PreferredSizeWidget {
  static const double _altura = 180;
  static const double _tamanhoCoruja = 132;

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
      centerTitle: centralizarTitulo,
      toolbarHeight: _altura,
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

      title: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: centralizarTitulo
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Image.asset(
                marca?.coruja ?? 'assets/images/coruja.png',
                width: _tamanhoCoruja,
                height: _tamanhoCoruja,
                excludeFromSemantics: true,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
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
