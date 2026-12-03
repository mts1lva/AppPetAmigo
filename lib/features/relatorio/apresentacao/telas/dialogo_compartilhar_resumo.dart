import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/tema/tipografia.dart';
import '../../../../core/relogio.dart';
import '../../../../core/ui/ui.dart';
import '../../domain/resumo_consulta.dart';
import '../providers/resumo_provider.dart';

Future<void> abrirCompartilharResumo(BuildContext context, {required String petId}) =>
    mostrarPaDialogo<void>(context, builder: (_) => DialogoCompartilharResumo(petId: petId));

class DialogoCompartilharResumo extends ConsumerStatefulWidget {
  const DialogoCompartilharResumo({super.key, required this.petId});
  final String petId;
  @override
  ConsumerState<DialogoCompartilharResumo> createState() => _DialogoCompartilharResumoState();
}

class _DialogoCompartilharResumoState extends ConsumerState<DialogoCompartilharResumo> {
  late DateTime _inicio, _fim;
  String? _erro;
  var _gerando = false;
  @override
  void initState() {
    super.initState();
    final agora = ref.read(agoraProvider)();
    _fim = DateTime(agora.year, agora.month, agora.day);
    _inicio = DateTime(_fim.year, _fim.month, _fim.day - 30);
  }

  Future<void> _compartilhar() async {
    if (_gerando) return;
    final erro = validarPeriodoResumo(_inicio, _fim);
    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }
    setState(() {
      _gerando = true;
      _erro = null;
    });
    try {
      await ref.read(compartilharResumoProvider)(widget.petId, _inicio, _fim);
    } catch (_) {
      if (mounted) setState(() => _erro = 'Não foi possível gerar ou compartilhar o PDF. Tente novamente.');
    } finally {
      if (mounted) setState(() => _gerando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hoje = ref.watch(agoraProvider)();
    return PopScope(
      canPop: !_gerando,
      child: PaDialogo(
        titulo: 'Compartilhar resumo',
        subtitulo: 'Somente quando você solicitar.',
        texto: 'Gera um PDF com perfil, meta, indicadores, gráfico, alimentação, atividades, pesagens e lacunas. Revise antes de enviar.',
        campos: [
          PaCampoData(
            rotulo: 'Início',
            valor: _inicio,
            ultimaData: hoje,
            aoEscolher: _gerando
                ? null
                : (d) => setState(() {
                    _inicio = d;
                    _erro = null;
                  }),
          ),
          PaCampoData(
            rotulo: 'Fim',
            valor: _fim,
            ultimaData: hoje,
            aoEscolher: _gerando
                ? null
                : (d) => setState(() {
                    _fim = d;
                    _erro = null;
                  }),
          ),
          if (_erro != null) Text(_erro!, style: PaTexto.corpo),
        ],
        botoes: [
          PaBotao.primario(
            texto: 'Abrir compartilhamento',
            aoTocar: _compartilhar,
            carregando: _gerando,
            rotuloCarregando: 'Gerando PDF…',
          ),
          PaBotao.secundario(texto: 'Voltar', aoTocar: _gerando ? null : () => Navigator.of(context).pop()),
        ],
      ),
    );
  }
}
