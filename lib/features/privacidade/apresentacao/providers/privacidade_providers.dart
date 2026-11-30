import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/banco/banco_provider.dart';
import '../../../../core/banco/daos/config_dao.dart';
import '../../../../core/relogio.dart';
import '../../../../core/sync/firebase_remoto.dart';
import '../../../../core/sync/wifi.dart';
import '../../../lembretes/apresentacao/providers/notificacoes_providers.dart';
import '../../../pets/apresentacao/providers/pets_providers.dart';
import '../../../relatorio/apresentacao/providers/exportacao_provider.dart';
import '../../../relatorio/data/compartilhar_arquivo.dart';
import '../../data/repositorios/exclusao_integral_local.dart';
import '../../data/repositorios/exclusao_integral_remota.dart';
import '../../data/repositorios/resolucao_conflitos.dart';
import '../../data/repositorios/servico_copia_remota.dart';

/// Função de compartilhamento injetável para testes unitários/widget (P5-2.2).
final compartilharArquivoExportadoProvider =
    Provider<Future<void> Function(File arquivo, {required String tipoMime})>(
  (ref) => compartilharArquivo,
);

/// Ação do botão "Exportar dados" na tela 14 (R13; P5-2.2).
final exportarDadosProvider = Provider<Future<void> Function()>((ref) {
  final gerador = ref.watch(geradorExportacaoProvider);
  final compartilhar = ref.watch(compartilharArquivoExportadoProvider);
  return () async {
    final arquivo = await gerador.gerarJson();
    await compartilhar(arquivo, tipoMime: 'application/json');
  };
});

/// Exclusão integral local (RF17; P5-1.2).
final exclusaoIntegralLocalProvider = Provider<ExclusaoIntegralLocal>(
  (ref) => ExclusaoIntegralLocal(
    banco: ref.watch(bancoProvider),
    fotos: ref.watch(armazenamentoFotosProvider),
    agendador: ref.watch(agendadorNotificacoesProvider),
  ),
);

/// Autenticação da cópia remota (P5-3.2).
final autenticacaoCopiaProvider = Provider<AutenticacaoCopia>(
  (ref) => AutenticacaoCopiaFirebase(),
);

/// Serviço de ativação, primeiro envio/restauração e desativação (P5-3.2).
final servicoCopiaRemotaProvider = Provider<ServicoCopiaRemota>(
  (ref) => ServicoCopiaRemota(
    banco: ref.watch(bancoProvider),
    auth: ref.watch(autenticacaoCopiaProvider),
    remoto: ref.watch(remotoSyncProvider),
    wifi: ref.watch(verificadorWifiProvider),
    motor: ref.watch(motorSyncProvider),
    reagendarTodos: () => ref.read(reagendarTodosProvider)(),
    agora: ref.watch(agoraProvider),
  ),
);

/// Resolução de conflitos da tela 17 (P5-3.4).
final resolucaoConflitosProvider = Provider<ResolucaoConflitos>(
  (ref) => ResolucaoConflitos(
    banco: ref.watch(bancoProvider),
    mapeadores: ref.watch(registroMapeadoresSyncProvider),
    agora: ref.watch(agoraProvider),
  ),
);

/// Exclusão integral remota executada quando há Wi-Fi (P5-3.5).
final exclusaoIntegralRemotaProvider = Provider<ExclusaoIntegralRemota>(
  (ref) => ExclusaoIntegralRemota(
    banco: ref.watch(bancoProvider),
    remoto: ref.watch(remotoSyncProvider),
    auth: ref.watch(autenticacaoCopiaProvider),
    wifi: ref.watch(verificadorWifiProvider),
  ),
);

/// Mensagem extra da tela 26 sobre remoção remota pendente ou concluída
/// (`pacote-5` → Exclusão integral; P5-3.5).
final mensagemRemocaoRemotaProvider = StreamProvider<String?>((ref) {
  final dao = ref.watch(bancoProvider).configDao;
  return dao.observar(ChavesConfig.exclusaoRemotaPendente).asyncMap((pendente) async {
    if (pendente == 'true') return mensagemRemocaoRemotaPendente;
    final concluida = await dao.ler(chaveExclusaoRemotaConcluida);
    if (concluida == 'true') return mensagemRemocaoRemotaConcluida;
    return null;
  });
});
