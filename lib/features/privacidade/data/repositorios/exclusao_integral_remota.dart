import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/banco/daos/config_dao.dart';
import '../../../../core/banco/database.dart';
import '../../../../core/sync/fila_sync.dart';
import '../../../../core/sync/remoto_sync.dart';
import '../../../../core/sync/wifi.dart';
import 'servico_copia_remota.dart';

/// Mensagens da tela 26 após exclusão integral (`pacote-5` → Exclusão integral).
const String mensagemRemocaoRemotaPendente =
    'Remoção da cópia remota pendente: será concluída no próximo Wi-Fi.';
const String mensagemRemocaoRemotaConcluida = 'Remoção da cópia remota concluída.';
const mensagemRemocaoRemotaReautenticar = 'Confirme sua conta para concluir a remoção da cópia remota.';
const chaveReautenticacaoExclusao = 'reautenticacaoExclusao';

/// Chave auxiliar em `config` para exibir a confirmação na tela 26 após
/// concluir a remoção remota.
const String chaveExclusaoRemotaConcluida = 'exclusaoRemotaConcluida';

/// Conclui a remoção da cópia remota e apaga a conta no Firebase Auth quando
/// houver Wi-Fi (RF17; P5-3.5).
final class ExclusaoIntegralRemota {
  ExclusaoIntegralRemota({
    required this._banco,
    required this._remoto,
    required this._auth,
    required this._wifi,
  });

  final BancoLocal _banco;
  final RemotoSync _remoto;
  final AutenticacaoCopia _auth;
  final VerificadorWifi _wifi;

  /// Executa a remoção remota se estiver pendente e houver Wi-Fi.
  /// Devolve `true` se concluiu agora.
  Future<bool> executarSePendente() async {
    final pendente = await _banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente) == 'true';
    if (!pendente) return false;

    final uid = await _banco.configDao.ler(ChavesConfig.uid) ?? _auth.uidAtual;
    if (uid == null || uid.isEmpty) {
      return false;
    }

    if (!await _wifi.estaNoWifi()) return false;
    if (_auth.uidAtual != uid) {
      await _banco.configDao.gravar(chaveReautenticacaoExclusao, 'true');
      return false;
    }
    if (await _banco.configDao.ler(chaveReautenticacaoExclusao) == 'true') {
      return false;
    }

    await _remoto.ligarRede();
    try {
      await _remoto.apagarTodosOsDados(uid, ColecoesSync.todas);
      await _auth.apagarContaAtual();
    } on FirebaseAuthException catch (erro) {
      if (erro.code != 'requires-recent-login') rethrow;
      await _banco.configDao.gravar(chaveReautenticacaoExclusao, 'true');
      return false;
    } finally {
      await _remoto.desligarRede();
    }

    await _banco.transaction(() async {
      await _banco.configDao.gravar(ChavesConfig.exclusaoRemotaPendente, 'false');
      await _banco.configDao.gravar(ChavesConfig.uid, null);
      await _banco.configDao.gravar(chaveExclusaoRemotaConcluida, 'true');
      await _banco.configDao.gravar(chaveReautenticacaoExclusao, null);
    });
    return true;
  }

  Future<bool> confirmarConta(String email, String senha) async {
    if (await _banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente) != 'true') {
      return true;
    }
    if (!await _wifi.estaNoWifi()) return false;
    final esperado = await _banco.configDao.ler(ChavesConfig.uid);
    if (esperado == null || esperado.isEmpty) {
      throw StateError('Conta da cópia não identificada.');
    }
    final recebido = await _auth.confirmarAcesso(email.trim(), senha);
    if (recebido != esperado) {
      await _auth.sair();
      throw StateError('Use a mesma conta da cópia que será removida.');
    }
    await _banco.configDao.gravar(chaveReautenticacaoExclusao, null);
    return executarSePendente();
  }
}
