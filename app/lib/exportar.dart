// A janela de exportar para Android. Quem monta e assina o APK é o player (`--empacotar-apk`).
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'dados_do_app.dart';
import 'tema.dart';

/// Nome, versão e identificação do app. Devolve os dados a usar, ou `null` se a pessoa desistiu.
class DialogoApk extends StatefulWidget {
  const DialogoApk({super.key, required this.dados, required this.assinaturas});
  final DadosDoApp dados;
  final Assinaturas assinaturas;
  @override
  State<DialogoApk> createState() => _DialogoApkState();
}

class _DialogoApkState extends State<DialogoApk> {
  DadosDoApp get d => widget.dados;
  late final _nome = TextEditingController(text: d.nome);
  late final _versao = TextEditingController(text: d.exportado ? proximaVersao(d.versao) : d.versao);
  late final _pacote = TextEditingController(text: d.pacote);
  String _aviso = '';

  @override
  void dispose() {
    _nome.dispose();
    _versao.dispose();
    _pacote.dispose();
    super.dispose();
  }

  bool get _falta => widget.assinaturas.para(d) == null;

  void _exportar() {
    final nome = _nome.text.trim(), versao = _versao.text.trim(), pacote = _pacote.text.trim();
    final erro = nome.isEmpty || nome.length > 50
        ? 'O nome tem de 1 a 50 letras.'
        : versao.isEmpty || versao.length > 30
            ? 'Escreva a versão, como 1.0.'
            : !pacoteValido(pacote)
                ? 'A identificação usa letras minúsculas, números e _, como com.veyra.meu_jogo.'
                : _falta && pacote == d.pacote
                    ? 'Mude a identificação: com a de antes e outra assinatura, o celular recusa o APK.'
                    : null;
    if (erro != null) return setState(() => _aviso = erro);
    Navigator.of(context).pop(DadosDoApp(
      idJogo: d.idJogo, pacote: pacote, nome: nome, versao: versao,
      // Sem a assinatura de antes: sai com a deste computador, como app novo.
      codigo: _falta ? 0 : d.codigo, assinatura: _falta ? '' : d.assinatura,
    ));
  }

  Future<void> _copiar() async {
    final de = widget.assinaturas.para(d);
    if (de == null) return;
    final l = await getSaveLocation(suggestedName: 'assinatura-veyra.pem', confirmButtonText: 'Guardar');
    if (l == null || !mounted) return;
    try {
      File(de).copySync(l.path);
      setState(() => _aviso = 'Cópia guardada. Não a mande a ninguém: quem a tem pode fazer atualizações do seu jogo.');
    } on FileSystemException catch (e) {
      setState(() => _aviso = 'Não deu para guardar: ${e.message}');
    }
  }

  Future<void> _trazer() async {
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Assinatura', extensions: ['pem'])]);
    if (f == null || !mounted) return;
    try {
      final marca = widget.assinaturas.trazer(f.path);
      setState(() => _aviso = marca == null
          ? 'Este arquivo não é uma assinatura da Veyra.'
          : d.assinatura.isNotEmpty && marca != d.assinatura
              ? 'Assinatura guardada, mas não é a deste jogo.'
              : 'Assinatura pronta a usar.');
    } on FileSystemException catch (e) {
      setState(() => _aviso = 'Não deu para usar: ${e.message}');
    }
  }

  Widget _campo(String nome, TextEditingController c, String chave, {bool ativo = true}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          SizedBox(width: DuplaCampos.larguraRotulo, child: Text(nome, style: letra(12, Cores.fraco))),
          Expanded(
            child: TextField(key: ValueKey(chave), controller: c, enabled: ativo, style: letraCampo(), decoration: decoracaoCampo(), onSubmitted: (_) => _exportar()),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final tem = !_falta && File(widget.assinaturas.para(d)!).existsSync();
    return Dialog(
      backgroundColor: Cores.painel,
      shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
      child: Container(
        width: 460,
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Exportar para Android', style: tituloDialogo()),
          const SizedBox(height: 12),
          _campo('Nome', _nome, 'apk-nome'),
          _campo('Versão', _versao, 'apk-versao'),
          _campo('Identificação', _pacote, 'apk-pacote', ativo: !d.exportado || _falta),
          Text(
            d.exportado
                ? 'Atualização da versão ${d.versao}. Quem já tem o jogo instala por cima e continua com o que salvou.'
                : 'A identificação é o endereço do app no Android e fica fixa depois da primeira exportação.',
            style: letra(11.5, Cores.fraco),
          ),
          const SizedBox(height: 14),
          Text('Assinatura', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Cores.texto)),
          const SizedBox(height: 4),
          Text(
            _falta
                ? 'A assinatura usada antes neste jogo não está neste computador. Traga a cópia para o atualizar. Sem ela, só dá para exportar com outra identificação, como app novo.'
                : tem
                    ? 'Fica só neste computador. Guarde uma cópia: sem ela não há como atualizar os jogos já instalados.'
                    : 'É criada agora, neste computador, e serve para todos os seus jogos.',
            key: const ValueKey('apk-assinatura'),
            style: letra(11.5, _falta ? Cores.erro : Cores.fraco),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Botao('Guardar cópia…', key: const ValueKey('apk-copiar'), onPressed: tem ? _copiar : null),
            Botao('Usar uma cópia…', key: const ValueKey('apk-trazer'), onPressed: _trazer),
          ]),
          if (_aviso.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_aviso, key: const ValueKey('apk-aviso'), style: letra(11.5, Cores.texto))),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            Botao('Cancelar', onPressed: () => Navigator.of(context).pop()),
            const SizedBox(width: 6),
            Botao(_falta ? 'Exportar como app novo' : 'Exportar', key: const ValueKey('apk-exportar'), destaque: true, onPressed: _exportar),
          ]),
        ]),
      ),
    );
  }
}
