import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/widgets/clubbar_app_bar.dart';

class CaixaVendaSucesso extends StatelessWidget {
  const CaixaVendaSucesso({
    super.key,
    required this.loja,
    required this.vendaId,
    required this.valor,
    required this.itens,
  });

  final String loja;
  final String vendaId;
  final double? valor;
  final List<Map> itens;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Center(child: ClubbarLogoLoja()),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(
                      child: CircleAvatar(
                        radius: 32,
                        backgroundColor: Color(0xFFE4F4EA),
                        foregroundColor: Color(0xFF17693A),
                        child: Icon(Icons.check_circle, size: 44),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Compra realizada com sucesso!',
                      textAlign: TextAlign.center,
                      style: tema.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      [
                        'Venda #$vendaId',
                        if (loja.isNotEmpty) loja,
                      ].join(' · '),
                      textAlign: TextAlign.center,
                    ),
                    if (itens.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Divider(),
                      for (final item in itens)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${item['quantidade']} × ${item['nome']}',
                          ),
                          trailing: Text(
                            moeda.format(
                              double.tryParse('${item['subtotal']}') ?? 0,
                            ),
                          ),
                        ),
                    ],
                    if (valor case final total?) ...[
                      const Divider(),
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Total pago'),
                        trailing: Text(
                          moeda.format(total),
                          style: tema.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
