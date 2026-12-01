import 'dart:convert';

import 'package:clubbar_qrcode/modules/leitor_qr/ticketman_eventos_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('lista eventos em andamento e futuros', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final caminhos = <String>[];
    final client = MockClient((request) async {
      caminhos.add(request.url.path);
      return http.Response(jsonEncode([
        {'evento_id': 1, 'nmtituloevento': 'Evento em andamento', 'dtinicioevento': '2026-11-30T20:00:00', 'nmlocalevento': 'Casa'},
        {'evento_id': 2, 'nmtituloevento': 'Evento futuro', 'dtinicioevento': '2026-12-31T20:00:00', 'nmlocalevento': 'Casa'},
      ]), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: TicketmanEventosHojePage()));
      await tester.pumpAndSettle();
      expect(caminhos, contains('/eventos/leitor-ingressos/proximos'));
      expect(find.text('Evento em andamento'), findsOneWidget);
      expect(find.text('Evento futuro'), findsOneWidget);
      expect(find.text('Eventos em andamento e próximos eventos do estabelecimento.'), findsOneWidget);
    }, () => client);
  });
}
