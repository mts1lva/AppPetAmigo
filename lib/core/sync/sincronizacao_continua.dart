import 'dart:async';

import '../banco/daos/config_dao.dart';
import '../banco/database.dart';
import 'remoto_sync.dart';
import 'wifi.dart';

const chaveFalhaCopiaRemota = 'falhaCopiaRemota';

/// Agrupa mudanças locais em um ciclo; retoma ao abrir o app ou voltar ao
/// Wi-Fi. Falhas não causam um laço de tentativas nem perdem a fila local.
final class SincronizacaoContinua {
  SincronizacaoContinua({
    required this.banco,
    required this.wifi,
    required this.remoto,
    required this.ciclo,
    this.espera = const Duration(milliseconds: 300),
  });
  final BancoLocal banco;
  final VerificadorWifi wifi;
  final RemotoSync remoto;
  final Future<void> Function() ciclo;
  final Duration espera;
  final _assinaturas = <StreamSubscription<Object?>>[];
  Timer? _timer;
  Future<void>? _rodando;
  bool _ativa = false, _ocupada = false, _repetir = false;

  void iniciar() {
    if (_ativa) return;
    _ativa = true;
    _assinaturas.add(
      wifi.observarWifi().listen((conectado) {
        if (conectado) {
          solicitar();
        } else {
          unawaited(_desligar());
        }
      }),
    );
    _assinaturas.add(
      (banco.select(banco.config)..where(
            (c) => c.chave.isIn([
              ChavesConfig.copiaRemotaAtiva,
              ChavesConfig.uid,
              ChavesConfig.exclusaoRemotaPendente,
            ]),
          ))
          .watch()
          .map((linhas) => linhas.map((l) => '${l.chave}:${l.valor}').join('|'))
          .distinct()
          .listen((_) => solicitar()),
    );
    _assinaturas.add(
      banco
          .select(banco.itensFilaSync)
          .watch()
          .map((linhas) => linhas.map((l) => l.id).join(','))
          .distinct()
          .listen((_) => solicitar()),
    );
    solicitar();
  }

  void solicitar() {
    if (!_ativa) return;
    _timer?.cancel();
    _timer = Timer(espera, () {
      if (_ocupada) {
        _repetir = true;
        return;
      }
      _rodando = _executar();
    });
  }

  Future<void> _executar() async {
    if (!_ativa) return;
    if (_ocupada) {
      _repetir = true;
      return;
    }
    _ocupada = true;
    try {
      await ciclo();
    } catch (_) {
      // O ciclo registra a falha para a interface. Recomeça por ação explícita,
      // nova alteração, retorno ao app ou mudança de conectividade.
    } finally {
      _ocupada = false;
      if (_repetir) {
        _repetir = false;
        solicitar();
      }
    }
  }

  Future<void> _desligar() async {
    try {
      await remoto.desligarRede();
    } catch (_) {
      /* Rede já indisponível. */
    }
  }

  Future<void> parar() async {
    _ativa = false;
    _timer?.cancel();
    for (final a in _assinaturas) {
      await a.cancel();
    }
    _assinaturas.clear();
    await _rodando;
  }
}
