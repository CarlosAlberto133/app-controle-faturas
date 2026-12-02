import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core.dart';
import '../repo.dart';
import 'compra.dart';
import 'widgets.dart';

class TelaPessoa extends StatelessWidget {
  final Repo repo;
  final String pessoaId;
  final int fatura;
  const TelaPessoa({
    super.key,
    required this.repo,
    required this.pessoaId,
    required this.fatura,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final p = repo.pessoa(pessoaId);
        if (p == null) {
          return const Scaffold(body: Center(child: Text('Pessoa removida.')));
        }
        return _conteudo(context, p);
      },
    );
  }

  Widget _conteudo(BuildContext context, Pessoa p) {
    final f = repo.cartao;
    final r = repo.resumo(fatura);
    final meus = r.itens.where((i) => i.compra.para.contains(p.id)).toList();
    final valor = r.porPessoa[p.id] ?? 0;
    final pct = r.total == 0 ? 0 : (valor * 1000 / r.total).round() / 10;
    final ok = repo.acertado(fatura, p.id);
    final falta = repo.pendente(fatura, p.id);
    final cobra =
        p.id !=
        repo
            .titularDe(repo.cartao)
            ?.id; // a parte do titular não precisa ser paga a ninguém
    final proxima = repo.resumo(fatura + 1).porPessoa[p.id] ?? 0;
    final hist = [
      for (var i = 5; i >= 0; i--)
        MapEntry(fatura - i, repo.resumo(fatura - i).porPessoa[p.id] ?? 0),
    ];
    final maxHist = hist.fold<int>(1, (a, e) => e.value > a ? e.value : a);
    final media = hist.fold<int>(0, (a, e) => a + e.value) ~/ hist.length;

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            color: Cores.verde,
            padding: EdgeInsets.fromLTRB(
              8,
              MediaQuery.of(context).padding.top + 8,
              20,
              22,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const BackButton(color: Colors.white),
                    Bolinha(p.cor, tam: 14),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        p.nome,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    Text(
                      nomeFatura(fatura, f),
                      style: const TextStyle(
                        color: Cores.textoClaro,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 10),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          brl(valor),
                          style: const TextStyle(
                            color: Cores.lima,
                            fontSize: 46,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                          ),
                        ),
                      ),
                      Text(
                        meus.isEmpty
                            ? 'nenhuma compra nesta fatura'
                            : '${meus.length} ${meus.length == 1 ? 'compra' : 'compras'} nesta fatura · ${pct.toString().replaceAll('.', ',')}% do total',
                        style: const TextStyle(
                          color: Cores.textoClaro,
                          fontSize: 14,
                        ),
                      ),
                      if (valor > 0) ...[
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            if (p.id != repo.titularDe(repo.cartao)?.id) ...[
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size.fromHeight(48),
                                    backgroundColor: ok
                                        ? Cores.lima
                                        : Cores.coral,
                                    foregroundColor: ok
                                        ? const Color(0xFF06352D)
                                        : const Color(0xFF2B0A04),
                                    textStyle: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: () =>
                                      repo.marcarAcerto(fatura, p.id, !ok),
                                  child: Text(
                                    ok
                                        ? (p.isDono
                                              ? 'Paguei tudo ✓'
                                              : 'Tudo pago ✓')
                                        : 'Marcar tudo como pago',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(
                                    color: Color(0x73FFFFFF),
                                    width: 1.5,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () => SharePlus.instance.share(
                                  ShareParams(
                                    text: _resumoTexto(p, meus, valor),
                                  ),
                                ),
                                icon: const Icon(Icons.ios_share, size: 18),
                                label: const Text(
                                  'Enviar resumo',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
            child: Text(
              'Compras de ${nomeFatura(fatura, f).split(' ').first}',
              style: tituloSecao,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                if (cobra && meus.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            ok
                                ? 'Tudo pago nesta fatura.'
                                : (falta < valor
                                      ? 'Pago ${brl(valor - falta)} · falta ${brl(falta)}'
                                      : 'Marque o que já foi pago:'),
                            style: TextStyle(
                              fontSize: 13,
                              color: ok ? Cores.verde : Cores.suave,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Text(
                          'pago',
                          style: TextStyle(fontSize: 12, color: Cores.suave),
                        ),
                        const SizedBox(width: 10),
                      ],
                    ),
                  ),
                for (final i in meus)
                  Row(
                    children: [
                      Expanded(
                        child: Opacity(
                          opacity: cobra && repo.parcelaPaga(i, fatura, p.id)
                              ? 0.5
                              : 1,
                          child: LinhaCompra(
                            item: i,
                            repo: repo,
                            soDe: p.id,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    TelaCompra(repo: repo, editar: i.compra),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (cobra)
                        Checkbox(
                          value: repo.parcelaPaga(i, fatura, p.id),
                          activeColor: Cores.verde,
                          onChanged: i.anterior
                              ? null // parcela de antes de cadastrar a compra: já paga
                              : (v) async {
                                  try {
                                    await repo.marcarParcela(
                                      i,
                                      fatura,
                                      p.id,
                                      v ?? false,
                                    );
                                  } catch (_) {
                                    if (context.mounted) {
                                      avisar(context, 'Não consegui salvar. Verifique a internet.');
                                    }
                                  }
                                },
                        ),
                    ],
                  ),
                if (meus.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Nada nesta fatura.',
                      style: TextStyle(color: Cores.suave),
                    ),
                  ),
              ],
            ),
          ),
          if (proxima > 0)
            Container(
              margin: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                border: Border.all(color: const Color(0xFFFFD9A8)),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.event_outlined,
                    size: 20,
                    color: Color(0xFF8A4B00),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: Color(0xFF5A3300),
                        ),
                        children: [
                          TextSpan(
                            text:
                                'A fatura de ${nomeFatura(fatura + 1, f).split(' ').first} já tem ',
                          ),
                          TextSpan(
                            text: brl(proxima),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const TextSpan(text: ' de parcelas.'),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Expanded(
                  child: Text('Últimas 6 faturas', style: tituloSecao),
                ),
                Text(
                  'média ${brl(media)}',
                  style: const TextStyle(fontSize: 13, color: Cores.suave),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            child: SizedBox(
              height: 150,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final e in hist)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            FittedBox(
                              child: Text(
                                '${(e.value / 100).round()}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF33443F),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: 4 + 92 * e.value / maxHist,
                              decoration: BoxDecoration(
                                color: e.key == fatura
                                    ? Cores.verde
                                    : const Color(0xFF9BE7C4),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(6),
                                  bottom: Radius.circular(2),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              mesCurto(vencimentoDa(e.key, f).month),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Cores.suave,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _resumoTexto(Pessoa p, List<ItemFatura> itens, int total) {
    final f = repo.cartao;
    final venc = vencimentoDa(fatura, f);
    final linhas = <String>[
      'Oi, ${p.nome}! Sua parte na fatura do ${f.nome} de ${nomeFatura(fatura, f).split(' ').first} (vence ${dd(venc.day)}/${dd(venc.month)}):',
      '',
    ];
    for (final i in itens) {
      final c = i.compra;
      final onde = c.estabelecimento.isNotEmpty && c.descricao.isNotEmpty
          ? ' (${c.estabelecimento})'
          : '';
      final parc = i.parcela.n > 1 ? ' ${i.parcela.k + 1}/${i.parcela.n}' : '';
      final div = c.para.length > 1 ? ' · dividido' : '';
      linhas.add(
        '• ${dd(c.data.day)}/${dd(c.data.month)} ${c.titulo}$onde$parc$div: ${brl(i.parteDe(p.id))}',
      );
    }
    linhas
      ..add('')
      ..add('Total: ${brl(total)}');
    return linhas.join('\n');
  }
}
