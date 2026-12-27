import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'core/config/api_config.dart';
import 'core/services/api_service.dart';
import 'core/services/cargo_operacional.dart';
import 'core/services/storage_service.dart';
import 'core/theme/app_theme.dart';
import 'modules/auth/login_page.dart';
import 'modules/caixa/caixa_page.dart';
import 'modules/leitor_qr/barman_home_page.dart';
import 'modules/leitor_qr/ticketman_home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR', null);
  Intl.defaultLocale = 'pt_BR';
  runApp(const ClubbarQRCodeApp());
}

class ClubbarQRCodeApp extends StatelessWidget {
  const ClubbarQRCodeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: StorageService.sessaoAlterada,
      builder: (_, versaoSessao, _) =>
          _AppDaSessao(key: ValueKey(versaoSessao)),
    );
  }
}

class _AppDaSessao extends StatefulWidget {
  const _AppDaSessao({required super.key});

  @override
  State<_AppDaSessao> createState() => _AppDaSessaoState();
}

class _AppDaSessaoState extends State<_AppDaSessao> {
  bool _carregando = true;
  CargoOperacional? _cargo;
  String? _nomeLoja;
  String? _logoLoja;
  Future<void>? _consultaLoja;

  @override
  void initState() {
    super.initState();
    _carregarSessao();
  }

  Future<void> _carregarSessao() async {
    final temToken = (await StorageService.getToken())?.isNotEmpty == true;
    final cargo = temToken
        ? CargoOperacional.deTexto(await StorageService.getCargo())
        : null;
    if (temToken && cargo == null) {
      await StorageService.clearToken();
    }
    if (!mounted) return;
    setState(() {
      _cargo = cargo;
      _carregando = false;
    });
    if (cargo != null) await _atualizarLoja();
  }

  Future<void> _atualizarLoja() {
    return _consultaLoja ??= _carregarLoja().whenComplete(() {
      _consultaLoja = null;
    });
  }

  Future<void> _carregarLoja() async {
    final usuarioId = await StorageService.getUsuarioId();
    if (!mounted || usuarioId == null || usuarioId <= 0) return;

    try {
      final loja = await ApiService.buscarLojaDoUsuario(usuarioId: usuarioId);
      if (!mounted) return;
      setState(() {
        _nomeLoja = loja['nmloja']?.toString().trim();
        _logoLoja = ApiConfig.buildUrl(loja['urllogoloja']?.toString() ?? '');
      });
    } catch (_) {
      // A identificação visual da loja não bloqueia a operação.
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: ApiConfig.nomeApp,
      theme: AppTheme.paraCargo(
        _cargo,
        nomeLoja: _nomeLoja,
        logoLoja: _logoLoja,
      ),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: _carregando
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : switch (_cargo) {
              CargoOperacional.cashier => CaixaPage(
                onAtualizarLoja: _atualizarLoja,
              ),
              CargoOperacional.ticketman => const TicketmanHomePage(),
              CargoOperacional.barman ||
              CargoOperacional.waiter ||
              CargoOperacional.motoboy => BarmanHomePage(
                onAtualizarLoja: _atualizarLoja,
              ),
              null => const LoginPage(),
            },
    );
  }
}
