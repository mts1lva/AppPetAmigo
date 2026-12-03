import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../providers/privacidade_providers.dart';

Future<void> abrirConfirmacaoExclusaoRemota(BuildContext context) =>
    mostrarPaDialogo<void>(context, builder: (_) => const DialogoConfirmarExclusaoRemota());

class DialogoConfirmarExclusaoRemota extends ConsumerStatefulWidget {
  const DialogoConfirmarExclusaoRemota({super.key});
  @override
  ConsumerState<DialogoConfirmarExclusaoRemota> createState() => _ConfirmarExclusaoState();
}

class _ConfirmarExclusaoState extends ConsumerState<DialogoConfirmarExclusaoRemota> {
  final _email = TextEditingController();
  final _senha = TextEditingController();
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    if (_ocupado) return;
    if (!_email.text.contains('@') || _senha.text.isEmpty) {
      setState(() => _erro = 'Informe o e-mail e a senha da cópia remota.');
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final concluiu = await ref.read(confirmarContaExclusaoProvider)(_email.text, _senha.text);
      if (!mounted) return;
      if (concluiu) {
        Navigator.of(context).pop();
      } else {
        setState(() => _erro = 'Conecte-se ao Wi-Fi para concluir a remoção.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _erro = 'Não foi possível concluir. Confira a conta da cópia e tente novamente no Wi-Fi.',
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_ocupado,
    child: PaDialogo(
      titulo: 'Concluir remoção da cópia',
      texto: 'Confirme a conta usada na cópia para concluir a exclusão dos dados remotos e da conta. A senha não é guardada.',
      campos: [
        PaCampo(rotulo: 'E-mail', controller: _email),
        PaCampo(rotulo: 'Senha', controller: _senha, ocultarTexto: true),
        if (_erro != null) PaMensagem(estado: PaMensagemEstado.falha, texto: _erro!),
      ],
      botoes: [
        PaBotao.perigo(
          texto: 'Confirmar e concluir',
          carregando: _ocupado,
          aoTocar: _ocupado ? null : _confirmar,
        ),
        PaBotao.secundario(texto: 'Voltar', aoTocar: _ocupado ? null : () => Navigator.of(context).pop()),
      ],
    ),
  );
}
