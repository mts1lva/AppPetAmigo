import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/banco/daos/config_dao.dart';
import '../../../../core/banco/database.dart';
import '../../../../core/sync/fila_sync.dart';
import '../../../../core/sync/motor_sync.dart';
import '../../../../core/sync/remoto_sync.dart';
import '../../../../core/sync/wifi.dart';
import '../../../../core/sync/receber_copia_remota.dart';
import '../../../../core/sync/registros_locais_sync.dart';
import '../../../../core/sync/trava_sync.dart';

/// Abstração da autenticação usada na cópia remota (P5-3.2), injetável nos
/// testes sem depender do Firebase nativo.
abstract interface class AutenticacaoCopia {
  String? get emailAtual;
  String? get uidAtual;

  /// Cria a conta com e-mail e senha; se o e-mail já existir, faz login.
  Future<String> entrarOuCriarConta(String email, String senha);

  /// Confirma uma conta existente, sem criar outra durante a exclusão.
  Future<String> confirmarAcesso(String email, String senha);

  Future<void> sair();

  Future<void> apagarContaAtual();
}

/// Implementação real sobre `firebase_auth`.
final class AutenticacaoCopiaFirebase implements AutenticacaoCopia {
  AutenticacaoCopiaFirebase({this._auth});

  final FirebaseAuth? _auth;

  FirebaseAuth get _instancia => _auth ?? FirebaseAuth.instance;

  @override
  String? get emailAtual => _auth == null && Firebase.apps.isEmpty ? null : _instancia.currentUser?.email;

  @override
  String? get uidAtual => _auth == null && Firebase.apps.isEmpty ? null : _instancia.currentUser?.uid;

  @override
  Future<String> entrarOuCriarConta(String email, String senha) async {
    try {
      final cred = await _instancia.createUserWithEmailAndPassword(email: email, password: senha);
      final uid = cred.user?.uid;
      if (uid == null) throw StateError('Autenticação sem uid.');
      return uid;
    } on FirebaseAuthException catch (e) {
      if (e.code != 'email-already-in-use') rethrow;
      final cred = await _instancia.signInWithEmailAndPassword(email: email, password: senha);
      final uid = cred.user?.uid;
      if (uid == null) throw StateError('Autenticação sem uid.');
      return uid;
    }
  }

  @override
  Future<void> sair() => _instancia.signOut();

  @override
  Future<String> confirmarAcesso(String email, String senha) async {
    final cred = await _instancia.signInWithEmailAndPassword(email: email, password: senha);
    final uid = cred.user?.uid;
    if (uid == null) throw StateError('Autenticação sem uid.');
    return uid;
  }

  @override
  Future<void> apagarContaAtual() async {
    final usuario = _instancia.currentUser;
    if (usuario == null) {
      throw StateError('Confirme a conta para concluir a exclusão.');
    }
    await usuario.delete();
  }
}

/// Resultado da tentativa de ativar a cópia remota na tela 15.
enum ResultadoAtivacaoCopia { ativada, semWifi, credenciaisInvalidas, erro }

/// Orquestra ativação, primeiro envio/restauração e desativação da cópia remota
/// (`pacote-5` → Tela 15; P5-3.2).
final class ServicoCopiaRemota {
  ServicoCopiaRemota({
    required this._banco,
    required this._auth,
    required this._remoto,
    required this._wifi,
    required this._motor,
    this._reagendarTodos,
    this._recebimento,
    TravaSync? trava,
    DateTime Function()? agora,
  }) : _agora = agora ?? DateTime.now,
       _trava = trava ?? TravaSync();

  final BancoLocal _banco;
  final AutenticacaoCopia _auth;
  final RemotoSync _remoto;
  final VerificadorWifi _wifi;
  final MotorSync _motor;
  final Future<void> Function()? _reagendarTodos;
  final DateTime Function() _agora;
  final ReceberCopiaRemota? _recebimento;
  final TravaSync _trava;

  static const _tabelasSincronizaveis = [
    ColecoesSync.pets,
    ColecoesSync.alimentos,
    ColecoesSync.refeicoes,
    ColecoesSync.extras,
    ColecoesSync.atividades,
    ColecoesSync.lembretes,
    ColecoesSync.pesagens,
    ColecoesSync.referencias,
  ];

  /// Ativa a cópia remota com e-mail e senha (somente por Wi-Fi; a senha nunca
  /// é gravada).
  Future<ResultadoAtivacaoCopia> ativar({required String email, required String senha}) =>
      _trava.executar(() => _ativar(email: email, senha: senha));

  Future<ResultadoAtivacaoCopia> _ativar({required String email, required String senha}) async {
    if (await _banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente) == 'true') {
      return ResultadoAtivacaoCopia.erro;
    }
    if (!await _wifi.estaNoWifi()) {
      return ResultadoAtivacaoCopia.semWifi;
    }

    await _remoto.ligarRede();
    String uid;
    try {
      uid = await _auth.entrarOuCriarConta(email.trim(), senha);
    } on FirebaseAuthException catch (e) {
      await _remoto.desligarRede();
      if (e.code == 'wrong-password' ||
          e.code == 'invalid-credential' ||
          e.code == 'invalid-email' ||
          e.code == 'weak-password') {
        return ResultadoAtivacaoCopia.credenciaisInvalidas;
      }
      return ResultadoAtivacaoCopia.erro;
    } catch (_) {
      await _remoto.desligarRede();
      return ResultadoAtivacaoCopia.erro;
    }

    final agora = _agora();
    var temDadosLocais = false;
    var exclusaoRemotaPendente = false;

    try {
      await _banco.transaction(() async {
        await _banco.configDao.gravar(ChavesConfig.uid, uid);
        await _banco.configDao.gravar(ChavesConfig.copiaRemotaAtiva, 'true');
        final disp = await _banco.configDao.ler(ChavesConfig.dispositivoId);
        if (disp == null || disp.isEmpty) {
          await _banco.configDao.gravar(ChavesConfig.dispositivoId, const Uuid().v4());
        }
        exclusaoRemotaPendente = await _banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente) == 'true';

        final pets = await _banco.select(_banco.pets).get();
        temDadosLocais = pets.isNotEmpty;

        if (temDadosLocais) {
          // Primeiro envio: enfileira todos os registros existentes de todos os pets.
          for (final tabela in _tabelasSincronizaveis) {
            final linhas = await _banco.customSelect('SELECT id, excluido FROM $tabela').get();
            for (final linha in linhas) {
              final id = linha.read<String>('id');
              final excluido = linha.read<int>('excluido') != 0;
              await _banco.customStatement('UPDATE $tabela SET estado_sync = ? WHERE id = ?', [
                EstadoSync.pendente.name,
                id,
              ]);
              await _banco
                  .into(_banco.itensFilaSync)
                  .insert(
                    ItensFilaSyncCompanion.insert(
                      tabela: tabela,
                      registroId: id,
                      operacao: excluido ? OperacaoSync.excluir.name : OperacaoSync.upsert.name,
                      criadoEm: agora,
                    ),
                  );
            }
          }
        }
      });
    } finally {
      await _remoto.desligarRede();
    }

    if (temDadosLocais) {
      await _motor.executarEnvio();
    }
    if (!exclusaoRemotaPendente) {
      await (_recebimento ??
              ReceberCopiaRemota(
                banco: _banco,
                remoto: _remoto,
                wifi: _wifi,
                registros: RegistrosLocaisSync(_banco),
                reagendarTodos: _reagendarTodos,
                agora: _agora,
              ))
          .executar();
    }

    return ResultadoAtivacaoCopia.ativada;
  }

  /// Desativa a cópia remota preservando todos os dados locais (P-09).
  Future<void> desativar() => _trava.executar(_desativar);
  Future<void> _desativar() async {
    try {
      await _auth.sair();
    } catch (_) {
      // Mesmo offline, desativar localmente sempre funciona.
    }
    await _banco.transaction(() async {
      await _banco.delete(_banco.itensFilaSync).go();
      for (final tabela in _tabelasSincronizaveis) {
        await _banco.customStatement('UPDATE $tabela SET estado_sync = ?', [EstadoSync.local.name]);
      }
      await _banco.configDao.gravar(ChavesConfig.copiaRemotaAtiva, 'false');
    });
  }
}
