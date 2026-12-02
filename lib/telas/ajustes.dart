import 'package:flutter/material.dart';

import '../core.dart';
import '../nativo.dart';
import '../repo.dart';
import 'compra.dart' show FormatoReais;
import 'widgets.dart';

class TelaAjustes extends StatefulWidget {
  final Repo repo;
  const TelaAjustes({super.key, required this.repo});
  @override
  State<TelaAjustes> createState() => _TelaAjustesState();
}

class _TelaAjustesState extends State<TelaAjustes> with WidgetsBindingObserver {
  bool _leitura = false, _notificar = false, _fixo = true, _bateria = true;

  Repo get repo => widget.repo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lerPermissoes();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _lerPermissoes();
  }

  Future<void> _lerPermissoes() async {
    final l = await Nativo.leituraAtiva(), n = await Nativo.podeNotificar(), f = await Nativo.lembreteFixo(), b = await Nativo.bateriaLivre();
    if (mounted) {
      setState(() {
        _leitura = l;
        _notificar = n;
        _fixo = f;
        _bateria = b;
      });
    }
  }

  Future<String?> _pedirTexto(String titulo, {String inicial = '', String dica = ''}) {
    final ctl = TextEditingController(text: inicial);
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(titulo),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: dica),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('Salvar')),
        ],
      ),
    );
  }

  Future<void> _tentar(Future<void> Function() f) async {
    try {
      await f();
    } catch (_) {
      if (mounted) avisar(context, 'Não consegui salvar. Verifique a internet.');
    }
  }

  Future<void> _editarPessoa(Pessoa p) async {
    final acao = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Renomear'), onTap: () => Navigator.pop(c, 'nome')),
          if (!p.isDono)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Color(0xFFB3261E)),
              title: const Text('Remover da família', style: TextStyle(color: Color(0xFFB3261E))),
              onTap: () => Navigator.pop(c, 'remover'),
            ),
        ]),
      ),
    );
    if (!mounted) return;
    if (acao == 'nome') {
      final n = await _pedirTexto('Renomear', inicial: p.nome);
      if (n != null && n.trim().isNotEmpty) await _tentar(() => repo.renomearPessoa(p.id, n));
    } else if (acao == 'remover') {
      if (repo.pessoaEhTitular(p.id)) {
        avisar(context, 'Há um cartão de ${p.nome} cadastrado. Remova o cartão ou mude o dono dele antes.');
        return;
      }
      if (repo.pessoaTemCompras(p.id)) {
        avisar(context, '${p.nome} tem compras registradas. Mude essas compras para outra pessoa antes de remover.');
        return;
      }
      await _tentar(() => repo.excluirPessoa(p.id));
    }
  }

  /// Adiciona (c == null) ou edita um cartão.
  Future<void> _editarCartao([Cartao? c]) async {
    final nome = TextEditingController(text: c?.nome ?? '');
    final fech = TextEditingController(text: c == null ? '' : '${c.fechamento}');
    final venc = TextEditingController(text: c == null ? '' : '${c.vencimento}');
    final lim = TextEditingController(text: c?.limite == null ? '' : brl(c!.limite!));
    String? titular = c?.titularId;
    final outros = repo.pessoas.where((p) => !p.isDono).toList();
    if (titular != null && !outros.any((p) => p.id == titular)) titular = null;
    final acao = await showDialog<String>(
      context: context,
      builder: (d) => StatefulBuilder(builder: (d, set) => AlertDialog(
        scrollable: true,
        title: Text(c == null ? 'Novo cartão' : 'Editar cartão'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: nome,
            autofocus: c == null,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome', hintText: 'Ex.: Itaú, Inter, C6'),
          ),
          const SizedBox(height: 12),
          TextField(controller: fech, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Dia do fechamento (1 a 28)')),
          const SizedBox(height: 12),
          TextField(controller: venc, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Dia do vencimento (1 a 31)')),
          const SizedBox(height: 12),
          TextField(
            controller: lim,
            keyboardType: TextInputType.number,
            inputFormatters: [FormatoReais()],
            decoration: const InputDecoration(labelText: 'Limite (opcional)', hintText: r'R$ 0,00'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: titular,
            decoration: const InputDecoration(labelText: 'De quem é o cartão?'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Meu')),
              for (final p in outros) DropdownMenuItem(value: p.id, child: Text('De ${p.nome}')),
            ],
            onChanged: (v) => set(() => titular = v),
          ),
          if (titular != null)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Compras para você neste cartão aparecem como "Você deve", e você marca quando pagar.',
                  style: TextStyle(fontSize: 13, color: Cores.suave)),
            ),
        ]),
        actions: [
          if (c != null)
            TextButton(onPressed: () => Navigator.pop(d, 'excluir'), child: const Text('Remover', style: TextStyle(color: Color(0xFFB3261E)))),
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(d, 'salvar'), child: const Text('Salvar')),
        ],
      )),
    );
    if (!mounted || acao == null) return;
    if (acao == 'excluir') {
      if (repo.cartoes.length <= 1) {
        avisar(context, 'Você precisa ter pelo menos um cartão.');
      } else if (repo.cartaoTemCompras(c!.id)) {
        avisar(context, 'O ${c.nome} tem compras registradas. Exclua ou mude essas compras de cartão antes.');
      } else {
        await _tentar(() => repo.excluirCartao(c.id));
      }
      return;
    }
    final a = int.tryParse(fech.text) ?? 0, b = int.tryParse(venc.text) ?? 0;
    if (nome.text.trim().isEmpty) return avisar(context, 'Dê um nome para o cartão.');
    if (a < 1 || a > 28 || b < 1 || b > 31) return avisar(context, 'Fechamento de 1 a 28 e vencimento de 1 a 31.');
    final limite = lerCentavos(lim.text);
    await _tentar(() => c == null
        ? repo.adicionarCartao(nome.text, a, b, titularId: titular, limite: limite > 0 ? limite : null)
        : repo.editarCartao(c.id, nome.text, a, b, titularId: titular, limite: limite > 0 ? limite : null));
  }

  /// Adiciona (r == null) ou edita uma renda (salário etc.).
  Future<void> _editarRenda([Renda? r]) async {
    final desc = TextEditingController(text: r?.descricao ?? 'Salário');
    final valor = TextEditingController(text: r == null ? '' : brl(r.valor));
    final dia = TextEditingController(text: '${r?.dia ?? 5}');
    final dia2 = TextEditingController(text: '${r?.dia2 ?? 20}');
    var freq = r?.frequencia ?? 'mensal';
    var semana = r?.diaSemana ?? 5;
    var inicio = r?.inicio ?? DateTime.now();
    final acao = await showDialog<String>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          scrollable: true,
          title: Text(r == null ? 'Nova renda' : 'Editar renda'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: desc,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'O que é', hintText: 'Ex.: Meu salário, aluguel, diária'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: valor,
              autofocus: r == null,
              keyboardType: TextInputType.number,
              inputFormatters: [FormatoReais()],
              onChanged: (_) => set(() {}),
              decoration: InputDecoration(
                labelText: switch (freq) {
                  'quinzenal' => 'Valor de cada quinzena',
                  'semanal' => 'Valor por semana',
                  'diario' => 'Valor por dia',
                  _ => 'Valor por mês',
                },
                hintText: r'R$ 0,00',
              ),
            ),
            const SizedBox(height: 14),
            const Text('Recebe', style: TextStyle(fontSize: 13, color: Cores.suave)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in Renda.frequencias.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: freq == e.key,
                  showCheckmark: false,
                  onSelected: (_) => set(() => freq = e.key),
                ),
            ]),
            const SizedBox(height: 12),
            if (freq == 'mensal')
              TextField(controller: dia, keyboardType: TextInputType.number, onChanged: (_) => set(() {}), decoration: const InputDecoration(labelText: 'Dia que cai (1 a 31)')),
            if (freq == 'quinzenal')
              Row(children: [
                Expanded(child: TextField(controller: dia, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '1º dia'))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: dia2, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '2º dia'))),
              ]),
            if (freq == 'semanal') ...[
              const Text('Toda semana, na:', style: TextStyle(fontSize: 13, color: Cores.suave)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (var i = 1; i <= 7; i++)
                  ChoiceChip(
                    label: Text(Renda.diasSemana[i - 1].substring(0, 3)),
                    selected: semana == i,
                    showCheckmark: false,
                    onSelected: (_) => set(() => semana = i),
                  ),
              ]),
            ],
            if (freq == 'diario') const Text('Entra todo dia.', style: TextStyle(color: Cores.suave)),
            const SizedBox(height: 12),
            Builder(builder: (_) {
              // Quanto dá no mês atual com o que foi preenchido
              final hoje = DateTime.now();
              final v = lerCentavos(valor.text);
              final teste = Renda('', '', v, int.tryParse(dia.text) ?? 1, DateTime(hoje.year, hoje.month, 1),
                  frequencia: freq, dia2: int.tryParse(dia2.text), diaSemana: semana);
              final n = teste.ocorrencias(DateTime(hoje.year, hoje.month, 1), DateTime(hoje.year, hoje.month + 1, 0)).length;
              final oque = switch (freq) {
                'semanal' => '$n ${Renda.diasSemana[semana - 1]}${n == 1 ? '' : 's'}',
                'quinzenal' => '$n quinzenas',
                'diario' => '$n dias',
                _ => '1 pagamento',
              };
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Cores.lima, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  v == 0 ? 'Em ${meses[hoje.month - 1]}: $oque' : 'Em ${meses[hoje.month - 1]}: $oque × ${brl(v)} = ${brl(v * n)}',
                  style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF06352D)),
                ),
              );
            }),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: Text(
                  _mesmoDia(inicio, DateTime.now()) ? 'Contando a partir de hoje' : 'Contando a partir de ${dd(inicio.day)}/${dd(inicio.month)}/${inicio.year}',
                  style: const TextStyle(fontSize: 13, color: Cores.suave),
                ),
              ),
              TextButton(
                onPressed: () async {
                  final x = await showDatePicker(
                    context: d,
                    initialDate: inicio,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 366)),
                    locale: const Locale('pt', 'BR'),
                    helpText: 'Contar o salário a partir de',
                  );
                  if (x != null) set(() => inicio = x);
                },
                child: const Text('mudar'),
              ),
            ]),
          ]),
          actions: [
            if (r != null)
              TextButton(onPressed: () => Navigator.pop(d, 'excluir'), child: const Text('Remover', style: TextStyle(color: Color(0xFFB3261E)))),
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(d, 'salvar'), child: const Text('Salvar')),
          ],
        ),
      ),
    );
    if (!mounted || acao == null) return;
    if (acao == 'excluir') return _tentar(() => repo.excluirRenda(r!.id));
    final v = lerCentavos(valor.text), d1 = int.tryParse(dia.text) ?? 0, d2 = int.tryParse(dia2.text) ?? 0;
    if (desc.text.trim().isEmpty || v <= 0) return avisar(context, 'Informe o que é e o valor.');
    if ((freq == 'mensal' || freq == 'quinzenal') && (d1 < 1 || d1 > 31)) return avisar(context, 'O dia vai de 1 a 31.');
    if (freq == 'quinzenal' && (d2 < 1 || d2 > 31)) return avisar(context, 'O 2º dia vai de 1 a 31.');
    await _tentar(() => repo.salvarRenda(
          id: r?.id,
          descricao: desc.text,
          valor: v,
          dia: d1 < 1 ? 1 : d1,
          frequencia: freq,
          dia2: freq == 'quinzenal' ? d2 : null,
          diaSemana: freq == 'semanal' ? semana : null,
          inicio: inicio,
        ));
  }

  bool _mesmoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// "≈ R$ 2.000/mês" para quem não recebe uma vez por mês.
  String _porMes(Renda r) {
    if (r.frequencia == 'mensal') return '';
    final h = DateTime.now();
    final teste = Renda(r.id, r.descricao, r.valor, r.dia, DateTime(2000), frequencia: r.frequencia, dia2: r.dia2, diaSemana: r.diaSemana);
    final n = teste.ocorrencias(DateTime(h.year, h.month, 1), DateTime(h.year, h.month + 1, 0)).length;
    return ' · ${brl(r.valor * n)} em ${meses[h.month - 1]}';
  }

  Future<void> _mudarModulos({required bool cartao, required bool dinheiro}) async {
    if (!cartao && !dinheiro) {
      avisar(context, 'Deixe pelo menos uma opção ligada.');
      return;
    }
    await _tentar(() => repo.setModulos(cartao: cartao, dinheiro: dinheiro));
  }

  Future<void> _excluirConta() async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
        scrollable: true,
          title: const Text('Excluir conta?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Todas as pessoas, compras e acertos serão apagados para sempre. Isso não pode ser desfeito.'),
            const SizedBox(height: 12),
            const Text('Digite EXCLUIR para confirmar:', style: TextStyle(fontWeight: FontWeight.w600)),
            TextField(controller: ctl, autofocus: true, onChanged: (_) => set(() {})),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            TextButton(
              onPressed: ctl.text.trim().toUpperCase() == 'EXCLUIR' ? () => Navigator.pop(c, true) : null,
              child: const Text('Excluir tudo', style: TextStyle(color: Color(0xFFB3261E))),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _tentar(repo.excluirConta);
  }

  @override
  Widget build(BuildContext context) {
    final email = repo.sb.auth.currentUser?.email ?? '';
    return Container(
      color: Cores.painel,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 20, 20, 32),
        children: [
          const Text('Ajustes', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.6)),
          const SizedBox(height: 18),

          _titulo('O que você quer controlar'),
          _caixa([
            SwitchListTile(
              value: repo.usarCartao,
              activeThumbColor: Cores.verde,
              secondary: const Icon(Icons.credit_card),
              title: const Text('Cartão de crédito', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Faturas, parcelas, limite e quem deve quanto.'),
              onChanged: (v) => _mudarModulos(cartao: v, dinheiro: repo.usarDinheiro),
            ),
            SwitchListTile(
              value: repo.usarDinheiro,
              activeThumbColor: Cores.verde,
              secondary: const Icon(Icons.account_balance_wallet_outlined),
              title: const Text('Renda e gastos fora do cartão', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Salário, pix, débito e boletos. Saldo do mês.'),
              onChanged: (v) => _mudarModulos(cartao: repo.usarCartao, dinheiro: v),
            ),
          ]),
          const SizedBox(height: 22),

          if (repo.usarDinheiro) ...[
            _titulo('Renda (salário)', acao: TextButton(
              onPressed: () => _editarRenda(),
              child: const Text('+ Adicionar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            )),
            if (repo.rendas.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Cadastre seu salário: quanto ganha e quando recebe (mensal, quinzenal, semanal ou diário).', style: TextStyle(color: Cores.suave)),
              )
            else
              _caixa([
                for (final r in repo.rendas)
                  ListTile(
                    leading: const Icon(Icons.payments_outlined, color: Cores.verde),
                    title: Text(r.descricao, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${Renda.frequencias[r.frequencia]} · ${r.quando}${_porMes(r)}'),
                    trailing: Text(brl(r.valor), style: const TextStyle(fontWeight: FontWeight.w600)),
                    onTap: () => _editarRenda(r),
                  ),
              ]),
            const SizedBox(height: 22),
          ],

          if (repo.usarCartao) ...[
          _titulo('Pessoas', acao: TextButton(
            onPressed: () async {
              final n = await _pedirTexto('Adicionar pessoa', dica: 'Ex.: Tia Rosa');
              if (n != null && n.trim().isNotEmpty) await _tentar(() => repo.adicionarPessoa(n));
            },
            child: const Text('+ Adicionar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
          )),
          _caixa([
            for (final p in repo.pessoas)
              ListTile(
                leading: Bolinha(p.cor, tam: 14),
                title: Text(p.nome, style: const TextStyle(fontWeight: FontWeight.w500)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (p.isDono) const Text('você', style: TextStyle(fontSize: 13, color: Cores.suave)),
                  const Icon(Icons.chevron_right, color: Cores.suave),
                ]),
                onTap: () => _editarPessoa(p),
              ),
          ]),
          const SizedBox(height: 22),

          _titulo('Cartões', acao: TextButton(
            onPressed: () => _editarCartao(),
            child: const Text('+ Adicionar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
          )),
          _caixa([
            for (final c in repo.cartoes)
              ListTile(
                leading: Container(
                  width: 34,
                  height: 24,
                  decoration: BoxDecoration(color: c.cor, borderRadius: BorderRadius.circular(5)),
                ),
                title: Text(c.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${repo.ehMeu(c) ? '' : 'De ${repo.titularDe(c)?.nome} · '}Fecha dia ${c.fechamento} · vence dia ${c.vencimento}'
                    '${c.limite == null ? '' : ' · limite ${brl(c.limite!)}'}'),
                trailing: const Icon(Icons.chevron_right, color: Cores.suave),
                onTap: () => _editarCartao(c),
              ),
          ]),
          const SizedBox(height: 6),
          const Text('Compras no dia do fechamento ou depois entram na fatura seguinte.', style: TextStyle(fontSize: 13, color: Cores.suave)),
          const SizedBox(height: 22),
          ],

          _titulo('Avisos do banco'),
          _caixa([
            ListTile(
              leading: Icon(_leitura ? Icons.check_circle : Icons.error_outline, color: _leitura ? Cores.verde : Cores.coral),
              title: Text(_leitura ? 'Lendo os avisos do banco' : 'Leitura dos avisos desligada'),
              subtitle: Text(_leitura
                  ? (repo.usarDinheiro
                      ? 'Apps de banco e SMS: compras, pix e pagamentos viram um lembrete.'
                      : 'Apps de banco e SMS: toda compra no cartão vira um lembrete.')
                  : 'Toque para permitir no Android.'),
              onTap: Nativo.abrirPermissaoLeitura,
            ),
            if (!_notificar)
              ListTile(
                leading: const Icon(Icons.notifications_off_outlined, color: Cores.coral),
                title: const Text('Notificações do app bloqueadas'),
                subtitle: const Text('Toque para permitir.'),
                onTap: () async {
                  await Nativo.pedirPermissaoNotificar();
                  _lerPermissoes();
                },
              ),
            if (!_bateria)
              ListTile(
                leading: const Icon(Icons.battery_alert_outlined, color: Cores.coral),
                title: const Text('O Android pode desligar a leitura'),
                subtitle: const Text('Toque e permita o app rodar sem restrição de bateria, para nenhum aviso escapar.'),
                onTap: () async {
                  await Nativo.abrirBateria();
                  _lerPermissoes();
                },
              ),
            ListTile(
              leading: const Icon(Icons.manage_search),
              title: const Text('Últimos avisos lidos'),
              subtitle: const Text('Veja o que chegou do banco e se virou lembrete.'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TelaAvisosVistos())),
            ),
            SwitchListTile(
              value: _fixo,
              activeThumbColor: Cores.verde,
              title: const Text('Lembrete fixo até registrar'),
              subtitle: const Text('Se for apagado, volta em alguns minutos.'),
              onChanged: (v) async {
                setState(() => _fixo = v);
                await Nativo.setLembreteFixo(v);
              },
            ),
            if (repo.usarCartao)
              ListTile(
                leading: const Icon(Icons.science_outlined),
                title: const Text('Testar: compra no cartão'),
                subtitle: const Text(r'Cria "R$ 47,90 em Padaria Real" sem dono.'),
                onTap: () async {
                  await Nativo.simularAviso();
                  if (context.mounted) avisar(context, 'Pronto! Veja a barra de notificações.');
                },
              ),
            if (repo.usarDinheiro)
              ListTile(
                leading: const Icon(Icons.science_outlined),
                title: const Text('Testar: pix recebido'),
                subtitle: const Text(r'Cria "Você recebeu R$ 1.500,00 de Empresa Ltda".'),
                onTap: () async {
                  await Nativo.simularAviso(tipo: 'pix_recebido');
                  if (context.mounted) avisar(context, 'Pronto! Veja a barra de notificações.');
                },
              ),
          ]),
          const SizedBox(height: 22),

          _titulo('Conta'),
          _caixa([
            ListTile(leading: const Icon(Icons.person_outline), title: Text(email)),
            ListTile(
              leading: const Icon(Icons.logout, color: Color(0xFFB3261E)),
              title: const Text('Sair da conta', style: TextStyle(color: Color(0xFFB3261E), fontWeight: FontWeight.w600)),
              onTap: repo.sair,
            ),
            ListTile(
              leading: const Icon(Icons.delete_forever_outlined, color: Color(0xFFB3261E)),
              title: const Text('Excluir minha conta', style: TextStyle(color: Color(0xFFB3261E))),
              subtitle: const Text('Apaga a conta, as pessoas e todas as compras.'),
              onTap: _excluirConta,
            ),
          ]),
        ],
      ),
    );
  }

  Widget _titulo(String t, {Widget? acao}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3))),
          ?acao,
        ]),
      );

  Widget _caixa(List<Widget> filhos) => Container(
        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Cores.linha), borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: ListTile.divideTiles(context: context, color: Cores.linha, tiles: filhos).toList()),
      );
}


/// Diagnóstico: avisos com valor que o app leu e o que fez com cada um.
class TelaAvisosVistos extends StatefulWidget {
  const TelaAvisosVistos({super.key});
  @override
  State<TelaAvisosVistos> createState() => _TelaAvisosVistosState();
}

class _TelaAvisosVistosState extends State<TelaAvisosVistos> {
  List<Map<String, dynamic>>? _lista;

  @override
  void initState() {
    super.initState();
    _ler();
  }

  Future<void> _ler() async {
    final l = await Nativo.avisosVistos();
    if (mounted) setState(() => _lista = l);
  }

  static const _tipos = {
    'credito': 'Virou lembrete · crédito',
    'debito': 'Virou lembrete · débito',
    'pix_enviado': 'Virou lembrete · pix enviado',
    'pix_recebido': 'Virou lembrete · pix recebido',
    'pagamento': 'Virou lembrete · pagamento',
  };

  @override
  Widget build(BuildContext context) {
    final l = _lista;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Últimos avisos lidos', style: TextStyle(fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Limpar',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () async {
              await Nativo.limparAvisosVistos();
              _ler();
            },
          ),
        ],
      ),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : l.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(28),
                  child: Text(
                    'Nenhum aviso com valor (R\$) foi lido ainda.\n\n'
                    'Se você fez uma compra e nada apareceu aqui, a leitura de avisos está desligada pelo Android: '
                    'em Ajustes, toque em "Leitura dos avisos", desligue e ligue de novo a permissão do Acerta, '
                    'e deixe o app sem restrição de bateria.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Cores.suave, height: 1.5),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _ler,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: l.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final a = l[i];
                      final tipo = (a['tipo'] as String?) ?? '';
                      final q = DateTime.fromMillisecondsSinceEpoch((a['quando'] as num).toInt());
                      final ok = tipo.isNotEmpty;
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Cores.linha),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Icon(ok ? Icons.check_circle : Icons.remove_circle_outline, size: 18, color: ok ? Cores.verde : Cores.suave),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(ok ? _tipos[tipo] ?? 'Virou lembrete' : 'Ignorado (não parece compra/pix)',
                                  style: TextStyle(fontWeight: FontWeight.w700, color: ok ? Cores.verde : Cores.suave)),
                            ),
                            Text('${dd(q.day)}/${dd(q.month)} ${dd(q.hour)}:${dd(q.minute)}', style: const TextStyle(fontSize: 12, color: Cores.suave)),
                          ]),
                          const SizedBox(height: 6),
                          Text('${a['app']}', style: const TextStyle(fontSize: 12, color: Cores.suave)),
                          Text('${a['titulo']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text('${a['texto']}', style: const TextStyle(fontSize: 13)),
                        ]),
                      );
                    },
                  ),
                ),
    );
  }
}
