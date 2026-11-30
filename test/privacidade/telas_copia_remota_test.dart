import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petamigo/core/ui/ui.dart';
import 'package:petamigo/features/pets/apresentacao/telas/tela_vamos_comecar.dart';
import 'package:petamigo/features/privacidade/apresentacao/telas/dialogo_conferir_versoes.dart';
import 'package:petamigo/features/privacidade/apresentacao/telas/dialogo_copia_remota.dart';
import 'package:petamigo/features/privacidade/apresentacao/telas/dialogo_copia_remota_opcional.dart';
import 'package:petamigo/features/privacidade/data/repositorios/exclusao_integral_remota.dart';
import 'package:petamigo/features/privacidade/data/repositorios/resolucao_conflitos.dart';
import 'package:petamigo/features/privacidade/data/repositorios/servico_copia_remota.dart';
import 'package:petamigo/features/privacidade/domain/entidades/estado_copia.dart';

import '../apoio/inicio_falso.dart';
import '../apoio/montar.dart';

void main() {
  testWidgets('Tela 15 desligada mostra mensagem sem Wi-Fi ao tentar ativar (P5-3.2)', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overridesPrivacidadeFalsa,
        child: appDeTeste(
          Scaffold(
            body: DialogoCopiaRemotaOpcional(
              copiaAtivaOverride: false,
              aoAtivar: (_, _) async => ResultadoAtivacaoCopia.semWifi,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'tutor@pet.com');
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.tap(find.widgetWithText(PaBotao, 'Ativar e aguardar Wi-Fi'));
    await tester.pumpAndSettle();

    expect(find.text('Conecte-se a um Wi-Fi para ativar.'), findsOneWidget);
  });

  testWidgets('Tela 15 ligada exibe confirmação ao tocar Desativar cópia (P5-3.2)', (tester) async {
    var desativou = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: overridesPrivacidadeFalsa,
        child: appDeTeste(
          Scaffold(
            body: DialogoCopiaRemotaOpcional(
              copiaAtivaOverride: true,
              emailInicial: 'tutor@pet.com',
              aoDesativar: () async => desativou++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ver situação da cópia'), findsOneWidget);
    await tester.tap(find.widgetWithText(PaBotao, 'Desativar cópia'));
    await tester.pumpAndSettle();

    expect(find.text('Desativar cópia remota'), findsOneWidget);
    await tester.tap(find.widgetWithText(PaBotao, 'Desativar'));
    await tester.pumpAndSettle();
    expect(desativou, 1);
  });

  testWidgets('Tela 16 exibe PaMensagem certa e botão Tentar agora só com falha + Wi-Fi (P5-3.3)', (tester) async {
    var tentou = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: overridesPrivacidadeFalsa,
        child: appDeTeste(
          Scaffold(
            body: DialogoCopiaRemota(
              estadoOverride: const CopiaComFalha(),
              temWifiOverride: true,
              aoTentarAgora: () async => tentou++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('falha: dados locais preservados. Nova tentativa no próximo Wi-Fi.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(PaBotao, 'Tentar agora'));
    await tester.pumpAndSettle();
    expect(tentou, 1);
  });

  testWidgets('Tela 17 exibe conflito lado a lado e aciona escolha (P5-3.4)', (tester) async {
    var escolheuLocal = 0;
    const conflito = ConflitoPendente(
      tabela: 'refeicoes',
      registroId: 'r1',
      nomeRegistro: 'refeição',
      resumoLocal: '30 g • 08:00',
      resumoRemoto: '40 g • 08:00',
      versaoRemota: 2,
      remotoExcluido: false,
      dadosRemotos: {},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: overridesPrivacidadeFalsa,
        child: appDeTeste(
          Scaffold(
            body: DialogoConferirVersoes(
              conflitoInicial: conflito,
              aoManterLocal: (_) async => escolheuLocal++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A mesma refeição foi editada em dois aparelhos.'), findsOneWidget);
    expect(find.textContaining('Neste aparelho: 30 g • 08:00'), findsOneWidget);
    expect(find.textContaining('Na cópia: 40 g • 08:00'), findsOneWidget);

    await tester.tap(find.widgetWithText(PaBotao, 'Manter versão local'));
    await tester.pumpAndSettle();
    expect(escolheuLocal, 1);
  });

  testWidgets('Tela 26 mostra mensagens de remoção remota pendente e concluída (P5-3.5)', (tester) async {
    await tester.pumpWidget(
      appDeTeste(
        TelaVamosComecar(
          aoCadastrar: () {},
          mensagemRemocaoRemota: mensagemRemocaoRemotaPendente,
        ),
      ),
    );
    expect(find.text(mensagemRemocaoRemotaPendente), findsOneWidget);

    await tester.pumpWidget(
      appDeTeste(
        TelaVamosComecar(
          aoCadastrar: () {},
          mensagemRemocaoRemota: mensagemRemocaoRemotaConcluida,
        ),
      ),
    );
    expect(find.text(mensagemRemocaoRemotaConcluida), findsOneWidget);
  });
}
