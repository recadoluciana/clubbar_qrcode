import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/config/api_config.dart';
import '../../../core/services/api_service.dart';
import 'package:flutter/services.dart';

import '../../core/widgets/app_snackbar.dart';
import '../../core/theme/clubbar_colors.dart';

class _QrInvalidoException implements Exception {
  const _QrInvalidoException(this.mensagem);
  final String mensagem;
}

class LeitorQrRetiradaScreen extends StatefulWidget {
  const LeitorQrRetiradaScreen({super.key});

  @override
  State<LeitorQrRetiradaScreen> createState() => _LeitorQrRetiradaScreenState();
}

class _LeitorQrRetiradaScreenState extends State<LeitorQrRetiradaScreen> {
  static Future<void> _encerramentoAnterior = Future<void>.value();
  final AudioPlayer _audioPlayer = AudioPlayer();

  final MobileScannerController _scannerController = MobileScannerController(
    autoStart: false,
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    torchEnabled: false,
  );

  bool processando = false;
  bool lendoQr = true;
  bool confirmandoRetirada = false;
  Future<void>? _inicioCamera;

  static const String _prefixoProduto = 'CLUBBAR-PRODUTO:';
  static const String _prefixoIngresso = 'CLUBBAR-INGRESSO:';

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _iniciarLeitura();
    });
  }

  @override
  void dispose() {
    final inicio = _inicioCamera;
    final anterior = _encerramentoAnterior;
    _encerramentoAnterior = () async {
      try {
        await anterior;
      } catch (_) {
        // Continue a liberação mesmo se um encerramento anterior falhar.
      }
      try {
        await inicio;
      } catch (_) {
        // Ainda é necessário liberar o controlador após uma falha ao iniciar.
      }
      await _scannerController.dispose();
    }();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> vibrarSucesso() async {
    await HapticFeedback.lightImpact();
  }

  Future<void> vibrarErro() async {
    await HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await HapticFeedback.heavyImpact();
  }

  Future<void> tocarOk() async {
    await _audioPlayer.play(AssetSource('sounds/ok.mp3'));
  }

  Future<void> tocarErro() async {
    await _audioPlayer.play(AssetSource('sounds/error.mp3'));
  }

  Future<void> tocarBeep() async {
    await _audioPlayer.play(AssetSource('sounds/beep.mp3'));
  }

  Future<void> _ignorarFalha(Future<void> operacao) async {
    try {
      await operacao;
    } catch (_) {
      // A leitura do QR Code não deve depender da câmera ou do áudio concluir.
    }
  }

  Future<void> _mostrarDiagnostico({
    required String titulo,
    required String conteudo,
  }) async {
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFFF6F6F6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: ClubbarColors.primaria,
                size: 90,
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480, maxHeight: 430),
            child: SingleChildScrollView(
              child: SelectableText(
                conteudo,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: conteudo));

                if (!dialogContext.mounted) return;

                AppSnackBar.sucesso(dialogContext, 'Diagnóstico copiado.');
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copiar'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: ClubbarColors.primaria,
                foregroundColor: Colors.black,
              ),
              child: const Text('Fechar'),
            ),
          ],
        );
      },
    );
  }

  String _extrairToken(String valorLido) {
    final texto = valorLido.trim();

    final prefixo = texto.startsWith(_prefixoProduto)
        ? _prefixoProduto
        : texto.startsWith(_prefixoIngresso)
        ? _prefixoIngresso
        : '';

    if (prefixo.isEmpty) {
      throw const _QrInvalidoException('Este QR Code não pertence ao Clubbar.');
    }

    final token = texto.substring(prefixo.length).trim();

    if (token.isEmpty) {
      throw const _QrInvalidoException('Token do produto não encontrado.');
    }

    return token;
  }

  String _mensagemErro(Object erro) {
    final texto = erro.toString().replaceFirst('Exception: ', '').trim();

    if (texto.isEmpty) {
      return 'Não foi possível processar o QR Code.';
    }

    return texto;
  }

  String _tituloDiagnostico(String mensagem) {
    final texto = mensagem.toLowerCase();
    if (texto.contains('outro bar') || texto.contains('outra casa noturna')) {
      return 'QR Code de outra casa noturna';
    }
    return 'Não foi possível ler o QR Code';
  }

  bool _produtoJaUtilizado(Map<String, dynamic> produto) {
    final entregue = (produto['identregaitvenda'] ?? produto['entregue'] ?? '')
        .toString()
        .trim()
        .toUpperCase();
    final controleBar = (produto['idcontrolebar'] ?? '')
        .toString()
        .trim()
        .toUpperCase();

    final status = (produto['status'] ?? produto['situacao'] ?? '')
        .toString()
        .trim()
        .toUpperCase();

    final disponivel = produto['disponivel'];

    return entregue == 'SIM' ||
        controleBar == 'ENTREGUE' ||
        status == 'UTILIZADO' ||
        status == 'ENTREGUE' ||
        disponivel == false;
  }

  String _textoCampo(
    Map<String, dynamic> dados,
    List<String> nomes, {
    String padrao = '',
  }) {
    for (final nome in nomes) {
      final valor = dados[nome];

      if (valor != null && valor.toString().trim().isNotEmpty) {
        return valor.toString().trim();
      }
    }

    return padrao;
  }

  Future<void> _iniciarLeitura() async {
    try {
      await _encerramentoAnterior;
    } catch (_) {
      // Uma falha no encerramento não deve impedir uma nova tentativa.
    }
    if (!mounted) return;

    setState(() {
      lendoQr = true;
      processando = false;
      confirmandoRetirada = false;
    });

    try {
      _inicioCamera = _scannerController.start();
      await _inicioCamera;
    } catch (_) {
      // A câmera pode já estar iniciada.
    }
  }

  Future<void> _prepararNovaLeitura() async {
    if (!mounted) return;

    setState(() {
      processando = false;
      confirmandoRetirada = false;
      lendoQr = true;
    });

    // Na web a câmera permanece ativa: parar e iniciar novamente pode deixar
    // o Safari do iPhone com uma operação de câmera pendente.
    if (kIsWeb) return;

    await Future.delayed(const Duration(milliseconds: 350));

    try {
      await _scannerController.start();
    } catch (_) {
      // Ignora se a câmera já estiver ativa.
    }
  }

  Future<void> _mostrarResultado({
    required bool sucesso,
    required String titulo,
    String? mensagem,
    double tamanhoMensagem = 15,
    Color? corSucesso,
    Duration? fecharAutomaticamente,
  }) async {
    if (!mounted) return;

    var fechamentoAgendado = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final cor = sucesso
            ? (corSucesso ?? Colors.green.shade700)
            : Colors.red.shade700;

        if (fecharAutomaticamente != null && !fechamentoAgendado) {
          fechamentoAgendado = true;
          Future<void>.delayed(fecharAutomaticamente, () {
            if (dialogContext.mounted) {
              Navigator.of(dialogContext).pop();
            }
          });
        }

        return AlertDialog(
          backgroundColor: cor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Icon(
            sucesso ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: Colors.white,
            size: 82,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (titulo.isNotEmpty)
                Text(
                  titulo,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              if (mensagem?.isNotEmpty ?? false) ...[
                SizedBox(height: titulo.isNotEmpty ? 10 : 2),
                Text(
                  mensagem!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: tamanhoMensagem,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: fecharAutomaticamente == null
              ? [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: cor,
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 11,
                      ),
                    ),
                    child: const Text(
                      'Continuar',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ]
              : const [],
        );
      },
    );
  }

  Future<void> _processarQr(String raw) async {
    if (processando) return;

    setState(() {
      processando = true;
    });

    // Na web, `processando` bloqueia leituras duplicadas durante a consulta.
    // Evitamos pausar a câmera no Safari, pois uma parada pendente poderia
    // interromper a próxima leitura depois que a tela já tivesse reiniciado.
    if (!kIsWeb) {
      unawaited(_ignorarFalha(_scannerController.stop()));
    }

    try {
      final token = _extrairToken(
        raw,
      ); // extrai o token do QR code lido e depois busca o produto na API

      debugPrint('TOKEN LIDO: $token');

      /*
       * Troque apenas o nome deste método caso seu ApiService
       * use outra nomenclatura.
       *
       * A resposta esperada é um Map com os dados do produto.
       */
      final produto = await ApiService.buscarProdutoPorToken(token: token)
          .timeout(const Duration(seconds: 12));

      if (!mounted) return;

      final tipo = (produto['idtipoproduto'] ?? '')
          .toString()
          .trim()
          .toUpperCase();
      if (tipo != 'P') {
        await tocarErro();
        await vibrarErro();

        if (!mounted) return;

        await _mostrarResultado(
          sucesso: false,
          titulo: 'Este QR Code é de um ingresso',
          mensagem: 'Abra Meus ingressos para validar este QR Code.',
        );
        await _prepararNovaLeitura();
        return;
      }

      if (_produtoJaUtilizado(produto)) {
        unawaited(_ignorarFalha(tocarErro()));
        unawaited(_ignorarFalha(vibrarErro()));
      } else {
        unawaited(_ignorarFalha(tocarBeep()));
      }

      await _abrirConfirmacaoProduto(produto: produto);
    } on _QrInvalidoException catch (e) {
      unawaited(_ignorarFalha(tocarErro()));
      unawaited(_ignorarFalha(vibrarErro()));

      if (!mounted) return;
      await _mostrarResultado(
        sucesso: false,
        titulo: 'QR Code inválido',
        mensagem: e.mensagem,
        fecharAutomaticamente: const Duration(seconds: 3),
      );
      if (mounted) Navigator.of(context).pop();
    } on TimeoutException {
      unawaited(_ignorarFalha(tocarErro()));
      unawaited(_ignorarFalha(vibrarErro()));

      if (!mounted) return;
      await _mostrarResultado(
        sucesso: false,
        titulo: 'Consulta demorou demais',
        mensagem: 'Verifique a conexão e tente ler o QR Code novamente.',
        fecharAutomaticamente: const Duration(seconds: 3),
      );
      await _prepararNovaLeitura();
    } catch (e) {
      unawaited(_ignorarFalha(tocarErro()));
      unawaited(_ignorarFalha(vibrarErro()));

      if (!mounted) return;

      final mensagem = _mensagemErro(e);

      await _mostrarDiagnostico(
        titulo: _tituloDiagnostico(mensagem),
        conteudo: mensagem,
      );

      await _prepararNovaLeitura();
    }
  }

  Future<void> _abrirConfirmacaoProduto({
    required Map<String, dynamic> produto,
  }) async {
    final entrega =
        (produto['tipo_operacao'] ?? '').toString().toUpperCase() == 'DELIVERY';
    final nomeProduto = _textoCampo(produto, [
      'nmproduto',
      'produto',
      'nome_produto',
    ], padrao: 'Produto Clubbar');

    final nomeCliente = _textoCampo(produto, [
      'nmcliente',
      'cliente',
      'nome_cliente',
    ], padrao: 'Não informado');

    final nomeLoja = _textoCampo(produto, [
      'nmloja',
      'loja',
      'nome_loja',
    ], padrao: 'Estabelecimento não informado');

    final observacao = _textoCampo(produto, ['dsobsitvenda', 'observacao']);

    final caminhoFoto = _textoCampo(produto, [
      'urlfotoproduto',
      'foto',
      'foto_url',
    ]);

    final fotoUrl = ApiConfig.buildUrl(caminhoFoto);
    final jaUtilizado = _produtoJaUtilizado(produto);

    final resultado = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFFF6F6F6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              titlePadding: EdgeInsets.zero,
              contentPadding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              title: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                decoration: BoxDecoration(
                  color: jaUtilizado
                      ? Colors.red.shade700
                      : Colors.green.shade700,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      jaUtilizado
                          ? Icons.cancel_rounded
                          : Icons.check_circle_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        jaUtilizado
                            ? (entrega
                                  ? 'Entrega já confirmada'
                                  : 'Produto já utilizado')
                            : (entrega
                                  ? 'Pedido pronto para entrega'
                                  : 'Produto disponível'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              content: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (fotoUrl.isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Image.network(
                            fotoUrl,
                            width: 150,
                            height: 150,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) {
                              return _placeholderProduto();
                            },
                          ),
                        )
                      else
                        _placeholderProduto(),

                      const SizedBox(height: 16),

                      Text(
                        nomeProduto,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),

                      const SizedBox(height: 14),

                      _linhaInformacao(
                        icone: Icons.person_outline_rounded,
                        titulo: 'Cliente',
                        valor: nomeCliente,
                      ),

                      const SizedBox(height: 10),

                      _linhaInformacao(
                        icone: Icons.storefront_outlined,
                        titulo: 'Estabelecimento',
                        valor: nomeLoja,
                      ),

                      if (entrega) ...[
                        const SizedBox(height: 10),
                        _linhaInformacao(
                          icone: Icons.location_on_outlined,
                          titulo: 'Endereço de entrega',
                          valor: _textoCampo(produto, ['endereco']),
                        ),
                        const SizedBox(height: 10),
                        _linhaInformacao(
                          icone: Icons.shopping_bag_outlined,
                          titulo: 'Itens',
                          valor: _textoCampo(produto, ['itens_resumo']),
                        ),
                        const SizedBox(height: 10),
                        _linhaInformacao(
                          icone: Icons.payments_outlined,
                          titulo: 'Pagamento',
                          valor:
                              (produto['mensagem_pagamento'] ??
                                      'Consulte a situação do pagamento.')
                                  .toString(),
                        ),
                      ],

                      if (observacao.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.priority_high_rounded,
                                color: Colors.red.shade700,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Observação',
                                      style: TextStyle(
                                        color: Colors.red.shade700,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      observacao,
                                      style: TextStyle(
                                        color: Colors.red.shade800,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      if (jaUtilizado) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            'Este produto não pode ser entregue novamente.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  child: jaUtilizado
                      ? Center(
                          child: SizedBox(
                            height: 48,
                            child: ElevatedButton.icon(
                              onPressed: confirmandoRetirada
                                  ? null
                                  : () => Navigator.pop(dialogContext, false),
                              icon: const Icon(Icons.close_rounded, size: 20),
                              label: const Text(
                                'Fechar',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade600,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 26,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 52,
                                    child: ElevatedButton.icon(
                                      onPressed: confirmandoRetirada
                                          ? null
                                          : () async {
                                              setDialogState(
                                                () =>
                                                    confirmandoRetirada = true,
                                              );
                                              final sucesso =
                                                  await _atualizarControleBar(
                                                    produto: produto,
                                                    situacao: 'ENTREGUE',
                                                    dialogContext:
                                                        dialogContext,
                                                  );
                                              if (dialogContext.mounted &&
                                                  !sucesso) {
                                                setDialogState(
                                                  () => confirmandoRetirada =
                                                      false,
                                                );
                                              }
                                            },
                                      icon: confirmandoRetirada
                                          ? const SizedBox(
                                              width: 19,
                                              height: 19,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Icon(
                                              Icons
                                                  .check_circle_outline_rounded,
                                            ),
                                      label: Text(
                                        confirmandoRetirada
                                            ? 'Entregando...'
                                            : (entrega
                                                  ? 'Confirmar entrega'
                                                  : 'Entregar'),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green.shade700,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: SizedBox(
                                    height: 52,
                                    child: ElevatedButton.icon(
                                      onPressed: confirmandoRetirada || entrega
                                          ? null
                                          : () async {
                                              final dados =
                                                  await _pedirDadosDeProducao();
                                              if (dados == null ||
                                                  !dialogContext.mounted) {
                                                return;
                                              }
                                              setDialogState(
                                                () =>
                                                    confirmandoRetirada = true,
                                              );
                                              final sucesso =
                                                  await _atualizarControleBar(
                                                    produto: produto,
                                                    situacao: 'EM_PRODUCAO',
                                                    nrMesa: dados['nrMesa'],
                                                    observacao:
                                                        dados['observacao'],
                                                    dialogContext:
                                                        dialogContext,
                                                  );
                                              if (dialogContext.mounted &&
                                                  !sucesso) {
                                                setDialogState(
                                                  () => confirmandoRetirada =
                                                      false,
                                                );
                                              }
                                            },
                                      icon: const Icon(
                                        Icons.restaurant_rounded,
                                      ),
                                      label: Text(
                                        entrega ? 'Não aplicável' : 'Preparar',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.orange.shade700,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 46,
                              child: ElevatedButton.icon(
                                onPressed: confirmandoRetirada
                                    ? null
                                    : () => Navigator.pop(dialogContext, false),
                                icon: const Icon(
                                  Icons.cancel_rounded,
                                  size: 20,
                                ),
                                label: const Text(
                                  'Cancelar',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red.shade600,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 26,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted) return;

    if (resultado != true) {
      await _prepararNovaLeitura();
    }
  }

  Future<Map<String, String>?> _pedirDadosDeProducao() async {
    final mesaController = TextEditingController();
    final observacaoController = TextEditingController();
    final resultado = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Enviar para preparação'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: mesaController,
              maxLength: 50,
              decoration: const InputDecoration(
                labelText: 'Número da mesa (opcional)',
                prefixIcon: Icon(Icons.table_restaurant_rounded),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: observacaoController,
              maxLength: 255,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Observação (opcional)',
                alignLabelWithHint: true,
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(dialogContext, {
              'nrMesa': mesaController.text.trim(),
              'observacao': observacaoController.text.trim(),
            }),
            icon: const Icon(Icons.restaurant_rounded),
            label: const Text('Preparar'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
    mesaController.dispose();
    observacaoController.dispose();
    return resultado;
  }

  Future<bool> _atualizarControleBar({
    required Map<String, dynamic> produto,
    required String situacao,
    String? nrMesa,
    String? observacao,
    required BuildContext dialogContext,
  }) async {
    try {
      final entrega =
          (produto['tipo_operacao'] ?? '').toString().toUpperCase() ==
          'DELIVERY';
      if (entrega) {
        final token = (produto['qrcode_token'] ?? '').toString().trim();
        if (token.isEmpty) throw Exception('QR Code de entrega inválido.');
        final resultado = await ApiService.confirmarRetiradaPorToken(
          token: token,
        );
        if (!mounted || !dialogContext.mounted) return false;
        Navigator.pop(dialogContext, true);
        await tocarOk();
        await vibrarSucesso();
        if (!mounted) return false;
        await _mostrarResultado(
          sucesso: true,
          titulo: 'Entrega confirmada',
          mensagem: (resultado['msg'] ?? 'Entrega confirmada.').toString(),
          fecharAutomaticamente: const Duration(seconds: 2),
        );
        await _prepararNovaLeitura();
        return true;
      }
      final itvendaId = int.tryParse('${produto['itvenda_id'] ?? ''}');
      if (itvendaId == null) {
        throw Exception('Produto inválido para controle de preparação.');
      }
      await ApiService.atualizarControleBar(
        itvendaId: itvendaId,
        situacao: situacao,
        nrMesa: nrMesa,
        observacao: observacao,
      );

      if (!mounted || !dialogContext.mounted) return false;

      Navigator.pop(dialogContext, true);

      await tocarOk();
      await vibrarSucesso();

      if (!mounted) return false;

      final emProducao = situacao == 'EM_PRODUCAO';
      await _mostrarResultado(
        sucesso: true,
        titulo: emProducao ? '' : 'Produto entregue',
        mensagem: emProducao
            ? 'O produto foi enviado para a preparação.'
            : null,
        tamanhoMensagem: emProducao ? 17 : 15,
        corSucesso: emProducao ? Colors.orange.shade700 : null,
        fecharAutomaticamente: const Duration(seconds: 1),
      );

      await _prepararNovaLeitura();

      return true;
    } catch (e) {
      if (!mounted) return false;

      final mensagem = _mensagemErro(e);
      final jaUtilizado =
          mensagem.toLowerCase().contains('já foi utilizado') ||
          mensagem.toLowerCase().contains('ja foi utilizado') ||
          mensagem.toLowerCase().contains('já utilizado') ||
          mensagem.toLowerCase().contains('ja utilizado') ||
          mensagem.toLowerCase().contains('já foi entregue') ||
          mensagem.toLowerCase().contains('ja foi entregue');

      unawaited(_ignorarFalha(tocarErro()));
      unawaited(_ignorarFalha(vibrarErro()));

      if (!mounted || !dialogContext.mounted) return false;

      Navigator.pop(dialogContext, true);

      await _mostrarResultado(
        sucesso: false,
        titulo: jaUtilizado
            ? 'Produto já utilizado'
            : 'Não foi possível atualizar o produto',
        mensagem: mensagem,
      );

      await _prepararNovaLeitura();

      return true;
    }
  }

  Widget _placeholderProduto() {
    return Container(
      width: 150,
      height: 150,
      decoration: BoxDecoration(
        color: ClubbarColors.primaria.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Icon(
        Icons.local_bar_rounded,
        size: 72,
        color: ClubbarColors.primariaEscuro,
      ),
    );
  }

  Widget _linhaInformacao({
    required IconData icone,
    required String titulo,
    required String valor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              color: ClubbarColors.primaria.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icone, color: Colors.black87, size: 21),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  valor,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _areaLeitura() {
    return Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _scannerController,
          onDetect: (capture) {
            if (processando) return;
            if (capture.barcodes.isEmpty) return;

            final raw = capture.barcodes.first.rawValue;

            if (raw == null || raw.trim().isEmpty) return;

            _processarQr(raw);
          },
        ),

        Container(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              radius: 0.75,
              colors: [
                Colors.transparent,
                Colors.black.withValues(alpha: 0.58),
              ],
              stops: const [0.55, 1],
            ),
          ),
        ),

        Center(
          child: Container(
            width: 270,
            height: 270,
            decoration: BoxDecoration(
              border: Border.all(color: ClubbarColors.primaria, width: 4),
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),

        Positioned(
          top: 20,
          right: 20,
          child: ValueListenableBuilder<MobileScannerState>(
            valueListenable: _scannerController,
            builder: (context, state, _) {
              if (state.torchState == TorchState.unavailable) {
                return const SizedBox.shrink();
              }

              final lanternaLigada = state.torchState == TorchState.on;
              return Material(
                color: lanternaLigada
                    ? ClubbarColors.primaria
                    : Colors.black.withValues(alpha: 0.72),
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: lanternaLigada
                      ? 'Desligar lanterna'
                      : 'Ligar lanterna',
                  color: lanternaLigada ? Colors.black : Colors.white,
                  icon: Icon(
                    lanternaLigada
                        ? Icons.flashlight_on_rounded
                        : Icons.flashlight_off_rounded,
                  ),
                  onPressed: processando
                      ? null
                      : () => _scannerController.toggleTorch(),
                ),
              );
            },
          ),
        ),

        Positioned(
          left: 24,
          right: 24,
          bottom: 34,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              processando
                  ? 'Consultando produto...'
                  : 'Centralize o QR Code dentro da moldura',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),

        if (processando)
          Container(
            color: Colors.black.withValues(alpha: 0.28),
            alignment: Alignment.center,
            child: const CircularProgressIndicator(
              color: ClubbarColors.primaria,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,

      appBar: AppBar(
        title: const Text(
          'Leitor de produto',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Fechar câmera',
            icon: const Icon(Icons.close_rounded),
            onPressed: processando ? null : () => Navigator.maybePop(context),
          ),
        ],
      ),

      body: _areaLeitura(),
    );
  }
}
