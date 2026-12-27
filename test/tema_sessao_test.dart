import 'dart:convert';

import 'package:clubbar_qrcode/core/services/storage_service.dart';
import 'package:clubbar_qrcode/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const perfis = {
    'BARMAN': ('Barman/Waiter', Color(0xFF795036)),
    'WAITER': ('Barman/Waiter', Color(0xFF795036)),
    'TICKETMAN': ('Ticketman', Color(0xFF6B3CB0)),
    'CASHIER': ('Frente de caixa', Color(0xFFB32630)),
    'MOTOBOY': ('Motoboy', Color(0xFFAA4A09)),
  };

  for (final MapEntry(key: cargo, value: (titulo, cor)) in perfis.entries) {
    testWidgets('Aplica a cor de $cargo ao entrar e restaurar a sessão', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      const canal = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final mensageiro = tester.binding.defaultBinaryMessenger;
      String? token;
      mensageiro.setMockMethodCallHandler(canal, (chamada) async {
        switch (chamada.method) {
          case 'read':
            return token;
          case 'write':
            token = chamada.arguments['value'] as String;
          case 'delete':
            token = null;
        }
        return null;
      });
      addTearDown(() => mensageiro.setMockMethodCallHandler(canal, null));

      final client = MockClient((request) async {
        final corpo = switch (request.url.path) {
          '/auth/loginuser' => {
            'access_token': 'token-ficticio',
            'dscargo': cargo,
            'usuario_id': 7,
            'nmusuario': 'Operador',
          },
          '/usuarios/7/loja' => {'nmloja': 'Loja de teste'},
          '/caixa/produtos' => [],
          _ => {},
        };
        return http.Response(
          jsonEncode(corpo),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      Color corAtual(Finder tela) =>
          Theme.of(tester.element(tela)).colorScheme.primary;
      final materialDaBarra = find
          .descendant(of: find.byType(AppBar), matching: find.byType(Material))
          .first;

      await http.runWithClient(() async {
        await tester.pumpWidget(const ClubbarQRCodeApp());
        await tester.pumpAndSettle();
        final corLogin = corAtual(find.text('Entrar'));
        expect(corLogin, isNot(cor));
        expect(tester.widget<Material>(materialDaBarra).color, Colors.black);

        await tester.enterText(
          find.byType(TextField).first,
          'caixa@example.com',
        );
        await tester.enterText(find.byType(TextField).last, 'senha-ficticia');
        await tester.tap(find.text('Entrar'));
        await tester.pumpAndSettle();
        final tela = find.text(titulo);
        expect(tela, findsOneWidget);
        expect(corAtual(tela), cor);
        expect(tester.widget<Material>(materialDaBarra).color, cor);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(const ClubbarQRCodeApp());
        await tester.pumpAndSettle();
        expect(corAtual(tela), cor);
        expect(tester.widget<Material>(materialDaBarra).color, cor);

        await StorageService.clearToken();
        await tester.pumpAndSettle();
        expect(corAtual(find.text('Entrar')), corLogin);
        expect(tester.widget<Material>(materialDaBarra).color, Colors.black);
      }, () => client);
    });
  }
}
