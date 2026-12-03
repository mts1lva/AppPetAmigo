import '../../features/atividades/data/mapeadores/atividade_mapeador.dart';
import '../../features/diario/data/mapeadores/alimento_mapeador.dart';
import '../../features/diario/data/mapeadores/extra_mapeador.dart';
import '../../features/diario/data/mapeadores/refeicao_mapeador.dart';
import '../../features/evolucao/data/mapeadores/pesagem_mapeador.dart';
import '../../features/evolucao/data/mapeadores/referencia_mapeador.dart';
import '../../features/lembretes/data/mapeadores/lembrete_mapeador.dart';
import '../../features/pets/data/mapeadores/foto_pet_mapeador.dart';
import '../../features/pets/data/mapeadores/pet_mapeador.dart';
import 'fila_sync.dart';
import 'mapeador_sync.dart';

/// Registro central de todos os mapeadores de sincronização dos 4 pacotes
/// (P1-3.1, P2-3.1, P3-3.1 e P4-3.1; reunidos pelo P5 na P5-3.1).
final class RegistroMapeadoresSync {
  RegistroMapeadoresSync({
    DateTime Function()? relogio,
    int Function(String id)? notificacaoIdLocal,
  }) : _porColecao = {
          ColecoesSync.pets: PetMapeador(relogio: relogio),
          ColecoesSync.fotos: const FotoPetMapeador(),
          ColecoesSync.alimentos: const AlimentoMapeador(),
          ColecoesSync.refeicoes: const RefeicaoMapeador(),
          ColecoesSync.extras: const ExtraMapeador(),
          ColecoesSync.atividades: AtividadeMapeador(),
          ColecoesSync.lembretes: LembreteMapeador(
            notificacaoIdLocal: notificacaoIdLocal ?? _notificacaoIdPadrao,
          ),
          ColecoesSync.pesagens: const PesagemMapeador(),
          ColecoesSync.referencias: const ReferenciaMapeador(),
        };

  final Map<String, MapeadorSync<Object?>> _porColecao;

  static int _notificacaoIdPadrao(String id) => id.hashCode & 0x7fffffff;

  /// Todas as coleções registradas.
  Iterable<String> get colecoes => _porColecao.keys;

  /// Mapeador da [colecao], ou `null` se desconhecida.
  MapeadorSync<Object?>? porColecao(String colecao) => _porColecao[colecao];

  /// Nome legível do tipo de registro no singular (para a tela 17:
  /// "A mesma {nomeRegistro} foi editada em dois aparelhos.").
  String nomeRegistroDe(String colecao) => _porColecao[colecao]?.nomeRegistro ?? colecao;
}
