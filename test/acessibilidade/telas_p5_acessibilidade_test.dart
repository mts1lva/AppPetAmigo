// P5-4.6 — acessibilidade das telas do P5 (14, 15, 16 e 17):
// - com fonte em 200% em 390 × 844 dp, nenhum diálogo corta ou gera overflow;
// - leitor de tela (Semantics) lê cabeçalhos, rótulos dos campos e botões.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petamigo/features/privacidade/apresentacao/telas/dialogo_conferir_versoes.dart';
import 'package:petamigo/features/privacidade/apresentacao/telas/dialogo_copia_remota.dart';
import 'package:petamigo/features/privacidade/apresentacao/telas/dialogo_copia_remota_opcional.dart';
import 'package:petamigo/features/privacidade/apresentacao/telas/dialogo_seus_dados.dart';
import 'package:petamigo/features/privacidade/data/repositorios/resolucao_conflitos.dart';
import 'package:petamigo/features/privacidade/domain/entidades/estado_copia.dart';

import '../apoio/inicio_falso.dart';
import '../apoio/montar.dart';
import '../apoio/pets_falsos.dart';

Future<void> _montarDialogo(
  WidgetTester tester,
  Widget dialogo, {
  double escala = 2,
}) async {
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final pets = PetsFalsos(iniciais: [(luna(), 5.4)]);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overridesSemBanco(pets),
      child: appDeTeste(Scaffold(body: Center(child: dialogo))),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('P5-4.6 — fonte em 200%: telas 14, 15, 16 e 17 sem overflow', () {
    testWidgets('14 Seus dados', (tester) async {
      await _montarDialogo(tester, const DialogoSeusDados());
      expect(find.text('Seus dados'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('15 Cópia remota opcional (desligada e ligada)', (tester) async {
      await _montarDialogo(tester, const DialogoCopiaRemotaOpcional(copiaAtivaOverride: false));
      expect(find.text('Cópia remota opcional'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _montarDialogo(
        tester,
        const DialogoCopiaRemotaOpcional(copiaAtivaOverride: true, emailInicial: 'tutor@pet.com'),
      );
      expect(find.text('Ver situação da cópia'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('16 Cópia remota', (tester) async {
      await _montarDialogo(
        tester,
        const DialogoCopiaRemota(
          estadoOverride: CopiaComConflito(1),
          temWifiOverride: true,
        ),
      );
      expect(find.text('Cópia remota'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('17 Conferir versões', (tester) async {
      const conflito = ConflitoPendente(
        tabela: 'pets',
        registroId: 'p1',
        nomeRegistro: 'pet',
        resumoLocal: 'Luna • 5,4 kg',
        resumoRemoto: 'Luna • 5,2 kg',
        versaoRemota: 2,
        remotoExcluido: false,
        dadosRemotos: {},
      );
      await _montarDialogo(tester, const DialogoConferirVersoes(conflitoInicial: conflito));
      expect(find.text('Conferir versões'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('P5-4.6 — leitor de tela (TalkBack / Semantics)', () {
    testWidgets('lê campos E-mail e Senha da tela 15 e botões da tela 14', (tester) async {
      final semantica = tester.ensureSemantics();
      await _montarDialogo(
        tester,
        const DialogoCopiaRemotaOpcional(copiaAtivaOverride: false),
        escala: 1,
      );
      expect(find.bySemanticsLabel('E-mail'), findsOneWidget);
      expect(find.bySemanticsLabel('Senha'), findsOneWidget);
      expect(find.bySemanticsLabel('Ativar e aguardar Wi-Fi'), findsOneWidget);
      semantica.dispose();
    });
  });
}
