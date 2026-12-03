import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petamigo/core/banco/daos/config_dao.dart';
import 'package:petamigo/core/banco/database.dart';
import 'package:petamigo/features/lembretes/domain/entidades/lembrete.dart';
import 'package:petamigo/features/lembretes/domain/repositorios/agendador_notificacoes.dart';
import 'package:petamigo/features/pets/domain/repositorios/fotos_pet.dart';
import 'package:petamigo/features/privacidade/data/repositorios/exclusao_integral_local.dart';
import 'package:petamigo/features/privacidade/data/repositorios/limpeza_local_pendente.dart';

final class _FotosFalsas implements ArmazenamentoFotos {
  final apagadas = <String>[];
  bool falhar = false;

  @override
  Future<void> apagar(String caminho) async {
    if (falhar) throw StateError('Armazenamento indisponível');
    apagadas.add(caminho);
  }

  @override
  Future<String> guardar(String origem, {required String petId}) async =>
      origem;

  @override
  Future<String> guardarBytes(
    Uint8List imagem, {
    required String petId,
  }) async => '/privado/$petId.jpg';

  @override
  Future<Uint8List?> ler(String caminho) async => null;
}

final class _AgendadorFalso implements AgendadorNotificacoes {
  int cancelouTodos = 0;
  bool falhar = false;

  @override
  Future<void> agendarDiario(
    Lembrete lembrete, {
    required String nomePet,
  }) async {}

  @override
  Future<void> cancelar(int notificacaoId) async {}

  @override
  Future<void> cancelarTodos() async {
    if (falhar) throw StateError('Alarmes indisponíveis');
    cancelouTodos++;
  }
}

void main() {
  final agora = DateTime(2026, 11, 29, 20);
  late BancoLocal banco;
  late _FotosFalsas fotos;
  late _AgendadorFalso agendador;
  late ExclusaoIntegralLocal exclusao;

  setUp(() async {
    banco = BancoLocal(NativeDatabase.memory());
    fotos = _FotosFalsas();
    agendador = _AgendadorFalso();
    exclusao = ExclusaoIntegralLocal(
      banco: banco,
      fotos: fotos,
      agendador: agendador,
    );

    await banco
        .into(banco.pets)
        .insert(
          PetsCompanion.insert(
            id: 'p1',
            criadoEm: agora,
            atualizadoEm: agora,
            nome: 'Luna',
            especie: 'gato',
            sexo: 'femea',
            idadeMeses: 72,
            idadeInformadaEm: agora,
            castrado: true,
            nivelAtividade: 'moderada',
            fotoArquivo: const Value('/privado/luna.jpg'),
          ),
        );
    await banco
        .into(banco.pesagens)
        .insert(
          PesagensCompanion.insert(
            id: 'w1',
            criadoEm: agora,
            atualizadoEm: agora,
            petId: 'p1',
            pesoKg: 5.4,
            dataHora: agora,
          ),
        );
    await banco
        .into(banco.itensFilaSync)
        .insert(
          ItensFilaSyncCompanion.insert(
            tabela: 'pets',
            registroId: 'p1',
            operacao: 'upsert',
            criadoEm: agora,
          ),
        );
    await banco
        .into(banco.conflitos)
        .insert(
          ConflitosCompanion.insert(
            tabela: 'pets',
            registroId: 'p1',
            dadosRemotos: '{}',
            detectadoEm: agora,
          ),
        );
    await banco.configDao.gravar(ChavesConfig.petAtualId, 'p1');
    await banco.configDao.gravar(
      ChavesConfig.sugestoesAdiadas,
      '{"s1":"2026-11-29"}',
    );
    await banco.configDao.gravar(ChavesConfig.dispositivoId, 'dev-1');
  });

  tearDown(() => banco.close());

  test('apaga tabelas, fila, conflitos, fotos e cancela lembretes mantendo config (cópia desligada)', () async {
    final remotaPendente = await exclusao.executar();

    expect(remotaPendente, isFalse);
    expect(await banco.select(banco.pets).get(), isEmpty);
    expect(await banco.select(banco.pesagens).get(), isEmpty);
    expect(await banco.select(banco.itensFilaSync).get(), isEmpty);
    expect(await banco.select(banco.conflitos).get(), isEmpty);

    expect(await banco.configDao.ler(ChavesConfig.petAtualId), isNull);
    expect(await banco.configDao.ler(ChavesConfig.sugestoesAdiadas), isNull);
    expect(await banco.configDao.ler(ChavesConfig.dispositivoId), 'dev-1');
    expect(
      await banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente),
      isNull,
    );

    expect(agendador.cancelouTodos, 1);
    expect(fotos.apagadas, ['/privado/luna.jpg']);
  });

  test('com cópia remota ativa, grava exclusaoRemotaPendente = true e desliga copiaRemotaAtiva', () async {
    await banco.configDao.gravar(ChavesConfig.copiaRemotaAtiva, 'true');
    await banco.configDao.gravar(ChavesConfig.uid, 'uid-1');

    final remotaPendente = await exclusao.executar();

    expect(remotaPendente, isTrue);
    expect(
      await banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente),
      'true',
    );
    expect(await banco.configDao.ler(ChavesConfig.copiaRemotaAtiva), 'false');
    expect(await banco.configDao.ler(ChavesConfig.uid), 'uid-1');
  });

  test('excluir também remove a cópia guardada depois de desativar a sincronização', () async {
    await banco.configDao.gravar(ChavesConfig.copiaRemotaAtiva, 'false');
    await banco.configDao.gravar(ChavesConfig.uid, 'uid-1');
    expect(await exclusao.executar(), isTrue);
    expect(
      await banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente),
      'true',
    );
    expect(await banco.configDao.ler(ChavesConfig.uid), 'uid-1');
  });

  test(
    'retoma a limpeza de fotos e alarmes mesmo depois de apagar o cadastro',
    () async {
      fotos.falhar = true;
      agendador.falhar = true;
      await exclusao.executar();
      expect(await banco.select(banco.pets).get(), isEmpty);
      expect(jsonDecode((await banco.configDao.ler(chaveFotosAExcluir))!), [
        '/privado/luna.jpg',
      ]);
      expect(await banco.configDao.ler(chaveCancelarLembretes), 'true');

      fotos.falhar = false;
      agendador.falhar = false;
      await LimpezaLocalPendente(banco, fotos, agendador).executar();
      expect(fotos.apagadas, ['/privado/luna.jpg']);
      expect(agendador.cancelouTodos, 1);
      expect(await banco.configDao.ler(chaveFotosAExcluir), isNull);
      expect(await banco.configDao.ler(chaveCancelarLembretes), isNull);
      await LimpezaLocalPendente(banco, fotos, agendador).executar();
      expect(agendador.cancelouTodos, 1);
    },
  );
}
