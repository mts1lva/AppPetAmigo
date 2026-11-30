import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/tema/cores.dart';
import '../../../../app/tema/tipografia.dart';
import '../../../../core/ui/ui.dart';
import '../../data/repositorios/servico_copia_remota.dart';
import '../../domain/entidades/estado_copia.dart';
import '../providers/estado_copia_provider.dart';
import '../providers/privacidade_providers.dart';
import 'dialogo_copia_remota.dart';

/// Abre a tela 15 "Cópia remota opcional" (substituindo o diálogo anterior).
Future<void> abrirCopiaRemotaOpcional(BuildContext context) {
  return mostrarPaDialogo<void>(
    context,
    builder: (_) => const DialogoCopiaRemotaOpcional(),
  );
}

/// Tela 15 "Cópia remota opcional" (`pacote-5` → 15; RF15; P5-3.2).
class DialogoCopiaRemotaOpcional extends ConsumerStatefulWidget {
  const DialogoCopiaRemotaOpcional({
    super.key,
    this.emailInicial,
    this.copiaAtivaOverride,
    this.aoAtivar,
    this.aoDesativar,
  });

  static const titulo = 'Cópia remota opcional';
  static const subtitulo = 'A conta só é necessária para esta opção.';
  static const texto = 'Sincronização só por Wi-Fi; o uso local continua livre.';
  static const botaoAtivar = 'Ativar e aguardar Wi-Fi';
  static const botaoVerSituacao = 'Ver situação da cópia';
  static const botaoDesativar = 'Desativar cópia';
  static const botaoVoltar = 'Voltar';
  static const mensagemSemWifi = 'Conecte-se a um Wi-Fi para ativar.';

  final String? emailInicial;
  final bool? copiaAtivaOverride;
  final Future<ResultadoAtivacaoCopia> Function(String email, String senha)? aoAtivar;
  final Future<void> Function()? aoDesativar;

  @override
  ConsumerState<DialogoCopiaRemotaOpcional> createState() =>
      _DialogoCopiaRemotaOpcionalState();
}

class _DialogoCopiaRemotaOpcionalState
    extends ConsumerState<DialogoCopiaRemotaOpcional> {
  late final TextEditingController _emailController;
  final TextEditingController _senhaController = TextEditingController();
  final FocusNode _focoEmail = FocusNode();
  final FocusNode _focoSenha = FocusNode();

  String? _erroEmail;
  String? _erroSenha;
  String? _mensagemAviso;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.emailInicial ?? '');
  }

  @override
  void dispose() {
    _emailController.dispose();
    _senhaController.dispose();
    _focoEmail.dispose();
    _focoSenha.dispose();
    super.dispose();
  }

  Future<void> _ativar() async {
    if (_ocupado) return;
    final email = _emailController.text.trim();
    final senha = _senhaController.text;

    String? erroEmail;
    String? erroSenha;
    if (email.isEmpty || !email.contains('@')) {
      erroEmail = 'Informe um e-mail válido.';
    }
    if (senha.length < 6) {
      erroSenha = 'A senha precisa ter pelo menos 6 caracteres.';
    }
    if (erroEmail != null || erroSenha != null) {
      setState(() {
        _erroEmail = erroEmail;
        _erroSenha = erroSenha;
        _mensagemAviso = null;
      });
      if (erroEmail != null) {
        _focoEmail.requestFocus();
      } else {
        _focoSenha.requestFocus();
      }
      return;
    }

    setState(() {
      _ocupado = true;
      _erroEmail = null;
      _erroSenha = null;
      _mensagemAviso = null;
    });

    try {
      final resultado = widget.aoAtivar != null
          ? await widget.aoAtivar!(email, senha)
          : await ref.read(servicoCopiaRemotaProvider).ativar(email: email, senha: senha);

      if (!mounted) return;
      switch (resultado) {
        case ResultadoAtivacaoCopia.ativada:
          final nav = Navigator.of(context);
          final ctx = nav.context;
          nav.pop();
          if (ctx.mounted) {
            await abrirCopiaRemota(ctx);
          }
        case ResultadoAtivacaoCopia.semWifi:
          setState(() => _mensagemAviso = DialogoCopiaRemotaOpcional.mensagemSemWifi);
        case ResultadoAtivacaoCopia.credenciaisInvalidas:
          setState(() => _mensagemAviso = 'Confira o e-mail e a senha.');
        case ResultadoAtivacaoCopia.erro:
          setState(() => _mensagemAviso = 'Não foi possível ativar agora. Tente no próximo Wi-Fi.');
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _desativar() async {
    if (_ocupado) return;
    final confirmou = await mostrarPaDialogo<bool>(
      context,
      builder: (contexto) => PaDialogo(
        titulo: 'Desativar cópia remota',
        texto: 'A cópia já enviada continua guardada na sua conta. '
            'Para apagá-la, use Excluir todos os dados.',
        botoes: [
          PaBotao.primario(
            texto: 'Desativar',
            aoTocar: () => Navigator.of(contexto).pop(true),
          ),
          PaBotao.secundario(
            texto: 'Cancelar',
            aoTocar: () => Navigator.of(contexto).pop(false),
          ),
        ],
      ),
    );
    if (confirmou != true || !mounted) return;

    setState(() => _ocupado = true);
    try {
      if (widget.aoDesativar != null) {
        await widget.aoDesativar!();
      } else {
        await ref.read(servicoCopiaRemotaProvider).desativar();
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(estadoCopiaProvider).value;
    final ligada = widget.copiaAtivaOverride ?? (estado != null && estado is! CopiaDesligada);
    final emailConta = !ligada
        ? ''
        : (widget.emailInicial ?? ref.read(autenticacaoCopiaProvider).emailAtual ?? '');

    return PaDialogo(
      titulo: DialogoCopiaRemotaOpcional.titulo,
      subtitulo: DialogoCopiaRemotaOpcional.subtitulo,
      texto: DialogoCopiaRemotaOpcional.texto,
      campos: ligada
          ? [
              PaCampoAcao(
                rotulo: 'E-mail',
                valorTexto: emailConta,
                aoTocar: null,
              ),
            ]
          : [
              PaCampo(
                rotulo: 'E-mail',
                controller: _emailController,
                focusNode: _focoEmail,
                erro: _erroEmail,
                acaoTeclado: TextInputAction.next,
              ),
              PaCampo(
                rotulo: 'Senha',
                controller: _senhaController,
                focusNode: _focoSenha,
                erro: _erroSenha,
                ocultarTexto: true,
                acaoTeclado: TextInputAction.done,
              ),
              if (_mensagemAviso != null)
                Text(
                  _mensagemAviso!,
                  style: PaTexto.legenda.copyWith(color: PaCores.erro),
                ),
            ],
      botoes: ligada
          ? [
              PaBotao.primario(
                texto: DialogoCopiaRemotaOpcional.botaoVerSituacao,
                aoTocar: _ocupado
                    ? null
                    : () {
                        final nav = Navigator.of(context);
                        final ctx = nav.context;
                        nav.pop();
                        abrirCopiaRemota(ctx);
                      },
              ),
              PaBotao.primario(
                texto: DialogoCopiaRemotaOpcional.botaoDesativar,
                carregando: _ocupado,
                aoTocar: _ocupado ? null : _desativar,
              ),
              PaBotao.secundario(
                texto: DialogoCopiaRemotaOpcional.botaoVoltar,
                aoTocar: _ocupado ? null : () => Navigator.of(context).pop(),
              ),
            ]
          : [
              PaBotao.primario(
                texto: DialogoCopiaRemotaOpcional.botaoAtivar,
                carregando: _ocupado,
                aoTocar: _ocupado ? null : _ativar,
              ),
              PaBotao.secundario(
                texto: DialogoCopiaRemotaOpcional.botaoVoltar,
                aoTocar: _ocupado ? null : () => Navigator.of(context).pop(),
              ),
            ],
    );
  }
}
