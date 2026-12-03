import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petamigo/core/banco/daos/config_dao.dart';
import 'package:petamigo/core/banco/database.dart';
import 'package:petamigo/core/sync/enviar_fotos.dart';
import 'package:petamigo/core/sync/fake_remoto.dart';
import 'package:petamigo/core/sync/fila_sync.dart';
import 'package:petamigo/core/sync/fila_sync_ativa.dart';
import 'package:petamigo/core/sync/motor_sync.dart';
import 'package:petamigo/core/sync/receber_copia_remota.dart';
import 'package:petamigo/core/sync/registros_locais_sync.dart';
import 'package:petamigo/core/sync/registro_mapeadores.dart';
import 'package:petamigo/core/sync/remoto_sync.dart';
import 'package:petamigo/core/sync/sincronizacao_continua.dart';
import 'package:petamigo/core/sync/wifi.dart';
import 'package:petamigo/features/atividades/domain/entidades/atividade.dart';
import 'package:petamigo/features/diario/domain/entidades/alimento.dart';
import 'package:petamigo/features/diario/domain/entidades/extra.dart';
import 'package:petamigo/features/diario/domain/entidades/refeicao.dart';
import 'package:petamigo/features/evolucao/domain/entidades/pesagem.dart';
import 'package:petamigo/features/evolucao/domain/entidades/referencia.dart';
import 'package:petamigo/features/lembretes/domain/entidades/lembrete.dart';
import 'package:petamigo/features/pets/data/fotos/fotos_pet_sync.dart';
import 'package:petamigo/features/pets/domain/entidades/foto_pet.dart';
import 'package:petamigo/features/privacidade/data/repositorios/resolucao_conflitos.dart';

import '../apoio/pets_falsos.dart';
import '../atividades/repositorios_p3_test.dart' show inserirPet;

final class WifiDeTeste implements VerificadorWifi {
  bool conectado = true;
  final mudancas = StreamController<bool>.broadcast();
  void mudar(bool valor) {
    conectado = valor;
    mudancas.add(valor);
  }

  @override
  Future<bool> estaNoWifi() async => conectado;
  @override
  Stream<bool> observarWifi() => mudancas.stream;
}

void main() {
  const uid = 'tutor-teste';
  final agora = DateTime(2026, 9, 30, 18);
  late BancoLocal banco;
  late FakeRemoto remoto;
  late WifiDeTeste wifi;
  late FotosFalsas fotos;
  late RegistroMapeadoresSync mapeadores;
  late RegistrosLocaisSync registros;
  late ReceberCopiaRemota receber;
  var reagendamentos = 0;
  DocumentoRemoto doc(
    String colecao,
    String id,
    Map<String, Object?> dados, {
    int versao = 1,
    bool excluido = false,
  }) => DocumentoRemoto(
    colecao: colecao,
    id: id,
    dados: dados,
    versao: versao,
    atualizadoEm: agora,
    dispositivoId: 'outro-aparelho',
    excluido: excluido,
  );
  void remotoDe(String colecao, String id, Object entidade, {int versao = 1}) =>
      remoto.gravarRemoto(
        uid,
        doc(
          colecao,
          id,
          mapeadores.porColecao(colecao)!.paraFirestore(entidade),
          versao: versao,
        ),
      );

  setUp(() async {
    banco = BancoLocal(NativeDatabase.memory());
    remoto = FakeRemoto(agora: () => agora);
    wifi = WifiDeTeste();
    fotos = FotosFalsas();
    mapeadores = RegistroMapeadoresSync();
    registros = RegistrosLocaisSync(
      banco,
      mapeadores: mapeadores,
      armazenamentoFotos: fotos,
    );
    reagendamentos = 0;
    receber = ReceberCopiaRemota(
      banco: banco,
      remoto: remoto,
      wifi: wifi,
      registros: registros,
      reagendarTodos: () async {
        reagendamentos++;
      },
      agora: () => agora,
    );
    await banco.configDao.gravar(ChavesConfig.uid, uid);
    await banco.configDao.gravar(ChavesConfig.copiaRemotaAtiva, 'true');
  });
  tearDown(() async {
    await wifi.mudancas.close();
    await banco.close();
  });

  test(
    'restauração atualiza uma lista que já está aberta na interface',
    () async {
      final nomes = <List<String>>[];
      final apareceu = Completer<void>();
      final assinatura = banco.select(banco.pets).watch().listen((pets) {
        nomes.add(pets.map((p) => p.nome).toList());
        if (pets.any((p) => p.nome == 'Luna') && !apareceu.isCompleted) {
          apareceu.complete();
        }
      });
      addTearDown(assinatura.cancel);
      await Future<void>.delayed(Duration.zero);
      remotoDe(ColecoesSync.pets, 'p1', luna());
      await receber.executar();
      await apareceu.future.timeout(const Duration(seconds: 3));
      expect(nomes.last, ['Luna']);
    },
  );

  test('restaura as nove coleções, escolhe o pet, guarda foto e reagenda sem criar fila', () async {
    remotoDe(ColecoesSync.pets, 'p1', luna());
    remotoDe(
      ColecoesSync.fotos,
      'p1',
      FotoPet(petId: 'p1', imagem: Uint8List.fromList([1, 2, 3])),
    );
    remotoDe(
      ColecoesSync.alimentos,
      'a1',
      const Alimento(
        id: 'a1',
        petId: 'p1',
        nome: 'Ração',
        densidadeKcalPor100g: 360,
        porcaoPadraoG: 30,
      ),
    );
    remotoDe(
      ColecoesSync.refeicoes,
      'r1',
      Refeicao(
        id: 'r1',
        petId: 'p1',
        alimentoId: 'a1',
        alimentoNome: 'Ração',
        densidadeKcalPor100g: 360,
        quantidadeG: 30,
        energiaKcal: 108,
        dataHora: agora,
      ),
    );
    remotoDe(
      ColecoesSync.extras,
      'e1',
      Extra(
        id: 'e1',
        petId: 'p1',
        descricao: 'Bifinho',
        energiaKcal: 12,
        dataHora: agora,
      ),
    );
    remotoDe(
      ColecoesSync.atividades,
      't1',
      Atividade(
        id: 't1',
        petId: 'p1',
        tipo: TipoAtividade.brincadeira,
        duracaoMin: 10,
        dataHora: agora,
      ),
    );
    remotoDe(
      ColecoesSync.lembretes,
      'l1',
      const Lembrete(
        id: 'l1',
        petId: 'p1',
        horaMinutos: 480,
        tipo: TipoLembrete.refeicao,
        ativo: true,
        notificacaoId: 999,
      ),
    );
    remotoDe(
      ColecoesSync.pesagens,
      'w1',
      Pesagem(
        id: 'w1',
        petId: 'p1',
        pesoKg: 5.4,
        dataHora: agora,
        conferida: true,
      ),
    );
    remotoDe(
      ColecoesSync.referencias,
      'f1',
      Referencia(
        id: 'f1',
        petId: 'p1',
        ecc: 7,
        origem: OrigemReferencia.veterinario,
        data: agora,
      ),
    );
    await receber.executar();
    expect((await banco.select(banco.pets).get()).single.nome, 'Luna');
    expect(await banco.configDao.ler(ChavesConfig.petAtualId), 'p1');
    expect((await banco.select(banco.refeicoes).get()).single.dataHora, agora);
    expect(
      (await banco.select(banco.lembretes).get()).single.notificacaoId,
      isNot(999),
    );
    expect((await banco.select(banco.pesagens).get()).single.conferida, isTrue);
    expect(
      (await banco.select(banco.extras).get()).single.descricao,
      'Bifinho',
    );
    expect(fotos.guardadas, hasLength(1));
    await receber.executar();
    expect(
      fotos.guardadas,
      hasLength(1),
      reason: 'a mesma foto não cria arquivos órfãos em cada ciclo',
    );
    expect(await banco.select(banco.itensFilaSync).get(), isEmpty);
    expect(reagendamentos, 2);
    expect(remoto.redeLigada, isFalse);
  });

  test(
    'recebimento inválido faz rollback, desliga a rede e permite repetir',
    () async {
      remotoDe(ColecoesSync.pets, 'p1', luna());
      remoto.gravarRemoto(
        uid,
        doc(ColecoesSync.pesagens, 'w1', {'petId': 'p1', 'pesoKg': 'inválido'}),
      );
      await expectLater(receber.executar(), throwsFormatException);
      expect(await banco.select(banco.pets).get(), isEmpty);
      expect(await banco.configDao.ler(ChavesConfig.ultimoPull), isNull);
      expect(remoto.redeLigada, isFalse);
      remotoDe(
        ColecoesSync.pesagens,
        'w1',
        Pesagem(id: 'w1', petId: 'p1', pesoKg: 5.4, dataHora: agora),
      );
      await receber.executar();
      expect(await banco.select(banco.pets).get(), hasLength(1));
    },
  );

  test('conflito preserva o local; usar a cópia aplica os campos e não apenas a versão', () async {
    await inserirPet(banco, 'p1', agora);
    await (banco.update(banco.pets)).write(
      const PetsCompanion(
        nome: Value('Nome local'),
        estadoSync: Value('pendente'),
      ),
    );
    remotoDe(ColecoesSync.pets, 'p1', luna(nome: 'Nome remoto'), versao: 2);
    await receber.executar();
    expect((await banco.select(banco.pets).get()).single.nome, 'Nome local');
    final resolver = ResolucaoConflitos(
      banco: banco,
      mapeadores: mapeadores,
      agora: () => agora,
    );
    final conflito = (await resolver.proximoConflito())!;
    await resolver.usarVersaoDaCopia(conflito);
    expect((await banco.select(banco.pets).get()).single.nome, 'Nome remoto');
    expect(await banco.select(banco.conflitos).get(), isEmpty);
  });

  test(
    'envia contratos camelCase e foto após o lote; sem Wi-Fi não envia',
    () async {
      await inserirPet(banco, 'p1', agora);
      fotos.arquivos['/privado/foto.jpg'] = Uint8List.fromList([4, 5, 6]);
      await (banco.update(banco.pets))
          .write(const PetsCompanion(fotoArquivo: Value('/privado/foto.jpg')));
      await FilaSyncAtiva(banco)
          .enfileirar(ColecoesSync.pets, 'p1', OperacaoSync.upsert);
      final motor = MotorSync(banco: banco, remoto: remoto, wifi: wifi);
      wifi.conectado = false;
      await motor.executarEnvio();
      expect(remoto.totalCommits, 0);
      wifi.conectado = true;
      await motor.executarEnvio();
      final enviado = remoto.lerRemoto(uid, ColecoesSync.pets, 'p1')!;
      expect(enviado.dados['idadeInformadaEm'], isA<Timestamp>());
      expect(enviado.dados['castrado'], isTrue);
      expect(enviado.dados, isNot(contains('foto_arquivo')));
      await EnviarFotos(
        banco: banco,
        remoto: remoto,
        wifi: wifi,
        fotos: FotosPetSync(fotos),
      ).executar();
      expect(
        remoto.lerRemoto(uid, ColecoesSync.fotos, 'p1')!.dados['imagem'],
        isA<Blob>(),
      );
      expect(remoto.redeLigada, isFalse);
    },
  );

  test(
    'fila retoma ao voltar ao Wi-Fi sem depender de abrir a tela de cópia',
    () async {
      wifi.conectado = false;
      final motor = MotorSync(banco: banco, remoto: remoto, wifi: wifi);
      final continua = SincronizacaoContinua(
        banco: banco,
        wifi: wifi,
        remoto: remoto,
        espera: Duration.zero,
        ciclo: () async {
          await motor.executarEnvio();
        },
      );
      continua.iniciar();
      try {
        await inserirPet(banco, 'p1', agora);
        await FilaSyncAtiva(banco)
            .enfileirar(ColecoesSync.pets, 'p1', OperacaoSync.upsert);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(remoto.totalCommits, 0);
        wifi.mudar(true);
        final limite = DateTime.now().add(const Duration(seconds: 3));
        while (remoto.totalCommits == 0 && DateTime.now().isBefore(limite)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(remoto.totalCommits, 1);
        expect(await banco.select(banco.itensFilaSync).get(), isEmpty);
      } finally {
        await continua.parar();
      }
    },
  );
}
