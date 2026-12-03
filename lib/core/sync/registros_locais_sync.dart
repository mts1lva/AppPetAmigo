import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../features/pets/data/fotos/fotos_pet_sync.dart';
import '../../features/pets/domain/entidades/foto_pet.dart';
import '../../features/pets/domain/repositorios/fotos_pet.dart';
import '../banco/database.dart';
import 'fila_sync.dart';
import 'registro_mapeadores.dart';
import 'remoto_sync.dart';

/// Fronteira entre colunas SQLite e contratos dos mapeadores do grupo.
/// Datas viajam como Timestamp, booleanos como bool e notificações ficam locais.
final class RegistrosLocaisSync {
  RegistrosLocaisSync(
    this.banco, {
    RegistroMapeadoresSync? mapeadores,
    FotosPetSync? fotos,
    this.armazenamentoFotos,
  }) : mapeadores = mapeadores ?? RegistroMapeadoresSync(),
       fotos = armazenamentoFotos == null ? fotos : FotosPetSync(armazenamentoFotos);
  final BancoLocal banco;
  final RegistroMapeadoresSync mapeadores;
  final FotosPetSync? fotos;
  final ArmazenamentoFotos? armazenamentoFotos;
  final _fotosAntigas = <String>[];
  final _fotosNovas = <String>[];

  Future<void> confirmarFotos() async {
    final antigas = [..._fotosAntigas];
    _fotosAntigas.clear();
    _fotosNovas.clear();
    await _limparFotos(antigas);
  }

  Future<void> desfazerFotos() async {
    final novas = [..._fotosNovas];
    _fotosNovas.clear();
    _fotosAntigas.clear();
    await _limparFotos(novas);
  }

  Future<void> _limparFotos(List<String> caminhos) async {
    if (armazenamentoFotos == null || caminhos.isEmpty) return;
    const chave = 'fotosAExcluir';
    final anterior = await banco.configDao.ler(chave);
    final pendentes = {if (anterior != null) ...(jsonDecode(anterior) as List).cast<String>(), ...caminhos};
    await banco.configDao.gravar(chave, jsonEncode(pendentes.toList()));
    for (final caminho in caminhos) {
      try {
        await armazenamentoFotos!.apagar(caminho);
        pendentes.remove(caminho);
      } catch (_) {
        /* Repete na próxima limpeza local. */
      }
    }
    await banco.configDao.gravar(chave, pendentes.isEmpty ? null : jsonEncode(pendentes.toList()));
  }

  static const _datas = {'data_hora', 'idade_informada_em', 'data'};
  static const _booleanos = {'castrado', 'arquivado', 'conferida', 'ativo'};
  static const _controle = {
    'id',
    'criado_em',
    'atualizado_em',
    'versao',
    'versao_remota',
    'estado_sync',
    'excluido',
    'foto_arquivo',
    'notificacao_id',
  };

  String _camel(String nome) => nome.replaceAllMapped(RegExp(r'_([a-z])'), (m) => m[1]!.toUpperCase());
  String _coluna(String nome) => nome.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

  Map<String, Object?> paraEnvio(String tabela, String id, Map<String, Object?> linha) {
    final dados = <String, Object?>{};
    for (final e in linha.entries) {
      if (_controle.contains(e.key)) continue;
      final nome = tabela == ColecoesSync.lembretes && e.key == 'hora_minutos' ? 'hora' : _camel(e.key);
      dados[nome] = _datas.contains(e.key) && e.value is int
          ? Timestamp.fromMillisecondsSinceEpoch((e.value as int) * 1000)
          : _booleanos.contains(e.key) && e.value is int
          ? e.value != 0
          : e.value;
    }
    final mapper = mapeadores.porColecao(tabela);
    if (mapper == null) throw ArgumentError('Coleção não sincronizável.');
    return mapper.paraFirestore(mapper.deFirestore(id, dados));
  }

  Future<void> aplicar(DocumentoRemoto documento) async {
    final tabela = documento.colecao;
    if (!ColecoesSync.todas.contains(tabela)) throw ArgumentError('Coleção não sincronizável.');
    if (tabela == ColecoesSync.fotos) {
      await _foto(documento);
      return;
    }
    final tabelaLocal = banco.allTables.firstWhere((t) => t.actualTableName == tabela);
    final existente = await banco
        .customSelect('SELECT * FROM $tabela WHERE id = ?', variables: [Variable.withString(documento.id)])
        .getSingleOrNull();
    if (documento.excluido) {
      if (existente != null) {
        await banco.customStatement(
          'UPDATE $tabela SET excluido = 1, versao = ?, versao_remota = ?, estado_sync = ? WHERE id = ?',
          [documento.versao, documento.versao, EstadoSync.sincronizado.name, documento.id],
        );
        if (tabela == ColecoesSync.pets) {
          final caminho = existente.readNullable<String>('foto_arquivo');
          if (caminho != null) _fotosAntigas.add(caminho);
          await banco.customStatement('UPDATE pets SET foto_arquivo = NULL WHERE id = ?', [documento.id]);
        }
      }
      banco.markTablesUpdated({tabelaLocal});
      return;
    }
    final mapper = mapeadores.porColecao(tabela)!;
    final dados = mapper.paraFirestore(mapper.deFirestore(documento.id, documento.dados));
    final colunas = tabelaLocal.$columns.map((c) => c.$name).toSet();
    final linha = <String, Object?>{
      'id': documento.id,
      'criado_em': existente?.data['criado_em'] ?? documento.atualizadoEm.millisecondsSinceEpoch ~/ 1000,
      'atualizado_em': documento.atualizadoEm.millisecondsSinceEpoch ~/ 1000,
      'versao': documento.versao,
      'versao_remota': documento.versao,
      'estado_sync': EstadoSync.sincronizado.name,
      'excluido': 0,
    };
    for (final e in dados.entries) {
      final coluna = _coluna(e.key);
      if (!colunas.contains(coluna)) continue;
      linha[coluna] = switch (e.value) {
        Timestamp v => v.millisecondsSinceEpoch ~/ 1000,
        bool v => v ? 1 : 0,
        final v => v,
      };
    }
    if (tabela == ColecoesSync.lembretes) {
      final maior = await banco
          .customSelect('SELECT MAX(notificacao_id) AS maior FROM lembretes')
          .getSingle();
      linha['notificacao_id'] =
          existente?.data['notificacao_id'] ?? (maior.readNullable<int>('maior') ?? 0) + 1;
    }
    final nomes = linha.keys.toList();
    await banco.customStatement(
      'INSERT INTO $tabela (${nomes.join(', ')}) VALUES (${List.filled(nomes.length, '?').join(', ')}) '
      'ON CONFLICT(id) DO UPDATE SET ${nomes.where((n) => n != 'id' && n != 'criado_em').map((n) => '$n = excluded.$n').join(', ')}',
      linha.values.toList(),
    );
    banco.markTablesUpdated({tabelaLocal});
  }

  Future<void> _foto(DocumentoRemoto doc) async {
    if (fotos == null) return;
    final pet = await (banco.select(
      banco.pets,
    )..where((p) => p.id.equals(doc.id) & p.excluido.equals(false))).getSingleOrNull();
    if (pet == null) return;
    if (doc.excluido) {
      if (pet.fotoArquivo != null) _fotosAntigas.add(pet.fotoArquivo!);
      await (banco.update(
        banco.pets,
      )..where((p) => p.id.equals(doc.id))).write(const PetsCompanion(fotoArquivo: Value(null)));
      return;
    }
    final imagem = mapeadores.porColecao(ColecoesSync.fotos)!.deFirestore(doc.id, doc.dados) as FotoPet;
    if (imagem.petId != pet.id) throw const FormatException('Foto de outro pet.');
    if (armazenamentoFotos != null && pet.fotoArquivo != null) {
      final atual = await armazenamentoFotos!.ler(pet.fotoArquivo!);
      if (listEquals(atual, imagem.imagem)) return;
    }
    final caminho = await fotos!.guardarFotoRecebida(imagem);
    _fotosNovas.add(caminho);
    if (pet.fotoArquivo != null) _fotosAntigas.add(pet.fotoArquivo!);
    await (banco.update(
      banco.pets,
    )..where((p) => p.id.equals(doc.id))).write(PetsCompanion(fotoArquivo: Value(caminho)));
  }
}
