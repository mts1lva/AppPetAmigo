# Diferenças entre os goldens e os PNGs do protótipo

Comparação lado a lado de `test/goldens/arquivos/*.png` com `docs/design/telas/*.png` (os dois com 780 px de largura, 390 dp a 2x), como pede `design-system.md` → Verificação visual. Cada pacote acrescenta as suas telas aqui.

## Cadastro, troca de pets e explicação da meta (03/12/2026)

Revisão de usabilidade solicitada após avaliação do app. Mesmos tokens, componentes, fórmula M1 e navegação em diálogos.

- `01-inicio.png` e `01-inicio-fonte-200.png`: botão secundário **Trocar ou cadastrar pet** abaixo do cabeçalho, inclusive com um único pet. Os cards seguintes descem para acomodar a ação.
- `n1-seus-pets.png`: instrução de toque, pet atual com fundo verde suave e ação **Cadastrar outro pet**. Não há necessidade de excluir um pet para cadastrar ou selecionar outro.
- `18-como-meta.png`: resultado diário em destaque; peso e cálculo em duas etapas; equivalência em alimento em seção própria; aviso em legenda e um único botão de retorno. Substitui o parágrafo contínuo e os dois botões com o mesmo efeito do protótipo.

As três telas foram inspecionadas visualmente em 390 × 844 dp. Os testes de fonte em 200% também verificam acesso ao gerenciamento com um pet e rolagem até o botão de retorno da explicação.

## 01 Início (P1-1.8, 24/11/2026)

Dados: Luna com foto, 5,4 kg, 30/09/2026 às 09:00, 108 kcal de ração e 12 de petiscos, Ração habitual (360 kcal/100 g).

| Diferença | Motivo |
|---|---|
| Título `Bom dia`, sem o nome do tutor | P-01 |
| Card Hoje: `Total: 120 de 397 kcal` em vez de `Total registrado: 120 kcal` | Unidade II: a meta está ativa (U2-01, R02) |
| Card Referência alimentar com a meta (`Meta de hoje: 397 kcal (≈ 110 g de Ração habitual)`), em 3 linhas, em vez de "Indisponível" | U2-01, R03 |
| Cards Lembretes e Sugestões a mais (abaixo da dobra de 844 dp; Sugestões só aparece com sugestão) | Unidade II (U2-09, U2-11) |
| Texto `corpo` cerca de 1 dp mais alto por linha (altura de linha 1,4 contra cerca de 21,5 dp do Figma), o que desloca os cards de baixo em poucos dp | Token `corpo` de `design-system.md` |

Corrigido nesta comparação: o cabeçalho estava centralizado na faixa de 80 dp; no Figma (`estrutura-page1.xml`), foto, nome e gato ficam alinhados ao topo.

## 05 Dados de Luna (P1-1.8, 24/11/2026)

| Diferença | Motivo |
|---|---|
| Campo **Sexo • Fêmea** a mais; o diálogo rola e "Voltar" fica abaixo da dobra | P-02 |
| `Peso inicial • 5,4 kg` com cerca de 4 dp a mais entre o número e a unidade | Largura do cursor do campo editável (o peso inicial é editável, U2-06) |
| O ponto `•` parece um pouco menor que no PNG | Renderização da Inter no teste contra a do Figma |

Corrigido nesta comparação: o campo de peso mostrava `5,4      kg`, porque a área de digitação tinha largura mínima de 48 dp mesmo com valor. Agora a largura mínima só vale com o campo vazio (`PaCampo`).

## 01 Início com a fonte em 200% (P1-4.6, 24/11/2026)

Evidência: `arquivos/01-inicio-fonte-200.png` (gerada por `test/acessibilidade/telas_p1_acessibilidade_test.dart`). Nada corta: cabeçalho, cards, botões e navegação crescem em altura, como pede `design-system.md`.

| Limitação | Motivo |
|---|---|
| Na navegação, "Atividades" e "Evolução" quebram no meio da palavra ("Ativida/des", "Evoluç/ão") | Cada item tem cerca de 87 dp de largura e a palavra em 200% não cabe numa linha. A spec pede crescer em altura em vez de cortar, e isso acontece; reduzir a fonte só na navegação iria contra a ampliação pedida pelo tutor |

## 03 Atividades (P3-1.9, 25/11/2026)

Comparados visualmente `arquivos/03-atividades.png` e `docs/design/telas/03-atividades.png`.

| Diferença | Motivo |
|---|---|
| A linha da atividade aumenta o card Hoje em aproximadamente 26 dp | `PaHistorico` mantém a área mínima de toque de 48 dp exigida pelo design system, enquanto o PNG mostra apenas a linha de texto |
| A navegação fica mais abaixo, com espaço livre após as dicas | Golden em 390 × 844 dp, como exigido; o PNG exportado tem altura menor |
| Anteriores aparece somente quando há registros nos sete dias anteriores | P-08; o exemplo do golden contém apenas a atividade de hoje |

Também gerado `arquivos/03-atividades-fonte-200.png`: texto rolável e navegação sem corte. Isso verifica o layout automatizado; a conferência manual com TalkBack continua pendente.

## 04 Evolução (P4-1.7, 25/11/2026)

Dados: Luna com 5,6 / 5,5 / 5,4 kg em 16, 23 e 30 set., hoje 30/09/2026 às 09:00, sem ECC nem objetivo e sem refeições (como o PNG, que mostra "objetivo não informado"). Também há os goldens com 1 pesagem (`04-evolucao-1-pesagem.png`) e sem pesagens (`04-evolucao-vazia.png`, estado vazio de M10).

| Diferença | Motivo |
|---|---|
| Gráfico de 180 dp com eixo X até hoje + 90, a linha `hoje` e a projeção tracejada; as pesagens ficam à esquerda | U2-02, U2-03, U2-04; `design-system.md` → Gráfico interativo |
| Legenda desenhada (traço contínuo, tracejado e pontilhado + palavra) | `design-system.md`; a Inter não tem o caractere `─` |
| Texto alternativo de R07 no lugar de `16 set. 5,6 kg → 23 set. 5,5 kg` / `30 set. 5,4 kg • objetivo não informado` | R07 |
| Card **Indicadores** novo, logo abaixo do gráfico; os outros cards descem | `pacote-4` → 04 |
| Card **Pesagens anteriores** (com 3 pesagens, mostra a primeira com ` • peso inicial`) | P-08 |

## 04 Evolução com a fonte em 200% (P4-4.6, 25/11/2026)

Mesmos dados do 04, com ECC 7. Sem PNG de referência: é evidência de que nada corta. Os textos quebram linha e os cards crescem; os rótulos desenhados dentro do gráfico (`hoje`, `ideal 4,5 kg`) não acompanham a escala, porque são parte do desenho (fora da acessibilidade), e quem lê o gráfico é o texto alternativo embaixo dele.
