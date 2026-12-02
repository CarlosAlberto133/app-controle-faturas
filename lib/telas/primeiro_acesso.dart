import 'package:flutter/material.dart';

import '../core.dart';
import '../nativo.dart';
import '../repo.dart';
import 'widgets.dart';

/// Passo 1: quem é da família. Passo 2: permitir ler os avisos do Nubank.
class TelaPrimeiroAcesso extends StatefulWidget {
  final Repo repo;
  const TelaPrimeiroAcesso({super.key, required this.repo});
  @override
  State<TelaPrimeiroAcesso> createState() => _TelaPrimeiroAcessoState();
}

class _TelaPrimeiroAcessoState extends State<TelaPrimeiroAcesso> {
  final _seuNome = TextEditingController();
  final _nome = TextEditingController();
  final _cartao = TextEditingController(text: 'Nubank');
  final _fech = TextEditingController(text: '3');
  final _venc = TextEditingController(text: '10');
  final _nomes = <String>[];
  int _passo = 1;
  bool _ocupado = false;
  bool _usarCartao = true, _usarDinheiro = false;

  static const _sugestoes = ['Mãe', 'Pai', 'Marido', 'Irmão', 'Irmã', 'Sogra', 'Filho', 'Filha'];

  void _adicionar(String n) {
    n = n.trim();
    if (n.isEmpty || _nomes.any((x) => x.toLowerCase() == n.toLowerCase())) return;
    setState(() => _nomes.add(n));
    _nome.clear();
  }

  Future<void> _criar() async {
    final fech = int.tryParse(_fech.text) ?? 0, venc = int.tryParse(_venc.text) ?? 0;
    if (!_usarCartao && !_usarDinheiro) {
      avisar(context, 'Escolha pelo menos uma opção para controlar.');
      return;
    }
    if (_usarCartao && (fech < 1 || fech > 28 || venc < 1 || venc > 31)) {
      avisar(context, 'Confira os dias do cartão: fechamento de 1 a 28 e vencimento de 1 a 31.');
      return;
    }
    setState(() => _ocupado = true);
    try {
      await widget.repo.criarFamilia(
        _seuNome.text.trim().isEmpty ? 'Eu' : _seuNome.text.trim(),
        _nomes,
        cartao: _cartao.text.trim().isEmpty ? 'Cartão' : _cartao.text.trim(),
        fechamento: _usarCartao ? fech : 3,
        vencimento: _usarCartao ? venc : 10,
        usarCartao: _usarCartao,
        usarDinheiro: _usarDinheiro,
      );
      setState(() => _passo = 2);
    } catch (e) {
      if (mounted) avisar(context, 'Não consegui salvar. Verifique a internet.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => _passo == 1 ? _passo1() : _passo2();

  Widget _passo1() {
    final sugestoes = _sugestoes.where((s) => !_nomes.contains(s)).toList();
    return Scaffold(
      body: Column(children: [
        Container(
          width: double.infinity,
          color: Cores.verde,
          padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 24, 20, 22),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Passo 1 de 2', style: TextStyle(color: Cores.textoClaro, fontSize: 14)),
            SizedBox(height: 8),
            Text('Vamos montar o seu Acerta',
                style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1.05, letterSpacing: -0.6)),
            SizedBox(height: 8),
            Text('Escolha o que quer controlar. Dá para mudar tudo depois em Ajustes.',
                style: TextStyle(color: Cores.textoClaro, fontSize: 15, height: 1.45)),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 20), children: [
            const Text('Seu nome', style: TextStyle(fontSize: 14, color: Cores.suave, fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            TextField(controller: _seuNome, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(hintText: 'Como você quer aparecer')),
            const SizedBox(height: 18),
            const Text('O que você quer controlar', style: TextStyle(fontSize: 14, color: Cores.suave, fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(border: Border.all(color: Cores.linha), borderRadius: BorderRadius.circular(14)),
              child: Column(children: [
                CheckboxListTile(
                  value: _usarCartao,
                  activeColor: Cores.verde,
                  title: const Text('Cartão de crédito', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Faturas, parcelas e quem deve quanto'),
                  onChanged: (v) => setState(() => _usarCartao = v ?? false),
                ),
                const Divider(height: 1, color: Cores.linha),
                CheckboxListTile(
                  value: _usarDinheiro,
                  activeColor: Cores.verde,
                  title: const Text('Renda e gastos fora do cartão', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Salário, pix, débito e saldo do mês'),
                  onChanged: (v) => setState(() => _usarDinheiro = v ?? false),
                ),
              ]),
            ),
            if (_usarCartao) ...[
            const SizedBox(height: 18),
            const Text('Familiares', style: TextStyle(fontSize: 14, color: Cores.suave, fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _nome,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(hintText: 'Ex.: Mãe, Tia Rosa'),
                  onSubmitted: _adicionar,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50), padding: const EdgeInsets.symmetric(horizontal: 16)),
                onPressed: () => _adicionar(_nome.text),
                child: const Text('Adicionar', style: TextStyle(fontSize: 15)),
              ),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in sugestoes)
                ActionChip(
                  label: Text('+ $s'),
                  onPressed: () => _adicionar(s),
                  labelStyle: const TextStyle(color: Cores.verde, fontWeight: FontWeight.w600),
                  side: const BorderSide(color: Color(0xFF9FB3AC)),
                  backgroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
            ]),
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(color: Cores.painel, border: Border.all(color: Cores.linha), borderRadius: BorderRadius.circular(14)),
              child: Column(children: [
                _linha('Você', const Color(0xFFFF9F80), 'dono(a) do cartão', null),
                for (var i = 0; i < _nomes.length; i++)
                  _linha(_nomes[i], Cores.paleta[i % Cores.paleta.length], '', () => setState(() => _nomes.removeAt(i))),
              ]),
            ),
            const SizedBox(height: 8),
            const Text('Cada pessoa ganha uma cor para aparecer na fatura.', style: TextStyle(fontSize: 13, color: Cores.suave)),
            const SizedBox(height: 22),
            const Text('Seu cartão', style: TextStyle(fontSize: 14, color: Cores.suave, fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            TextField(
              controller: _cartao,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'Ex.: Nubank, Itaú', prefixIcon: Icon(Icons.credit_card)),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(controller: _fech, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Fecha dia')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(controller: _venc, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Vence dia')),
              ),
            ]),
            const SizedBox(height: 8),
            const Text('Tem mais de um cartão? Adicione os outros depois em Ajustes.', style: TextStyle(fontSize: 13, color: Cores.suave)),
            ],
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: FilledButton(onPressed: _ocupado ? null : _criar, child: Text(_ocupado ? 'Salvando…' : 'Continuar')),
          ),
        ),
      ]),
    );
  }

  Widget _linha(String nome, Color cor, String obs, VoidCallback? tirar) => Container(
        height: 54,
        padding: const EdgeInsets.only(left: 14, right: 4),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cores.linha))),
        child: Row(children: [
          Bolinha(cor, tam: 16),
          const SizedBox(width: 12),
          Expanded(child: Text(nome, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500))),
          Text(obs, style: const TextStyle(fontSize: 13, color: Cores.suave)),
          if (tirar != null) IconButton(onPressed: tirar, icon: const Icon(Icons.close, size: 20), tooltip: 'Remover'),
          if (tirar == null) const SizedBox(width: 12),
        ]),
      );

  Widget _passo2() => Scaffold(
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(color: Cores.verdeNoite, height: MediaQuery.of(context).padding.top),
          const ExemploLembrete(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Passo 2 de 2', style: TextStyle(color: Cores.suave, fontSize: 14)),
                const SizedBox(height: 6),
                const Text('Nenhuma compra esquecida', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.05, letterSpacing: -0.5)),
                const SizedBox(height: 10),
                const Text(
                  'Quando o banco avisar uma compra, o app pega o valor e o estabelecimento e deixa um lembrete fixo na barra de notificações até você dizer para quem foi.',
                  style: TextStyle(fontSize: 15, height: 1.5, color: Color(0xFF33443F)),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () async {
                    await Nativo.pedirPermissaoNotificar();
                    await Nativo.abrirPermissaoLeitura();
                    await widget.repo.iniciar();
                  },
                  child: const Text('Permitir ler os avisos do banco'),
                ),
                TextButton(onPressed: widget.repo.iniciar, child: const Text('Agora não', style: TextStyle(fontWeight: FontWeight.w600))),
              ]),
            ),
          ),
        ]),
      );
}
