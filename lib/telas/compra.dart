import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core.dart';
import '../nativo.dart';
import '../repo.dart';
import 'widgets.dart';

/// Nova compra, edição, ou registro de uma compra avisada pelo Nubank.
class TelaCompra extends StatefulWidget {
  final Repo repo;
  final Compra? editar;
  final Pendente? pendente;
  /// Vindo da tela de saída de dinheiro ao escolher "Crédito".
  final int? valorInicial;
  final String? lojaInicial, descInicial;
  final DateTime? dataInicial;
  const TelaCompra({super.key, required this.repo, this.editar, this.pendente, this.valorInicial, this.lojaInicial, this.descInicial, this.dataInicial});
  @override
  State<TelaCompra> createState() => _TelaCompraState();
}

class _TelaCompraState extends State<TelaCompra> {
  final _valor = TextEditingController();
  final _loja = TextEditingController();
  final _desc = TextEditingController();
  late DateTime _data;
  int _parcelas = 1;
  late String _cartaoId;
  bool _porParcela = false; // digitou o valor de cada parcela em vez do total
  bool _emAndamento = false; // compra antiga, já no meio das parcelas
  int _parcelaAtual = 2;
  int? _faturaEscolhida; // compra em andamento: fatura em que vem a parcela [_parcelaAtual]
  final _para = <String>{};
  bool _ocupado = false;
  String? _erro;

  Repo get repo => widget.repo;

  @override
  void initState() {
    super.initState();
    final c = widget.editar, p = widget.pendente;
    _data = c?.data ?? p?.quando ?? DateTime.now();
    _cartaoId = c?.cartaoId ?? (p != null ? repo.cartaoNubank.id : repo.cartao.id);
    if (repo.cartaoPorId(_cartaoId) == null) _cartaoId = repo.cartao.id;
    if (c != null && c.parcelaInicial > 1) {
      _emAndamento = true;
      _parcelaAtual = c.parcelaInicial;
      _faturaEscolhida = faturaDaData(c.data, (repo.cartaoPorId(c.cartaoId) ?? repo.cartao).fechamento);
    }
    if (c != null) {
      _valor.text = brl(c.valor);
      _loja.text = c.estabelecimento;
      _desc.text = c.descricao;
      _parcelas = c.parcelas;
      _para.addAll(c.para);
    } else if (p != null) {
      _valor.text = brl(p.valor);
      _loja.text = p.loja;
    } else {
      if ((widget.valorInicial ?? 0) > 0) _valor.text = brl(widget.valorInicial!);
      _loja.text = widget.lojaInicial ?? '';
      _desc.text = widget.descInicial ?? '';
      _data = widget.dataInicial ?? _data;
    }
  }

  int get _centavos => lerCentavos(_valor.text);
  int get _total => _porParcela && _parcelas > 1 ? _centavos * _parcelas : _centavos;
  int get _inicial => _emAndamento && _parcelas > 1 ? _parcelaAtual.clamp(1, _parcelas) : 1;
  Cartao get _cartao => repo.cartaoPorId(_cartaoId) ?? repo.cartao;
  bool get _andamento => _emAndamento && _parcelas > 1;
  /// Em andamento: a fatura escolhida (padrão: a que vai pagar agora).
  int get _faturaDaParcela => _faturaEscolhida ?? repo.faturaParaPagar(_cartao);
  DateTime get _dataFinal => _andamento ? dataNaFatura(_faturaDaParcela, _cartao) : _data;

  Future<void> _salvar() async {
    if (_centavos <= 0) return setState(() => _erro = 'Informe o valor da compra.');
    if (_loja.text.trim().isEmpty && _desc.text.trim().isEmpty) {
      return setState(() => _erro = 'Diga onde foi ou o que foi comprado.');
    }
    if (_para.isEmpty) return setState(() => _erro = 'Escolha para quem foi a compra.');
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await repo.salvarCompra(Compra(
        id: widget.editar?.id,
        cartaoId: _cartaoId,
        parcelaInicial: _inicial,
        descricao: _desc.text.trim(),
        estabelecimento: _loja.text.trim(),
        valor: _total,
        data: _dataFinal,
        parcelas: _parcelas,
        para: repo.pessoas.where((p) => _para.contains(p.id)).map((p) => p.id).toList(),
      ));
      if (widget.pendente != null) await Nativo.removerPendente(widget.pendente!.id);
      if (mounted) {
        // Diz em qual fatura a compra caiu (ex.: comprou depois do fechamento -> próxima fatura)
        final f = faturaDaData(_dataFinal, _cartao.fechamento);
        final ini = _inicial;
        avisar(context, '${ini > 1 ? 'Parcela $ini/$_parcelas' : (_parcelas > 1 ? 'Parcela 1/$_parcelas' : 'Compra')} '
            'na fatura de ${nomeFatura(f, _cartao).split(' ').first} do ${_cartao.nome}.');
        Navigator.pop(context);
      }
    } catch (e) {
      setState(() => _erro = 'Não consegui salvar. Verifique a internet.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _excluir() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Excluir compra?'),
        content: Text('${widget.editar!.titulo} · ${brl(widget.editar!.valor)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Excluir', style: TextStyle(color: Color(0xFFB3261E)))),
        ],
      ),
    );
    if (ok != true) return;
    await repo.excluirCompra(widget.editar!.id!);
    if (mounted) Navigator.pop(context);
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

  String _explicacao() {
    final f = _cartao;
    final primeira = faturaDaData(_dataFinal, f.fechamento);
    final ini = _inicial;
    final ultima = primeira + _parcelas - ini;
    final v = _total;
    final nomes = repo.pessoas.where((p) => _para.contains(p.id)).map((p) => p.nome).toList();
    final String quando;
    if (_parcelas == 1) {
      quando = 'Entra na fatura de ${nomeFatura(primeira, f)} do ${f.nome}';
    } else if (ini > 1) {
      quando = 'Parcela $ini/$_parcelas na fatura de ${nomeFatura(primeira, f)}, última na de ${nomeFatura(ultima, f)} (${f.nome}). '
          'As ${ini - 1} parcelas anteriores aparecem nas faturas passadas como já pagas';
    } else {
      quando = 'Parcela 1 na fatura de ${nomeFatura(primeira, f)}, última na de ${nomeFatura(ultima, f)} (${f.nome})';
    }
    if (v == 0 || nomes.isEmpty) return '$quando.';
    final parcela = (v / _parcelas).round();
    final cada = (parcela / nomes.length).round();
    final porMes = _parcelas == 1 ? '' : ' por mês';
    final totalTxt = _parcelas > 1 ? ' Total da compra: ${brl(v)}.' : '';
    return nomes.length == 1
        ? '$quando. ${nomes.first} paga ${brl(cada)}$porMes.$totalTxt'
        : '$quando. ${nomes.join(', ')} pagam ${brl(cada)} cada$porMes.$totalTxt';
  }

  Future<void> _outrasParcelas() async {
    final ctl = TextEditingController();
    final n = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Quantas parcelas?'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'De 2 a 48'),
          onSubmitted: (v) => Navigator.pop(c, int.tryParse(v)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, int.tryParse(ctl.text)), child: const Text('OK')),
        ],
      ),
    );
    if (n != null && n >= 2 && n <= 48) setState(() => _parcelas = n);
  }

  Future<void> _escolherParcelaAtual() async {
    final n = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Text('Qual parcela vem na fatura de ${nomeFatura(_faturaDaParcela, _cartao).split(' ').first}?',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (var k = 1; k <= _parcelas; k++)
                  _pilula('$k de $_parcelas', _parcelaAtual == k, () => Navigator.pop(c, k)),
              ]),
            ),
          ]),
        ),
      ),
    );
    if (n != null) setState(() => _parcelaAtual = n);
  }

  @override
  Widget build(BuildContext context) {
    final opcoesParcela = {1, 2, 3, 4, 5, 6, 8, 10, 12, _parcelas}.toList()..sort();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.editar != null ? 'Editar compra' : 'Nova compra', style: const TextStyle(fontWeight: FontWeight.w700)),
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
            child: const Row(children: [
              Icon(Icons.notifications_none, size: 20, color: Color(0xFF06352D)),
              SizedBox(width: 10),
              Expanded(
                child: Text('Valor, local e data vieram do aviso do banco. Confira e diga para quem foi.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF06352D), height: 1.4)),
              ),
            ]),
          ),
        Center(child: Text(_porParcela && _parcelas > 1 ? 'Valor de cada parcela' : 'Valor total', style: TextStyle(fontSize: 14, color: Cores.suave, fontWeight: FontWeight.w500))),
        TextField(
          controller: _valor,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          autofocus: widget.editar == null && widget.pendente == null,
          inputFormatters: [FormatoReais()],
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: Cores.verde, letterSpacing: -1),
          decoration: const InputDecoration(
            hintText: r'R$ 0,00',
            border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
          ),
        ),
        const SizedBox(height: 8),
        if (repo.cartoes.length > 1) ...[
          _rotulo('Cartão'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in repo.cartoes)
              _pilula(repo.nomeCartao(c), _cartaoId == c.id, () => setState(() => _cartaoId = c.id), cor: c.cor),
          ]),
          const SizedBox(height: 14),
        ],
        _rotulo('Estabelecimento'),
        TextField(
          controller: _loja,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Onde foi a compra', prefixIcon: Icon(Icons.storefront_outlined)),
        ),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _rotulo('O que foi comprado'),
              TextField(controller: _desc, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Opcional')),
            ]),
          ),
          if (!_andamento) const SizedBox(width: 10),
          if (!_andamento) Expanded(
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
        const SizedBox(height: 18),
        _rotulo('Parcelas'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in opcoesParcela)
            _pilula(k == 1 ? '1x (à vista)' : '${k}x', _parcelas == k, () => setState(() => _parcelas = k)),
          _pilula('Outro', false, _outrasParcelas),
        ]),
        if (_parcelas > 1) ...[
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Digitei o total')),
              ButtonSegment(value: true, label: Text('Digitei a parcela')),
            ],
            selected: {_porParcela},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _porParcela = v.first),
          ),
          if (_porParcela && _centavos > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('$_parcelas x ${brl(_centavos)} = ${brl(_total)}', style: const TextStyle(fontSize: 13, color: Cores.suave)),
            ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _emAndamento,
            activeThumbColor: Cores.verde,
            title: const Text('Compra antiga, já no meio das parcelas', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            subtitle: const Text('As parcelas que já passaram ficam nas faturas antigas como pagas.'),
            onChanged: (v) => setState(() {
              _emAndamento = v;
              if (_parcelaAtual > _parcelas) _parcelaAtual = _parcelas;
            }),
          ),
          if (_emAndamento) ...[
            _rotulo('Em qual fatura vem essa parcela?'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in [repo.faturaParaPagar(_cartao) - 1, repo.faturaParaPagar(_cartao), repo.faturaParaPagar(_cartao) + 1])
                _pilula(
                  '${nomeFatura(f, _cartao).split(' ').first} · vence ${dd(vencimentoDa(f, _cartao).day)}/${dd(vencimentoDa(f, _cartao).month)}',
                  _faturaDaParcela == f,
                  () => setState(() => _faturaEscolhida = f),
                ),
            ]),
            const SizedBox(height: 12),
            InkWell(
              onTap: _escolherParcelaAtual,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Parcela que vem na fatura de ${nomeFatura(_faturaDaParcela, _cartao).split(' ').first}',
                  suffixIcon: const Icon(Icons.expand_more),
                ),
                child: Text('$_inicial de $_parcelas', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ],
        const SizedBox(height: 18),
        _rotulo('Para quem'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in repo.pessoas)
            _pilula(p.nome, _para.contains(p.id), () => setState(() => _para.contains(p.id) ? _para.remove(p.id) : _para.add(p.id)), cor: p.cor),
        ]),
        const SizedBox(height: 6),
        const Text('Marque mais de uma pessoa para dividir igualmente.', style: TextStyle(fontSize: 13, color: Cores.suave)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Cores.painel, border: Border.all(color: Cores.linha), borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Como vai entrar nas faturas', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            const SizedBox(height: 4),
            Text(_explicacao(), style: const TextStyle(fontSize: 14, height: 1.45, color: Color(0xFF33443F))),
          ]),
        ),
        if (_erro != null) ...[
          const SizedBox(height: 12),
          Text(_erro!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 14)),
        ],
      ]),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Cores.linha))),
          child: FilledButton(
            onPressed: _ocupado ? null : _salvar,
            child: Text(_ocupado ? 'Salvando…' : (widget.editar != null ? 'Salvar alterações' : 'Salvar compra')),
          ),
        ),
      ),
    );
  }

  Widget _rotulo(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: const TextStyle(fontSize: 14, color: Cores.suave, fontWeight: FontWeight.w500)),
      );

  Widget _pilula(String texto, bool sel, VoidCallback onTap, {Color? cor}) => Material(
        color: sel ? Cores.tinta : Colors.white,
        shape: StadiumBorder(side: BorderSide(color: sel ? Cores.tinta : const Color(0xFFD5DDD9))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (cor != null) ...[Bolinha(cor, tam: 11), const SizedBox(width: 7)],
              Text(texto, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: sel ? Colors.white : Cores.tinta)),
            ]),
          ),
        ),
      );
}

/// Digita como no app do banco: cada número entra pela direita (4790 -> R$ 47,90).
class FormatoReais extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue antigo, TextEditingValue novo) {
    final c = lerCentavos(novo.text);
    if (c == 0) return const TextEditingValue(text: '');
    if (c > 99999999) return antigo;
    final t = brl(c);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}
