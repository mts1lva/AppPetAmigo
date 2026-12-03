import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petamigo/core/ui/ui.dart';
import 'package:petamigo/features/diario/apresentacao/providers/alimento_atalho_provider.dart';
import 'package:petamigo/features/evolucao/apresentacao/providers/ultima_pesagem_provider.dart';
import 'package:petamigo/features/nutricao/apresentacao/telas/dialogo_como_meta.dart';

import '../apoio/diario_falso.dart';
import '../apoio/montar.dart';
import '../apoio/pets_falsos.dart';

void main() {
  testWidgets('sem pesagem, explica o motivo e não mostra um resultado inventado', (tester) async {
    final pets = PetsFalsos(iniciais: [(luna(), 5.4)]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...pets.overrides,
          alimentoAtalhoProvider.overrideWith((ref, petId) => Stream.value(null)),
          ultimaPesagemProvider.overrideWith((ref, petId) => Stream.value(null)),
        ],
        child: appDeTeste(const DialogoComoMeta(petId: 'p1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Registre uma pesagem para calcular a meta.'), findsOneWidget);
    expect(find.text('Meta diária de Luna'), findsNothing);
    expect(find.text('Equivalência em alimento'), findsNothing);
    expect(find.widgetWithText(PaBotao, 'Voltar ao perfil'), findsOneWidget);
  });

  testWidgets('o diálogo aberto recalcula resultado e gramas ao atualizar o peso', (tester) async {
    final pets = PetsFalsos(iniciais: [(luna(), 5.4)]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...pets.overrides,
          alimentoAtalhoProvider.overrideWith((ref, petId) => Stream.value(racaoHabitual())),
        ],
        child: appDeTeste(const DialogoComoMeta(petId: 'p1')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('397 kcal por dia'), findsOneWidget);
    expect(find.text('≈ 110 g por dia de Ração habitual.'), findsOneWidget);

    await pets.editar(luna(), pesoInicialKg: 4.5, agora: DateTime(2026, 12, 3));
    await tester.pumpAndSettle();
    expect(find.text('346 kcal por dia'), findsOneWidget);
    expect(find.text('≈ 96 g por dia de Ração habitual.'), findsOneWidget);
    expect(find.text('Peso usado: 4,5 kg (última pesagem)'), findsOneWidget);
    expect(find.text('397 kcal por dia'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
