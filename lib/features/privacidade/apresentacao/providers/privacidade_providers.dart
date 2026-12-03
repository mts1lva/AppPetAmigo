import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/banco/banco_provider.dart';
import '../../../../core/banco/daos/config_dao.dart';
import '../../../../core/relogio.dart';
import '../../../../core/sync/firebase_remoto.dart';
import '../../../../core/sync/wifi.dart';
import '../../../../core/sync/receber_copia_remota.dart';
import '../../../../core/sync/registros_locais_sync.dart';
import '../../../../core/sync/sincronizacao_continua.dart';
import '../../../../core/sync/trava_sync.dart';
import '../../../../core/sync/enviar_fotos.dart';
import '../../../pets/data/fotos/fotos_pet_sync.dart';
import '../../../lembretes/apresentacao/providers/notificacoes_providers.dart';
import '../../../pets/apresentacao/providers/pets_providers.dart';
import '../../../relatorio/apresentacao/providers/exportacao_provider.dart';
import '../../../relatorio/data/compartilhar_arquivo.dart';
import '../../data/repositorios/exclusao_integral_local.dart';
import '../../data/repositorios/exclusao_integral_remota.dart';
import '../../data/repositorios/resolucao_conflitos.dart';
import '../../data/repositorios/servico_copia_remota.dart';
import '../../data/repositorios/limpeza_local_pendente.dart';

/// Função de compartilhamento injetável para testes unitários/widget (P5-2.2).
final compartilharArquivoExportadoProvider =
    Provider<Future<void> Function(File arquivo, {required String tipoMime})>((ref) => compartilharArquivo);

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
    trava: ref.watch(travaSyncProvider),
  ),
);

/// Autenticação da cópia remota (P5-3.2).
final autenticacaoCopiaProvider = Provider<AutenticacaoCopia>((ref) => AutenticacaoCopiaFirebase());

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
    recebimento: ref.watch(receberCopiaRemotaProvider),
    trava: ref.watch(travaSyncProvider),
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
  final banco = ref.watch(bancoProvider);
  final dao = banco.configDao;
  return banco.select(banco.config).watch().asyncMap((_) async {
    if (await dao.ler(ChavesConfig.exclusaoRemotaPendente) == 'true') {
      if (await dao.ler(chaveReautenticacaoExclusao) == 'true') {
        return mensagemRemocaoRemotaReautenticar;
      }
      return mensagemRemocaoRemotaPendente;
    }
    final concluida = await dao.ler(chaveExclusaoRemotaConcluida);
    if (concluida == 'true') return mensagemRemocaoRemotaConcluida;
    return null;
  });
});

final confirmarContaExclusaoProvider = Provider<Future<bool> Function(String, String)>((ref) {
  final exclusao = ref.watch(exclusaoIntegralRemotaProvider);
  final trava = ref.watch(travaSyncProvider);
  return (email, senha) => trava.executar(() => exclusao.confirmarConta(email, senha));
});

final travaSyncProvider = Provider((ref) => TravaSync());
final receberCopiaRemotaProvider = Provider(
  (ref) => ReceberCopiaRemota(
    banco: ref.watch(bancoProvider),
    remoto: ref.watch(remotoSyncProvider),
    wifi: ref.watch(verificadorWifiProvider),
    registros: RegistrosLocaisSync(
      ref.watch(bancoProvider),
      mapeadores: ref.watch(registroMapeadoresSyncProvider),
      armazenamentoFotos: ref.watch(armazenamentoFotosProvider),
    ),
    reagendarTodos: () => ref.read(reagendarTodosProvider)(),
    agora: ref.watch(agoraProvider),
  ),
);

final cicloCopiaRemotaProvider = Provider<Future<void> Function()>((ref) {
  final banco = ref.watch(bancoProvider);
  final wifi = ref.watch(verificadorWifiProvider);
  final trava = ref.watch(travaSyncProvider);
  final exclusao = ref.watch(exclusaoIntegralRemotaProvider);
  final motor = ref.watch(motorSyncProvider);
  final receber = ref.watch(receberCopiaRemotaProvider);
  final fotos = ref.watch(enviarFotosProvider);
  final limpeza = LimpezaLocalPendente(
    banco,
    ref.watch(armazenamentoFotosProvider),
    ref.watch(agendadorNotificacoesProvider),
  );
  return () => trava.executar(() async {
    await limpeza.executar();
    if (!await wifi.estaNoWifi()) return;
    try {
      if (await banco.configDao.ler(ChavesConfig.exclusaoRemotaPendente) == 'true') {
        await exclusao.executarSePendente();
        return;
      }
      if (await banco.configDao.ler(ChavesConfig.copiaRemotaAtiva) != 'true') {
        return;
      }
      final resultado = await motor.executarEnvio();
      if (resultado.falhou) throw StateError('Envio não concluído.');
      await fotos.executar();
      await receber.executar();
      await banco.configDao.gravar(chaveFalhaCopiaRemota, null);
    } catch (_) {
      await banco.configDao.gravar(chaveFalhaCopiaRemota, 'true');
      rethrow;
    }
  });
});

final sincronizacaoContinuaProvider = Provider(
  (ref) => SincronizacaoContinua(
    banco: ref.watch(bancoProvider),
    wifi: ref.watch(verificadorWifiProvider),
    remoto: ref.watch(remotoSyncProvider),
    ciclo: ref.watch(cicloCopiaRemotaProvider),
  ),
);

final enviarFotosProvider = Provider(
  (ref) => EnviarFotos(
    banco: ref.watch(bancoProvider),
    remoto: ref.watch(remotoSyncProvider),
    wifi: ref.watch(verificadorWifiProvider),
    fotos: FotosPetSync(ref.watch(armazenamentoFotosProvider)),
  ),
);
