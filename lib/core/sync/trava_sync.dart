import 'dart:async';

/// Evita que ativação, envio, restauração e exclusão usem a rede ou o banco
/// ao mesmo tempo. Uma falha libera a próxima operação normalmente.
final class TravaSync {
  Future<void> _anterior = Future.value();
  Future<T> executar<T>(Future<T> Function() acao) async {
    final anterior = _anterior;
    final concluida = Completer<void>();
    _anterior = concluida.future;
    await anterior;
    try {
      return await acao();
    } finally {
      concluida.complete();
    }
  }
}
