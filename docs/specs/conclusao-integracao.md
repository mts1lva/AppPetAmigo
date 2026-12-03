# Conclusão dos fluxos de relatório e cópia remota

Revisão de 03/12/2026 sobre a `dev`, com o código do PR #34 e as correções de integração.

## Fluxos disponíveis

- **Resumo para consulta:** Evolução → Compartilhar resumo → escolher período → Abrir compartilhamento. O PDF A4 usa Inter, o perfil do pet selecionado, os mesmos modelos matemáticos da Evolução, meta NRC, indicadores, gráfico, alimentação, atividades, pesagens e ECC/objetivo. Dias vazios aparecem como `sem registros`. O aviso educativo se repete no rodapé de todas as páginas. O arquivo é local e temporário, e só abre o compartilhamento após solicitação.
- **Exclusão integral:** Seus dados → Excluir todos os dados → confirmação. A transação apaga todos os pets e seus registros, limpa fila/conflitos e volta ao primeiro acesso. Alarmes e fotos são removidos. Uma falha na limpeza mantém as referências necessárias para repetir a operação. Quando existia cópia remota, mesmo desativada, a exclusão das coleções e da conta é concluída no Wi-Fi. Se a sessão expirou ou o Firebase pede login recente, **Concluir remoção da cópia** confirma a mesma conta com senha, sem armazená-la ou criar outra conta.
- **Cópia remota opcional:** ativação com e-mail/senha no Wi-Fi, envio dos registros existentes em lotes, recebimento de alterações e restauração do banco local. O coordenador reage à fila, ao retorno ao app e à conectividade. Sem Wi-Fi não inicia envio/recebimento. Operações de ativação, sincronização e exclusão usam uma trava compartilhada.

## Correções da integração

- Os campos SQLite são convertidos pelos mapeadores do grupo antes do envio: datas `Timestamp`, booleanos, nomes de campo e identificadores por pet seguem o contrato remoto.
- O recebimento aplica os dados numa transação, atualiza os observadores da interface, escolhe um pet ativo e reagenda os lembretes. Não cria alterações na fila durante a restauração.
- Fotos seguem o lote confirmado do pet, sem expor caminhos do aparelho. Uma foto já recebida não gera um arquivo novo a cada ciclo.
- Conflitos preservam a alteração local até a escolha do tutor. `Usar versão da cópia` aplica os valores remotos, além da versão. Datas e imagens são serializadas de forma reversível no registro do conflito.
- A exclusão remota não confirma conclusão se não há identificação da conta. Uma nova ativação não substitui a conta enquanto sua exclusão está sendo processada.

## Verificação

No Windows, com Flutter 3.50.1 / Dart 3.14.0, a suíte local completa passou com **655 testes**, incluindo os testes oficiais T1–T5, goldens, o relatório e as regressões de restauração, limpeza e confirmação de conta na exclusão. A análise estática não encontrou problemas. A integração Firebase é executada separadamente no Emulator Suite pelo CI do PR.

```text
flutter analyze
flutter test
dart tool/dependencias.dart validar
firebase emulators:exec --only auth,firestore --project pet-amigo-bac9e "flutter test integration_test"
```

Testes específicos: `test/relatorio/`, `test/sync/restauracao_e_retomada_test.dart`, `test/privacidade/` e `integration_test/sync_atividades_lembretes_test.dart`.

Os testes Firebase apontam exclusivamente para Auth e Firestore do Emulator Suite. Nenhum teste grava dados de demonstração no projeto real. Os testes automatizados de fonte ampliada e semântica não substituem a avaliação manual com TalkBack ou os testes de notificações em aparelhos Android físicos.
