import 'package:flutter/material.dart';

import '../../core/config/api_config.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/cargo_operacional.dart';
import '../../core/theme/clubbar_colors.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _identificacao = TextEditingController();
  final _senha = TextEditingController();
  CargoOperacional? _cargoSelecionado;
  String? _erro;
  bool _carregando = false;
  bool _mostrarSenha = false;

  @override
  void dispose() {
    _identificacao.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_carregando) return;
    final cargo = _cargoSelecionado;
    if (cargo == null) {
      setState(() => _erro = 'Selecione seu cargo.');
      return;
    }
    final identificacao = _identificacao.text.trim();
    final senha = _senha.text;
    if (identificacao.isEmpty || senha.isEmpty) {
      setState(() => _erro = 'Informe a identificação e a senha.');
      return;
    }

    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      await AuthService.login(identificacao, senha, cargoSelecionado: cargo);
    } on AuthException catch (erro) {
      if (mounted) setState(() => _erro = erro.message);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: ClubbarColors.fundo,
      appBar: AppBar(
        toolbarHeight: 60,
        title: Semantics(
          label: ApiConfig.nomeApp,
          excludeSemantics: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ColorFiltered(
                  // Mescla o fundo preto da marca com o cinza da barra.
                  colorFilter: ColorFilter.mode(
                    cores.primary,
                    BlendMode.screen,
                  ),
                  child: const Image(
                    image: AssetImage('assets/images/clubbar_wordmark.png'),
                    height: 34,
                  ),
                ),
                const SizedBox(width: 3),
                const Text(
                  'Work',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 32,
                      backgroundColor: cores.primary,
                      foregroundColor: cores.onPrimary,
                      child: const Icon(
                        Icons.qr_code_scanner_rounded,
                        size: 36,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  DropdownButtonFormField<CargoOperacional>(
                    initialValue: _cargoSelecionado,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Cargo',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    items: [
                      for (final cargo in CargoOperacional.values)
                        DropdownMenuItem(value: cargo, child: Text(cargo.nome)),
                    ],
                    onChanged: _carregando
                        ? null
                        : (cargo) => setState(() {
                            _cargoSelecionado = cargo;
                            _erro = null;
                          }),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _identificacao,
                    enabled: !_carregando,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.username],
                    decoration: const InputDecoration(
                      labelText: 'Identificação',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _senha,
                    enabled: !_carregando,
                    obscureText: !_mostrarSenha,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _entrar(),
                    decoration: InputDecoration(
                      labelText: 'Senha',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        tooltip: _mostrarSenha
                            ? 'Ocultar senha'
                            : 'Mostrar senha',
                        onPressed: _carregando
                            ? null
                            : () => setState(
                                () => _mostrarSenha = !_mostrarSenha,
                              ),
                        icon: Icon(
                          _mostrarSenha
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                      ),
                    ),
                  ),
                  if (_erro case final erro?) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(erro, style: TextStyle(color: cores.error)),
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: _carregando ? null : _entrar,
                      icon: _carregando
                          ? SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: cores.onPrimary,
                              ),
                            )
                          : const Icon(Icons.login_rounded),
                      label: Text(_carregando ? 'Entrando…' : 'Entrar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
