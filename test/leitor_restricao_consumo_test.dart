import 'dart:convert';

import 'package:clubbar_qrcode/modules/leitor_qr/leitor_qr_retirada_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('leitor mostra dia e horário mesmo sem áudio ou vibração', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'usuario_id': 7});
    const secure = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(secure, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(secure, null));
    const mensagem = 'Este produto pode ser retirado ou consumido somente às quintas-feiras, das 17:00 às 20:00 (horário de Brasília).';
    var tentativas = 0;
    final cliente = MockClient((request) async {
      if (request.url.path.contains('/buscar-por-token/')) {
        return http.Response(jsonEncode({
          'idtipoproduto': 'P', 'itvenda_id': 1, 'nmproduto': 'Caipirinha de teste',
          'nmcliente': 'Cliente de teste', 'nmloja': 'Oh! Madalena',
          'identregaitvenda': 'NAO', 'idcontrolebar': 'PENDENTE',
        }), 200);
      }
      if (request.url.path.contains('/controle-bar/')) {
        tentativas++;
        return http.Response(jsonEncode({'detail': mensagem}), 409,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response('{}', 404);
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: LeitorQrRetiradaScreen()));
      await tester.pump();
      tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
        const BarcodeCapture(barcodes: [Barcode(rawValue: 'CLUBBAR-PRODUTO:ficha-teste')]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Entregar'), findsOneWidget);
      await tester.tap(find.text('Entregar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tentativas, 1);
      expect(find.text('Não foi possível atualizar o produto'), findsOneWidget);
      expect(find.text(mensagem), findsOneWidget);
      expect(find.text('Continuar'), findsOneWidget);
    }, () => cliente);
  });
}
