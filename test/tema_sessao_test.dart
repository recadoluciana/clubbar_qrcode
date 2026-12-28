import 'dart:convert';
import 'dart:ui' as ui;

import 'package:clubbar_qrcode/core/config/api_config.dart';
import 'package:clubbar_qrcode/core/services/cargo_operacional.dart';
import 'package:clubbar_qrcode/core/services/storage_service.dart';
import 'package:clubbar_qrcode/core/widgets/clubbar_page_header.dart';
import 'package:clubbar_qrcode/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void configurarSessaoVazia(WidgetTester tester) {
  SharedPreferences.setMockInitialValues({});
  const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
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
}

Future<void> escolherCargo(WidgetTester tester, String opcao) async {
  await tester.tap(find.byType(DropdownButtonFormField<CargoOperacional>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(opcao).last);
  await tester.pumpAndSettle();
}

void main() {
  test('A saudação preserva nomes personalizados', () {
    expect(
      CargoOperacional.motoboy.nomeParaSaudacao('Motogirl da Silva'),
      'Motogirl da Silva',
    );
    expect(
      CargoOperacional.ticketman.nomeParaSaudacao('Ana Souza'),
      'Ana Souza',
    );
  });

  testWidgets('A logomarca do Clubbar Staff se integra à barra cinza', (
    tester,
  ) async {
    configurarSessaoVazia(tester);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final captura = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(key: captura, child: const ClubbarQRCodeApp()),
    );
    await tester.pumpAndSettle();

    const marca = AssetImage('assets/images/clubbar_staff_wordmark.png');
    final logo = find.image(marca);
    await tester.runAsync(() => precacheImage(marca, tester.element(logo)));
    await tester.pumpAndSettle();
    final area = tester.getRect(logo);

    final quadro =
        captura.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final imagem = (await tester.runAsync(() => quadro.toImage()))!;
    addTearDown(imagem.dispose);
    final rgba = (await tester.runAsync(
      () => imagem.toByteData(format: ui.ImageByteFormat.rawRgba),
    ))!;
    Color pixel(int x, int y) {
      final indice = (y * imagem.width + x) * 4;
      return Color.fromARGB(
        rgba.getUint8(indice + 3),
        rgba.getUint8(indice),
        rgba.getUint8(indice + 1),
        rgba.getUint8(indice + 2),
      );
    }

    final topoLogo = area.top.ceil() + 1;
    expect(pixel(area.left.ceil() + 1, topoLogo), pixel(4, topoLogo));
    expect(pixel(4, topoLogo), const Color(0xFF374151));
    expect(find.bySemanticsLabel('Clubbar Staff'), findsOneWidget);
    expect(tester.getRect(find.byType(AppBar)).contains(area.center), isTrue);
    expect(area.left, greaterThanOrEqualTo(0));
    expect(area.right, lessThanOrEqualTo(320));
    final pixelsCentrais = [
      for (var x = area.left.ceil(); x < area.right.floor(); x++)
        pixel(x, area.center.dy.round()),
    ];
    expect(pixelsCentrais.any((cor) => cor.computeLuminance() > 0.9), isTrue);
  });

  const perfis = {
    'BARMAN': (
      'Bartender',
      'Olá, Bartender 1 - Oh! Madalena',
      Color(0xFF795036),
    ),
    'WAITER': ('Table Attendant', 'Olá, Table Attendant 1', Color(0xFF795036)),
    'TICKETMAN': (
      'Ticket Checker',
      'Olá, Ticket Checker 1 - Copo a Copo',
      Color(0xFF6B3CB0),
    ),
    'CASHIER': ('Cashier', 'Cashier', Color(0xFFB32630)),
    'MOTOBOY': (
      'Delivery Rider',
      'Olá, Delivery Rider 1 - Oh! Madalena',
      Color(0xFFAA4A09),
    ),
  };

  for (final MapEntry(key: cargo, value: (opcao, titulo, cor))
      in perfis.entries) {
    testWidgets('Cabeçalho e coruja de $cargo na sessão', (tester) async {
      configurarSessaoVazia(tester);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final atendimentoBar = cargo == 'BARMAN' || cargo == 'WAITER';
      final consultasProdutos = <String>[];
      final nomeLoja = cargo == 'TICKETMAN' ? 'Copo a Copo' : 'Oh! Madalena';
      const caminhoLogo = '/uploads/logo-madalena.png';
      final client = MockClient((request) async {
        if (request.url.path == '/auth/loginuser') {
          expect(jsonDecode(request.body), {
            'identificacao': '${cargo.toLowerCase()}-om-7',
            'senha': 'senha-ficticia',
          });
        }
        if (request.url.path.startsWith('/entregas/controle-bar/produtos/')) {
          consultasProdutos.add(request.url.pathSegments.last);
        }
        final corpo = switch (request.url.path) {
          '/auth/loginuser' => {
            'access_token': 'token-ficticio',
            'dscargo': cargo,
            'usuario_id': 7,
            'nmusuario': switch (cargo) {
              'BARMAN' => 'Barman 1 - Oh! Madalena',
              'WAITER' => 'Server 1',
              'MOTOBOY' => 'Courier 1 - Oh! Madalena',
              'TICKETMAN' => 'Ticketgirl 1 - Copo a Copo',
              _ => 'Operador',
            },
          },
          '/usuarios/7/loja' => {
            'nmloja': nomeLoja,
            'urllogoloja': caminhoLogo,
          },
          '/entregas/controle-bar/resumo' => {
            'pendentes': 13,
            'em_preparacao': 4,
          },
          '/caixa/contexto' => {'nmloja': nomeLoja},
          '/caixa/cardapio' => {'categorias': []},
          '/eventos/leitor-ingressos/proximos' => [],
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
      final barra = find.byType(AppBar);
      final caixa = cargo == 'CASHIER';
      final cabecalho = caixa ? find.byType(ClubbarPageHeader) : barra;
      final materialDaBarra = find
          .descendant(of: barra, matching: find.byType(Material))
          .first;
      final coruja = find.descendant(
        of: cabecalho,
        matching: find.image(
          AssetImage('assets/images/coruja_${cargo.toLowerCase()}.png'),
        ),
      );
      final cargoNaBarra = find.descendant(
        of: cabecalho,
        matching: find.text(opcao),
      );
      final logoDaLoja = find.image(
        NetworkImage(ApiConfig.buildUrl(caminhoLogo)),
      );

      void verificarCabecalhoDoCargo() {
        if (caixa) {
          expect(barra, findsNothing);
          expect(cabecalho, findsOneWidget);
          final lojaNoCabecalho = find.descendant(
            of: cabecalho,
            matching: find.text(nomeLoja),
          );
          expect(lojaNoCabecalho, findsOneWidget);
          expect(
            tester.getRect(lojaNoCabecalho).bottom,
            lessThanOrEqualTo(tester.getRect(cargoNaBarra).top),
          );
          expect(logoDaLoja, findsNothing);
          expect(find.byTooltip('Atualizar').hitTestable(), findsOneWidget);
        } else {
          expect(tester.getSize(barra).height, 90);
          expect(tester.widget<Material>(materialDaBarra).color, Colors.white);
          final appBar = tester.widget<AppBar>(barra);
          expect(appBar.foregroundColor, cor);
          expect(appBar.shape, isNull);
          expect(logoDaLoja, findsOneWidget);
          expect(tester.widget<Image>(logoDaLoja).semanticLabel, nomeLoja);
          expect(tester.getSize(logoDaLoja), const Size(248, 88));
          expect(
            tester.getRect(logoDaLoja).top,
            greaterThanOrEqualTo(tester.getRect(barra).bottom + 16),
          );
          expect(
            tester.widget<Scaffold>(find.byType(Scaffold)).bottomNavigationBar,
            isNull,
          );
        }
        expect(coruja, findsOneWidget);
        expect(tester.getSize(coruja).height, caixa ? 54 : 76);
        expect(cargoNaBarra, findsOneWidget);
        expect(find.text(opcao), findsOneWidget);
        expect(
          tester.getRect(coruja).right,
          lessThan(tester.getRect(cargoNaBarra).left),
        );
        expect(
          tester.getRect(cargoNaBarra).right,
          lessThanOrEqualTo(tester.getRect(find.byTooltip('Sair')).left),
        );
        expect(find.bySemanticsLabel('Clubbar Staff'), findsNothing);
        expect(find.text('Barman/Waiter'), findsNothing);
      }

      await http.runWithClient(() async {
        await tester.pumpWidget(const ClubbarQRCodeApp());
        await tester.pumpAndSettle();
        final logo = find.descendant(
          of: find.byType(AppBar),
          matching: find.image(
            const AssetImage('assets/images/clubbar_staff_wordmark.png'),
          ),
        );
        expect(logo, findsOneWidget);
        expect(find.widgetWithText(TextField, 'Identificação'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Senha'), findsOneWidget);
        final corLogin = corAtual(find.text('Cargo'));
        expect(corLogin, const Color(0xFF374151));
        expect(tester.widget<Material>(materialDaBarra).color, corLogin);

        await escolherCargo(tester, opcao);
        expect(corAtual(find.text('Entrar')), corLogin);
        await tester.enterText(find.byType(TextField).first, '$cargo-OM-7');
        await tester.enterText(find.byType(TextField).last, 'senha-ficticia');
        await tester.tap(find.text('Entrar'));
        await tester.pumpAndSettle();
        final tela = find.text(titulo);
        expect(tela, findsOneWidget);
        expect(corAtual(tela), cor);
        verificarCabecalhoDoCargo();

        if (atendimentoBar) {
          expect(find.text('13'), findsOneWidget);
          expect(find.text('4'), findsOneWidget);
          expect(
            find.text('Ler QR Code do Produto').hitTestable(),
            findsOneWidget,
          );
          for (final titulo in ['Pendentes', 'Preparando/buscando']) {
            final card = find.text(titulo);
            await tester.ensureVisible(card);
            await tester.tap(card);
            await tester.pumpAndSettle();
            await tester.tap(find.byTooltip('Voltar'));
            await tester.pumpAndSettle();
          }
          expect(consultasProdutos, ['PENDENTES', 'EM_PRODUCAO']);
        } else if (cargo == 'TICKETMAN') {
          final selecionar = find.widgetWithText(
            FilledButton,
            'Selecionar evento',
          );
          expect(selecionar.hitTestable(), findsOneWidget);
          await tester.tap(selecionar);
          await tester.pumpAndSettle();
          expect(
            find.text(
              'Eventos em andamento e próximos eventos do estabelecimento.',
            ),
            findsOneWidget,
          );
          await tester.tap(find.byTooltip('Voltar'));
          await tester.pumpAndSettle();
        } else if (cargo == 'MOTOBOY') {
          expect(
            find
                .widgetWithText(FilledButton, 'Ler QR Code de entrega')
                .hitTestable(),
            findsOneWidget,
          );
          final entregas = find.widgetWithText(
            OutlinedButton,
            'Entregas pendentes',
          );
          await tester.tap(entregas);
          await tester.pumpAndSettle();
          expect(find.text('Nenhuma entrega pendente.'), findsOneWidget);
          await tester.tap(find.byTooltip('Voltar'));
          await tester.pumpAndSettle();
        }

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(const ClubbarQRCodeApp());
        await tester.pumpAndSettle();
        expect(corAtual(tela), cor);
        verificarCabecalhoDoCargo();

        await tester.tap(find.byTooltip('Sair'));
        await tester.pumpAndSettle();
        if (cargo == 'BARMAN' || cargo == 'WAITER' || cargo == 'MOTOBOY') {
          await tester.tap(find.text('Sair'));
          await tester.pumpAndSettle();
        }
        expect(corAtual(find.text('Cargo')), corLogin);
        expect(tester.widget<Material>(materialDaBarra).color, corLogin);
      }, () => client);
    });
  }

  testWidgets(
    'Só informa divergência após validar a senha e exige o cargo certo',
    (tester) async {
      configurarSessaoVazia(tester);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var tentativas = 0;
      final client = MockClient((requisicao) async {
        if (requisicao.url.path == '/auth/loginuser') {
          tentativas++;
          final dados = jsonDecode(requisicao.body) as Map;
          expect(dados['email'], 'operador@example.com');
          expect(dados.containsKey('identificacao'), isFalse);
          if (dados['senha'] != 'senha-ficticia') {
            return http.Response('{}', 401);
          }
          return http.Response(
            jsonEncode({
              'access_token': 'token-ficticio',
              'dscargo': ' barman ',
              'usuario_id': 7,
              'loja_id': 9,
            }),
            200,
          );
        }
        return http.Response('{"nmloja":"Loja de teste"}', 200);
      });
      const divergencia =
          'Você possui cadastro de Bartender e escolheu Delivery Rider.';

      await http.runWithClient(() async {
        await tester.pumpWidget(const ClubbarQRCodeApp());
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).first,
          'operador@example.com',
        );
        await tester.enterText(find.byType(TextField).last, 'senha-errada');
        await tester.tap(find.text('Entrar'));
        await tester.pumpAndSettle();
        expect(find.text('Selecione seu cargo.'), findsOneWidget);
        expect(tentativas, 0);

        await escolherCargo(tester, 'Delivery Rider');
        await tester.tap(find.text('Entrar'));
        await tester.pumpAndSettle();
        expect(find.text('Identificação ou senha inválida.'), findsOneWidget);
        expect(find.text(divergencia), findsNothing);

        await tester.enterText(find.byType(TextField).last, 'senha-ficticia');
        await tester.tap(find.text('Entrar'));
        await tester.pumpAndSettle();
        expect(find.text(divergencia), findsOneWidget);
        expect(await StorageService.getToken(), isNull);
        expect(await StorageService.getCargo(), isNull);
        expect(await StorageService.getLojaId(), isNull);
        expect(find.text('Entrar'), findsOneWidget);

        await escolherCargo(tester, 'Bartender');
        expect(find.text(divergencia), findsNothing);
        await tester.tap(find.text('Entrar'));
        await tester.pumpAndSettle();
        expect(find.text('Olá, Bartender'), findsOneWidget);
        expect(find.text('Loja de teste'), findsOneWidget);
        expect(
          tester.getRect(find.text('Loja de teste')).top,
          greaterThan(tester.getRect(find.byType(AppBar)).bottom),
        );
      }, () => client);
    },
  );
}
