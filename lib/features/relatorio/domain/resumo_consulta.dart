import '../../atividades/domain/entidades/atividade.dart';
import '../../atividades/domain/gasto_atividade.dart';
import '../../diario/domain/aderencia.dart';
import '../../diario/domain/entidades/extra.dart';
import '../../diario/domain/entidades/refeicao.dart';
import '../../diario/domain/entidades/resumo_dia.dart';
import '../../diario/domain/resumo_do_dia.dart';
import '../../evolucao/domain/calendario.dart';
import '../../evolucao/domain/entidades/pesagem.dart';
import '../../evolucao/domain/entidades/referencia.dart';
import '../../evolucao/domain/modelos_do_pet.dart';
import '../../nutricao/domain/meta_diaria.dart';
import '../../pets/domain/entidades/pet.dart';

String? validarPeriodoResumo(DateTime inicio, DateTime fim) =>
    diaDe(inicio).isAfter(diaDe(fim)) ? 'O início deve ser anterior ou igual ao fim.' : null;

/// Uma leitura consistente do pet. Indicadores usam os mesmos modelos da
/// Evolução; o período escolhido filtra os históricos, sem transformar lacunas em zero.
final class ResumoConsulta {
  ResumoConsulta({
    required this.pet,
    required this.inicio,
    required this.fim,
    required this.hoje,
    required this.refeicoes,
    required this.extras,
    required this.atividades,
    required this.pesagens,
    required this.referencia,
  });

  final Pet pet;
  final DateTime inicio, fim, hoje;
  final List<Refeicao> refeicoes;
  final List<Extra> extras;
  final List<Atividade> atividades;
  final List<Pesagem> pesagens;
  final Referencia? referencia;

  bool noPeriodo(DateTime data) => !diaDe(data).isBefore(diaDe(inicio)) && !diaDe(data).isAfter(diaDe(fim));
  ResumoDia dia(DateTime d) => resumoDoDia(dia: d, refeicoes: refeicoes, extras: extras);
  Iterable<ResumoDia> get alimentacao sync* {
    for (var d = diaDe(inicio); !d.isAfter(diaDe(fim)); d = somarDias(d, 1)) {
      yield dia(d);
    }
  }

  late final meta = metaDiaria(pet, pesagens.lastOrNull?.pesoKg, hoje);
  late final _janela = [for (var i = 13; i >= 0; i--) dia(somarDias(hoje, -i))];
  late final modelos = calcularModelos(
    pesagens: pesagens,
    referencia: referencia,
    ingestao: ingestaoPorDia(_janela),
    atividadeKcalPorDia: meta.valorOuNulo == null
        ? 0
        : mediaGastoAtividade(atividades, meta.valorOuNulo!.rer, hoje).valorOuNulo ?? 0,
    mer: meta.valorOuNulo?.mer,
    aderencia: aderencia(dias: _janela, meta: meta, hoje: hoje),
    hoje: hoje,
  );
}

abstract interface class ResumoRepositorio {
  Future<ResumoConsulta> carregar(String petId, DateTime inicio, DateTime fim, DateTime hoje);
}
