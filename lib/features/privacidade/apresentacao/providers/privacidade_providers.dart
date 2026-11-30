import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/banco/banco_provider.dart';
import '../../../lembretes/apresentacao/providers/notificacoes_providers.dart';
import '../../../pets/apresentacao/providers/pets_providers.dart';
import '../../../relatorio/apresentacao/providers/exportacao_provider.dart';
import '../../../relatorio/data/compartilhar_arquivo.dart';
import '../../data/repositorios/exclusao_integral_local.dart';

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
