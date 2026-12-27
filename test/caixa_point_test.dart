import 'dart:convert';

import 'package:clubbar_qrcode/core/widgets/clubbar_page_header.dart';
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
      if (pix) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
      }
      var status = '';
      var quantidade = 0;
      var cobrancas = 0;
      var consultasNaPoint = 0;
      var segundosRestantes = pix ? 2 : 120;
      Map<String, Object?> resumo() => {
        'id': 11,
        'status': status,
        'venda_id': status == 'PAGO' ? 89 : null,
        'valor': 6,
        'segundos_restantes': status == 'PAGO' ? null : segundosRestantes,
        if (pix) 'meio': 'PIX',
        'itens': [
          {'nome': 'Água', 'quantidade': 1, 'subtotal': 6},
        ],
      };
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
              'saldo': status == 'PAGO' ? 3 : 4,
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
          corpo = resumo();
        } else if (rota == '/caixa/checkout/point/11') {
          consultasNaPoint++;
          if (!pix) {
            status = 'PAGO';
            quantidade = 0;
          }
          corpo = resumo();
        } else if (rota == '/caixa/checkout/point/ultimo') {
          corpo = status.isEmpty ? {} : resumo();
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
        expect(find.text('Clubbar Cashier'), findsNothing);
        expect(tester.widget<AppBar>(find.byType(AppBar)).centerTitle, isFalse);
        final cabecalho = find.byType(ClubbarPageHeader);
        expect(
          find.descendant(
            of: cabecalho,
            matching: find.text('Frente de caixa'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: cabecalho, matching: find.text('Loja de teste')),
          findsNothing,
        );
        await tester.enterText(find.byType(TextField), 'AGUA');
        await tester.pumpAndSettle();
        expect(find.text('Água'), findsOneWidget);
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
          expect(find.text('Tempo para pagar · 00:02'), findsOneWidget);
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('Tempo para pagar · 00:01'), findsOneWidget);
          segundosRestantes = 0;
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
          expect(find.text('Conferindo o resultado na Point…'), findsOneWidget);
          expect(find.text('Iniciar outra venda'), findsNothing);
          expect(consultasNaPoint, 1);
          status = 'PAGO';
          quantidade = 0;
          await tester.pump(const Duration(seconds: 4));
          await tester.pumpAndSettle();
        } else {
          await tester.tap(find.text('Consultar pagamento'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Compra realizada com sucesso!'), findsOneWidget);
        expect(find.text('Venda #89 · Loja de teste'), findsOneWidget);
        expect(find.text('1 × Água'), findsOneWidget);
        expect(find.text('Total pago'), findsOneWidget);
        expect(find.text('Buscar produto'), findsNothing);
        expect(cobrancas, 1);

        if (pix) {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(const ClubbarQRCodeApp());
          await tester.pumpAndSettle();
          expect(find.text('Compra realizada com sucesso!'), findsOneWidget);
          expect(find.text('1 × Água'), findsOneWidget);
        }
        await tester.tap(find.text('Iniciar outra venda'));
        await tester.pumpAndSettle();
        expect(find.text('Buscar produto'), findsOneWidget);
        expect(find.text('1 × Água'), findsNothing);
        expect(find.textContaining('3 disponíveis'), findsOneWidget);
        expect(find.text('Compra realizada com sucesso!'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(const ClubbarQRCodeApp());
        await tester.pumpAndSettle();
        expect(find.text('Compra realizada com sucesso!'), findsNothing);
        expect(find.byTooltip('Adicionar ao pedido'), findsOneWidget);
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
