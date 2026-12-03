import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petamigo/core/relogio.dart';
import 'package:petamigo/core/ui/ui.dart';
import 'package:petamigo/features/relatorio/apresentacao/providers/resumo_provider.dart';
import 'package:petamigo/features/relatorio/apresentacao/telas/dialogo_compartilhar_resumo.dart';

import '../apoio/montar.dart';

Future<void> montar(WidgetTester tester, AcaoCompartilharResumo acao, {double escala = 1}) async {
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        agoraProvider.overrideWithValue(() => DateTime(2026, 9, 30, 18)),
        compartilharResumoProvider.overrideWithValue(acao),
      ],
      child: appDeTeste(
        Scaffold(
          body: Builder(
            builder: (c) => PaBotao.primario(
              texto: 'Abrir',
              aoTocar: () => abrirCompartilharResumo(c, petId: 'p2'),
            ),
          ),
        ),
        escalaTexto: escala,
      ),
    ),
  );
  await tester.tap(find.text('Abrir'));
  await tester.pumpAndSettle();
}

Future<void> tocar(WidgetTester tester, String texto) async {
  final alvo = find.widgetWithText(PaBotao, texto);
  await tester.ensureVisible(alvo);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pump();
}

void main() {
  testWidgets('só gera após solicitar, usa o pet capturado e bloqueia toque duplicado', (t) async {
    final espera = Completer<void>();
    final chamadas = <(String, DateTime, DateTime)>[];
    await montar(t, (id, inicio, fim) {
      chamadas.add((id, inicio, fim));
      return espera.future;
    });
    expect(chamadas, isEmpty);
    await tocar(t, 'Abrir compartilhamento');
    expect(chamadas.single, ('p2', DateTime(2026, 8, 31), DateTime(2026, 9, 30)));
    expect(find.text('Gerando PDF…'), findsOneWidget);
    expect(t.widget<PaBotao>(find.widgetWithText(PaBotao, 'Voltar')).aoTocar, isNull);
    await t.tap(find.text('Gerando PDF…'));
    expect(chamadas, hasLength(1));
    espera.complete();
    await t.pumpAndSettle();
    await tocar(t, 'Voltar');
    await t.pumpAndSettle();
    expect(find.byType(DialogoCompartilharResumo), findsNothing);
  });

  testWidgets('período invertido não gera; erro permite tentar novamente com fonte em 200%', (t) async {
    var chamadas = 0;
    await montar(t, (_, _, _) async {
      chamadas++;
      throw StateError('Falha simulada');
    }, escala: 2);
    final inicio = t.widget<PaCampoData>(find.byType(PaCampoData).first);
    final fim = t.widget<PaCampoData>(find.byType(PaCampoData).last);
    fim.aoEscolher!(DateTime(2026, 8, 1));
    await t.pumpAndSettle();
    await tocar(t, 'Abrir compartilhamento');
    expect(chamadas, 0);
    expect(find.text('O início deve ser anterior ou igual ao fim.'), findsOneWidget);
    inicio.aoEscolher!(DateTime(2026, 7, 31));
    await t.pumpAndSettle();
    await tocar(t, 'Abrir compartilhamento');
    await t.pumpAndSettle();
    expect(chamadas, 1);
    expect(find.text('Não foi possível gerar ou compartilhar o PDF. Tente novamente.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
