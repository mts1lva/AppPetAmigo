import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/tema/tipografia.dart';
import '../../../../core/formato/numeros.dart';
import '../../../../core/resultado.dart';
import '../../../../core/ui/ui.dart';
import '../../../diario/apresentacao/providers/alimento_atalho_provider.dart';
import '../../../pets/apresentacao/providers/pets_providers.dart';
import '../../domain/descricao_meta.dart';
import '../../domain/parametros.dart';
import '../providers/meta_provider.dart';

/// Abre a tela 18 "Como a meta é calculada" do pet, pelo botão "Entender a
/// referência" do Início.
Future<void> abrirComoMetaECalculada(BuildContext context, String petId) {
  return mostrarPaDialogo<void>(context, builder: (_) => DialogoComoMeta(petId: petId));
}

/// Tela 18 (`pacote-1` → 18; U2-01): explica o cálculo da meta (M1) com os
/// números do pet, separados em resultado, etapas do cálculo e alimento.
class DialogoComoMeta extends ConsumerWidget {
  const DialogoComoMeta({super.key, required this.petId});

  static const botaoVoltarAoPerfil = 'Voltar ao perfil';

  final String petId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pet = ref.watch(petProvider(petId)).value;
    final meta = ref.watch(metaProvider(petId));
    final alimento = ref.watch(alimentoAtalhoProvider(petId)).value;
    final m = switch (meta) {
      Disponivel(:final valor) => valor,
      _ => null,
    };
    final emGramas = m == null || alimento == null
        ? null
        : gramasAproximadas(m.mer, alimento.densidadeKcalPor100g);
    void fechar() => Navigator.of(context).pop();

    return PaDialogo(
      titulo: tituloComoMeta,
      subtitulo: subtituloComoMeta,
      campos: [
        if (pet == null || meta == null)
          const Text('Carregando a referência…', style: PaTexto.corpo)
        else if (m != null) ...[
          PaCard(
            variante: PaCardVariante.destaque,
            titulo: 'Meta diária de ${pet.nome}',
            filhos: [Text('${formatarEnergia(m.mer)} por dia', style: PaTexto.titulo)],
          ),
          PaCard(
            titulo: 'Como chegamos ao valor',
            filhos: [
              Text('Peso usado: ${formatarPeso(m.pesoKg)} (última pesagem)', style: PaTexto.corpo),
              const Text('1. Energia em repouso (RER)', style: PaTexto.secao),
              Text(
                '${formatarNumero(coeficienteRer, casas: 0)} × '
                '${formatarNumero(m.pesoKg)}^${formatarNumero(expoenteRer, casas: 2)} = '
                '${formatarEnergia(m.rer)}',
                style: PaTexto.corpo,
              ),
              const Text('2. Ajuste ao perfil', style: PaTexto.secao),
              Text(
                'Fator ${formatarNumero(m.fator.valor)} • ${rotuloFator(pet, m.fator)}',
                style: PaTexto.corpo,
              ),
              Text(
                'RER × ${formatarNumero(m.fator.valor)} = ${formatarEnergia(m.mer)} por dia',
                style: PaTexto.corpo,
              ),
            ],
          ),
          if (emGramas != null && alimento != null)
            PaCard(
              titulo: 'Equivalência em alimento',
              texto: '$emGramas por dia de ${alimento.nome}.',
              filhos: [
                Text(
                  'Rótulo: ${formatarNumero(alimento.densidadeKcalPor100g, casas: alimento.densidadeKcalPor100g == alimento.densidadeKcalPor100g.roundToDouble() ? 0 : 1)} kcal/100 g.',
                  style: PaTexto.legenda,
                ),
              ],
            ),
          const Text(avisoMeta, style: PaTexto.legenda),
        ] else if (meta case Indisponivel(:final motivo))
          Text(motivo, style: PaTexto.corpo),
      ],
      botoes: [PaBotao.primario(texto: botaoVoltarAoPerfil, aoTocar: fechar)],
    );
  }
}
