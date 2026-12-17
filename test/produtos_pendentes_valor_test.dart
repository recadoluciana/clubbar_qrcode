import 'dart:convert';

import 'package:clubbar_qrcode/modules/leitor_qr/produtos_em_producao_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('mostra mesa, cliente e observação na etapa preparando', (tester) async {
    SharedPreferences.setMockInitialValues({'usuario_id': 7});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    Map<String, dynamic>? envio;
    final item = <String, dynamic>{'itvenda_id': 1, 'nmproduto': 'Bebida', 'nmcliente': 'Ana', 'nrmesa': '5', 'dsobsitvenda': 'Sem gelo'};
    final client = MockClient((request) async {
      if (request.method == 'PATCH') {
        envio = Map<String, dynamic>.from(jsonDecode(request.body));
        item.addAll({'nrmesa': envio!['nrmesa'], 'nome_retirada': envio!['nome'], 'dsobsitvenda': envio!['observacao']});
        return http.Response('{}', 200, headers: {'content-type': 'application/json'});
      }
      return http.Response(jsonEncode({'itens': [item]}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: ProdutosEmProducaoPage(filtro: ProdutosControleBarFiltro.preparando)));
      await tester.pumpAndSettle();
      expect(find.text('Preparando/buscando'), findsOneWidget);
      expect(find.text('Mesa: 5'), findsOneWidget);
      expect(find.textContaining('Nome para retirada: Ana', findRichText: true), findsOneWidget);
      expect(find.textContaining('Observação: Sem gelo', findRichText: true), findsOneWidget);
      await tester.ensureVisible(find.text('Editar dados'));
      await tester.tap(find.text('Editar dados'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Mesa'), '8');
      await tester.enterText(find.widgetWithText(TextField, 'Nome'), 'Carlos');
      await tester.enterText(find.widgetWithText(TextField, 'Observação'), 'Com gelo');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(envio, {'nrmesa': '8', 'nome': 'Carlos', 'observacao': 'Com gelo'});
      expect(find.text('Mesa: 8'), findsOneWidget);
      expect(find.textContaining('Nome para retirada: Carlos', findRichText: true), findsOneWidget);
      expect(find.textContaining('Observação: Com gelo', findRichText: true), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });

  testWidgets('identifica etapa preparando vazia', (tester) async {
    SharedPreferences.setMockInitialValues({'usuario_id': 7});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final client = MockClient((_) async => http.Response('{"itens":[]}', 200, headers: {'content-type': 'application/json'}));
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: ProdutosEmProducaoPage(filtro: ProdutosControleBarFiltro.preparando)));
      await tester.pumpAndSettle();
      expect(find.text('Nenhum produto nesta etapa.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });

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
