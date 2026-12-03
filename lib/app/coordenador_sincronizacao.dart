import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/privacidade/apresentacao/providers/privacidade_providers.dart';
import '../core/sync/sincronizacao_continua.dart';

/// Os plugins são inicializados no main antes de montar este coordenador.
class CoordenadorSincronizacao extends ConsumerStatefulWidget {
  const CoordenadorSincronizacao({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<CoordenadorSincronizacao> createState() => _CoordenadorSincronizacaoState();
}

class _CoordenadorSincronizacaoState extends ConsumerState<CoordenadorSincronizacao>
    with WidgetsBindingObserver {
  late final SincronizacaoContinua _sincronizacao;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sincronizacao = ref.read(sincronizacaoContinuaProvider)..iniciar();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sincronizacao.solicitar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_sincronizacao.parar());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
