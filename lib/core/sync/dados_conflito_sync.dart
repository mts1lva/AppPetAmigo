import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'remoto_sync.dart';

String codificarConflito(DocumentoRemoto doc) => jsonEncode(
  doc.paraJson(),
  toEncodable: (v) {
    if (v is Timestamp) return {'_timestampMicros': v.microsecondsSinceEpoch};
    if (v is Blob) return {'_imagemBase64': base64Encode(v.bytes)};
    if (v is DateTime) return {'_timestampMicros': v.microsecondsSinceEpoch};
    throw const FormatException('Campo remoto não serializável.');
  },
);

Map<String, dynamic> decodificarConflito(String texto) => jsonDecode(
  texto,
  reviver: (_, v) {
    if (v is Map && v.length == 1 && v['_timestampMicros'] is int) {
      return Timestamp.fromMicrosecondsSinceEpoch(v['_timestampMicros'] as int);
    }
    if (v is Map && v.length == 1 && v['_imagemBase64'] is String) {
      return Blob(base64Decode(v['_imagemBase64'] as String));
    }
    return v;
  },
) as Map<String, dynamic>;
