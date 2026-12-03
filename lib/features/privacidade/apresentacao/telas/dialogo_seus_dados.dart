import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../../pets/apresentacao/providers/pet_atual_provider.dart';
import '../../../pets/apresentacao/providers/pets_providers.dart';
import '../../domain/entidades/estado_copia.dart';
import '../providers/estado_copia_provider.dart';
import '../providers/privacidade_providers.dart';
import '../../data/repositorios/exclusao_integral_remota.dart';
import 'dialogo_confirmar_exclusao_remota.dart';
import 'dialogo_copia_remota.dart';
import 'dialogo_copia_remota_opcional.dart';

/// Abre a tela 14 "Seus dados", a partir do card "Seu controle" do Início.
Future<void> abrirSeusDados(BuildContext context) {
  return mostrarPaDialogo<void>(context, builder: (_) => const DialogoSeusDados());
}

/// Texto explicativo da tela 14 (`pacote-5` → 14).
String textoSeusDados(String nomePet) =>
    'Perfil, foto e registros servem ao acompanhamento de $nomePet. '
    'Ficam neste aparelho. Você controla a exportação e a exclusão. '
    'Cópia remota é opcional.';

/// Tela 14 "Seus dados" (`pacote-5` → 14; RF14, RF15, RF16, RF17).
class DialogoSeusDados extends ConsumerStatefulWidget {
  const DialogoSeusDados({
    super.key,
    this.aoAbrirCopiaRemota,
    this.aoExportarDados,
    this.aoExcluirTodosOsDados,
  });

  static const tituloSeusDados = 'Seus dados';
  static const subtituloSeusDados = 'O uso essencial funciona sem conta.';
  static const botaoCopiaRemota = 'Cópia remota opcional';
  static const botaoExportarDados = 'Exportar dados';
  static const botaoExcluirTodos = 'Excluir todos os dados';
  static const botaoVoltar = 'Voltar';

  final VoidCallback? aoAbrirCopiaRemota;
  final Future<void> Function()? aoExportarDados;
  final Future<void> Function()? aoExcluirTodosOsDados;

  @override
  ConsumerState<DialogoSeusDados> createState() => _DialogoSeusDadosState();
}

class _DialogoSeusDadosState extends ConsumerState<DialogoSeusDados> {
  bool _ocupado = false;

  Future<void> _exportar() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final acao = widget.aoExportarDados;
      if (acao != null) {
        await acao();
      } else {
        await ref.read(exportarDadosProvider)();
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _excluirTodos() async {
    if (_ocupado) return;
    final confirmou = await confirmarExclusao(context, integral: true);
    if (!confirmou || !mounted) return;

    setState(() => _ocupado = true);
    try {
      if (widget.aoExcluirTodosOsDados != null) {
        await widget.aoExcluirTodosOsDados!();
      } else {
        await ref.read(exclusaoIntegralLocalProvider).executar();
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final petId = ref.watch(petAtualIdProvider).value;
    final pet = petId == null ? null : ref.watch(petProvider(petId)).value;
    final nomePet = pet?.nome ?? 'seu pet';
    final remocao = ref.watch(mensagemRemocaoRemotaProvider).value;

    return PaDialogo(
      titulo: DialogoSeusDados.tituloSeusDados,
      subtitulo: DialogoSeusDados.subtituloSeusDados,
      texto: textoSeusDados(nomePet),
      botoes: [
        if (remocao == mensagemRemocaoRemotaReautenticar)
          PaBotao.secundario(
            texto: 'Concluir remoção da cópia',
            aoTocar: _ocupado
                ? null
                : () {
                    final nav = Navigator.of(context);
                    final ctx = nav.context;
                    nav.pop();
                    abrirConfirmacaoExclusaoRemota(ctx);
                  },
          ),
        PaBotao.primario(
          texto: DialogoSeusDados.botaoCopiaRemota,
          aoTocar: _ocupado
              ? null
              : () {
                  if (widget.aoAbrirCopiaRemota != null) {
                    widget.aoAbrirCopiaRemota!();
                    return;
                  }
                  final estado = ref.read(estadoCopiaProvider).value;
                  final ligada = estado != null && estado is! CopiaDesligada;
                  final nav = Navigator.of(context);
                  final ctx = nav.context;
                  nav.pop();
                  if (ligada) {
                    abrirCopiaRemota(ctx);
                  } else {
                    abrirCopiaRemotaOpcional(ctx);
                  }
                },
        ),
        PaBotao.primario(texto: DialogoSeusDados.botaoExportarDados, aoTocar: _ocupado ? null : _exportar),
        PaBotao.perigo(texto: DialogoSeusDados.botaoExcluirTodos, aoTocar: _ocupado ? null : _excluirTodos),
        PaBotao.secundario(
          texto: DialogoSeusDados.botaoVoltar,
          aoTocar: _ocupado ? null : () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
