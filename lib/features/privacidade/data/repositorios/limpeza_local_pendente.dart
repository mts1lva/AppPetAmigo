import 'dart:convert';

import '../../../../core/banco/database.dart';
import '../../../lembretes/domain/repositorios/agendador_notificacoes.dart';
import '../../../pets/domain/repositorios/fotos_pet.dart';

const chaveFotosAExcluir = 'fotosAExcluir';
const chaveCancelarLembretes = 'cancelarTodosLembretes';

/// A exclusão do banco não perde a referência de arquivos ou alarmes cuja
/// limpeza falhou. A próxima abertura do app repete apenas o que falta.
final class LimpezaLocalPendente {
  LimpezaLocalPendente(this.banco, this.fotos, this.agendador);
  final BancoLocal banco;
  final ArmazenamentoFotos fotos;
  final AgendadorNotificacoes agendador;
  Future<void> executar() async {
    if (await banco.configDao.ler(chaveCancelarLembretes) == 'true') {
      try {
        await agendador.cancelarTodos();
        await banco.configDao.gravar(chaveCancelarLembretes, null);
      } catch (_) {
        /* Mantém a marca para repetir no próximo ciclo. */
      }
    }
    final bruto = await banco.configDao.ler(chaveFotosAExcluir);
    if (bruto == null) return;
    final restantes = <String>[];
    for (final caminho in (jsonDecode(bruto) as List).cast<String>()) {
      try {
        await fotos.apagar(caminho);
      } catch (_) {
        restantes.add(caminho);
      }
    }
    await banco.configDao.gravar(chaveFotosAExcluir, restantes.isEmpty ? null : jsonEncode(restantes));
  }
}
