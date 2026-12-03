import 'package:flutter_test/flutter_test.dart';
import 'package:petamigo/core/sync/fake_remoto.dart';
import 'package:petamigo/core/sync/fila_sync.dart';
import 'package:petamigo/core/sync/registro_mapeadores.dart';
import 'package:petamigo/core/sync/remoto_sync.dart';

void main() {
  test('RegistroMapeadoresSync registra todas as 9 coleções dos 4 pacotes', () {
    final registro = RegistroMapeadoresSync();
    expect(registro.colecoes.toSet(), ColecoesSync.todas.toSet());

    for (final colecao in ColecoesSync.todas) {
      final mapeador = registro.porColecao(colecao);
      expect(mapeador, isNotNull, reason: 'faltou mapeador para $colecao');
      expect(mapeador!.colecao, colecao);
      expect(mapeador.nomeRegistro, isNotEmpty);
      expect(registro.nomeRegistroDe(colecao), mapeador.nomeRegistro);
    }
  });

  test('FakeRemoto suporta buscarAlterados, enviarDocumentoUnico e apagarTodosOsDados', () async {
    final remoto = FakeRemoto(agora: () => DateTime(2026, 11, 29, 20));
    await remoto.enviarDocumentoUnico(
      'uid-1',
      const EscritaLote(
        colecao: ColecoesSync.fotos,
        id: 'p1',
        dados: {'petId': 'p1'},
        versao: 1,
        dispositivoId: 'dev-1',
        excluido: false,
      ),
    );

    final todos = await remoto.buscarAlterados('uid-1', ColecoesSync.fotos);
    expect(todos, hasLength(1));
    expect(todos.single.id, 'p1');

    final recentes = await remoto.buscarAlterados(
      'uid-1',
      ColecoesSync.fotos,
      desde: DateTime(2026, 11, 29, 21),
    );
    expect(recentes, isEmpty);

    await remoto.apagarTodosOsDados('uid-1', ColecoesSync.todas);
    expect(await remoto.buscarAlterados('uid-1', ColecoesSync.fotos), isEmpty);
  });
}
