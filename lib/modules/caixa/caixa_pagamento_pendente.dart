import 'dart:math';
import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/clubbar_colors.dart';

class CaixaPagamentoPendente extends StatelessWidget {
  const CaixaPagamentoPendente({
    super.key,
    required this.mensagem,
    required this.segundosRestantes,
    required this.ocupado,
    required this.mostrarInstrucaoPix,
    required this.onConsultar,
    this.onReenviar,
  });

  final String mensagem;
  final ValueListenable<int?> segundosRestantes;
  final bool ocupado;
  final bool mostrarInstrucaoPix;
  final VoidCallback onConsultar;
  final VoidCallback? onReenviar;

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final margem = max(16.0, (constraints.maxWidth - 480) / 2);
        return ListView(
          padding: EdgeInsets.fromLTRB(margem, 20, margem, 20),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFFF3DB), Color(0xFFFFFBF4)],
                ),
                border: Border.all(color: const Color(0xFFF0DDAD)),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  const CircleAvatar(
                    radius: 24,
                    backgroundColor: Color(0xFFFFE3A6),
                    foregroundColor: Color(0xFF664314),
                    child: Icon(Icons.point_of_sale_outlined, size: 27),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: Text(
                      mensagem,
                      textAlign: TextAlign.center,
                      style: texto.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (mostrarInstrucaoPix) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Use o QR Code desta cobrança exibido na Point.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                  ValueListenableBuilder<int?>(
                    valueListenable: segundosRestantes,
                    builder: (context, segundos, _) {
                      if (segundos == null) return const SizedBox.shrink();
                      final minutos = (segundos ~/ 60).toString().padLeft(
                        2,
                        '0',
                      );
                      final restante = (segundos % 60).toString().padLeft(
                        2,
                        '0',
                      );
                      return Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: segundos == 0
                            ? const Text(
                                'Conferindo o resultado na Point…',
                                textAlign: TextAlign.center,
                              )
                            : Column(
                                children: [
                                  const Text('Tempo para pagar'),
                                  Text(
                                    '$minutos:$restante',
                                    style: texto.displaySmall?.copyWith(
                                      color: const Color(0xFF664314),
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: ocupado ? null : onConsultar,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Consultar pagamento'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
            ),
            if (onReenviar != null) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: ocupado ? null : onReenviar,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text('Reenviar a mesma ordem'),
              ),
            ],
            if (ocupado) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
          ],
        );
      },
    );
  }
}
