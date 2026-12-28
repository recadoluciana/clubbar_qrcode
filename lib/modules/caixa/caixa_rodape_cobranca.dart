import 'package:flutter/material.dart';

import '../../core/theme/clubbar_colors.dart';

class CaixaRodapeCobranca extends StatelessWidget {
  const CaixaRodapeCobranca({
    super.key,
    required this.total,
    required this.quantidade,
    required this.pixDisponivel,
    required this.onCobrar,
    required this.onPix,
  });

  final String total;
  final int quantidade;
  final bool pixDisponivel;
  final VoidCallback? onCobrar;
  final VoidCallback? onPix;

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    const formato = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    );
    const minimo = Size(0, 48);
    const espacamento = EdgeInsets.symmetric(horizontal: 8, vertical: 8);
    final cartao = FilledButton.icon(
      onPressed: onCobrar,
      icon: const Icon(Icons.point_of_sale, size: 18),
      label: const Text('Cobrar na Point'),
      style: FilledButton.styleFrom(
        minimumSize: minimo,
        padding: espacamento,
        shape: formato,
      ),
    );
    final pix = OutlinedButton.icon(
      onPressed: onPix,
      icon: const Icon(Icons.pix, size: 18),
      label: const Text('Pix na Point'),
      style: OutlinedButton.styleFrom(
        minimumSize: minimo,
        padding: espacamento,
        shape: formato,
      ),
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: ClubbarColors.borda)),
        boxShadow: [
          BoxShadow(
            color: Color(0x10000000),
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Total da venda',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (quantidade > 0)
                            Text(
                              quantidade == 1
                                  ? '1 item selecionado'
                                  : '$quantidade itens selecionados',
                              style: const TextStyle(
                                fontSize: 12,
                                color: ClubbarColors.textoSecundario,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          total,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: quantidade > 0
                                ? cor
                                : ClubbarColors.textoPrincipal,
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (!pixDisponivel)
                  cartao
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final escala =
                          MediaQuery.textScalerOf(context).scale(13) / 13;
                      if (constraints.maxWidth < 280 * escala) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [cartao, const SizedBox(height: 6), pix],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: cartao),
                          const SizedBox(width: 8),
                          Expanded(child: pix),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
