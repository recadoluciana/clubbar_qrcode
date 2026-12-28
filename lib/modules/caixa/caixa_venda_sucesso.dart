import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/clubbar_colors.dart';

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

  static const double larguraMaxima = 480;
  static const _verdeConfirmacao = Color(0xFF17693A);

  static final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final margem = max(16.0, (constraints.maxWidth - larguraMaxima) / 2);
        return ListView(
          padding: EdgeInsets.fromLTRB(margem, 16, margem, 20),
          children: [
            _confirmacao(context),
            if (itens.isNotEmpty) ...[
              const SizedBox(height: 12),
              _resumoProdutos(context),
            ],
          ],
        );
      },
    );
  }

  Widget _confirmacao(BuildContext context) {
    final tema = Theme.of(context);
    final logo = tema.extension<MarcaOperacional>()?.logoLoja ?? '';
    const iconeLoja = Icon(
      Icons.storefront_outlined,
      size: 21,
      color: _verdeConfirmacao,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDFF2E7), Color(0xFFF5FBF7)],
        ),
        border: Border.all(color: const Color(0xFFC4E4D0)),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 21,
                backgroundColor: _verdeConfirmacao,
                foregroundColor: Colors.white,
                child: Icon(Icons.check_rounded, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Compra realizada com sucesso!',
                    style: tema.textTheme.titleLarge?.copyWith(
                      color: const Color(0xFF153F2B),
                      fontWeight: FontWeight.w800,
                      height: 1.18,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (valor case final total?) ...[
            const SizedBox(height: 16),
            const Text(
              'Total pago',
              style: TextStyle(
                color: _verdeConfirmacao,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _moeda.format(total),
              style: tema.textTheme.headlineLarge?.copyWith(
                color: _verdeConfirmacao,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFC4E4D0)),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                width: logo.isEmpty ? 36 : 56,
                height: 36,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: ClubbarColors.branco,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: logo.isEmpty
                    ? iconeLoja
                    : Image.network(
                        logo,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => iconeLoja,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  ['Venda #$vendaId', if (loja.isNotEmpty) loja].join(' · '),
                  style: tema.textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF315343),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _resumoProdutos(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: ClubbarColors.borda),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Produtos da venda',
              style: texto.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 8),
          for (final item in itens) ...[
            const Divider(height: 1, color: ClubbarColors.divisor),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${item['quantidade']} × ',
                            style: const TextStyle(
                              color: ClubbarColors.textoSecundario,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextSpan(text: '${item['nome']}'),
                        ],
                      ),
                      style: texto.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    flex: 2,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        _moeda.format(
                          double.tryParse('${item['subtotal']}') ?? 0,
                        ),
                        textAlign: TextAlign.end,
                        style: texto.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
