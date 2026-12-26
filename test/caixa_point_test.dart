import 'dart:convert';

import 'package:clubbar_qrcode/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Cashier entra no caixa e acompanha o pagamento da Point', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'dscargo': 'CASHIER'});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final mensageiro = tester.binding.defaultBinaryMessenger;
    mensageiro.setMockMethodCallHandler(canal, (_) async => 'token-ficticio');
    addTearDown(() => mensageiro.setMockMethodCallHandler(canal, null));
    var status = '';
    var quantidade = 0;
    var cobrancas = 0;
    final client = MockClient((request) async {
      final rota = request.url.path;
      Object corpo = {};
      if (rota == '/caixa/contexto') {
        corpo = {'nmloja': 'Loja de teste', 'point_habilitada': true};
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
      } else if (rota == '/caixa/checkout/point' && request.method == 'POST') {
        cobrancas++;
        expect(jsonDecode(request.body), {'valor': '6.00'});
        status = 'PENDENTE';
        corpo = {'id': 11, 'status': status};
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
      await tester.tap(find.widgetWithIcon(FilledButton, Icons.point_of_sale));
      await tester.pumpAndSettle();
      expect(find.text('Aguardando pagamento na Point.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithIcon(FilledButton, Icons.point_of_sale),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Consultar pagamento'));
      await tester.pumpAndSettle();
      expect(find.text('Pagamento aprovado. Venda #89.'), findsOneWidget);
      expect(find.text('1 × Água'), findsNothing);
      expect(cobrancas, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
