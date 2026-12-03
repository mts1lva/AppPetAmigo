import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petamigo/core/banco/database.dart';
import 'package:petamigo/features/relatorio/data/gerador_pdf.dart';
import 'package:petamigo/features/relatorio/data/repositorios/resumo_repositorio_drift.dart';

import '../atividades/repositorios_p3_test.dart' show inserirPet;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('R12: lê apenas o pet ativo, preserva lacunas, gera PDF local e não enfileira nada', () async {
    final banco = BancoLocal(NativeDatabase.memory());
    final pasta = await Directory.systemTemp.createTemp('petamigo-pdf-teste-');
    addTearDown(banco.close);
    addTearDown(() => pasta.delete(recursive: true));
    final hoje = DateTime(2026, 9, 30, 18);
    await inserirPet(banco, 'p1', hoje);
    await inserirPet(banco, 'p2', hoje);
    await (banco.update(
      banco.pets,
    )..where((p) => p.id.equals('p1'))).write(const PetsCompanion(nome: Value('Luna')));
    for (final (id, kg, dia) in [('w1', 5.6, 16), ('w2', 5.5, 23), ('w3', 5.4, 30)]) {
      await banco
          .into(banco.pesagens)
          .insert(
            PesagensCompanion.insert(
              id: id,
              petId: 'p1',
              criadoEm: hoje,
              atualizadoEm: hoje,
              pesoKg: kg,
              dataHora: DateTime(2026, 9, dia, 8),
            ),
          );
    }
    await banco
        .into(banco.referencias)
        .insert(
          ReferenciasCompanion.insert(
            id: 'ecc',
            petId: 'p1',
            criadoEm: hoje,
            atualizadoEm: hoje,
            ecc: const Value(7),
            origem: 'veterinario',
            data: hoje,
          ),
        );
    for (final (petId, kcal) in [('p1', 108.0), ('p2', 999.0)]) {
      await banco
          .into(banco.refeicoes)
          .insert(
            RefeicoesCompanion.insert(
              id: 'r-$petId',
              petId: petId,
              criadoEm: hoje,
              atualizadoEm: hoje,
              alimentoNome: petId == 'p1' ? 'Ração habitual' : 'Somente outro pet',
              densidadeKcalPor100g: 360,
              quantidadeG: 30,
              energiaKcal: kcal,
              dataHora: hoje,
            ),
          );
    }
    final repo = ResumoRepositorioDrift(banco);
    final resumo = await repo.carregar('p1', DateTime(2026, 9, 28), hoje, hoje);
    expect(resumo.refeicoes.single.energiaKcal, 108);
    expect(resumo.alimentacao.map((d) => d.temRegistros), [false, false, true]);
    expect(resumo.meta.valorOuNulo?.pesoKg, 5.4);
    final arquivo = await GeradorPdf(
      repo,
      temporarios: () async => pasta,
    ).gerar('p1', DateTime(2026, 9, 28), hoje, hoje);
    expect(String.fromCharCodes((await arquivo.readAsBytes()).take(4)), '%PDF');
    expect(await arquivo.length(), greaterThan(1000));
    expect(await banco.select(banco.itensFilaSync).get(), isEmpty);
    final evidencia = Platform.environment['PETAMIGO_PDF_EXEMPLO'];
    if (evidencia != null) await arquivo.copy(evidencia);
  });

  test('sem pesagem ou registros gera estado vazio e rejeita período invertido e pet excluído', () async {
    final banco = BancoLocal(NativeDatabase.memory());
    final pasta = await Directory.systemTemp.createTemp('petamigo-pdf-teste-');
    addTearDown(banco.close);
    addTearDown(() => pasta.delete(recursive: true));
    final hoje = DateTime(2026, 9, 30);
    await inserirPet(banco, 'p1', hoje);
    final repo = ResumoRepositorioDrift(banco);
    final resumo = await repo.carregar('p1', hoje, hoje, hoje);
    expect(resumo.meta.valorOuNulo, isNull);
    final arquivo = await GeradorPdf(repo, temporarios: () async => pasta).gerar('p1', hoje, hoje, hoje);
    expect(await arquivo.exists(), isTrue);
    await expectLater(
      repo.carregar('p1', hoje.add(const Duration(days: 1)), hoje, hoje),
      throwsArgumentError,
    );
    await (banco.update(
      banco.pets,
    )..where((p) => p.id.equals('p1'))).write(const PetsCompanion(excluido: Value(true)));
    await expectLater(repo.carregar('p1', hoje, hoje, hoje), throwsStateError);
  });
}
