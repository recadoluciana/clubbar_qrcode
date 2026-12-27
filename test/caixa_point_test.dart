import 'dart:convert';

import 'package:clubbar_qrcode/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void configurarSessaoCashier(WidgetTester tester) {
  SharedPreferences.setMockInitialValues({'dscargo': 'CASHIER'});
  const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final mensageiro = tester.binding.defaultBinaryMessenger;
  mensageiro.setMockMethodCallHandler(canal, (_) async => 'token-ficticio');
  addTearDown(() => mensageiro.setMockMethodCallHandler(canal, null));
}

void main() {
  for (final pix in [false, true]) {
    testWidgets('Cashier acompanha a cobrança na Point (Pix: $pix)', (
      tester,
    ) async {
      configurarSessaoCashier(tester);
      var status = '';
      var quantidade = 0;
      var cobrancas = 0;
      final client = MockClient((request) async {
        final rota = request.url.path;
        Object corpo = {};
        if (rota == '/caixa/contexto') {
          corpo = {
            'nmloja': 'Loja de teste',
            'point_habilitada': true,
            'point_pix_disponivel': true,
          };
        } else if (rota == '/caixa/produtos') {
          corpo = [
            {
              'produto_id': 10,
              'nome': 'Água',
              'preco': 6,
              'saldo': 4,
              'reservado': 0,
            },
          ];
        } else if (rota == '/caixa/carrinho/itens') {
          quantidade++;
        } else if (rota == '/caixa/carrinho') {
          corpo = {
            'total': quantidade * 6,
            'itens': [
              if (quantidade > 0)
                {
                  'produto_id': 10,
                  'nmproduto': 'Água',
                  'qtitcarrinho': quantidade,
                  'subtotal': quantidade * 6,
                },
            ],
          };
        } else if (rota == '/caixa/checkout/point' &&
            request.method == 'POST') {
          cobrancas++;
          expect(jsonDecode(request.body), {
            'valor': '6.00',
            if (pix) 'meio': 'PIX',
          });
          status = 'PENDENTE';
          corpo = {'id': 11, 'status': status, if (pix) 'meio': 'PIX'};
        } else if (rota == '/caixa/checkout/point/11') {
          status = 'PAGO';
          quantidade = 0;
          corpo = {'id': 11, 'status': status, 'venda_id': 89};
        } else if (rota == '/caixa/checkout/point/ultimo') {
          corpo = {
            if (status.isNotEmpty) ...{
              'id': 11,
              'status': status,
              'venda_id': 89,
              if (pix) 'meio': 'PIX',
            },
          };
        } else {
          fail('Rota fora da simulação: $rota');
        }
        return http.Response(
          jsonEncode(corpo),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(const ClubbarQRCodeApp());
        await tester.pumpAndSettle();
        expect(find.text('Frente de caixa'), findsOneWidget);
        expect(find.text('Loja de teste'), findsOneWidget);
        await tester.tap(find.byTooltip('Adicionar ao pedido'));
        await tester.pumpAndSettle();
        expect(find.text('1 × Água'), findsOneWidget);
        await tester.tap(
          pix
              ? find.text('Pix na Point')
              : find.widgetWithIcon(FilledButton, Icons.point_of_sale),
        );
        await tester.pumpAndSettle();
        expect(find.text('Aguardando pagamento na Point.'), findsOneWidget);
        expect(
          find.text('Use o QR Code desta cobrança exibido na Point.'),
          pix ? findsOneWidget : findsNothing,
        );
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithIcon(FilledButton, Icons.point_of_sale),
              )
              .onPressed,
          isNull,
        );
        if (pix) {
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(seconds: 6));
            await tester.pumpAndSettle();
          }
        } else {
          await tester.tap(find.text('Consultar pagamento'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Pagamento aprovado. Venda #89.'), findsOneWidget);
        expect(find.text('1 × Água'), findsNothing);
        expect(cobrancas, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }

  testWidgets('exibe o catálogo antes da configuração do estoque', (
    tester,
  ) async {
    configurarSessaoCashier(tester);
    final client = MockClient((request) async {
      final Object corpo = switch (request.url.path) {
        '/caixa/contexto' => {
          'nmloja': 'Loja de teste',
          'estoque_disponivel': false,
        },
        '/caixa/produtos' => [
          {'produto_id': 10, 'nome': 'Água', 'preco': 6, 'saldo': null},
        ],
        '/caixa/carrinho' || '/caixa/checkout/point/ultimo' => {},
        _ => fail('Rota fora da simulação: ${request.url.path}'),
      };
      return http.Response(
        jsonEncode(corpo),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const ClubbarQRCodeApp());
      await tester.pumpAndSettle();
      expect(find.text('Água'), findsOneWidget);
      expect(find.textContaining('precisam ser configurados'), findsOneWidget);
      final adicionar = find.byWidgetPredicate(
        (widget) =>
            widget is IconButton && widget.tooltip == 'Adicionar ao pedido',
      );
      expect(tester.widget<IconButton>(adicionar).onPressed, isNull);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithIcon(FilledButton, Icons.point_of_sale),
            )
            .onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });

  testWidgets('mostra falha de conexão sem dizer que o catálogo está vazio', (
    tester,
  ) async {
    configurarSessaoCashier(tester);
    final client = MockClient((request) async {
      throw http.ClientException('Load failed', request.url);
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const ClubbarQRCodeApp());
      await tester.pumpAndSettle();
      expect(
        find.text('Não foi possível carregar a Frente de Caixa.'),
        findsOneWidget,
      );
      expect(find.text('Nenhum produto encontrado.'), findsNothing);
      expect(find.text('Tentar novamente'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
