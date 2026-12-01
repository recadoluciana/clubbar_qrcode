import 'dart:convert';

import 'package:clubbar_qrcode/modules/leitor_qr/produtos_em_producao_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('mostra cortesia e preço pago nos produtos pendentes', (tester) async {
    SharedPreferences.setMockInitialValues({'usuario_id': 7});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final client = MockClient((request) async => http.Response(jsonEncode({'itens': [
      {'itvenda_id': 1, 'nmproduto': 'Cortesia', 'nmcliente': 'Cliente', 'eh_cortesia': true, 'valor_unitario': 0},
      {'itvenda_id': 2, 'nmproduto': 'Comprado', 'nmcliente': 'Cliente', 'eh_cortesia': false, 'valor_unitario': 2.70},
    ]}), 200, headers: {'content-type': 'application/json; charset=utf-8'}));
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: ProdutosEmProducaoPage(filtro: ProdutosControleBarFiltro.pendentes)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cortesia: R\$ 0,00', findRichText: true), findsOneWidget);
      expect(find.textContaining('Comprado (valor unitário): R\$ 2,70', findRichText: true), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
