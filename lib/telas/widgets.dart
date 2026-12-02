import 'package:flutter/material.dart';

import '../core.dart';
import '../repo.dart';

class Bolinha extends StatelessWidget {
  final Color cor;
  final double tam;
  const Bolinha(this.cor, {super.key, this.tam = 12});
  @override
  Widget build(BuildContext context) =>
      Container(width: tam, height: tam, decoration: BoxDecoration(color: cor, shape: BoxShape.circle));
}

const tituloSecao = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: Cores.tinta);

/// Etiqueta "Pendente", "Acertado ✓" ou "Sua parte".
class Selo extends StatelessWidget {
  final String texto;
  final Color fundo, cor;
  const Selo(this.texto, this.fundo, this.cor, {super.key});

  /// [titular] = a pessoa é dona deste cartão.
  factory Selo.para(Pessoa p, bool acertado, {bool titular = false, int falta = 0, int total = 0}) {
    if (titular) return Selo(p.isDono ? 'Sua parte' : 'Parte do titular', const Color(0xFFE2E8E5), const Color(0xFF33443F));
    if (!acertado && falta > 0 && falta < total) return Selo('Falta ${brl(falta)}', const Color(0xFFFFF4E5), const Color(0xFF8A4B00));
    if (p.isDono) return acertado ? const Selo('Paguei ✓', Cores.lima, Color(0xFF06352D)) : const Selo('Você deve', Color(0xFFFFE1DB), Color(0xFF8A2414));
    if (acertado) return const Selo('Acertado ✓', Cores.lima, Color(0xFF06352D));
    return const Selo('Pendente', Color(0xFFFFE1DB), Color(0xFF8A2414));
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(99)),
        child: Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cor)),
      );
}

/// A barra grossa da fatura dividida em fatias por pessoa.
class BarraDivisao extends StatelessWidget {
  final Map<String, int> porPessoa;
  final Repo repo;
  final double altura;
  const BarraDivisao({super.key, required this.porPessoa, required this.repo, this.altura = 40});

  @override
  Widget build(BuildContext context) {
    final total = porPessoa.values.fold(0, (a, b) => a + b);
    final fatias = repo.pessoas.where((p) => (porPessoa[p.id] ?? 0) > 0).toList();
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: altura,
        child: total == 0
            ? Container(color: Colors.white.withValues(alpha: 0.1))
            : Row(children: [
                for (var i = 0; i < fatias.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: ((porPessoa[fatias[i].id]! * 1000) ~/ total).clamp(1, 1000),
                    child: Container(color: fatias[i].cor),
                  ),
                ],
              ]),
      ),
    );
  }
}

/// Uma linha de compra na lista (dia, descrição, quem, valor).
class LinhaCompra extends StatelessWidget {
  final ItemFatura item;
  final Repo repo;
  final String? soDe; // mostra só a parte desta pessoa
  final VoidCallback? onTap;
  final String? etiqueta; // ex.: "pago"
  const LinhaCompra({super.key, required this.item, required this.repo, this.soDe, this.onTap, this.etiqueta});

  @override
  Widget build(BuildContext context) {
    final c = item.compra, p = item.parcela;
    final quem = c.para.map((id) => repo.pessoa(id)?.nome ?? '?').join(' + ');
    final partes = <String>[
      if (soDe == null) quem,
      if (p.n > 1) '${p.k + 1}/${p.n}',
      if (c.estabelecimento.isNotEmpty && c.descricao.isNotEmpty) c.estabelecimento,
    ];
    final valor = soDe == null ? p.valor : item.parteDe(soDe!);
    final extra = soDe != null && c.para.length > 1
        ? 'de ${brl(p.valor)}'
        : (p.n > 1 ? 'total ${brl(c.valor)}' : null);
    final cor = repo.pessoa(c.para.isEmpty ? '' : c.para.first)?.cor ?? Cores.linha;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cores.linha))),
        child: Row(children: [
          SizedBox(
            width: 42,
            child: Column(children: [
              Text('${c.data.day}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1)),
              Text(mesCurto(c.data.month), style: const TextStyle(fontSize: 12, color: Cores.suave)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              const SizedBox(height: 2),
              Row(children: [
                if (etiqueta != null) ...[Selo(etiqueta!, Cores.lima, const Color(0xFF06352D)), const SizedBox(width: 6)],
                if (soDe == null) ...[Bolinha(cor, tam: 9), const SizedBox(width: 6)],
                Expanded(
                  child: Text(partes.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: Cores.suave)),
                ),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(brl(valor), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            if (extra != null) Text(extra, style: const TextStyle(fontSize: 12, color: Cores.suave)),
          ]),
        ]),
      ),
    );
  }
}

/// Cartão de crédito desenhado da tela de entrada.
class CartaoIlustrado extends StatelessWidget {
  const CartaoIlustrado({super.key});
  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(
        left: 10, top: 6,
        child: Transform.rotate(
          angle: -0.16,
          child: Container(width: 230, height: 140, decoration: BoxDecoration(color: const Color(0xFF9BE7C4), borderRadius: BorderRadius.circular(18))),
        ),
      ),
      Positioned(
        left: 40, top: 26,
        child: Transform.rotate(
          angle: 0.07,
          child: Container(
            width: 240, height: 148,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(
              color: Cores.lima,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 14))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Container(width: 36, height: 26, decoration: BoxDecoration(color: const Color(0xFFFFD166), borderRadius: BorderRadius.circular(6))),
                const Text('família', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF06352D))),
              ]),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 12,
                  child: Row(children: [
                    for (final f in const [[28, 0xFFFF9F80], [23, 0xFF00463C], [15, 0xFFFFD166], [14, 0xFFA5B4FC], [12, 0xFFF9A8D4], [9, 0xFF7DD3FC]])
                      Expanded(flex: f[0], child: Container(margin: const EdgeInsets.only(right: 2), color: Color(f[1]))),
                  ]),
                ),
              ),
              const Text('•••• família', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, letterSpacing: 1.2, color: Color(0xFF06352D))),
            ]),
          ),
        ),
      ),
    ]);
  }
}

/// Explicação do lembrete com a notificação de exemplo (usada no primeiro acesso e em Ajustes).
class ExemploLembrete extends StatelessWidget {
  const ExemploLembrete({super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      color: Cores.verdeNoite,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Exemplo na barra de notificações', style: TextStyle(color: Cores.textoClaro, fontSize: 13)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(18)),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Banco · agora', style: TextStyle(fontSize: 12, color: Cores.suave)),
            SizedBox(height: 3),
            Text('Compra aprovada', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            Text('Compra de R\$ 47,90 aprovada em PADARIA REAL.', style: TextStyle(fontSize: 13, color: Color(0xFF33443F))),
          ]),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Cores.lima,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Cores.coral, width: 2),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Text('Acerta', style: TextStyle(fontSize: 12, color: Color(0xFF2F5048))),
              Spacer(),
              Icon(Icons.push_pin_outlined, size: 14, color: Color(0xFF2F5048)),
              Text(' fixa', style: TextStyle(fontSize: 12, color: Color(0xFF2F5048))),
            ]),
            const SizedBox(height: 4),
            const Text('R\$ 47,90 em Padaria Real: de quem foi?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Color(0xFF06352D))),
            const Text('Fica aqui até você registrar.', style: TextStyle(fontSize: 13, color: Color(0xFF2F5048))),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _botaoFalso('Registrar', true)),
              const SizedBox(width: 8),
              Expanded(child: _botaoFalso('É minha', false)),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _botaoFalso(String t, bool cheio) => Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cheio ? Cores.verde : Colors.transparent,
          border: Border.all(color: Cores.verde),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(t, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: cheio ? Colors.white : Cores.verde)),
      );
}

void avisar(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
}
