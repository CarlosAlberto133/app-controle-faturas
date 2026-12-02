import 'package:flutter/material.dart';

import '../core.dart';
import '../repo.dart';
import 'compra.dart';
import 'movimento.dart';
import 'pendentes.dart';
import 'widgets.dart';

/// Dinheiro agora (saldo acumulado) + extrato do mês: salário, pix, débito, dinheiro, compras no crédito e faturas.
class AbaDinheiro extends StatefulWidget {
  final Repo repo;
  final void Function(String cartaoId, int fatura) abrirFatura;
  final VoidCallback abrirAjustes;
  const AbaDinheiro({super.key, required this.repo, required this.abrirFatura, required this.abrirAjustes});
  @override
  State<AbaDinheiro> createState() => _AbaDinheiroState();
}

class _AbaDinheiroState extends State<AbaDinheiro> {
  int _mes = indiceMes(DateTime.now());
  Repo get repo => widget.repo;

  Future<void> _ajustarSaldo() async {
    final ctl = TextEditingController();
    final atual = repo.saldoAgora();
    final v = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Quanto você tem agora?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Some o que está na conta e o dinheiro em mãos. A partir daqui o app soma o que entrar e tira o que sair.',
              style: TextStyle(color: Cores.suave, height: 1.4)),
          const SizedBox(height: 12),
          TextField(
            controller: ctl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FormatoReais()],
            decoration: InputDecoration(labelText: 'Saldo de agora', hintText: brl(atual < 0 ? 0 : atual)),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, lerCentavos(ctl.text)), child: const Text('Salvar')),
        ],
      ),
    );
    if (v == null) return;
    try {
      await repo.definirSaldo(v);
    } catch (_) {
      if (mounted) avisar(context, 'Não consegui salvar. Verifique a internet.');
    }
  }

  void _abrir(Transacao t) {
    switch (t.tipo) {
      case 'movimento':
        abrirMovimento(context, repo, editar: t.ref as Movimento);
      case 'credito':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => TelaCompra(repo: repo, editar: t.ref as Compra)));
      case 'renda':
        widget.abrirAjustes();
      case 'fatura' || 'recebido':
        final (cid, f) = t.ref as (String, int);
        widget.abrirFatura(cid, f);
    }
  }

  @override
  Widget build(BuildContext context) {
    final agora = DateTime.now();
    final ini = inicioDoMes(_mes), fim = DateTime(_mes ~/ 12, _mes % 12 + 2, 0);
    final lista = repo.transacoes(ini, fim);
    final saldo = repo.saldoAgora();
    var entrou = 0, saiu = 0, previsto = 0;
    for (final t in lista) {
      if (!t.contaNoSaldo) continue;
      final v = t.entrada ? t.valor : -t.valor;
      if (t.data.isAfter(agora)) {
        previsto += v;
      } else if (t.entrada) {
        entrou += t.valor;
      } else {
        saiu += t.valor;
      }
    }
    final esteMes = _mes == indiceMes(agora);
    final nome = '${meses[_mes % 12]} ${_mes ~/ 12}';

    // agrupa por dia
    final porDia = <DateTime, List<Transacao>>{};
    for (final t in lista) {
      porDia.putIfAbsent(DateTime(t.data.year, t.data.month, t.data.day), () => []).add(t);
    }

    return ListView(padding: EdgeInsets.zero, children: [
      Container(
        color: Cores.verde,
        padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 14, 12, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
              child: Text('Dinheiro agora', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
            ),
            TextButton.icon(
              onPressed: _ajustarSaldo,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Ajustar'),
              style: TextButton.styleFrom(foregroundColor: Cores.lima),
            ),
          ]),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('${saldo < 0 ? '− ' : ''}${brl(saldo.abs())}',
                style: TextStyle(
                    color: saldo < 0 ? const Color(0xFFFFB4A6) : Cores.lima, fontSize: 46, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1.1)),
          ),
          if (repo.familia?.saldoInicial == null)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Text('Toque em "Ajustar" e diga quanto você tem hoje para o saldo bater com a sua conta.',
                  style: TextStyle(color: Cores.textoClaro, fontSize: 13, height: 1.4)),
            ),
          const SizedBox(height: 16),
          Row(children: [
            _botaoMes(Icons.chevron_left, () => setState(() => _mes--)),
            Expanded(
              child: Text(nome, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
            ),
            _botaoMes(Icons.chevron_right, () => setState(() => _mes++)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _bloco('Entrou', entrou, Icons.south_west)),
            const SizedBox(width: 10),
            Expanded(child: _bloco('Saiu', saiu, Icons.north_east)),
          ]),
          if (previsto != 0) ...[
            const SizedBox(height: 10),
            Text(
              esteMes
                  ? 'Até o fim do mês: ${previsto > 0 ? '+' : '−'} ${brl(previsto.abs())} previsto · fecha em ${brl(saldo + previsto)}'
                  : 'Previsto no mês: ${previsto > 0 ? '+' : '−'} ${brl(previsto.abs())}',
              style: const TextStyle(color: Cores.textoClaro, fontSize: 13),
            ),
          ],
          if (!esteMes)
            TextButton(
              onPressed: () => setState(() => _mes = indiceMes(agora)),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: Cores.lima),
              child: const Text('Voltar para este mês'),
            ),
        ]),
      ),
      BannerPendentes(repo: repo),
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Text('Extrato', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
      ),
      if (lista.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Text('Nada neste mês. Cadastre seu salário em Ajustes ou toque em "+".', style: TextStyle(color: Cores.suave)),
        ),
      for (final e in porDia.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 2),
          child: Text(_nomeDia(e.key, agora), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Cores.suave)),
        ),
        for (final t in e.value) _item(t, agora),
      ],
      const SizedBox(height: 110),
    ]);
  }

  String _nomeDia(DateTime d, DateTime agora) {
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final dif = d.difference(hoje).inDays;
    if (dif == 0) return 'Hoje';
    if (dif == -1) return 'Ontem';
    if (dif == 1) return 'Amanhã';
    return '${d.day} de ${meses[d.month - 1]}${dif > 0 ? ' · previsto' : ''}';
  }

  Widget _botaoMes(IconData icone, VoidCallback onTap) => IconButton(
        onPressed: onTap,
        style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.12), foregroundColor: Colors.white),
        icon: Icon(icone),
      );

  Widget _bloco(String rotulo, int valor, IconData icone) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(icone, color: Cores.textoClaro, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(rotulo, style: const TextStyle(color: Cores.textoClaro, fontSize: 12)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(brl(valor), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ]),
      );

  Widget _item(Transacao t, DateTime agora) {
    final futuro = t.data.isAfter(agora);
    final apagado = futuro || !t.contaNoSaldo;
    return Opacity(
      opacity: futuro ? 0.55 : 1,
      child: InkWell(
        onTap: () => _abrir(t),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          constraints: const BoxConstraints(minHeight: 62),
          child: Row(children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: !t.contaNoSaldo ? const Color(0xFFEDE7F6) : (t.entrada ? Cores.lima : const Color(0xFFFFE1DB)),
              child: Icon(t.icone, size: 18,
                  color: !t.contaNoSaldo ? const Color(0xFF5B3A8C) : (t.entrada ? Cores.verde : const Color(0xFF8A2414))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                  Text(t.sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Cores.suave)),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('${t.entrada ? '+' : '−'} ${brl(t.valor)}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: apagado ? Cores.suave : (t.entrada ? Cores.verde : Cores.tinta),
                  )),
              if (!t.contaNoSaldo) Text(t.nota ?? '', style: const TextStyle(fontSize: 11, color: Cores.suave)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Botão "+" da aba Dinheiro: escolhe o tipo de lançamento.
Future<void> novoLancamento(BuildContext context, Repo repo) async {
  final escolha = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
          child: Align(alignment: Alignment.centerLeft, child: Text('O que aconteceu?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
        ),
        ListTile(
          leading: const CircleAvatar(backgroundColor: Cores.lima, child: Icon(Icons.south_west, color: Cores.verde)),
          title: const Text('Entrou dinheiro', style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: const Text('Pix recebido, achei dinheiro, venda, presente...'),
          onTap: () => Navigator.pop(c, 'entrada'),
        ),
        ListTile(
          leading: const CircleAvatar(backgroundColor: Color(0xFFFFE1DB), child: Icon(Icons.north_east, color: Color(0xFF8A2414))),
          title: const Text('Saiu dinheiro', style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: const Text('Pix, débito, boleto, dinheiro vivo'),
          onTap: () => Navigator.pop(c, 'saida'),
        ),
        if (repo.usarCartao)
          ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFFEDE7F6), child: Icon(Icons.credit_card, color: Color(0xFF5B3A8C))),
            title: const Text('Compra no crédito', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Parcelas, cartão e para quem foi'),
            onTap: () => Navigator.pop(c, 'credito'),
          ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (!context.mounted || escolha == null) return;
  if (escolha == 'credito') {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TelaCompra(repo: repo)));
  } else {
    abrirMovimento(context, repo, entrada: escolha == 'entrada');
  }
}
