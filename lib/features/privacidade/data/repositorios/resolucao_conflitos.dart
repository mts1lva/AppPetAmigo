import 'package:drift/drift.dart';

import '../../../../core/banco/database.dart';
import '../../../../core/sync/fila_sync.dart';
import '../../../../core/sync/registro_mapeadores.dart';
import '../../../../core/sync/dados_conflito_sync.dart';
import '../../../../core/sync/registros_locais_sync.dart';
import '../../../../core/sync/remoto_sync.dart';

/// Um conflito pendente pronto para exibição na tela 17 "Conferir versões".
final class ConflitoPendente {
  const ConflitoPendente({
    required this.tabela,
    required this.registroId,
    required this.nomeRegistro,
    required this.resumoLocal,
    required this.resumoRemoto,
    required this.versaoRemota,
    required this.remotoExcluido,
    required this.dadosRemotos,
  });

  final String tabela;
  final String registroId;
  final String nomeRegistro;
  final String resumoLocal;
  final String resumoRemoto;
  final int versaoRemota;
  final bool remotoExcluido;
  final Map<String, Object?> dadosRemotos;
}

/// Leitura e resolução de conflitos entre aparelhos (`dados-e-sync.md` →
/// Conflito; tela 17; P5-3.4).
final class ResolucaoConflitos {
  ResolucaoConflitos({required this._banco, required this._mapeadores, DateTime Function()? agora})
    : _agora = agora ?? DateTime.now;

  final BancoLocal _banco;
  final RegistroMapeadoresSync _mapeadores;
  final DateTime Function() _agora;

  /// Carrega o primeiro conflito pendente, ou `null` se não houver.
  Future<ConflitoPendente?> proximoConflito() async {
    final linhas = await (_banco.select(_banco.conflitos)..limit(1)).get();
    if (linhas.isEmpty) return null;
    final linha = linhas.single;

    final jsonRemoto = decodificarConflito(linha.dadosRemotos);
    final versaoRemota = (jsonRemoto['versao'] as num?)?.toInt() ?? 1;
    final remotoExcluido = jsonRemoto['excluido'] == true;
    final dadosRemotos =
        (jsonRemoto['dados'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, v as Object?)) ??
        const <String, Object?>{};

    final localLinha = await _banco
        .customSelect(
          'SELECT * FROM ${linha.tabela} WHERE id = ?',
          variables: [Variable.withString(linha.registroId)],
        )
        .getSingleOrNull();
    final dadosLocais = localLinha == null
        ? const <String, Object?>{}
        : localLinha.data.map((k, v) => MapEntry(k, v as Object?));

    return ConflitoPendente(
      tabela: linha.tabela,
      registroId: linha.registroId,
      nomeRegistro: _mapeadores.nomeRegistroDe(linha.tabela),
      resumoLocal: _resumoSimples(dadosLocais),
      resumoRemoto: remotoExcluido ? 'Excluído na cópia' : _resumoSimples(dadosRemotos),
      versaoRemota: versaoRemota,
      remotoExcluido: remotoExcluido,
      dadosRemotos: dadosRemotos,
    );
  }

  /// "Manter versão local": força o envio com `versao = remoto.versao + 1`.
  Future<void> manterVersaoLocal(ConflitoPendente conflito) async {
    final agora = _agora();
    await _banco.transaction(() async {
      await _banco.customStatement(
        'UPDATE ${conflito.tabela} '
        'SET versao_remota = ?, estado_sync = ?, atualizado_em = ? '
        'WHERE id = ?',
        [
          conflito.versaoRemota,
          EstadoSync.pendente.name,
          agora.millisecondsSinceEpoch ~/ 1000,
          conflito.registroId,
        ],
      );
      await _banco
          .into(_banco.itensFilaSync)
          .insert(
            ItensFilaSyncCompanion.insert(
              tabela: conflito.tabela,
              registroId: conflito.registroId,
              operacao: OperacaoSync.upsert.name,
              criadoEm: agora,
            ),
          );
      await (_banco.delete(
        _banco.conflitos,
      )..where((c) => c.tabela.equals(conflito.tabela) & c.registroId.equals(conflito.registroId))).go();
    });
  }

  /// "Usar versão da cópia": aplica a versão remota no local e remove da fila
  /// e dos conflitos.
  Future<void> usarVersaoDaCopia(ConflitoPendente conflito) async {
    await _banco.transaction(() async {
      await RegistrosLocaisSync(_banco, mapeadores: _mapeadores).aplicar(
        DocumentoRemoto(
          colecao: conflito.tabela,
          id: conflito.registroId,
          dados: conflito.dadosRemotos,
          versao: conflito.versaoRemota,
          atualizadoEm: _agora(),
          dispositivoId: '',
          excluido: conflito.remotoExcluido,
        ),
      );
      await _banco.customStatement(
        'UPDATE ${conflito.tabela} '
        'SET versao = ?, versao_remota = ?, estado_sync = ?, excluido = ? '
        'WHERE id = ?',
        [
          conflito.versaoRemota,
          conflito.versaoRemota,
          EstadoSync.sincronizado.name,
          conflito.remotoExcluido ? 1 : 0,
          conflito.registroId,
        ],
      );
      await (_banco.delete(
        _banco.itensFilaSync,
      )..where((f) => f.tabela.equals(conflito.tabela) & f.registroId.equals(conflito.registroId))).go();
      await (_banco.delete(
        _banco.conflitos,
      )..where((c) => c.tabela.equals(conflito.tabela) & c.registroId.equals(conflito.registroId))).go();
    });
  }

  static String _resumoSimples(Map<String, Object?> dados) {
    final candidatos = [
      dados['nome'],
      dados['alimentoNome'] ?? dados['alimento_nome'],
      dados['descricao'],
      dados['pesoKg'] ?? dados['peso_kg'],
      dados['energiaKcal'] ?? dados['energia_kcal'],
      dados['tipo'],
    ].where((v) => v != null && '$v'.isNotEmpty).map((v) => '$v').toList();
    if (candidatos.isEmpty) return 'Registro atualizado';
    return candidatos.take(3).join(' • ');
  }
}
