import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petamigo/core/banco/daos/config_dao.dart';
import 'package:petamigo/core/banco/database.dart';
import 'package:petamigo/core/sync/fake_remoto.dart';
import 'package:petamigo/core/sync/fila_sync.dart';
import 'package:petamigo/core/sync/motor_sync.dart';
import 'package:petamigo/core/sync/registro_mapeadores.dart';
import 'package:petamigo/core/sync/remoto_sync.dart';
import 'package:petamigo/core/sync/wifi.dart';
import 'package:petamigo/features/privacidade/apresentacao/providers/estado_copia_provider.dart';
import 'package:petamigo/features/privacidade/data/repositorios/exclusao_integral_remota.dart';
import 'package:petamigo/features/privacidade/data/repositorios/resolucao_conflitos.dart';
import 'package:petamigo/features/privacidade/data/repositorios/servico_copia_remota.dart';
import 'package:petamigo/features/privacidade/domain/entidades/estado_copia.dart';

final class _WifiFalso implements VerificadorWifi {
  _WifiFalso({this.conectado = true});
  bool conectado;

  @override
  Future<bool> estaNoWifi() async => conectado;

  @override
  Stream<bool> observarWifi() => Stream.value(conectado);
}

final class _AuthFalsa implements AutenticacaoCopia {
  String? _email;
  String? _uid;
  int contasApagadas = 0;
  int saidas = 0;
  bool exigirSenhaRecente = false;

  @override
  String? get emailAtual => _email;

  @override
  String? get uidAtual => _uid;

  @override
  Future<String> entrarOuCriarConta(String email, String senha) async {
    _email = email;
    _uid = 'uid-teste-1';
    return _uid!;
  }

  @override
  Future<String> confirmarAcesso(String email, String senha) async {
    exigirSenhaRecente = false;
    _email = email;
    _uid = email == 'outra@pet.com' ? 'outra-conta' : 'uid-teste-1';
    return _uid!;
  }

  @override
  Future<void> sair() async {
    saidas++;
    _email = null;
    _uid = null;
  }

  @override
  Future<void> apagarContaAtual() async {
    if (exigirSenhaRecente) {
      throw FirebaseAuthException(code: 'requires-recent-login');
    }
    contasApagadas++;
    _email = null;
    _uid = null;
  }
}

void main() {
  final agora = DateTime(2026, 11, 29, 21, 30);
  late BancoLocal banco;
  late FakeRemoto remoto;
  late _WifiFalso wifi;
  late _AuthFalsa auth;
  late MotorSync motor;
  late ServicoCopiaRemota servico;

  setUp(() {
    banco = BancoLocal(NativeDatabase.memory());
    remoto = FakeRemoto(agora: () => agora);
    wifi = _WifiFalso(conectado: true);
    auth = _AuthFalsa();
    motor = MotorSync(banco: banco, remoto: remoto, wifi: wifi, agora: () => agora);
    servico = ServicoCopiaRemota(
      banco: banco,
      auth: auth,
      remoto: remoto,
      wifi: wifi,
      motor: motor,
      agora: () => agora,
    );
  });

  tearDown(() => banco.close());

  Future<void> inserirPet(String id, String nome) async {
    await banco
        .into(banco.pets)
        .insert(
          PetsCompanion.insert(
            id: id,
            criadoEm: agora,
            atualizadoEm: agora,
            nome: nome,
            especie: 'gato',
            sexo: 'femea',
            idadeMeses: 72,
            idadeInformadaEm: agora,
            castrado: true,
            nivelAtividade: 'moderada',
          ),
        );
  }

  group('ServicoCopiaRemota (P5-3.2)', () {
    test('sem Wi-Fi não ativa nem fala com o remoto', () async {
      wifi.conectado = false;
      final res = await servico.ativar(email: 'tutor@pet.com', senha: 'segredo');

      expect(res, ResultadoAtivacaoCopia.semWifi);
      expect(await banco.configDao.ler(ChavesConfig.copiaRemotaAtiva), isNull);
      expect(remoto.totalCommits, 0);
    });

    test('com Wi-Fi e dados locais: ativa, envia em lote e sincroniza', () async {
      await inserirPet('p1', 'Luna');

      final res = await servico.ativar(email: 'tutor@pet.com', senha: 'segredo');

      expect(res, ResultadoAtivacaoCopia.ativada);
      expect(await banco.configDao.ler(ChavesConfig.copiaRemotaAtiva), 'true');
      expect(await banco.configDao.ler(ChavesConfig.uid), 'uid-teste-1');
      expect(remoto.lerRemoto('uid-teste-1', ColecoesSync.pets, 'p1')?.dados['nome'], 'Luna');
      expect(await banco.select(banco.itensFilaSync).get(), isEmpty);
    });

    test('não troca a conta enquanto há exclusão remota pendente', () async {
      var reagendou = 0;
      final servicoComReagendar = ServicoCopiaRemota(
        banco: banco,
        auth: auth,
        remoto: remoto,
        wifi: wifi,
        motor: motor,
        reagendarTodos: () async => reagendou++,
        agora: () => agora,
      );
      await banco.configDao.gravar(ChavesConfig.exclusaoRemotaPendente, 'true');

      final res = await servicoComReagendar.ativar(email: 'tutor@pet.com', senha: 'segredo');

      expect(res, ResultadoAtivacaoCopia.erro);
      expect(reagendou, 0);
      expect(auth.uidAtual, isNull);
    });

    test('desativar limpa a fila, volta registros para local e preserva dados', () async {
      await inserirPet('p1', 'Luna');
      await servico.ativar(email: 'tutor@pet.com', senha: 'segredo');

      await servico.desativar();

      expect(auth.saidas, 1);
      expect(await banco.configDao.ler(ChavesConfig.copiaRemotaAtiva), 'false');
      final pet = await (banco.select(banco.pets)..where((p) => p.id.equals('p1'))).getSingle();
      expect(pet.nome, 'Luna');
      expect(pet.estadoSync, EstadoSync.local.name);
    });
  });

  group('calcularEstadoCopia (P5-3.3)', () {
    test('reflete desligada, pendente, falha, conflito e sincronizada', () async {
      expect(await calcularEstadoCopia(banco, agora: () => agora), const CopiaDesligada());

      await banco.configDao.gravar(ChavesConfig.copiaRemotaAtiva, 'true');
      expect(await calcularEstadoCopia(banco, agora: () => agora), CopiaSincronizada(agora));

      await banco
          .into(banco.itensFilaSync)
          .insert(
            ItensFilaSyncCompanion.insert(
              tabela: ColecoesSync.pets,
              registroId: 'p1',
              operacao: OperacaoSync.upsert.name,
              criadoEm: agora,
            ),
          );
      expect(await calcularEstadoCopia(banco, agora: () => agora), const CopiaPendente(1));

      await (banco.update(banco.itensFilaSync)).write(const ItensFilaSyncCompanion(tentativas: Value(1)));
      expect(await calcularEstadoCopia(banco, agora: () => agora), const CopiaComFalha());

      await banco
          .into(banco.conflitos)
          .insert(
            ConflitosCompanion.insert(
              tabela: ColecoesSync.pets,
              registroId: 'p1',
              dadosRemotos: '{}',
              detectadoEm: agora,
            ),
          );
      expect(await calcularEstadoCopia(banco, agora: () => agora), const CopiaComConflito(1));
    });
  });

  group('ResolucaoConflitos (P5-3.4)', () {
    test('manterVersaoLocal reenfileira e remove conflito; usarVersaoDaCopia sincroniza', () async {
      await inserirPet('p1', 'Luna local');
      await banco
          .into(banco.conflitos)
          .insert(
            ConflitosCompanion.insert(
              tabela: ColecoesSync.pets,
              registroId: 'p1',
              dadosRemotos: jsonEncode({
                'versao': 3,
                'excluido': false,
                'dados': {'nome': 'Luna cópia'},
              }),
              detectadoEm: agora,
            ),
          );

      final resolucao = ResolucaoConflitos(
        banco: banco,
        mapeadores: RegistroMapeadoresSync(relogio: () => agora),
        agora: () => agora,
      );

      final conflito = await resolucao.proximoConflito();
      expect(conflito, isNotNull);
      expect(conflito!.nomeRegistro, 'pet');
      expect(conflito.resumoLocal, contains('Luna local'));
      expect(conflito.resumoRemoto, contains('Luna cópia'));

      await resolucao.manterVersaoLocal(conflito);
      expect(await banco.select(banco.conflitos).get(), isEmpty);
      expect(await banco.select(banco.itensFilaSync).get(), hasLength(1));
      final p1 = await (banco.select(banco.pets)..where((p) => p.id.equals('p1'))).getSingle();
      expect(p1.versaoRemota, 3);
      expect(p1.estadoSync, EstadoSync.pendente.name);
    });
  });

  group('ExclusaoIntegralRemota (P5-3.5)', () {
    test('aguarda Wi-Fi; no Wi-Fi apaga remoto, apaga conta e marca concluída', () async {
      await auth.entrarOuCriarConta('tutor@pet.com', '123456');
      await banco.configDao.gravar(ChavesConfig.exclusaoRemotaPendente, 'true');
      await banco.configDao.gravar(ChavesConfig.uid, 'uid-teste-1');
      remoto.gravarRemoto(
        'uid-teste-1',
        DocumentoRemoto(
          colecao: ColecoesSync.pets,
          id: 'p1',
          dados: const {'nome': 'Luna'},
          versao: 1,
          atualizadoEm: agora,
          dispositivoId: 'dev-1',
          excluido: false,
        ),
      );

      final exclusaoRemota = ExclusaoIntegralRemota(banco: banco, remoto: remoto, auth: auth, wifi: wifi);

      wifi.conectado = false;
      expect(await exclusaoRemota.executarSePendente(), isFalse);
      expect(remoto.lerRemoto('uid-teste-1', ColecoesSync.pets, 'p1'), isNotNull);

      wifi.conectado = true;
      expect(await exclusaoRemota.executarSePendente(), isTrue);
      expect(remoto.lerRemoto('uid-teste-1', ColecoesSync.pets, 'p1'), isNull);
      expect(auth.contasApagadas, 1);
      expect(await banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente), 'false');
      expect(await banco.configDao.ler(chaveExclusaoRemotaConcluida), 'true');
      expect(remoto.redeLigada, isFalse);
    });

    test('login recente mantém a exclusão pendente até confirmar a mesma conta', () async {
      await auth.entrarOuCriarConta('tutor@pet.com', '123456');
      auth.exigirSenhaRecente = true;
      await banco.configDao.gravar(ChavesConfig.uid, 'uid-teste-1');
      await banco.configDao.gravar(ChavesConfig.exclusaoRemotaPendente, 'true');
      final exclusao = ExclusaoIntegralRemota(banco: banco, remoto: remoto, auth: auth, wifi: wifi);
      expect(await exclusao.executarSePendente(), isFalse);
      expect(await banco.configDao.ler(chaveReautenticacaoExclusao), 'true');
      expect(await banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente), 'true');
      expect(auth.contasApagadas, 0);
      expect(remoto.redeLigada, isFalse);
      await expectLater(exclusao.confirmarConta('outra@pet.com', '123456'), throwsStateError);
      expect(auth.contasApagadas, 0);
      expect(await banco.configDao.ler(ChavesConfig.uid), 'uid-teste-1');
      expect(await exclusao.confirmarConta('tutor@pet.com', '123456'), isTrue);
      expect(auth.contasApagadas, 1);
      expect(await banco.configDao.ler(chaveReautenticacaoExclusao), isNull);
      expect(await banco.configDao.ler(chaveExclusaoRemotaConcluida), 'true');
    });

    test('conta desconectada exige confirmação e não apaga a conta errada', () async {
      await banco.configDao.gravar(ChavesConfig.uid, 'uid-teste-1');
      await banco.configDao.gravar(ChavesConfig.exclusaoRemotaPendente, 'true');
      final exclusao = ExclusaoIntegralRemota(banco: banco, remoto: remoto, auth: auth, wifi: wifi);
      expect(await exclusao.executarSePendente(), isFalse);
      expect(auth.contasApagadas, 0);
      expect(await banco.configDao.ler(chaveReautenticacaoExclusao), 'true');
      wifi.conectado = false;
      expect(await exclusao.confirmarConta('tutor@pet.com', '123456'), isFalse);
      expect(auth.uidAtual, isNull);
      wifi.conectado = true;
      expect(await exclusao.confirmarConta('tutor@pet.com', '123456'), isTrue);
    });
  });
}
