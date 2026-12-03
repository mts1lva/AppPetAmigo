import '../../../../core/banco/daos/config_dao.dart';
import '../../../../core/banco/database.dart';
import '../../../../core/sync/fila_sync.dart';
import '../../../../core/sync/remoto_sync.dart';
import '../../../../core/sync/wifi.dart';
import 'servico_copia_remota.dart';

/// Mensagens da tela 26 após exclusão integral (`pacote-5` → Exclusão integral).
const String mensagemRemocaoRemotaPendente =
    'Remoção da cópia remota pendente: será concluída no próximo Wi-Fi.';
const String mensagemRemocaoRemotaConcluida =
    'Remoção da cópia remota concluída.';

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
    final pendente =
        await _banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente) == 'true';
    if (!pendente) return false;

    final uid = await _banco.configDao.ler(ChavesConfig.uid) ?? _auth.uidAtual;
    if (uid == null || uid.isEmpty) {
      await _banco.configDao.gravar(ChavesConfig.exclusaoRemotaPendente, 'false');
      await _banco.configDao.gravar(chaveExclusaoRemotaConcluida, 'true');
      return true;
    }

    if (!await _wifi.estaNoWifi()) return false;

    await _remoto.ligarRede();
    try {
      await _remoto.apagarTodosOsDados(uid, ColecoesSync.todas);
      await _auth.apagarContaAtual();
    } finally {
      await _remoto.desligarRede();
    }

    await _banco.configDao.gravar(ChavesConfig.exclusaoRemotaPendente, 'false');
    await _banco.configDao.gravar(ChavesConfig.uid, null);
    await _banco.configDao.gravar(chaveExclusaoRemotaConcluida, 'true');
    return true;
  }
}
