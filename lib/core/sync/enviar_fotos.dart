import '../banco/daos/config_dao.dart';
import '../banco/database.dart';
import '../../features/pets/data/fotos/fotos_pet_sync.dart';
import '../../features/pets/data/mapeadores/foto_pet_mapeador.dart';
import '../../features/pets/domain/entidades/pet.dart';
import 'fila_sync.dart';
import 'remoto_sync.dart';
import 'wifi.dart';

/// P-27: fotos seguem o lote confirmado do pet, fora do WriteBatch.
final class EnviarFotos {
  EnviarFotos({required this.banco, required this.remoto, required this.wifi, required this.fotos});
  final BancoLocal banco;
  final RemotoSync remoto;
  final VerificadorWifi wifi;
  final FotosPetSync fotos;
  Future<void> executar() async {
    if (await banco.configDao.ler(ChavesConfig.copiaRemotaAtiva) != 'true' || !await wifi.estaNoWifi()) {
      return;
    }
    final uid = await banco.configDao.ler(ChavesConfig.uid);
    if (uid == null) return;
    final dispositivo = await banco.configDao.ler(ChavesConfig.dispositivoId) ?? 'aparelho-local';
    final pets = await (banco.select(
      banco.pets,
    )..where((p) => p.estadoSync.equals(EstadoSync.sincronizado.name))).get();
    await remoto.ligarRede();
    try {
      for (final p in pets) {
        if (!await wifi.estaNoWifi()) throw StateError('Wi-Fi desconectado.');
        if (p.versaoRemota != p.versao) continue;
        final anterior = (await remoto.buscarDocumentos(uid, ColecoesSync.fotos, [p.id]))[p.id];
        final excluir = p.excluido || p.fotoArquivo == null;
        if (excluir) {
          if (anterior == null || anterior.excluido) continue;
          await remoto.enviarDocumentoUnico(
            uid,
            EscritaLote(
              colecao: ColecoesSync.fotos,
              id: p.id,
              dados: const {},
              versao: p.versao,
              dispositivoId: dispositivo,
              excluido: true,
            ),
          );
        } else {
          if (anterior != null && !anterior.excluido && anterior.versao == p.versao) continue;
          final pet = Pet(
            id: p.id,
            nome: p.nome,
            especie: Especie.values.byName(p.especie),
            sexo: Sexo.values.byName(p.sexo),
            idadeMeses: p.idadeMeses,
            idadeInformadaEm: p.idadeInformadaEm,
            castrado: p.castrado,
            nivelAtividade: NivelAtividade.values.byName(p.nivelAtividade),
            fotoArquivo: p.fotoArquivo,
          );
          final foto = await fotos.fotoParaEnvio(pet);
          if (foto == null) continue;
          await remoto.enviarDocumentoUnico(
            uid,
            EscritaLote(
              colecao: ColecoesSync.fotos,
              id: p.id,
              dados: const FotoPetMapeador().paraFirestore(foto),
              versao: p.versao,
              dispositivoId: dispositivo,
              excluido: false,
            ),
          );
        }
      }
    } finally {
      await remoto.desligarRede();
    }
  }
}
