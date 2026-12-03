import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petamigo/core/ui/ui.dart';
import 'package:petamigo/features/privacidade/apresentacao/providers/privacidade_providers.dart';
import 'package:petamigo/features/privacidade/apresentacao/telas/dialogo_confirmar_exclusao_remota.dart';

import '../apoio/montar.dart';

void main() {
  testWidgets('confirmação valida campos, trata erro e impede envio duplicado', (tester) async {
    var chamadas = 0;
    var falhar = true;
    final concluiu = Completer<bool>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          confirmarContaExclusaoProvider.overrideWithValue((email, senha) async {
            chamadas++;
            expect(email, 'tutor@pet.com');
            expect(senha, '123456');
            if (falhar) throw StateError('Credencial inválida');
            return concluiu.future;
          }),
        ],
        child: appDeTeste(
          Scaffold(
            body: Builder(
              builder: (context) =>
                  PaBotao.primario(texto: 'Abrir', aoTocar: () => abrirConfirmacaoExclusaoRemota(context)),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(chamadas, 0);
    await tester.tap(find.text('Confirmar e concluir'));
    await tester.pumpAndSettle();
    expect(find.text('Informe o e-mail e a senha da cópia remota.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'tutor@pet.com');
    await tester.enterText(find.byType(TextField).at(1), '123456');
    expect(tester.widget<TextField>(find.byType(TextField).at(1)).obscureText, isTrue);
    await tester.tap(find.text('Confirmar e concluir'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Não foi possível concluir.'), findsOneWidget);
    falhar = false;
    await tester.tap(find.text('Confirmar e concluir'));
    await tester.pump();
    final botao = tester.widget<PaBotao>(
      find.descendant(of: find.byType(DialogoConfirmarExclusaoRemota), matching: find.byType(PaBotao)).first,
    );
    expect(botao.carregando, isTrue);
    expect(botao.aoTocar, isNull);
    expect(chamadas, 2);
    concluiu.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(DialogoConfirmarExclusaoRemota), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
