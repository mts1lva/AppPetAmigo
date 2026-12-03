import 'package:drift/drift.dart';

import '../../../../core/banco/database.dart';
import '../../../atividades/domain/entidades/atividade.dart';
import '../../../diario/domain/entidades/extra.dart';
import '../../../diario/domain/entidades/refeicao.dart';
import '../../../evolucao/domain/entidades/pesagem.dart';
import '../../../evolucao/domain/entidades/referencia.dart';
import '../../../pets/domain/entidades/pet.dart';
import '../../domain/resumo_consulta.dart';

final class ResumoRepositorioDrift implements ResumoRepositorio {
  const ResumoRepositorioDrift(this._banco);
  final BancoLocal _banco;

  @override
  Future<ResumoConsulta> carregar(String petId, DateTime inicio, DateTime fim, DateTime hoje) async {
    if (validarPeriodoResumo(inicio, fim) != null) throw ArgumentError('Período inválido.');
    return _banco.transaction(() async {
      final p = await (_banco.select(
        _banco.pets,
      )..where((p) => p.id.equals(petId) & p.excluido.equals(false))).getSingleOrNull();
      if (p == null) throw StateError('Pet não encontrado.');
      final refeicoes =
          await (_banco.select(_banco.refeicoes)
                ..where(
                  (r) =>
                      r.petId.equals(petId) &
                      r.excluido.equals(false) &
                      r.dataHora.isSmallerOrEqualValue(hoje),
                )
                ..orderBy([(r) => OrderingTerm.asc(r.dataHora)]))
              .get();
      final extras =
          await (_banco.select(_banco.extras)
                ..where(
                  (r) =>
                      r.petId.equals(petId) &
                      r.excluido.equals(false) &
                      r.dataHora.isSmallerOrEqualValue(hoje),
                )
                ..orderBy([(r) => OrderingTerm.asc(r.dataHora)]))
              .get();
      final atividades =
          await (_banco.select(_banco.atividades)
                ..where(
                  (r) =>
                      r.petId.equals(petId) &
                      r.excluido.equals(false) &
                      r.dataHora.isSmallerOrEqualValue(hoje),
                )
                ..orderBy([(r) => OrderingTerm.asc(r.dataHora)]))
              .get();
      final pesagens =
          await (_banco.select(_banco.pesagens)
                ..where(
                  (r) =>
                      r.petId.equals(petId) &
                      r.excluido.equals(false) &
                      r.dataHora.isSmallerOrEqualValue(hoje),
                )
                ..orderBy([(r) => OrderingTerm.asc(r.dataHora)]))
              .get();
      final r =
          await (_banco.select(_banco.referencias)
                ..where(
                  (r) =>
                      r.petId.equals(petId) & r.excluido.equals(false) & r.data.isSmallerOrEqualValue(hoje),
                )
                ..orderBy([(r) => OrderingTerm.desc(r.data)])
                ..limit(1))
              .getSingleOrNull();
      return ResumoConsulta(
        pet: Pet(
          id: p.id,
          nome: p.nome,
          especie: Especie.values.byName(p.especie),
          sexo: Sexo.values.byName(p.sexo),
          idadeMeses: p.idadeMeses,
          idadeInformadaEm: p.idadeInformadaEm,
          castrado: p.castrado,
          nivelAtividade: NivelAtividade.values.byName(p.nivelAtividade),
        ),
        inicio: inicio,
        fim: fim,
        hoje: hoje,
        refeicoes: [
          for (final r in refeicoes)
            Refeicao(
              id: r.id,
              petId: r.petId,
              alimentoId: r.alimentoId,
              alimentoNome: r.alimentoNome,
              densidadeKcalPor100g: r.densidadeKcalPor100g,
              quantidadeG: r.quantidadeG,
              energiaKcal: r.energiaKcal,
              dataHora: r.dataHora,
            ),
        ],
        extras: [
          for (final r in extras)
            Extra(
              id: r.id,
              petId: r.petId,
              descricao: r.descricao,
              quantidadeG: r.quantidadeG,
              alimentoId: r.alimentoId,
              unidades: r.unidades,
              energiaKcal: r.energiaKcal,
              dataHora: r.dataHora,
            ),
        ],
        atividades: [
          for (final r in atividades)
            Atividade(
              id: r.id,
              petId: r.petId,
              tipo: TipoAtividade.values.byName(r.tipo),
              duracaoMin: r.duracaoMin,
              dataHora: r.dataHora,
            ),
        ],
        pesagens: [
          for (final r in pesagens)
            Pesagem(id: r.id, petId: r.petId, pesoKg: r.pesoKg, dataHora: r.dataHora, conferida: r.conferida),
        ],
        referencia: r == null
            ? null
            : Referencia(
                id: r.id,
                petId: r.petId,
                ecc: r.ecc,
                objetivoKg: r.objetivoKg,
                origem: OrigemReferencia.values.byName(r.origem),
                data: r.data,
              ),
      );
    });
  }
}
