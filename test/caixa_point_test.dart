import 'dart:convert';

import 'package:clubbar_qrcode/core/widgets/clubbar_page_header.dart';
import 'package:clubbar_qrcode/modules/caixa/caixa_rodape_cobranca.dart';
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

Map<String, Object> cardapioCaixa({int? saldo = 4}) => {
  'categorias': [
    {
      'id': 1,
      'nome': 'Bebidas',
      'itens': [
        {
          'produto_id': 10,
          'cardapioitem_id': 21,
          'nome': 'Água',
          'descricao': 'Água mineral sem gás',
          'preco': 6,
          'saldo': saldo,
        },
      ],
    },
    {
      'id': 2,
      'nome': 'Porções',
      'itens': [
        {
          'produto_id': 11,
          'cardapioitem_id': 22,
          'nome': 'Batata frita',
          'preco': 12,
          'saldo': saldo,
        },
      ],
    },
  ],
};

void main() {
  for (final pix in [false, true]) {
    testWidgets('Cashier acompanha a cobrança na Point (Pix: $pix)', (
      tester,
    ) async {
      configurarSessaoCashier(tester);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = pix
          ? const Size(390, 800)
          : const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var status = '';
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
        } else if (rota == '/caixa/cardapio') {
          corpo = cardapioCaixa(saldo: status == 'PAGO' ? 3 : 4);
        } else if (rota == '/caixa/checkout/point' &&
            request.method == 'POST') {
          cobrancas++;
          final dados = jsonDecode(request.body) as Map;
          expect(dados['valor'], '6.00');
          expect(dados['meio'], pix ? 'PIX' : isNull);
          expect(dados['selecao']['id'], isA<String>());
          expect(dados['selecao']['itens'], [
            {'cardapioitem_id': 21, 'quantidade': 1},
          ]);
          status = 'PENDENTE';
          corpo = resumo();
        } else if (rota == '/caixa/checkout/point/11') {
          consultasNaPoint++;
          if (!pix) {
            status = 'PAGO';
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
        expect(find.byType(AppBar), findsNothing);
        expect(find.text('Frente de caixa'), findsNothing);
        final cabecalho = find.byType(ClubbarPageHeader);
        expect(
          find.descendant(of: cabecalho, matching: find.text('Cashier')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: cabecalho, matching: find.byTooltip('Atualizar')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: cabecalho, matching: find.byTooltip('Sair')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: cabecalho, matching: find.text('Loja de teste')),
          findsOneWidget,
        );
        await tester.tap(find.text('Porções'));
        await tester.pumpAndSettle();
        expect(find.text('Batata frita'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'AGUA');
        await tester.pumpAndSettle();
        expect(find.text('Água'), findsOneWidget);
        await tester.tap(find.byTooltip('Aumentar quantidade'));
        await tester.pumpAndSettle();
        expect(find.text('1'), findsOneWidget);
        expect(find.text('Pedido'), findsNothing);
        if (!pix) {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(const ClubbarQRCodeApp());
          await tester.pumpAndSettle();
          expect(find.text('0'), findsOneWidget);
          expect(cobrancas, 0);
          await tester.ensureVisible(find.byTooltip('Aumentar quantidade'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Aumentar quantidade'));
          await tester.pumpAndSettle();
        }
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
        expect(find.byType(TextField), findsNothing);
        expect(find.byTooltip('Ver todas as categorias'), findsNothing);
        expect(find.byTooltip('Aumentar quantidade'), findsNothing);
        expect(
          find.widgetWithIcon(FilledButton, Icons.point_of_sale),
          findsNothing,
        );
        expect(find.text('Pix na Point'), findsNothing);
        expect(find.text('Reenviar a mesma ordem'), findsNothing);
        if (pix) {
          expect(find.text('Tempo para pagar'), findsOneWidget);
          expect(find.text('00:02'), findsOneWidget);
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('00:01'), findsOneWidget);
          segundosRestantes = 0;
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
          expect(find.text('Conferindo o resultado na Point…'), findsOneWidget);
          expect(find.text('Iniciar outra venda'), findsNothing);
          expect(consultasNaPoint, 1);
          status = 'PAGO';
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
        expect(find.byType(TextField), findsNothing);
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
        expect(find.byType(TextField), findsOneWidget);
        expect(find.text('1 × Água'), findsNothing);
        expect(find.textContaining('3 disponíveis'), findsOneWidget);
        expect(find.text('Compra realizada com sucesso!'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(const ClubbarQRCodeApp());
        await tester.pumpAndSettle();
        expect(find.text('Compra realizada com sucesso!'), findsNothing);
        expect(find.byTooltip('Aumentar quantidade'), findsOneWidget);
        expect(cobrancas, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }

  testWidgets('retoma uma ordem da Point em tela própria até o cancelamento', (
    tester,
  ) async {
    configurarSessaoCashier(tester);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    var reenvios = 0;
    var consultas = 0;
    var cardapios = 0;
    final client = MockClient((request) async {
      Object corpo;
      switch (request.url.path) {
        case '/caixa/contexto':
          corpo = {'nmloja': 'Loja de teste', 'point_habilitada': true};
        case '/caixa/checkout/point/ultimo':
          corpo = {'id': 42, 'status': 'INCERTO', 'segundos_restantes': 95};
        case '/caixa/checkout/point/42/reenviar':
          expect(request.method, 'POST');
          reenvios++;
          corpo = {
            'id': 42,
            'status': 'PAGAR_NO_TERMINAL',
            'segundos_restantes': 92,
          };
        case '/caixa/checkout/point/42':
          expect(request.method, 'GET');
          consultas++;
          corpo = {'id': 42, 'status': 'CANCELADO'};
        case '/caixa/cardapio':
          cardapios++;
          corpo = cardapioCaixa();
        default:
          fail('Rota fora da simulação: ${request.url.path}');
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
      expect(find.text('A Point ainda não confirmou o envio.'), findsOneWidget);
      expect(find.text('01:35'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(cardapios, 0);

      await tester.tap(find.text('Reenviar a mesma ordem'));
      await tester.pumpAndSettle();
      expect(reenvios, 1);
      expect(find.text('Aguardando pagamento na Point.'), findsOneWidget);
      expect(find.text('01:32'), findsOneWidget);
      expect(find.text('Reenviar a mesma ordem'), findsNothing);
      expect(cardapios, 0);

      await tester.tap(find.text('Consultar pagamento'));
      await tester.pumpAndSettle();
      expect(consultas, 1);
      expect(find.textContaining('Pagamento cancelado.'), findsOneWidget);
      expect(find.text('Consultar pagamento'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(cardapios, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });

  testWidgets('resumo longo do Cashier mantém outra venda ao alcance', (
    tester,
  ) async {
    configurarSessaoCashier(tester);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final client = MockClient((request) async {
      final Object corpo = switch (request.url.path) {
        '/caixa/contexto' => {
          'nmloja': 'Loja com um nome longo',
          'point_habilitada': true,
        },
        '/caixa/cardapio' => cardapioCaixa(),
        '/caixa/checkout/point/ultimo' => {
          'id': 11,
          'status': 'PAGO',
          'venda_id': 89,
          'valor': 96,
          'itens': [
            for (var i = 1; i <= 12; i++)
              {'nome': 'Produto $i', 'quantidade': 1, 'subtotal': 8},
          ],
        },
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
      expect(find.text('Total pago').hitTestable(), findsOneWidget);
      final outraVenda = find.text('Iniciar outra venda').hitTestable();
      expect(outraVenda, findsOneWidget);
      final ultimoProduto = find.text('1 × Produto 12');
      await tester.scrollUntilVisible(ultimoProduto, 120);
      await tester.pumpAndSettle();
      expect(ultimoProduto.hitTestable(), findsOneWidget);
      expect(outraVenda, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });

  testWidgets(
    'vitrine de promoções abre a campanha e envia o pacote para a Point',
    (tester) async {
      configurarSessaoCashier(tester);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var cobrancas = 0;
      final client = MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path == '/caixa/checkout/point') {
          cobrancas++;
          final dados = jsonDecode(request.body) as Map;
          expect(dados['valor'], '15.00');
          expect(dados['selecao']['itens'], [
            {'cardapioitem_id': 21, 'quantidade': 1, 'campanha_id': 29},
          ]);
        }
        final Object resposta = switch (request.url.path) {
          '/caixa/contexto' => {
            'nmloja': 'Loja de teste',
            'point_habilitada': true,
            'point_pix_disponivel': true,
          },
          '/caixa/checkout/point/ultimo' => {},
          '/caixa/checkout/point' => {'id': 11, 'status': 'PENDENTE'},
          '/caixa/cardapio' => {
            ...cardapioCaixa(),
            'ofertas': [
              {
                'chave': 'campanha-29',
                'tipo': 'PACOTE',
                'nmcampanha': r'Três águas por R$ 15',
                'restantes': 1,
                'itens': [
                  {
                    'cardapioitem_id': 21,
                    'campanha_id': 29,
                    'unidades': 3,
                    'preco': 15,
                  },
                ],
              },
              {
                'chave': 'campanha-30',
                'tipo': 'CORTESIA',
                'nmcampanha': 'Água cortesia',
                'itens': [
                  {'cardapioitem_id': 21, 'campanha_id': 30, 'preco': 0},
                ],
              },
            ],
          },
          _ => fail('Rota fora da simulação: ${request.url.path}'),
        };
        return http.Response(
          jsonEncode(resposta),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(const ClubbarQRCodeApp());
        await tester.pumpAndSettle();
        expect(find.text('Promoções/Cortesias'), findsOneWidget);
        expect(find.text('Bebidas'), findsOneWidget);
        await tester.tap(find.byTooltip('Ver todas as categorias'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, 'Porções'));
        await tester.pumpAndSettle();
        expect(find.text('Batata frita'), findsOneWidget);
        await tester.tap(find.text('Promoções/Cortesias'));
        await tester.pumpAndSettle();
        expect(find.text('Água cortesia'), findsNothing);
        final rodape = find.byType(CaixaRodapeCobranca);
        expect(
          find.descendant(of: rodape, matching: find.text('Total da venda')),
          findsOneWidget,
        );
        expect(
          tester.getCenter(find.text('Cobrar na Point')).dy,
          tester.getCenter(find.text('Pix na Point')).dy,
        );
        await tester.tap(find.text(r'Três águas por R$ 15'));
        await tester.pumpAndSettle();
        expect(find.text('3 unidades por pacote'), findsOneWidget);
        await tester.ensureVisible(find.byTooltip('Aumentar quantidade'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Aumentar quantidade'));
        await tester.pumpAndSettle();
        final aumentar = find.widgetWithIcon(IconButton, Icons.add_rounded);
        expect(tester.widget<IconButton>(aumentar).onPressed, isNull);
        expect(find.text('1 item selecionado'), findsOneWidget);
        expect(
          find.descendant(of: rodape, matching: find.textContaining('15,00')),
          findsOneWidget,
        );
        await tester.ensureVisible(find.byTooltip('Voltar às promoções'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Voltar às promoções'));
        await tester.pumpAndSettle();
        expect(find.text('3 unidades por pacote'), findsNothing);
        expect(find.text('1 item selecionado'), findsOneWidget);
        expect(cobrancas, 0);
        await tester.tap(
          find.widgetWithIcon(FilledButton, Icons.point_of_sale),
        );
        await tester.pumpAndSettle();
        expect(find.text('Aguardando pagamento na Point.'), findsOneWidget);
        expect(cobrancas, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    },
  );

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
        '/caixa/cardapio' => cardapioCaixa(saldo: null),
        '/caixa/checkout/point/ultimo' => {},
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
      expect(find.text('Estoque não cadastrado'), findsOneWidget);
      final adicionar = find.byWidgetPredicate(
        (widget) =>
            widget is IconButton && widget.tooltip == 'Aumentar quantidade',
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
