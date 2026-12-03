import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/banco/banco_provider.dart';
import '../../../../core/relogio.dart';
import '../../data/compartilhar_arquivo.dart';
import '../../data/gerador_pdf.dart';
import '../../data/repositorios/resumo_repositorio_drift.dart';

final geradorPdfProvider = Provider((ref) => GeradorPdf(ResumoRepositorioDrift(ref.watch(bancoProvider))));
final compartilharPdfProvider = Provider<Future<void> Function(File)>(
  (ref) =>
      (arquivo) => compartilharArquivo(arquivo, tipoMime: 'application/pdf'),
);

typedef AcaoCompartilharResumo = Future<void> Function(String petId, DateTime inicio, DateTime fim);
final compartilharResumoProvider = Provider<AcaoCompartilharResumo>((ref) {
  final gerador = ref.watch(geradorPdfProvider);
  final compartilhar = ref.watch(compartilharPdfProvider);
  final agora = ref.watch(agoraProvider);
  return (petId, inicio, fim) async {
    final arquivo = await gerador.gerar(petId, inicio, fim, agora());
    try {
      await compartilhar(arquivo);
    } finally {
      if (await arquivo.exists()) await arquivo.delete();
      if (await arquivo.parent.exists() && await arquivo.parent.list().isEmpty) await arquivo.parent.delete();
    }
  };
});
