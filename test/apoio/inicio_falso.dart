import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:petamigo/core/sugestao.dart';
import 'package:petamigo/features/evolucao/apresentacao/providers/ultima_pesagem_provider.dart';
import 'package:petamigo/features/lembretes/apresentacao/providers/lembretes_provider.dart';
import 'package:petamigo/features/inicio/apresentacao/providers/sugestoes_provider.dart';
import 'package:petamigo/features/inicio/domain/repositorios/sugestoes_adiadas_repositorio.dart';
import 'package:petamigo/features/privacidade/apresentacao/providers/estado_copia_provider.dart';
import 'package:petamigo/features/privacidade/apresentacao/providers/privacidade_providers.dart';
import 'package:petamigo/features/privacidade/domain/entidades/estado_copia.dart';

import 'diario_falso.dart';
import 'pets_falsos.dart';

/// "Agora não" falso: só anota o que foi adiado.
final class AdiadasFalsas implements SugestoesAdiadasRepositorio {
  final adiadas = <TipoSugestao, DateTime>{};

  @override
  Stream<Map<TipoSugestao, DateTime>> observar() => Stream.value(const {});

  @override
  Future<void> adiar(TipoSugestao tipo, DateTime em) async => adiadas[tipo] = em;
}

/// Overrides de privacidade sem abrir o banco (cópia desligada e sem remoção pendente).
List<Override> get overridesPrivacidadeFalsa => [
  estadoCopiaProvider.overrideWith((ref) => Stream.value(const CopiaDesligada())),
  mensagemRemocaoRemotaProvider.overrideWith((ref) => Stream.value(null)),
];

/// Overrides para montar o app inteiro (com a aba Início real) sem abrir o
/// banco: pets falsos, nenhuma pesagem e nenhuma sugestão adiada.
List<Override> overridesSemBanco([PetsFalsos? pets]) => [
  ...(pets ?? PetsFalsos()).overrides,
  ...DiarioFalsos().overrides,
  ...overridesPrivacidadeFalsa,
  ultimaPesagemProvider.overrideWith((ref, petId) => Stream.value(null)),
  lembretesProvider.overrideWith((ref, petId) => Stream.value([])),
  sugestoesAdiadasRepositorioProvider.overrideWithValue(AdiadasFalsas()),
];
