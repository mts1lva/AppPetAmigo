import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/repositorios/resolucao_conflitos.dart';
import '../providers/privacidade_providers.dart';

/// Abre a tela 17 "Conferir versões" para o próximo conflito pendente.
Future<void> abrirConferirVersoes(BuildContext context, {ConflitoPendente? conflito}) {
  return mostrarPaDialogo<void>(
    context,
    builder: (_) => DialogoConferirVersoes(conflitoInicial: conflito),
  );
}

/// Tela 17 "Conferir versões" (`pacote-5` → 17; P-28; P5-3.4).
///
/// Mostra um conflito por vez, lado a lado ("Neste aparelho" / "Na cópia").
/// "Voltar" fecha mantendo o conflito pendente.
class DialogoConferirVersoes extends ConsumerStatefulWidget {
  const DialogoConferirVersoes({
    super.key,
    this.conflitoInicial,
    this.aoManterLocal,
    this.aoUsarCopia,
  });

  static const titulo = 'Conferir versões';
  static const botaoManterLocal = 'Manter versão local';
  static const botaoUsarCopia = 'Usar versão da cópia';
  static const botaoVoltar = 'Voltar';

  final ConflitoPendente? conflitoInicial;
  final Future<void> Function(ConflitoPendente)? aoManterLocal;
  final Future<void> Function(ConflitoPendente)? aoUsarCopia;

  @override
  ConsumerState<DialogoConferirVersoes> createState() =>
      _DialogoConferirVersoesState();
}

class _DialogoConferirVersoesState extends ConsumerState<DialogoConferirVersoes> {
  ConflitoPendente? _conflito;
  bool _carregando = true;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    if (widget.conflitoInicial != null) {
      _conflito = widget.conflitoInicial;
      _carregando = false;
    } else {
      _carregar();
    }
  }

  Future<void> _carregar() async {
    final proximo = await ref.read(resolucaoConflitosProvider).proximoConflito();
    if (mounted) {
      setState(() {
        _conflito = proximo;
        _carregando = false;
      });
    }
  }

  Future<void> _resolver(bool manterLocal) async {
    final conflito = _conflito;
    if (conflito == null || _salvando) return;
    setState(() => _salvando = true);
    try {
      if (manterLocal) {
        if (widget.aoManterLocal != null) {
          await widget.aoManterLocal!(conflito);
        } else {
          await ref.read(resolucaoConflitosProvider).manterVersaoLocal(conflito);
        }
      } else {
        if (widget.aoUsarCopia != null) {
          await widget.aoUsarCopia!(conflito);
        } else {
          await ref.read(resolucaoConflitosProvider).usarVersaoDaCopia(conflito);
        }
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return PaDialogo(
        titulo: DialogoConferirVersoes.titulo,
        botoes: [
          PaBotao.secundario(
            texto: DialogoConferirVersoes.botaoVoltar,
            aoTocar: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }

    final conflito = _conflito;
    if (conflito == null) {
      return PaDialogo(
        titulo: DialogoConferirVersoes.titulo,
        texto: 'Não há conflitos pendentes.',
        botoes: [
          PaBotao.secundario(
            texto: DialogoConferirVersoes.botaoVoltar,
            aoTocar: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }

    return PaDialogo(
      titulo: DialogoConferirVersoes.titulo,
      subtitulo: 'A mesma ${conflito.nomeRegistro} foi editada em dois aparelhos.',
      texto: 'Neste aparelho: ${conflito.resumoLocal}\n'
          'Na cópia: ${conflito.resumoRemoto}\n'
          'Escolha a versão. Exclusões confirmadas têm precedência.',
      botoes: [
        if (!conflito.remotoExcluido)
          PaBotao.primario(
            texto: DialogoConferirVersoes.botaoManterLocal,
            carregando: _salvando,
            aoTocar: _salvando ? null : () => _resolver(true),
          ),
        PaBotao.primario(
          texto: DialogoConferirVersoes.botaoUsarCopia,
          carregando: _salvando,
          aoTocar: _salvando ? null : () => _resolver(false),
        ),
        PaBotao.secundario(
          texto: DialogoConferirVersoes.botaoVoltar,
          aoTocar: _salvando ? null : () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
