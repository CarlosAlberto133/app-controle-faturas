import 'package:flutter/material.dart';

import '../core.dart';
import '../nativo.dart';
import '../repo.dart';
import 'compra.dart';
import 'movimento.dart';
import 'inicio.dart' show registrarComoMinha;

/// Compras avisadas pelo Nubank que ainda não têm dono.
class TelaPendentes extends StatelessWidget {
  final Repo repo;
  const TelaPendentes({super.key, required this.repo});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Para registrar', style: TextStyle(fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
      ),
      body: ValueListenableBuilder<List<Pendente>>(
        valueListenable: Nativo.pendentes,
        builder: (context, lista, _) {
          if (lista.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Tudo registrado. Nada esperando.', textAlign: TextAlign.center, style: TextStyle(color: Cores.suave)),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            itemCount: lista.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _item(context, lista[i]),
          );
        },
      ),
    );
  }

  Widget _item(BuildContext context, Pendente p) {
    final q = p.quando;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Cores.painel, border: Border.all(color: Cores.linha), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(p.loja.isEmpty ? p.rotulo : p.loja,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
          ),
          Text(brl(p.valor), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        ]),
        const SizedBox(height: 2),
        Text('${p.rotulo} · ${dd(q.day)}/${dd(q.month)} às ${dd(q.hour)}:${dd(q.minute)}', style: const TextStyle(fontSize: 13, color: Cores.suave)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(42), textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              onPressed: () => abrirPendente(context, repo, p),
              child: const Text('Registrar'),
            ),
          ),
          if (p.ehCredito) ...[
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(42)),
                onPressed: () => registrarComoMinha(context, repo, p),
                child: const Text('É minha', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          ],
          IconButton(
            tooltip: 'Descartar (não era compra)',
            icon: const Icon(Icons.delete_outline, color: Cores.suave),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Descartar aviso?'),
                  content: const Text('Use se o aviso não precisa ser registrado (ex.: estorno, teste ou transferência entre suas contas).'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
                    TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Descartar')),
                  ],
                ),
              );
              if (ok == true) await Nativo.removerPendente(p.id);
            },
          ),
        ]),
      ]),
    );
  }
}

/// Abre a tela certa para registrar um aviso do banco.
void abrirPendente(BuildContext context, Repo repo, Pendente p) {
  if (p.ehCredito) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => TelaCompra(repo: repo, pendente: p)));
  } else {
    abrirMovimento(context, repo, pendente: p);
  }
}

/// Faixa "N para registrar" que aparece no topo das abas enquanto houver aviso pendente.
class BannerPendentes extends StatelessWidget {
  final Repo repo;
  const BannerPendentes({super.key, required this.repo});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<Pendente>>(
        valueListenable: Nativo.pendentes,
        builder: (context, pend, _) {
          if (pend.isEmpty) return const SizedBox.shrink();
          final p = pend.first;
          final nome = p.loja.isEmpty ? p.rotulo.toLowerCase() : p.loja;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Material(
              color: const Color(0xFFFFF1EE),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Cores.coral, width: 1.5)),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => pend.length == 1
                    ? abrirPendente(context, repo, p)
                    : Navigator.of(context).push(MaterialPageRoute(builder: (_) => TelaPendentes(repo: repo))),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: Cores.coral,
                      child: Text('${pend.length}', style: const TextStyle(color: Color(0xFF2B0A04), fontWeight: FontWeight.w800, fontSize: 17)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(pend.length == 1 ? '${p.rotulo} para registrar' : '${pend.length} avisos para registrar',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Color(0xFF4A1208))),
                        Text('${brl(p.valor)} · $nome${pend.length > 1 ? ' e mais ${pend.length - 1}' : ''}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0xFF6B2A1D))),
                      ]),
                    ),
                    const Text('Registrar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF8A2414))),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}
