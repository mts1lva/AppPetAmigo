import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/formato/formato.dart';
import '../../atividades/domain/entidades/atividade.dart';
import '../../atividades/domain/gasto_atividade.dart';
import '../../evolucao/domain/calendario.dart';
import '../../evolucao/domain/projecao.dart';
import '../../evolucao/domain/textos_tela_evolucao.dart';
import '../../nutricao/domain/descricao_meta.dart';
import '../../pets/domain/descricao_pet.dart';
import '../../pets/domain/entidades/pet.dart';
import '../domain/resumo_consulta.dart';

const avisoRodapeResumo =
    'Estimativa educativa gerada pelo PetAmigo. Não substitui a avaliação do veterinário.';

/// R12: gera apenas por solicitação, lendo uma transação local. Sem Firebase.
final class GeradorPdf {
  GeradorPdf(this._repositorio, {Future<Directory> Function()? temporarios})
    : _temporarios = temporarios ?? getTemporaryDirectory;
  final ResumoRepositorio _repositorio;
  final Future<Directory> Function() _temporarios;
  static const _verde = PdfColor.fromInt(0xff236447);

  Future<File> gerar(String petId, DateTime inicio, DateTime fim, DateTime hoje) async {
    final resumo = await _repositorio.carregar(petId, inicio, fim, hoje);
    final fonte = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    final negrito = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf'));
    final pdf = pw.Document(title: 'PetAmigo - Resumo para consulta', author: 'PetAmigo');
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        theme: pw.ThemeData.withFont(base: fonte, bold: negrito),
        maxPages: 1000,
        header: (_) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: pw.Text(
            'PetAmigo • Resumo para consulta',
            style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: _verde),
          ),
        ),
        footer: (c) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child: pw.Column(
            children: [
              pw.Text(avisoRodapeResumo, style: const pw.TextStyle(fontSize: 8)),
              pw.Text('${c.pageNumber} / ${c.pagesCount}', style: const pw.TextStyle(fontSize: 8)),
            ],
          ),
        ),
        build: (_) => _conteudo(resumo),
      ),
    );
    final pasta = await (await _temporarios()).createTemp('petamigo-resumo-');
    try {
      return await File('${pasta.path}/petamigo-resumo.pdf').writeAsBytes(await pdf.save(), flush: true);
    } catch (_) {
      await pasta.delete(recursive: true);
      rethrow;
    }
  }

  pw.Widget _secao(String titulo) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 16, bottom: 7),
    child: pw.Text(
      titulo,
      style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _verde),
    ),
  );
  pw.Widget _texto(String texto) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 5),
    child: pw.Text(texto, style: const pw.TextStyle(fontSize: 10)),
  );
  pw.Widget _tabela(List<String> cabecalho, List<List<String>> dados) => pw.TableHelper.fromTextArray(
    headers: cabecalho,
    data: dados,
    headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8),
    cellStyle: const pw.TextStyle(fontSize: 8),
    cellPadding: const pw.EdgeInsets.all(5),
    headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xffe4eee5)),
  );

  List<pw.Widget> _conteudo(ResumoConsulta r) {
    final m = r.meta.valorOuNulo;
    final atividades = r.atividades.where((a) => r.noPeriodo(a.dataHora)).toList();
    final pesagens = r.pesagens.where((a) => r.noPeriodo(a.dataHora)).toList();
    return [
      _texto('Pet: ${r.pet.nome}'),
      _texto('Período: ${formatarDataCurta(r.inicio)} a ${formatarDataCurta(r.fim)}'),
      _texto('Gerado em: ${formatarDataCurta(r.hoje)} • ${formatarHora(r.hoje)}'),
      _secao('Perfil'),
      _texto(
        '${linhaEspecieIdade(r.pet, r.hoje)} • ${r.pet.sexo == Sexo.femea ? 'Fêmea' : 'Macho'} • ${castracaoTexto(r.pet)}',
      ),
      _texto('Atividade ${nivelAtividadeTexto(r.pet.nivelAtividade)}'),
      _secao('Indicadores atuais'),
      for (final linha in linhasIndicadores(r.modelos)) _texto(linha),
      _secao('Meta diária atual'),
      _texto(textoComoMetaECalculada(r.meta, r.pet)),
      _texto('Fórmula: RER = 70 × peso^0,75; meta diária = RER × fator. Fonte: NRC.'),
      _secao('Evolução do peso'),
      _grafico(r),
      _texto(
        'Legenda: pesagens do período; projeção adaptativa; curva ideal. Curvas futuras: 90 dias a partir da geração.',
      ),
      if (r.modelos.projecao.valorOuNulo?.limitada ?? false) _texto(textoProjecaoLimitada),
      _secao('Alimentação por dia'),
      _texto('A meta exibida é a referência atual. Dias sem registro indicam lacunas, não consumo zero.'),
      _tabela(
        ['Dia', 'Ração', 'Petiscos / extras', 'Total', 'Meta atual'],
        [
          for (final d in r.alimentacao)
            [
              formatarDataCurta(d.dia),
              if (!d.temRegistros) ...[
                'sem registros',
                '—',
                '—',
              ] else ...[
                formatarEnergia(d.racaoKcal),
                formatarEnergia(d.extrasKcal),
                formatarEnergia(d.totalKcal),
              ],
              m == null ? 'indisponível' : formatarEnergia(m.mer),
            ],
        ],
      ),
      _secao('Atividades do período'),
      if (atividades.isEmpty)
        _texto('Sem registros de atividades no período.')
      else
        _tabela(
          ['Data e hora', 'Tipo', 'Duração', 'Gasto estimado'],
          [
            for (final a in atividades)
              [
                '${formatarDataCurta(a.dataHora)} ${formatarHora(a.dataHora)}',
                a.tipo == TipoAtividade.passeio ? 'Passeio' : 'Brincadeira',
                '${a.duracaoMin} min',
                m == null ? 'indisponível' : formatarEnergia(gastoAtividade(a, m.rer).valorOuNulo ?? 0),
              ],
          ],
        ),
      _secao('Pesagens do período'),
      if (pesagens.isEmpty)
        _texto('Sem registros de pesagens no período.')
      else
        _tabela(
          ['Data e hora', 'Peso', 'Conferência'],
          [
            for (final p in pesagens)
              [
                '${formatarDataCurta(p.dataHora)} ${formatarHora(p.dataHora)}',
                formatarPeso(p.pesoKg),
                p.conferida ? 'valor conferido pelo tutor' : '—',
              ],
          ],
        ),
      _secao('ECC e objetivo'),
      _texto(textoEccObjetivo(r.referencia)),
    ];
  }

  pw.Widget _grafico(ResumoConsulta r) {
    if (r.pesagens.isEmpty) return _texto('Ainda não há pesagens. Registre a primeira para ver o gráfico.');
    final pontos = r.pesagens
        .where((p) => r.noPeriodo(p.dataHora))
        .map((p) => pw.PointChartValue(diasEntre(r.inicio, p.dataHora).toDouble(), p.pesoKg))
        .toList();
    List<pw.PointChartValue> curva(List<double>? valores) => valores == null
        ? []
        : [
            for (var i = 0; i < valores.length; i++)
              pw.PointChartValue(diasEntre(r.inicio, somarDias(r.hoje, i)).toDouble(), valores[i]),
          ];
    final projecao = curva(r.modelos.projecao.valorOuNulo?.curva);
    final ideal = curva(r.modelos.curvaIdeal.valorOuNulo);
    final todos = [...pontos, ...projecao, ...ideal];
    if (todos.isEmpty) return _texto('Sem pesagens no período e sem dados suficientes para projetar.');
    final ys = todos.map((p) => p.y);
    final minimo = math.max(0.0, ys.reduce(math.min) - 0.5);
    final maximo = ys.reduce(math.max) + 0.5;
    final limite = math.max(1, diasEntre(r.inicio, somarDias(r.hoje, 90))).toDouble();
    return pw.SizedBox(
      height: 180,
      child: pw.Chart(
        grid: pw.CartesianGrid(
          xAxis: pw.FixedAxis(
            [0.0, limite / 2, limite],
            format: (x) => formatarDiaMes(somarDias(r.inicio, x.toInt())),
            textStyle: const pw.TextStyle(fontSize: 8),
          ),
          yAxis: pw.FixedAxis(
            [minimo, (minimo + maximo) / 2, maximo],
            format: (y) => formatarPeso(y.toDouble()),
            textStyle: const pw.TextStyle(fontSize: 8),
          ),
        ),
        datasets: [
          if (pontos.isNotEmpty) pw.LineDataSet(data: pontos, color: _verde, lineWidth: 2),
          if (projecao.isNotEmpty)
            pw.LineDataSet(data: projecao, color: PdfColors.grey700, drawPoints: false),
          if (ideal.isNotEmpty) pw.LineDataSet(data: ideal, color: PdfColors.grey400, drawPoints: false),
        ],
      ),
    );
  }
}
