import 'package:flutter/foundation.dart';

import '../../../../core/banco/daos/config_dao.dart';
import '../../../../core/banco/database.dart';
import '../../../lembretes/domain/repositorios/agendador_notificacoes.dart';
import '../../../pets/domain/repositorios/fotos_pet.dart';

/// Exclusão integral local (`dados-e-sync.md` → Exclusão integral; RF17; P5-1.2).
///
/// 1. Numa transação do drift, apaga todas as tabelas de domínio, a fila de
///    sincronização e os conflitos, preservando a tabela `config`.
/// 2. Limpa `petAtualId`, `sugestoesAdiadas` e `ultimoPull`; se a cópia remota
///    estava ativa, grava `exclusaoRemotaPendente = 'true'` e desliga
///    `copiaRemotaAtiva`.
/// 3. Cancela todos os lembretes agendados no aparelho (`cancelarTodos`).
/// 4. Apaga os arquivos locais das fotos dos pets.
final class ExclusaoIntegralLocal {
  ExclusaoIntegralLocal({
    required this._banco,
    required this._fotos,
    required this._agendador,
  });

  final BancoLocal _banco;
  final ArmazenamentoFotos _fotos;
  final AgendadorNotificacoes _agendador;

  /// Executa a exclusão integral local. Devolve `true` se ficou remoção remota
  /// pendente (a ser concluída no próximo Wi-Fi na P5-3.5).
  Future<bool> executar() async {
    final pets = await _banco.select(_banco.pets).get();
    final caminhosFotos = [
      for (final p in pets)
        if (p.fotoArquivo != null && p.fotoArquivo!.isNotEmpty) p.fotoArquivo!,
    ];

    var remotaPendente = false;

    await _banco.transaction(() async {
      final copiaAtiva = await _banco.configDao.ler(ChavesConfig.copiaRemotaAtiva) == 'true';

      // Ordem respeitando chaves estrangeiras.
      await _banco.delete(_banco.referencias).go();
      await _banco.delete(_banco.pesagens).go();
      await _banco.delete(_banco.lembretes).go();
      await _banco.delete(_banco.atividades).go();
      await _banco.delete(_banco.extras).go();
      await _banco.delete(_banco.refeicoes).go();
      await _banco.delete(_banco.alimentos).go();
      await _banco.delete(_banco.pets).go();
      await _banco.delete(_banco.itensFilaSync).go();
      await _banco.delete(_banco.conflitos).go();

      // `config` não é apagada (guarda pendência de remoção remota).
      await _banco.configDao.gravar(ChavesConfig.petAtualId, null);
      await _banco.configDao.gravar(ChavesConfig.sugestoesAdiadas, null);
      await _banco.configDao.gravar(ChavesConfig.ultimoPull, null);

      if (copiaAtiva) {
        remotaPendente = true;
        await _banco.configDao.gravar(ChavesConfig.copiaRemotaAtiva, 'false');
        await _banco.configDao.gravar(ChavesConfig.exclusaoRemotaPendente, 'true');
      }
    });

    try {
      await _agendador.cancelarTodos();
    } catch (erro) {
      debugPrint('Cancelamento de lembretes pendente (${erro.runtimeType}).');
    }

    for (final caminho in caminhosFotos) {
      try {
        await _fotos.apagar(caminho);
      } catch (erro) {
        debugPrint('Remoção de foto local pendente (${erro.runtimeType}).');
      }
    }

    return remotaPendente;
  }
}
