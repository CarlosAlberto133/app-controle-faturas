import 'dart:async';

import 'package:flutter/material.dart';

import '../core.dart';
import '../nativo.dart';
import '../repo.dart';
import 'ajustes.dart';
import 'compra.dart';
import 'dinheiro.dart';
import 'pendentes.dart';
import 'pessoa.dart';
import 'widgets.dart';

class TelaInicio extends StatefulWidget {
  final Repo repo;
  const TelaInicio({super.key, required this.repo});
  @override
  State<TelaInicio> createState() => _TelaInicioState();
}

class _TelaInicioState extends State<TelaInicio> with WidgetsBindingObserver {
  /// 'fatura' | 'dinheiro' | 'pessoas' | 'ajustes'
  String _aba = 'fatura';
  late int _fatura;
  StreamSubscription<AcaoNotificacao>? _sub;

  Repo get repo => widget.repo;

  @override
  void initState() {
    super.initState();
    _fatura = repo.faturaAtual;
    WidgetsBinding.instance.addObserver(this);
    Nativo.atualizarPendentes().then((_) => Nativo.atualizarLembrete());
    _sub = Nativo.acoes.listen(_tratarAcao);
    Nativo.acaoInicial().then((a) {
      if (a != null) _tratarAcao(a);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) Nativo.atualizarPendentes();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _tratarAcao(AcaoNotificacao a) async {
    await Nativo.atualizarPendentes();
    if (!mounted) return;
    Pendente? p;
    for (final x in Nativo.pendentes.value) {
      if (x.id == a.id) p = x;
    }
    if (a.acao == 'fatura' && a.id != null) {
      // Lembrete de vencimento: abre a fatura certa
      final partes = a.id!.split('|');
      if (partes.length == 2 && repo.cartaoPorId(partes[0]) != null) {
        Navigator.of(context).popUntil((r) => r.isFirst);
        _abrirFatura(partes[0], int.tryParse(partes[1]) ?? repo.faturaAtual);
      }
      return;
    }
    if (a.acao == 'minha' && p != null) {
      await registrarComoMinha(context, repo, p);
    } else if (a.acao == 'registrar' && p != null) {
      abrirPendente(context, repo, p);
    } else if (Nativo.pendentes.value.isNotEmpty) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => TelaPendentes(repo: repo)));
    }
  }

  void _abrirFatura(String cartaoId, int fatura) {
    if (!repo.usarCartao) return;
    setState(() {
      _aba = 'fatura';
      repo.cartaoSelecionado = cartaoId;
      _fatura = fatura;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        // Abas conforme os módulos ligados em Ajustes
        final abas = <(String, NavigationDestination, Widget Function())>[
          if (repo.usarCartao)
            ('fatura', const NavigationDestination(icon: Icon(Icons.credit_card_outlined), selectedIcon: Icon(Icons.credit_card), label: 'Fatura'), _abaFatura),
          if (repo.usarDinheiro)
            ('dinheiro', const NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Dinheiro'),
                () => AbaDinheiro(repo: repo, abrirFatura: _abrirFatura, abrirAjustes: () => setState(() => _aba = 'ajustes'))),
          if (repo.usarCartao)
            ('pessoas', const NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Pessoas'), _abaPessoas),
          ('ajustes', const NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Ajustes'),
              () => TelaAjustes(repo: repo)),
        ];
        var i = abas.indexWhere((a) => a.$1 == _aba);
        if (i < 0) i = 0;
        final atual = abas[i].$1;
        return Scaffold(
          body: IndexedStack(index: i, children: [for (final a in abas) a.$3()]),
          floatingActionButton: atual == 'fatura' || atual == 'dinheiro'
              ? FloatingActionButton.extended(
                  onPressed: () => atual == 'fatura' ? abrirCompra(context, repo) : novoLancamento(context, repo),
                  backgroundColor: Cores.verde,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.add),
                  label: Text(atual == 'fatura' ? 'Compra' : 'Lançar', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: i,
            onDestinationSelected: (k) => setState(() => _aba = abas[k].$1),
            backgroundColor: Colors.white,
            indicatorColor: Cores.lima,
            destinations: [for (final a in abas) a.$2],
          ),
        );
      },
    );
  }

  // ---------------- Aba Fatura ----------------
  Widget _abaFatura() {
    final f = repo.cartao;
    final titular = repo.titularDe(f);
    final meu = repo.ehMeu(f);
    final r = repo.resumo(_fatura);
    final faltaReceber = repo.pessoas
        .where((p) => p.id != titular?.id)
        .fold<int>(0, (a, p) => a + repo.pendente(_fatura, p.id));
    final fech = fechamentoDa(_fatura, f), venc = vencimentoDa(_fatura, f);
    final ordenadas = [...repo.pessoas]..sort((a, b) => (r.porPessoa[b.id] ?? 0).compareTo(r.porPessoa[a.id] ?? 0));
    final n = r.itens.length;
    final pagoFatura = r.itens.fold<int>(0, (a, i) => a + repo.pagoNoItem(i, _fatura));
    final pagaEm = repo.faturaPagaEm(f, _fatura);

    return RefreshIndicator(
      onRefresh: () async {
        await Nativo.atualizarPendentes();
        await repo.iniciar();
      },
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Container(
            color: Cores.verde,
            padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 14, 12, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(
                  child: Text('Fatura', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
                ),
                _botaoMes(Icons.chevron_left, 'Fatura anterior', () => setState(() => _fatura--)),
                SizedBox(
                  width: 118,
                  child: Text(nomeFatura(_fatura, f), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
                ),
                _botaoMes(Icons.chevron_right, 'Próxima fatura', () => setState(() => _fatura++)),
              ]),
              if (repo.cartoes.length > 1) ...[
                const SizedBox(height: 12),
                _seletorCartao(),
              ],
              const SizedBox(height: 16),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(brl(r.total - pagoFatura),
                    style: const TextStyle(color: Cores.lima, fontSize: 46, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1.05)),
              ),
              if (pagoFatura > 0)
                Text(
                  pagaEm != null
                      ? 'fatura paga ✓ em ${dd(pagaEm.day)}/${dd(pagaEm.month)} · total ${brl(r.total)}'
                      : pagoFatura >= r.total
                          ? 'tudo pago · total ${brl(r.total)}'
                          : 'falta pagar · de ${brl(r.total)} no total · pago ${brl(pagoFatura)}',
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                ),
              const SizedBox(height: 4),
              Text.rich(TextSpan(style: const TextStyle(color: Cores.textoClaro, fontSize: 14), children: [
                TextSpan(
                    text: n == 0
                        ? 'nenhuma compra nesta fatura'
                        : '$n ${n == 1 ? 'lançamento' : 'lançamentos'} · ${meu ? 'falta receber' : 'falta pagar a ${titular?.nome}'} '),
                if (n > 0) TextSpan(text: brl(faltaReceber), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ])),
              const SizedBox(height: 14),
              Padding(padding: const EdgeInsets.only(right: 8), child: BarraDivisao(porPessoa: r.porPessoa, repo: repo)),
              const SizedBox(height: 12),
              Row(children: [
                _status(),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${repo.nomeCartao(f)} · fecha ${dd(fech.day)}/${dd(fech.month)} · vence ${dd(venc.day)}/${dd(venc.month)}',
                      style: const TextStyle(color: Cores.textoClaro, fontSize: 13)),
                ),
              ]),
              if (meu && r.total > 0) _botaoFaturaPaga(f, pagaEm != null),
              if (f.limite != null) _limite(f),
              if (!repo.faturaAberta(_fatura) && _fatura == repo.faturaAtual) _avisoAberta(f),
              if (_fatura != repo.faturaAtual)
                TextButton(
                  onPressed: () => setState(() => _fatura = repo.faturaAtual),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: Cores.lima),
                  child: const Text('Voltar para a fatura a pagar'),
                ),
            ]),
          ),
        ),
        SliverToBoxAdapter(child: BannerPendentes(repo: repo)),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Text(meu ? 'Quem deve quanto' : 'Quem deve para ${titular?.nome}', style: tituloSecao)),
              const Text('toque para ver', style: TextStyle(fontSize: 13, color: Cores.suave)),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 104),
            delegate: SliverChildBuilderDelegate(
              (context, i) => _cartaoPessoa(ordenadas[i], r.porPessoa[ordenadas[i].id] ?? 0),
              childCount: ordenadas.length,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 4),
            child: Text(n == 0 ? 'Compras' : 'Compras desta fatura', style: tituloSecao),
          ),
        ),
        if (n == 0)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: Text('Nenhuma compra nesta fatura ainda.\nToque em "+ Compra" para registrar a primeira.',
                  textAlign: TextAlign.center, style: TextStyle(color: Cores.suave, height: 1.5)),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          sliver: SliverList.builder(
            itemCount: n,
            itemBuilder: (context, i) {
              final item = r.itens[i];
              final pago = repo.pagoNoItem(item, _fatura);
              return Opacity(
                opacity: pago >= item.parcela.valor ? 0.5 : 1,
                child: LinhaCompra(
                  item: item,
                  repo: repo,
                  etiqueta: pago == 0 ? null : (pago >= item.parcela.valor ? 'pago' : 'pago ${brl(pago)}'),
                  onTap: () => abrirCompra(context, repo, editar: item.compra),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _limite(Cartao c) {
    final usado = limiteUsado(repo.compras, c, DateTime.now());
    final livre = c.limite! - usado;
    final frac = c.limite! == 0 ? 1.0 : (usado / c.limite!).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(top: 10, right: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: frac,
            minHeight: 6,
            backgroundColor: Colors.white.withValues(alpha: 0.15),
            color: frac > 0.9 ? Cores.coral : Cores.lima,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          livre >= 0 ? 'Limite disponível ${brl(livre)} de ${brl(c.limite!)}' : 'Passou ${brl(-livre)} do limite de ${brl(c.limite!)}',
          style: const TextStyle(color: Cores.textoClaro, fontSize: 13),
        ),
      ]),
    );
  }

  /// Só no seu cartão: "paguei a fatura ao banco". Ao marcar, já mostra a próxima.
  Widget _botaoFaturaPaga(Cartao c, bool paga) {
    if (paga) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => repo.marcarFaturaPaga(_fatura, false),
          style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: Cores.textoClaro),
          icon: const Icon(Icons.undo, size: 18),
          label: const Text('Não paguei ainda (desfazer)'),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12, right: 8),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Cores.lima, foregroundColor: const Color(0xFF06352D)),
          icon: const Icon(Icons.check_circle_outline),
          label: const Text('Fatura paga', style: TextStyle(fontWeight: FontWeight.w700)),
          onPressed: () async {
            final f = _fatura;
            final messenger = ScaffoldMessenger.of(context);
            setState(() => _fatura = f + 1);
            messenger.showSnackBar(SnackBar(
              content: Text('Fatura de ${nomeFatura(f, c).split(' ').first} paga ✓ Mostrando a de ${nomeFatura(f + 1, c).split(' ').first}.'),
              action: SnackBarAction(
                label: 'Desfazer',
                onPressed: () {
                  repo.marcarFaturaPaga(f, false);
                  if (mounted) setState(() => _fatura = f);
                },
              ),
            ));
            try {
              await repo.marcarFaturaPaga(f, true);
            } catch (_) {
              if (mounted) avisar(context, 'Não consegui salvar. Verifique a internet.');
            }
          },
        ),
      ),
    );
  }

  /// Na fatura fechada: compras novas já estão na próxima.
  Widget _avisoAberta(Cartao c) {
    final aberta = faturaDaData(DateTime.now(), c.fechamento);
    final n = repo.resumo(aberta).itens.length;
    return TextButton(
      onPressed: () => setState(() => _fatura = aberta),
      style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: Cores.lima),
      child: Text('Compras novas estão na fatura de ${nomeFatura(aberta, c).split(' ').first}${n > 0 ? ' ($n)' : ''} →'),
    );
  }

  /// Etiqueta da fatura: Aberta · Fechada · a pagar · Paga · Vencida.
  Widget _status() {
    final c = repo.cartao;
    final agora = DateTime.now();
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final venceu = vencimentoDa(_fatura, c).isBefore(hoje);
    final String texto;
    final Color fundo, cor;
    if (repo.faturaPaga(c, _fatura)) {
      (texto, fundo, cor) = ('Paga ✓', Cores.lima, const Color(0xFF06352D));
    } else if (repo.faturaAberta(_fatura)) {
      (texto, fundo, cor) = ('Aberta', Colors.white.withValues(alpha: 0.14), Colors.white);
    } else if (!venceu) {
      (texto, fundo, cor) = ('Fechada · a pagar', Cores.coral, const Color(0xFF2B0A04));
    } else {
      // Já venceu: no seu cartão a fatura foi paga ao banco; no de outra pessoa, depende da sua parte
      final eu = repo.dono;
      final falta = !repo.ehMeu(c) && eu != null ? repo.pendente(_fatura, eu.id) : 0;
      (texto, fundo, cor) = falta > 0
          ? ('Vencida · falta ${brl(falta)}', Cores.coral, const Color(0xFF2B0A04))
          : ('Paga ✓', Cores.lima, const Color(0xFF06352D));
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(99)),
      child: Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cor)),
    );
  }

  Widget _seletorCartao() => SizedBox(
        height: 38,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final c in repo.cartoes)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _pilulaCartao(c, c.id == repo.cartao.id),
            ),
        ]),
      );

  Widget _pilulaCartao(Cartao c, bool sel) => Material(
        color: sel ? Cores.lima : Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: sel ? Cores.lima : Colors.white.withValues(alpha: 0.45), width: 1.5)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => setState(() {
            repo.cartaoSelecionado = c.id;
            _fatura = repo.faturaAtual;
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: c.cor, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
              ),
              const SizedBox(width: 8),
              Text(repo.nomeCartao(c),
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: sel ? Cores.tinta : Colors.white)),
            ]),
          ),
        ),
      );

  Widget _botaoMes(IconData icone, String dica, VoidCallback onTap) => IconButton(
        onPressed: onTap,
        tooltip: dica,
        style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.12), foregroundColor: Colors.white),
        icon: Icon(icone),
      );

  Widget _cartaoPessoa(Pessoa p, int valor) {
    final ok = repo.acertado(_fatura, p.id);
    return Material(
      color: Cores.painel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Cores.linha)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => abrirPessoa(context, repo, p, _fatura),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Bolinha(p.cor),
              const SizedBox(width: 8),
              Expanded(child: Text(p.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
            ]),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(brl(valor),
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: valor == 0 ? Cores.suave : Cores.tinta)),
            ),
            const Spacer(),
            valor == 0
                ? const Text('nada nesta fatura', style: TextStyle(fontSize: 12, color: Cores.suave))
                : Selo.para(p, ok, titular: p.id == repo.titularDe(repo.cartao)?.id, falta: repo.pendente(_fatura, p.id), total: valor),
          ]),
        ),
      ),
    );
  }

  // ---------------- Aba Pessoas ----------------
  Widget _abaPessoas() {
    final r = repo.resumo(_fatura);
    return ListView(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 20, 20, 24),
      children: [
        const Text('Pessoas', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.6)),
        const SizedBox(height: 4),
        Text('Fatura de ${nomeFatura(_fatura, repo.cartao)}', style: const TextStyle(color: Cores.suave)),
        const SizedBox(height: 14),
        for (final p in repo.pessoas)
          InkWell(
            onTap: () => abrirPessoa(context, repo, p, _fatura),
            child: Container(
              height: 64,
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cores.linha))),
              child: Row(children: [
                Bolinha(p.cor, tam: 16),
                const SizedBox(width: 12),
                Expanded(child: Text(p.nome, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500))),
                Text(brl(r.porPessoa[p.id] ?? 0), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right, color: Cores.suave),
              ]),
            ),
          ),
        const SizedBox(height: 14),
        const Text('Para adicionar ou renomear pessoas, vá em Ajustes.', style: TextStyle(fontSize: 13, color: Cores.suave)),
      ],
    );
  }
}

void abrirPessoa(BuildContext context, Repo repo, Pessoa p, int fatura) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => TelaPessoa(repo: repo, pessoaId: p.id, fatura: fatura)));
}

void abrirCompra(BuildContext context, Repo repo, {Compra? editar, Pendente? pendente}) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => TelaCompra(repo: repo, editar: editar, pendente: pendente)));
}

/// Botão "É minha" da notificação: registra direto para o dono do cartão.
Future<void> registrarComoMinha(BuildContext context, Repo repo, Pendente p) async {
  final dono = repo.dono;
  if (dono == null) return;
  try {
    await repo.salvarCompra(Compra(
      cartaoId: repo.cartaoNubank.id,
      descricao: '',
      estabelecimento: p.loja,
      valor: p.valor,
      data: p.quando,
      parcelas: 1,
      para: [dono.id],
    ));
    await Nativo.removerPendente(p.id);
    if (context.mounted) avisar(context, '${brl(p.valor)} em ${p.loja.isEmpty ? 'compra' : p.loja} registrada para ${dono.nome}.');
  } catch (_) {
    if (context.mounted) avisar(context, 'Não consegui registrar. Verifique a internet.');
  }
}
