import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../services/cargo_operacional.dart';
import '../theme/app_theme.dart';
import 'clubbar_app_bar.dart';

class ClubbarPainelOperacional extends StatelessWidget {
  const ClubbarPainelOperacional({
    super.key,
    required this.nomeUsuario,
    required this.dataHora,
    required this.acaoPrincipal,
    required this.iconePrincipal,
    required this.onAcaoPrincipal,
    this.complemento,
  });

  final String nomeUsuario;
  final String dataHora;
  final String acaoPrincipal;
  final IconData iconePrincipal;
  final VoidCallback onAcaoPrincipal;
  final Widget? complemento;

  static bool _usaTonsDoBar(BuildContext context) {
    final cargo = Theme.of(context).extension<MarcaOperacional>()?.cargo;
    return cargo == CargoOperacional.barman || cargo == CargoOperacional.waiter;
  }

  static Color corDeFundo(BuildContext context) => _usaTonsDoBar(context)
      ? const Color(0xFFF7F4F0)
      : Color.alphaBlend(
          Theme.of(context).colorScheme.primary.withValues(alpha: 0.05),
          const Color(0xFFFCFBFA),
        );

  Widget _boasVindas(BuildContext context) {
    final corCargo = Theme.of(context).colorScheme.primary;
    final tonsDoBar = _usaTonsDoBar(context);
    final borda = tonsDoBar
        ? const Color(0xFFE9DFD4)
        : Color.alphaBlend(corCargo.withValues(alpha: 0.20), Colors.white);
    final inicio = tonsDoBar
        ? const Color(0xFFFDF3E7)
        : Color.alphaBlend(corCargo.withValues(alpha: 0.06), Colors.white);
    final fim = tonsDoBar
        ? const Color(0xFFF6E7D7)
        : Color.alphaBlend(corCargo.withValues(alpha: 0.15), Colors.white);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: ClubbarLogoLoja(
              altura: 88,
              padding: EdgeInsets.symmetric(vertical: 6),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [inicio, fim],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border(
                top: BorderSide(
                  color: tonsDoBar ? const Color(0xFFF0E4D7) : borda,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(19, 15, 19, 17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Olá, $nomeUsuario',
                    style: const TextStyle(
                      color: Color(0xFF282019),
                      fontSize: 23,
                      height: 1.18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        color: tonsDoBar ? const Color(0xFF775640) : corCargo,
                        size: 16,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          dataHora,
                          style: const TextStyle(
                            color: Color(0xFF59493F),
                            fontSize: 13,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 510),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _boasVindas(context),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onAcaoPrincipal,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(58),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: Icon(iconePrincipal),
                label: Text(acaoPrincipal),
              ),
              ?complemento,
            ],
          ),
        ),
      ),
    );
  }
}
