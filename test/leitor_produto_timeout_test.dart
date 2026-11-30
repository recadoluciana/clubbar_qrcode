import 'dart:async';

import 'package:clubbar_qrcode/modules/leitor_qr/leitor_qr_retirada_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('QR externo libera leitor e não repete o mesmo aviso', (tester) async {
    SharedPreferences.setMockInitialValues({'usuario_id': 1});
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    var consultas = 0;
    final client = MockClient((_) async {
      consultas++;
      return http.Response('{}', 200);
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: LeitorQrRetiradaScreen()));
      await tester.pump();
      void ler(String codigo) {
        tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
          BarcodeCapture(barcodes: [Barcode(rawValue: codigo)]),
        );
      }
      ler('https://exemplo.com');
      await tester.pump();
      expect(find.text('Este QR Code não pertence ao Clubbar.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Centralize o QR Code dentro da moldura'), findsOneWidget);
      ler('https://exemplo.com');
      await tester.pump();
      expect(find.text('QR Code inválido'), findsNothing);
      ler('outro código');
      await tester.pump();
      expect(find.text('QR Code inválido'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      expect(consultas, 0);
    }, () => client);
  });

  testWidgets('consulta demorada mostra aviso e libera nova leitura', (tester) async {
    SharedPreferences.setMockInitialValues({'usuario_id': 1});
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final resposta = Completer<http.Response>();
    final client = MockClient((_) => resposta.future);
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: LeitorQrRetiradaScreen()));
      await tester.pump();
      tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
        const BarcodeCapture(barcodes: [Barcode(rawValue: 'CLUBBAR-PRODUTO:teste')]),
      );
      await tester.pump();
      expect(find.text('Consultando produto...'), findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
      expect(find.text('Consulta demorou demais'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Centralize o QR Code dentro da moldura'), findsOneWidget);
      resposta.complete(http.Response('{"idtipoproduto":"P"}', 200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Produto disponível'), findsNothing);
    }, () => client);
  });
}
