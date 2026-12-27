import 'dart:convert';

import 'api_service.dart';
import 'cargo_operacional.dart';
import 'storage_service.dart';

class AuthException implements Exception {
  final String message;

  const AuthException(this.message);

  @override
  String toString() => message;
}

class AuthService {
  static Future<String> solicitarRecuperacao(String email) async {
    try {
      final response = await ApiService.post('/auth/esqueci-senha-user', {
        'email': email.trim().toLowerCase(),
      });
      final data = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
      if (response.statusCode != 200) {
        throw AuthException(
          data is Map && data['detail'] != null
              ? data['detail'].toString()
              : 'Não foi possível solicitar a recuperação.',
        );
      }
      return data is Map && data['message'] != null
          ? data['message'].toString()
          : 'Código de recuperação enviado.';
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Não foi possível conectar ao servidor. Tente novamente.',
      );
    }
  }

  static Future<String> redefinirSenha({
    required String email,
    required String codigo,
    required String novaSenha,
  }) async {
    try {
      final response = await ApiService.post('/auth/redefinir-senha-user', {
        'email': email.trim().toLowerCase(),
        'codigo': codigo.trim(),
        'nova_senha': novaSenha,
      });
      final data = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
      if (response.statusCode != 200) {
        throw AuthException(
          data is Map && data['detail'] != null
              ? data['detail'].toString()
              : 'Não foi possível redefinir a senha.',
        );
      }
      return data is Map && data['message'] != null
          ? data['message'].toString()
          : 'Senha redefinida com sucesso.';
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Não foi possível conectar ao servidor. Tente novamente.',
      );
    }
  }

  static Future<void> login(
    String identificacao,
    String senha, {
    required CargoOperacional cargoSelecionado,
  }) async {
    try {
      final acesso = identificacao.trim().toLowerCase();
      final response = await ApiService.post('/auth/loginuser', {
        if (acesso.contains('@')) 'email': acesso else 'identificacao': acesso,
        'senha': senha,
      }, limparSessaoAo401: false);

      if (response.statusCode == 401 || response.statusCode == 422) {
        throw const AuthException('Identificação ou senha inválida.');
      }

      if (response.statusCode == 403) {
        throw const AuthException(
          'Este usuário está inativo. Entre em contato com o responsável.',
        );
      }

      if (response.statusCode != 200) {
        throw const AuthException(
          'Não foi possível realizar o login. Tente novamente.',
        );
      }

      final data = jsonDecode(response.body);

      final token = data['access_token'];
      final lojaId = data['loja_id'];
      final usuarioId = data['usuario_id'];
      final organizacaoId = data['organizacao_id'];
      final cargo = data['dscargo']?.toString() ?? '';

      if (token == null || token.toString().isEmpty) {
        throw const AuthException(
          'Não foi possível concluir o login. Tente novamente.',
        );
      }

      final cargoCadastrado = CargoOperacional.deTexto(cargo);
      if (cargoCadastrado == null) {
        final cargosPermitidos = CargoOperacional.values
            .map((cargo) => cargo.nome)
            .join(', ');
        throw AuthException(
          'Este aplicativo é exclusivo para os cargos $cargosPermitidos.',
        );
      }
      if (cargoCadastrado != cargoSelecionado) {
        throw AuthException(
          'Você possui cadastro de ${cargoCadastrado.nome} e escolheu ${cargoSelecionado.nome}.',
        );
      }

      await StorageService.saveToken(token.toString());

      if (lojaId != null) {
        await StorageService.saveLojaId(lojaId);
      } else {
        await StorageService.clearLojaId();
      }

      if (usuarioId != null) {
        await StorageService.saveUsuarioId(usuarioId);
        await StorageService.saveNomeUsuario(
          data['nmusuario']?.toString() ?? '',
        );
      }

      if (organizacaoId != null) {
        await StorageService.saveOrganizacaoId(organizacaoId);
        await StorageService.saveNomeOrganizacao(
          data['nmorganizacao']?.toString() ?? '',
        );
      }

      await StorageService.saveCargo(cargo);
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Não foi possível conectar ao servidor. Tente novamente.',
      );
    }
  }
}
