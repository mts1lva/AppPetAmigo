import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/banco/banco_provider.dart';
import '../../../../core/banco/daos/config_dao.dart';
import '../../../../core/banco/database.dart';
import '../../../../core/relogio.dart';
import '../../../../core/sync/sincronizacao_continua.dart' show chaveFalhaCopiaRemota;
import '../../domain/entidades/estado_copia.dart';

/// Calcula o [EstadoCopia] a partir do estado atual do banco local (P5-3.3).
Future<EstadoCopia> calcularEstadoCopia(BancoLocal banco, {required DateTime Function() agora}) async {
  final ativa = await banco.configDao.ler(ChavesConfig.copiaRemotaAtiva) == 'true';
  if (!ativa) return const CopiaDesligada();

  final conflitos = await banco.select(banco.conflitos).get();
  if (conflitos.isNotEmpty) return CopiaComConflito(conflitos.length);
  if (await banco.configDao.ler(chaveFalhaCopiaRemota) == 'true') return const CopiaComFalha();

  final fila = await banco.select(banco.itensFilaSync).get();
  if (fila.any((i) => i.tentativas > 0)) return const CopiaComFalha();
  if (fila.isNotEmpty) return CopiaPendente(fila.length);

  final ultimoPull = await banco.configDao.ler(ChavesConfig.ultimoPull);
  final data = ultimoPull == null ? null : DateTime.tryParse(ultimoPull);
  return CopiaSincronizada(data ?? agora());
}

/// Estado real da cópia remota (vale para todos os pets do aparelho; P5-3.3).
///
/// Reage em tempo real a mudanças em `config.copiaRemotaAtiva`, `fila_sync` e
/// `conflitos`, atualizando o card "Seu controle" do Início e a tela 16.
final estadoCopiaProvider = StreamProvider<EstadoCopia>((ref) {
  final banco = ref.watch(bancoProvider);
  final agora = ref.watch(agoraProvider);

  final controller = StreamController<EstadoCopia>();
  Future<void> emitir() async {
    if (controller.isClosed) return;
    try {
      final estado = await calcularEstadoCopia(banco, agora: agora);
      if (!controller.isClosed) controller.add(estado);
    } catch (erro, stack) {
      if (!controller.isClosed) controller.addError(erro, stack);
    }
  }

  final subConfig = banco.select(banco.config).watch().listen((_) => emitir());
  final subFila = banco.select(banco.itensFilaSync).watch().listen((_) => emitir());
  final subConflitos = banco.select(banco.conflitos).watch().listen((_) => emitir());
  emitir();

  ref.onDispose(() async {
    await subConfig.cancel();
    await subFila.cancel();
    await subConflitos.cancel();
    await controller.close();
  });

  return controller.stream.distinct();
});
