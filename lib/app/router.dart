import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/ui/ui.dart';
import '../features/diario/apresentacao/providers/diario_ui_providers.dart';
import '../features/diario/apresentacao/telas/tela_diario.dart';
import '../features/evolucao/apresentacao/telas/tela_evolucao.dart';
import '../features/inicio/apresentacao/telas/tela_inicio.dart';
import '../features/atividades/apresentacao/telas/tela_atividades.dart';
import '../features/pets/apresentacao/providers/pet_atual_provider.dart';
import '../features/pets/apresentacao/telas/dialogo_dados_pet.dart';
import '../features/pets/apresentacao/telas/tela_vamos_comecar.dart';
import '../features/privacidade/apresentacao/providers/privacidade_providers.dart';
import '../features/privacidade/apresentacao/telas/dialogo_confirmar_exclusao_remota.dart';
import '../features/privacidade/data/repositorios/exclusao_integral_remota.dart';
import 'tema/cores.dart';

/// Rotas do app (`docs/specs/comum/navegacao.md`). Só existem as 4 abas e o
/// estado sem pet; todo o resto é diálogo (`PaDialogo`) por cima da aba atual.
abstract final class Rotas {
  static const inicio = '/inicio';
  static const diario = '/diario';
  static const atividades = '/atividades';
  static const evolucao = '/evolucao';

  /// 26 "Vamos começar?": sem pet, sem navegação inferior.
  static const comecar = '/comecar';

  /// Enquanto o banco ainda não respondeu qual é o pet atual.
  static const carregando = '/carregando';

  /// As 4 abas, na ordem da `PaNavegacao`.
  static const abas = [inicio, diario, atividades, evolucao];
}

/// Decide para onde ir conforme o pet atual (U2-10):
/// - ainda carregando → [Rotas.carregando];
/// - sem pet → [Rotas.comecar];
/// - com pet, saindo do 26 ou do carregamento → [Rotas.inicio].
String? redirecionarPorPet(AsyncValue<String?> petAtual, String local) {
  if (!petAtual.hasValue) {
    return local == Rotas.carregando ? null : Rotas.carregando;
  }
  if (petAtual.value == null) {
    return local == Rotas.comecar ? null : Rotas.comecar;
  }
  if (local == Rotas.comecar || local == Rotas.carregando) return Rotas.inicio;
  return null;
}

final chaveNavegadorProvider = Provider((ref) => GlobalKey<NavigatorState>());

final roteadorProvider = Provider<GoRouter>((ref) {
  final petAtual = ValueNotifier<AsyncValue<String?>>(ref.read(petAtualIdProvider));
  ref.listen(petAtualIdProvider, (_, proximo) => petAtual.value = proximo);

  final roteador = GoRouter(
    navigatorKey: ref.watch(chaveNavegadorProvider),
    initialLocation: Rotas.inicio,
    refreshListenable: petAtual,
    redirect: (context, state) => redirecionarPorPet(petAtual.value, state.matchedLocation),
    routes: [
      GoRoute(
        path: Rotas.carregando,
        builder: (context, state) => const ColoredBox(color: PaCores.fundo),
      ),
      GoRoute(path: Rotas.comecar, builder: (context, state) => const _PaginaComecar()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, abas) => EstruturaAbas(abas: abas),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: Rotas.inicio, builder: (context, state) => const TelaInicio())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Rotas.diario, builder: (context, state) => const TelaDiario())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Rotas.atividades, builder: (context, state) => const TelaAtividades())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Rotas.evolucao, builder: (context, state) => const TelaEvolucao())],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    roteador.dispose();
    petAtual.dispose();
  });
  return roteador;
});

class _PaginaComecar extends ConsumerWidget {
  const _PaginaComecar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mensagem = ref.watch(mensagemRemocaoRemotaProvider).value;
    return TelaVamosComecar(
      aoCadastrar: () => abrirDadosPet(context),
      mensagemRemocaoRemota: mensagem,
      aoConfirmarRemocao: mensagem == mensagemRemocaoRemotaReautenticar
          ? () => abrirConfirmacaoExclusaoRemota(context)
          : null,
    );
  }
}

/// Shell das 4 abas: cada aba guarda a própria pilha e rolagem
/// (`indexedStack`) e a `PaNavegacao` fica fixa embaixo.
///
/// Botão voltar do Android: numa aba ≠ Início, vai para o Início; no Início,
/// sai do app. Diálogos abertos fecham antes (rota do navegador raiz).
class EstruturaAbas extends ConsumerWidget {
  const EstruturaAbas({super.key, required this.abas});

  final StatefulNavigationShell abas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final noInicio = abas.currentIndex == 0;
    return PopScope(
      canPop: noInicio,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) {
          if (abas.currentIndex == 1) {
            ref.read(diarioAtualizadoProvider.notifier).limpar();
          }
          abas.goBranch(0);
        }
      },
      child: Scaffold(
        backgroundColor: PaCores.fundo,
        body: abas,
        bottomNavigationBar: PaNavegacao(
          indiceAtual: abas.currentIndex,
          // Tocar na aba atual volta à raiz dela.
          aoSelecionar: (i) {
            if (abas.currentIndex == 1 && i != 1) {
              ref.read(diarioAtualizadoProvider.notifier).limpar();
            }
            abas.goBranch(i, initialLocation: i == abas.currentIndex);
          },
        ),
      ),
    );
  }
}
