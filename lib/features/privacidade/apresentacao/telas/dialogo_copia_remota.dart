import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/formato/datas.dart';
import '../../../../core/sync/firebase_remoto.dart';
import '../../../../core/sync/wifi.dart';
import '../../../../core/ui/ui.dart';
import '../../domain/entidades/estado_copia.dart';
import '../providers/estado_copia_provider.dart';
import 'dialogo_conferir_versoes.dart';

/// Abre a tela 16 "Cópia remota".
Future<void> abrirCopiaRemota(BuildContext context) {
  return mostrarPaDialogo<void>(context, builder: (_) => const DialogoCopiaRemota());
}

/// Subtítulo da tela 16 (`pacote-5` → 16).
String subtituloCopiaRemota(EstadoCopia estado, {bool sincronizando = false}) {
  if (sincronizando) return 'Local salvo • sincronizando';
  return switch (estado) {
    CopiaSincronizada(:final em) => 'Local salvo • atualizado às ${formatarHora(em)}',
    CopiaDesligada() || CopiaPendente() || CopiaComFalha() || CopiaComConflito() =>
      'Local salvo • aguardando Wi-Fi',
  };
}

/// Estado visual e texto da `PaMensagem` na tela 16 (`pacote-5` → 16).
(PaMensagemEstado, String) mensagemCopiaRemota(EstadoCopia estado) => switch (estado) {
      CopiaPendente(:final itens) => (
          PaMensagemEstado.pendente,
          'pendente: $itens alterações na fila',
        ),
      CopiaSincronizada(:final em) => (
          PaMensagemEstado.sincronizado,
          'sincronizado: cópia atualizada às ${formatarHora(em)}',
        ),
      CopiaComFalha() => (
          PaMensagemEstado.falha,
          'falha: dados locais preservados. Nova tentativa no próximo Wi-Fi.',
        ),
      CopiaComConflito(:final registros) => (
          PaMensagemEstado.pendente,
          'pendente: $registros alterações na fila',
        ),
      CopiaDesligada() => (
          PaMensagemEstado.pendente,
          'pendente: 0 alterações na fila',
        ),
    };

/// Tela 16 "Cópia remota" (`pacote-5` → 16; RF15; P5-3.3).
class DialogoCopiaRemota extends ConsumerStatefulWidget {
  const DialogoCopiaRemota({
    super.key,
    this.estadoOverride,
    this.temWifiOverride,
    this.aoTentarAgora,
    this.aoResolverConflito,
  });

  static const titulo = 'Cópia remota';
  static const textoFixo = 'Pendente: alterações na fila.\n'
      'Sincronizado: cópia atualizada.\n'
      'Falha: dados locais preservados.';
  static const botaoResolverConflito = 'Resolver conflito';
  static const botaoTentarAgora = 'Tentar agora';
  static const botaoVoltar = 'Voltar';

  final EstadoCopia? estadoOverride;
  final bool? temWifiOverride;
  final Future<void> Function()? aoTentarAgora;
  final VoidCallback? aoResolverConflito;

  @override
  ConsumerState<DialogoCopiaRemota> createState() => _DialogoCopiaRemotaState();
}

class _DialogoCopiaRemotaState extends ConsumerState<DialogoCopiaRemota> {
  bool _sincronizando = false;
  bool _temWifi = false;

  @override
  void initState() {
    super.initState();
    _verificarWifi();
  }

  Future<void> _verificarWifi() async {
    if (widget.temWifiOverride != null) {
      setState(() => _temWifi = widget.temWifiOverride!);
      return;
    }
    try {
      final wifi = await ref.read(verificadorWifiProvider).estaNoWifi();
      if (mounted) setState(() => _temWifi = wifi);
    } catch (_) {
      // Sem plugin em testes de widget.
    }
  }

  Future<void> _tentarAgora() async {
    if (_sincronizando) return;
    setState(() => _sincronizando = true);
    try {
      if (widget.aoTentarAgora != null) {
        await widget.aoTentarAgora!();
      } else {
        await ref.read(motorSyncProvider).executarEnvio();
      }
    } finally {
      if (mounted) setState(() => _sincronizando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = widget.estadoOverride ??
        ref.watch(estadoCopiaProvider).value ??
        const CopiaDesligada();
    final (variante, textoMensagem) = mensagemCopiaRemota(estado);
    final temWifi = widget.temWifiOverride ?? _temWifi;

    return PaDialogo(
      titulo: DialogoCopiaRemota.titulo,
      subtitulo: subtituloCopiaRemota(estado, sincronizando: _sincronizando),
      texto: DialogoCopiaRemota.textoFixo,
      campos: [
        PaMensagem(estado: variante, texto: textoMensagem),
      ],
      botoes: [
        if (estado is CopiaComConflito)
          PaBotao.primario(
            texto: DialogoCopiaRemota.botaoResolverConflito,
            aoTocar: _sincronizando
                ? null
                : () {
                    if (widget.aoResolverConflito != null) {
                      widget.aoResolverConflito!();
                      return;
                    }
                    final nav = Navigator.of(context);
                    final ctx = nav.context;
                    nav.pop();
                    abrirConferirVersoes(ctx);
                  },
          ),
        if (estado is CopiaComFalha && temWifi)
          PaBotao.primario(
            texto: DialogoCopiaRemota.botaoTentarAgora,
            carregando: _sincronizando,
            aoTocar: _sincronizando ? null : _tentarAgora,
          ),
        PaBotao.secundario(
          texto: DialogoCopiaRemota.botaoVoltar,
          aoTocar: _sincronizando ? null : () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
