import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../banco/banco_provider.dart';
import '../relogio.dart';
import 'motor_sync.dart';
import 'registro_mapeadores.dart';
import 'remoto_sync.dart';
import 'wifi.dart';

/// Única classe que fala com `cloud_firestore` na cópia remota (`pacote-5` →
/// Componentes de código; P5-3.1).
///
/// - Nunca habilita persistência offline (desligada na inicialização do P1).
/// - A rede do Firestore só é ligada via [ligarRede] dentro de um ciclo no
///   Wi-Fi e desligada no `finally` via [desligarRede].
/// - Envio em lote usa um único `WriteBatch` (máximo de 500 operações).
final class FirebaseRemoto implements RemotoSync {
  FirebaseRemoto({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  static const _camposControle = {
    'versao',
    'atualizadoEm',
    'dispositivoId',
    'excluido',
  };

  CollectionReference<Map<String, dynamic>> _colecao(String uid, String colecao) =>
      _db.collection('usuarios').doc(uid).collection(colecao);

  @override
  Future<void> ligarRede() => _db.enableNetwork();

  @override
  Future<void> desligarRede() => _db.disableNetwork();

  @override
  Future<Map<String, DocumentoRemoto>> buscarDocumentos(
    String uid,
    String colecao,
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const {};
    final resultado = <String, DocumentoRemoto>{};
    final ref = _colecao(uid, colecao);

    for (var i = 0; i < ids.length; i += 30) {
      final fatia = ids.sublist(i, i + 30 > ids.length ? ids.length : i + 30);
      final snap = await ref.where(FieldPath.documentId, whereIn: fatia).get();
      for (final doc in snap.docs) {
        resultado[doc.id] = _paraDocumentoRemoto(colecao, doc);
      }
    }
    return resultado;
  }

  @override
  Future<void> enviarLote(String uid, List<EscritaLote> escritas) async {
    if (escritas.isEmpty) return;
    if (escritas.length > limiteWriteBatch) {
      throw ArgumentError.value(
        escritas.length,
        'escritas',
        'Um WriteBatch aceita no máximo $limiteWriteBatch operações.',
      );
    }

    final batch = _db.batch();
    for (final escrita in escritas) {
      final docRef = _colecao(uid, escrita.colecao).doc(escrita.id);
      batch.set(docRef, _corpoFirestore(escrita));
    }
    await batch.commit();
  }

  @override
  Future<void> enviarDocumentoUnico(String uid, EscritaLote escrita) async {
    final docRef = _colecao(uid, escrita.colecao).doc(escrita.id);
    await docRef.set(_corpoFirestore(escrita));
  }

  @override
  Future<List<DocumentoRemoto>> buscarAlterados(
    String uid,
    String colecao, {
    DateTime? desde,
  }) async {
    Query<Map<String, dynamic>> consulta = _colecao(uid, colecao);
    if (desde != null) {
      consulta = consulta.where('atualizadoEm', isGreaterThan: Timestamp.fromDate(desde));
    }
    final snap = await consulta.get();
    return [for (final doc in snap.docs) _paraDocumentoRemoto(colecao, doc)];
  }

  @override
  Future<void> apagarTodosOsDados(String uid, List<String> colecoes) async {
    for (final colecao in colecoes) {
      final ref = _colecao(uid, colecao);
      while (true) {
        final snap = await ref.limit(limiteWriteBatch).get();
        if (snap.docs.isEmpty) break;
        final batch = _db.batch();
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
        if (snap.docs.length < limiteWriteBatch) break;
      }
    }
  }

  Map<String, Object?> _corpoFirestore(EscritaLote escrita) => {
        ...escrita.dados,
        'versao': escrita.versao,
        'atualizadoEm': FieldValue.serverTimestamp(),
        'dispositivoId': escrita.dispositivoId,
        'excluido': escrita.excluido,
      };

  DocumentoRemoto _paraDocumentoRemoto(
    String colecao,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final bruto = doc.data();
    final atualizadoBruto = bruto['atualizadoEm'];
    final atualizadoEm = atualizadoBruto is Timestamp
        ? atualizadoBruto.toDate()
        : DateTime.fromMillisecondsSinceEpoch(0);
    final versaoBruta = bruto['versao'];
    final versao = versaoBruta is num ? versaoBruta.toInt() : 1;
    final dispositivoId = bruto['dispositivoId'] is String ? bruto['dispositivoId'] as String : '';
    final excluido = bruto['excluido'] is bool ? bruto['excluido'] as bool : false;

    final dados = <String, Object?>{
      for (final entry in bruto.entries)
        if (!_camposControle.contains(entry.key)) entry.key: entry.value,
    };

    return DocumentoRemoto(
      colecao: colecao,
      id: doc.id,
      dados: dados,
      versao: versao,
      atualizadoEm: atualizadoEm,
      dispositivoId: dispositivoId,
      excluido: excluido,
    );
  }
}

/// Registro com todos os mapeadores dos 4 pacotes (P5-3.1).
final registroMapeadoresSyncProvider = Provider<RegistroMapeadoresSync>(
  (ref) => RegistroMapeadoresSync(relogio: ref.watch(agoraProvider)),
);

/// Implementação real do [RemotoSync] sobre Cloud Firestore (P5-3.1).
final remotoSyncProvider = Provider<RemotoSync>((ref) => FirebaseRemoto());

/// Motor de sincronização configurado com banco local, Wi-Fi e [RemotoSync].
final motorSyncProvider = Provider<MotorSync>(
  (ref) => MotorSync(
    banco: ref.watch(bancoProvider),
    remoto: ref.watch(remotoSyncProvider),
    wifi: ref.watch(verificadorWifiProvider),
    agora: ref.watch(agoraProvider),
  ),
);
