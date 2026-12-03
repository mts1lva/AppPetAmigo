import 'package:drift/drift.dart';

import '../banco/daos/config_dao.dart';
import '../banco/database.dart';
import 'dados_conflito_sync.dart';
import 'fila_sync.dart';
import 'registros_locais_sync.dart';
import 'remoto_sync.dart';
import 'wifi.dart';

/// Baixa antes de abrir a transação. Só avança a confirmação depois de aplicar
/// todas as coleções, preservando alterações locais e conflitos entre aparelhos.
final class ReceberCopiaRemota {
  ReceberCopiaRemota({
    required this.banco,
    required this.remoto,
    required this.wifi,
    required this.registros,
    this.reagendarTodos,
    DateTime Function()? agora,
  }) : agora = agora ?? DateTime.now;
  final BancoLocal banco;
  final RemotoSync remoto;
  final VerificadorWifi wifi;
  final RegistrosLocaisSync registros;
  final Future<void> Function()? reagendarTodos;
  final DateTime Function() agora;

  Future<void> executar() async {
    final uid = await banco.configDao.ler(ChavesConfig.uid);
    if (uid == null ||
        await banco.configDao.ler(ChavesConfig.copiaRemotaAtiva) != 'true' ||
        await banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente) == 'true' ||
        !await wifi.estaNoWifi()) {
      return;
    }
    final documentos = <DocumentoRemoto>[];
    await remoto.ligarRede();
    try {
      for (final colecao in ColecoesSync.todas) {
        if (!await wifi.estaNoWifi()) throw StateError('Wi-Fi desconectado.');
        documentos.addAll(await remoto.buscarAlterados(uid, colecao));
      }
      if (!await wifi.estaNoWifi()) throw StateError('Wi-Fi desconectado.');
      try {
        await banco.transaction(() async {
          for (final doc in documentos) {
            if (!ColecoesSync.todas.contains(doc.colecao)) {
              throw const FormatException('Coleção remota inválida.');
            }
            if (doc.colecao == ColecoesSync.fotos) {
              final conflito =
                  await (banco.select(banco.conflitos)
                        ..where((c) => c.tabela.equals(ColecoesSync.pets) & c.registroId.equals(doc.id)))
                      .getSingleOrNull();
              if (conflito == null) await registros.aplicar(doc);
              continue;
            }
            final local = await banco
                .customSelect(
                  'SELECT * FROM ${doc.colecao} WHERE id = ?',
                  variables: [Variable.withString(doc.id)],
                )
                .getSingleOrNull();
            final versaoConfirmada = local?.readNullable<int>('versao_remota') ?? 0;
            if (!doc.excluido && doc.versao <= versaoConfirmada) continue;
            final estado = local?.read<String>('estado_sync');
            final alterado =
                estado == EstadoSync.pendente.name ||
                estado == EstadoSync.falha.name ||
                estado == EstadoSync.conflito.name;
            if (!doc.excluido && local != null && alterado) {
              await banco
                  .into(banco.conflitos)
                  .insertOnConflictUpdate(
                    ConflitosCompanion.insert(
                      tabela: doc.colecao,
                      registroId: doc.id,
                      dadosRemotos: codificarConflito(doc),
                      detectadoEm: agora(),
                    ),
                  );
              await banco.customStatement('UPDATE ${doc.colecao} SET estado_sync = ? WHERE id = ?', [
                EstadoSync.conflito.name,
                doc.id,
              ]);
            } else {
              await registros.aplicar(doc);
              await (banco.delete(
                banco.conflitos,
              )..where((c) => c.tabela.equals(doc.colecao) & c.registroId.equals(doc.id))).go();
            }
            await (banco.delete(
              banco.itensFilaSync,
            )..where((f) => f.tabela.equals(doc.colecao) & f.registroId.equals(doc.id))).go();
          }
          final atuais =
              await (banco.select(banco.pets)
                    ..where((p) => p.excluido.equals(false))
                    ..orderBy([(p) => OrderingTerm.asc(p.criadoEm), (p) => OrderingTerm.asc(p.id)]))
                  .get();
          final atual = await banco.configDao.ler(ChavesConfig.petAtualId);
          if (!atuais.any((p) => p.id == atual)) {
            await banco.configDao.gravar(ChavesConfig.petAtualId, atuais.firstOrNull?.id);
          }
          await banco.configDao.gravar(ChavesConfig.ultimoPull, agora().toIso8601String());
        });
      } catch (_) {
        await registros.desfazerFotos();
        rethrow;
      }
      await registros.confirmarFotos();
      if (reagendarTodos != null) await reagendarTodos!();
    } finally {
      await remoto.desligarRede();
    }
  }
}
