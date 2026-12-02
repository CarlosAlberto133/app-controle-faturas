import 'package:flutter/material.dart';

import '../core.dart';
import '../nativo.dart';
import '../repo.dart';
import 'compra.dart';
import 'widgets.dart';

/// Dinheiro que entrou ou saiu fora do cartão de crédito (pix, débito, boleto, dinheiro...).
class TelaMovimento extends StatefulWidget {
  final Repo repo;
  final Movimento? editar;
  final Pendente? pendente;
  final bool entrada;
  const TelaMovimento({super.key, required this.repo, this.editar, this.pendente, this.entrada = false});
  @override
  State<TelaMovimento> createState() => _TelaMovimentoState();
}

class _TelaMovimentoState extends State<TelaMovimento> {
  final _valor = TextEditingController();
  final _contraparte = TextEditingController();
  final _desc = TextEditingController();
  late bool _entrada;
  late String _forma;
  late DateTime _data;
  bool _ocupado = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    final m = widget.editar, p = widget.pendente;
    _entrada = m?.entrada ?? p?.ehEntrada ?? widget.entrada;
    _forma = m?.forma ?? p?.forma ?? 'pix';
    _data = m?.data ?? p?.quando ?? DateTime.now();
    if (m != null) {
      _valor.text = brl(m.valor);
      _contraparte.text = m.contraparte;
      _desc.text = m.descricao;
    } else if (p != null) {
      _valor.text = brl(p.valor);
      _contraparte.text = p.loja;
    }
  }

  Future<void> _salvar() async {
    final v = lerCentavos(_valor.text);
    if (v <= 0) return setState(() => _erro = 'Informe o valor.');
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await widget.repo.salvarMovimento(Movimento(
        id: widget.editar?.id,
        entrada: _entrada,
        forma: _forma,
        descricao: _desc.text.trim(),
        contraparte: _contraparte.text.trim(),
        valor: v,
        data: _data,
      ));
      if (widget.pendente != null) await Nativo.removerPendente(widget.pendente!.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      setState(() => _erro = 'Não consegui salvar. Verifique a internet.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// Compra no cartão de crédito: abre o formulário completo (parcelas, cartão, para quem).
  void _irParaCredito() {
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => TelaCompra(
        repo: widget.repo,
        valorInicial: lerCentavos(_valor.text),
        lojaInicial: _contraparte.text.trim(),
        descInicial: _desc.text.trim(),
        dataInicial: _data,
      ),
    ));
  }

  Future<void> _excluir() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Excluir?'),
        content: Text('${widget.editar!.titulo} · ${brl(widget.editar!.valor)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Excluir', style: TextStyle(color: Color(0xFFB3261E)))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.repo.excluirMovimento(widget.editar!.id!);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) avisar(context, 'Não consegui excluir. Verifique a internet.');
    }
  }

  Future<void> _escolherData() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 366)),
      locale: const Locale('pt', 'BR'),
    );
    if (d != null) setState(() => _data = d);
  }

  @override
  Widget build(BuildContext context) {
    final cor = _entrada ? Cores.verde : const Color(0xFFB3261E);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.editar != null ? 'Editar' : (_entrada ? 'Dinheiro que entrou' : 'Dinheiro que saiu'),
            style: const TextStyle(fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        actions: [
          if (widget.editar != null) IconButton(onPressed: _excluir, icon: const Icon(Icons.delete_outline), tooltip: 'Excluir'),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        if (widget.pendente != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Cores.lima, borderRadius: BorderRadius.circular(12)),
            child: Text('${widget.pendente!.rotulo}: valor e data vieram do aviso do banco. Confira e salve.',
                style: const TextStyle(fontSize: 13, color: Color(0xFF06352D), height: 1.4)),
          ),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Saiu'), icon: Icon(Icons.arrow_upward)),
            ButtonSegment(value: true, label: Text('Entrou'), icon: Icon(Icons.arrow_downward)),
          ],
          selected: {_entrada},
          onSelectionChanged: (v) => setState(() => _entrada = v.first),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _valor,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          autofocus: widget.editar == null && widget.pendente == null,
          inputFormatters: [FormatoReais()],
          style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: cor, letterSpacing: -1),
          decoration: const InputDecoration(
            hintText: r'R$ 0,00',
            border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
          ),
        ),
        _rotulo('Como'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!_entrada && widget.editar == null && widget.pendente == null && widget.repo.usarCartao)
            ChoiceChip(
              avatar: const Icon(Icons.credit_card, size: 18),
              label: const Text('Crédito'),
              selected: false,
              onSelected: (_) => _irParaCredito(),
            ),
          for (final e in Movimento.formas.entries)
            ChoiceChip(
              avatar: Icon(Movimento.icones[e.key], size: 18, color: _forma == e.key ? Colors.white : Cores.tinta),
              label: Text(e.value),
              selected: _forma == e.key,
              showCheckmark: false,
              selectedColor: Cores.tinta,
              labelStyle: TextStyle(fontWeight: FontWeight.w600, color: _forma == e.key ? Colors.white : Cores.tinta),
              onSelected: (_) => setState(() => _forma = e.key),
            ),
        ]),
        const SizedBox(height: 16),
        _rotulo(_entrada ? 'De quem' : 'Para quem ou onde'),
        TextField(
          controller: _contraparte,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: _entrada ? 'Ex.: Empresa, cliente, Mãe' : 'Ex.: Mercado, Maria, conta de luz',
            prefixIcon: Icon(_entrada ? Icons.person_outline : Icons.storefront_outlined),
          ),
        ),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _rotulo('Descrição'),
              TextField(controller: _desc, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Opcional')),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _rotulo('Data'),
              InkWell(
                onTap: _escolherData,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: const InputDecoration(),
                  child: Text('${dd(_data.day)}/${dd(_data.month)}/${_data.year}', style: const TextStyle(fontSize: 16)),
                ),
              ),
            ]),
          ),
        ]),
        if (_erro != null) ...[
          const SizedBox(height: 12),
          Text(_erro!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 14)),
        ],
      ]),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Cores.linha))),
          child: FilledButton(onPressed: _ocupado ? null : _salvar, child: Text(_ocupado ? 'Salvando…' : 'Salvar')),
        ),
      ),
    );
  }

  Widget _rotulo(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: const TextStyle(fontSize: 14, color: Cores.suave, fontWeight: FontWeight.w500)),
      );
}

void abrirMovimento(BuildContext context, Repo repo, {Movimento? editar, Pendente? pendente, bool entrada = false}) {
  Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TelaMovimento(repo: repo, editar: editar, pendente: pendente, entrada: entrada)));
}
