import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:petamigo/core/banco/banco_provider.dart';
import 'package:petamigo/core/banco/daos/config_dao.dart';
import 'package:petamigo/core/banco/database.dart';
import 'package:petamigo/core/sync/enviar_fotos.dart';
import 'package:petamigo/core/sync/fila_sync.dart';
import 'package:petamigo/core/sync/fila_sync_ativa.dart';
import 'package:petamigo/core/sync/firebase_remoto.dart';
import 'package:petamigo/core/sync/motor_sync.dart';
import 'package:petamigo/core/sync/receber_copia_remota.dart';
import 'package:petamigo/core/sync/registros_locais_sync.dart';
import 'package:petamigo/core/sync/wifi.dart';
import 'package:petamigo/features/lembretes/apresentacao/providers/notificacoes_providers.dart';
import 'package:petamigo/features/pets/data/fotos/fotos_pet_sync.dart';
import 'package:petamigo/features/privacidade/data/repositorios/exclusao_integral_local.dart';
import 'package:petamigo/features/privacidade/data/repositorios/exclusao_integral_remota.dart';
import 'package:petamigo/features/privacidade/data/repositorios/servico_copia_remota.dart';
import 'package:petamigo/firebase_options.dart';

import '../test/apoio/lembretes_falsos.dart';
import '../test/apoio/pets_falsos.dart' show FotosFalsas;
import '../test/atividades/repositorios_p3_test.dart' show inserirPet;
import 'apoio_firebase.dart';

final class _Wifi implements VerificadorWifi {
  bool ligado = true;
  @override
  Future<bool> estaNoWifi() async => ligado;
  @override
  Stream<bool> observarWifi() => Stream.value(ligado);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
    }
    await usarEmuladores();
  });

  test('envio, restauração e exclusão integral usam somente Auth e Firestore dos emuladores', () async {
    await limparEmuladores();
    final uid = (await criarUsuarioDeTeste('conclusao-p3')).uid;
    final banco = BancoLocal(NativeDatabase.memory());
    final restaurado = BancoLocal(NativeDatabase.memory());
    addTearDown(banco.close);
    addTearDown(restaurado.close);
    final agora = DateTime(2026, 9, 30, 18);
    final wifi = _Wifi();
    final remoto = FirebaseRemoto();
    final fotos = FotosFalsas();
    final recebidas = FotosFalsas();
    final agendador = AgendadorFalso();
    final container = ProviderContainer(
      overrides: [
        bancoProvider.overrideWithValue(restaurado),
        agendadorNotificacoesProvider.overrideWithValue(agendador),
      ],
    );
    addTearDown(container.dispose);
    for (final db in [banco, restaurado]) {
      await db.configDao.gravar(ChavesConfig.uid, uid);
      await db.configDao.gravar(ChavesConfig.copiaRemotaAtiva, 'true');
    }
    await inserirPet(banco, 'p1', agora);
    fotos.arquivos['/privado/luna.jpg'] = Uint8List.fromList([1, 2, 3]);
    await (banco.update(banco.pets)).write(
      const PetsCompanion(
        nome: Value('Luna'),
        fotoArquivo: Value('/privado/luna.jpg'),
      ),
    );
    await banco
        .into(banco.atividades)
        .insert(
          AtividadesCompanion.insert(
            id: 'a1',
            petId: 'p1',
            criadoEm: agora,
            atualizadoEm: agora,
            tipo: 'brincadeira',
            duracaoMin: 10,
            dataHora: agora,
          ),
        );
    await banco
        .into(banco.lembretes)
        .insert(
          LembretesCompanion.insert(
            id: 'l1',
            petId: 'p1',
            criadoEm: agora,
            atualizadoEm: agora,
            hora: 480,
            tipo: 'refeicao',
            ativo: const Value(true),
            notificacaoId: 5,
          ),
        );
    final fila = FilaSyncAtiva(banco);
    for (final (tabela, id) in [
      (ColecoesSync.pets, 'p1'),
      (ColecoesSync.atividades, 'a1'),
      (ColecoesSync.lembretes, 'l1'),
    ]) {
      await fila.enfileirar(tabela, id, OperacaoSync.upsert);
    }
    final motor = MotorSync(banco: banco, remoto: remoto, wifi: wifi);
    wifi.ligado = false;
    expect((await motor.executarEnvio()).ignoradoSemWifi, isTrue);
    wifi.ligado = true;
    expect((await motor.executarEnvio()).itensSincronizados, 3);
    await EnviarFotos(
      banco: banco,
      remoto: remoto,
      wifi: wifi,
      fotos: FotosPetSync(fotos),
    ).executar();
    await remoto.ligarRede();
    final base = FirebaseFirestore.instance.collection('usuarios').doc(uid);
    final atividade = (await base.collection('atividades').doc('a1').get())
        .data()!;
    expect(atividade['petId'], 'p1');
    expect(atividade['dataHora'], isA<Timestamp>());
    expect(atividade.containsKey('pet_id'), isFalse);
    final lembrete = (await base.collection('lembretes').doc('l1').get())
        .data()!;
    expect(lembrete['hora'], 480);
    expect(lembrete.containsKey('notificacaoId'), isFalse);
    await remoto.desligarRede();

    final receber = ReceberCopiaRemota(
      banco: restaurado,
      remoto: remoto,
      wifi: wifi,
      registros: RegistrosLocaisSync(restaurado, armazenamentoFotos: recebidas),
      reagendarTodos: () => container.read(reagendarTodosProvider)(),
    );
    await receber.executar();
    expect(
      (await restaurado.select(restaurado.pets).get()).single.nome,
      'Luna',
    );
    expect(
      (await restaurado.select(restaurado.atividades).get()).single.duracaoMin,
      10,
    );
    expect(agendador.agendados.values.single.lembrete.petId, 'p1');
    expect(recebidas.guardadas, hasLength(1));
    expect(await restaurado.select(restaurado.itensFilaSync).get(), isEmpty);

    await AutenticacaoCopiaFirebase().sair();
    await restaurado.configDao.gravar(ChavesConfig.copiaRemotaAtiva, 'false');
    await ExclusaoIntegralLocal(
      banco: restaurado,
      fotos: recebidas,
      agendador: agendador,
    ).executar();
    expect(await restaurado.select(restaurado.pets).get(), isEmpty);
    expect(agendador.agendados, isEmpty);
    wifi.ligado = false;
    final exclusao = ExclusaoIntegralRemota(
      banco: restaurado,
      remoto: remoto,
      wifi: wifi,
      auth: AutenticacaoCopiaFirebase(),
    );
    expect(await exclusao.executarSePendente(), isFalse);
    wifi.ligado = true;
    expect(await exclusao.executarSePendente(), isFalse);
    expect(await restaurado.configDao.ler(chaveReautenticacaoExclusao), 'true');
    expect(
      await exclusao.confirmarConta(
        'teste.conclusao-p3@petamigo.invalid',
        'senha-teste-123456',
      ),
      isTrue,
    );
    expect(FirebaseAuth.instance.currentUser, isNull);
    expect(
      await restaurado.configDao.ler(ChavesConfig.exclusaoRemotaPendente),
      'false',
    );
  });
}
