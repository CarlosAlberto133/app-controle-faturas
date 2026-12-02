import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core.dart';
import 'nativo.dart';
import 'telas/login.dart' show sairDoGoogle;

/// Guarda os dados da família e mantém tudo sincronizado com o Supabase em tempo real.
class Repo extends ChangeNotifier {
  final SupabaseClient sb = Supabase.instance.client;

  bool carregando = true;
  bool semFamilia = false;
  String? erro;
  Familia? familia;
  List<Pessoa> pessoas = [];
  List<Cartao> cartoes = [];
  List<Compra> compras = [];
  List<Movimento> movimentos = [];
  List<Renda> rendas = [];
  /// cartaoId -> chave do mês ('2026-12') -> pessoaId -> acertado
  Map<String, Map<String, Map<String, bool>>> acertos = {};
  String? _cartaoId;
  /// Parcelas marcadas como pagas uma a uma: 'compraId|AAAA-MM|pessoaId'
  /// ... e quando foi marcada (o dinheiro sai/entra nesse dia)
  Map<String, DateTime> parcelasPagas = {};
  /// Quando o "marcar tudo" foi feito: cartaoId -> mês -> pessoaId
  Map<String, Map<String, Map<String, DateTime>>> acertoEm = {};

  final _subs = <StreamSubscription>[];

  String get _fid => familia!.id;

  Pessoa? pessoa(String id) {
    for (final p in pessoas) {
      if (p.id == id) return p;
    }
    return null;
  }

  Pessoa? get dono {
    for (final p in pessoas) {
      if (p.isDono) return p;
    }
    return pessoas.isEmpty ? null : pessoas.first;
  }

  /// Cartão escolhido na tela da fatura.
  Cartao get cartao {
    for (final c in cartoes) {
      if (c.id == _cartaoId) return c;
    }
    return cartoes.isNotEmpty ? cartoes.first : Cartao('', 'Cartão', 3, 10);
  }

  set cartaoSelecionado(String id) {
    _cartaoId = id;
    notifyListeners();
  }

  Cartao? cartaoPorId(String id) {
    for (final c in cartoes) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Dono do cartão (você, se não for de outra pessoa).
  Pessoa? titularDe(Cartao c) => (c.titularId == null ? null : pessoa(c.titularId!)) ?? dono;
  bool ehMeu(Cartao c) => titularDe(c)?.id == dono?.id;
  String nomeCartao(Cartao c) => ehMeu(c) ? c.nome : '${c.nome} · ${titularDe(c)?.nome ?? ''}';

  /// Cartão sugerido para um aviso do Nubank.
  Cartao get cartaoNubank => cartoes.firstWhere((c) => c.ehNubank && ehMeu(c),
      orElse: () => cartoes.firstWhere((c) => ehMeu(c), orElse: () => cartao));

  /// Fatura que a pessoa vai pagar agora: a que já fechou e ainda não venceu; se não houver, a aberta.
  int get faturaAtual => faturaParaPagar(cartao);
  /// Se a fechada já foi marcada como paga, passa a mostrar a próxima.
  int faturaParaPagar(Cartao c) {
    final agora = DateTime.now();
    final aberta = faturaDaData(agora, c.fechamento);
    final hoje = DateTime(agora.year, agora.month, agora.day);
    if (vencimentoDa(aberta - 1, c).isBefore(hoje)) return aberta;
    return faturaPaga(c, aberta - 1) ? aberta : aberta - 1;
  }

  /// No seu cartão: você marcou que pagou esta fatura ao banco.
  /// (Fica guardado como o "acerto" do próprio titular, que não deve nada a ninguém.)
  bool faturaPaga(Cartao c, int fatura) {
    final eu = dono;
    if (eu == null || !ehMeu(c)) return false;
    return acertos[c.id]?[chaveMes(fatura)]?[eu.id] == true;
  }

  DateTime? faturaPagaEm(Cartao c, int fatura) =>
      faturaPaga(c, fatura) ? (acertoEm[c.id]?[chaveMes(fatura)]?[dono!.id] ?? DateTime.now()) : null;

  /// Marca (ou desfaz) "paguei a fatura" do seu cartão selecionado.
  Future<void> marcarFaturaPaga(int fatura, bool paga) async {
    final eu = dono;
    if (eu == null) return;
    final mes = chaveMes(fatura), cid = cartao.id;
    acertos.putIfAbsent(cid, () => {}).putIfAbsent(mes, () => {})[eu.id] = paga;
    if (paga) acertoEm.putIfAbsent(cid, () => {}).putIfAbsent(mes, () => {})[eu.id] = DateTime.now();
    notifyListeners();
    _agendarVencimentos();
    await _gravarAcerto(cid, mes, eu.id, paga);
  }

  /// A fatura que ainda recebe compras novas.
  bool faturaAberta(int fatura) => fatura >= faturaDaData(DateTime.now(), cartao.fechamento);
  ResumoFatura resumo(int fatura) => ResumoFatura.calcular(compras, fatura, cartao.fechamento, cartaoId: cartao.id);
  /// A parte desta pessoa nesta compra/parcela já foi paga?
  bool parcelaPaga(ItemFatura i, int fatura, String pessoaId) {
    if (i.anterior) return true;
    final mes = chaveMes(fatura);
    return (acertos[i.compra.cartaoId]?[mes]?[pessoaId] ?? false) || parcelasPagas.containsKey('${i.compra.id}|$mes|$pessoaId');
  }

  /// Quando a parte foi marcada como paga (null = não paga, ou parcela de antes de usar o app).
  DateTime? quandoPago(ItemFatura i, int fatura, String pessoaId) {
    if (i.anterior) return null;
    final mes = chaveMes(fatura);
    final linha = parcelasPagas['${i.compra.id}|$mes|$pessoaId'];
    if (linha != null) return linha;
    if (acertos[i.compra.cartaoId]?[mes]?[pessoaId] == true) return acertoEm[i.compra.cartaoId]?[mes]?[pessoaId] ?? DateTime.now();
    return null;
  }

  /// Quanto a pessoa ainda deve na fatura deste cartão.
  int pendenteNo(Cartao k, int fatura, String pessoaId) {
    var v = 0;
    for (final i in ResumoFatura.calcular(compras, fatura, k.fechamento, cartaoId: k.id).itens) {
      final parte = i.parteDe(pessoaId);
      if (parte > 0 && !parcelaPaga(i, fatura, pessoaId)) v += parte;
    }
    return v;
  }

  /// Quanto desta compra (parcela) já foi marcado como pago, somando as pessoas.
  /// A parte do dono do cartão não é cobrada de ninguém, então nunca conta como paga.
  int pagoNoItem(ItemFatura i, int fatura) {
    final k = cartaoPorId(i.compra.cartaoId);
    if (k != null && faturaPaga(k, fatura)) return i.parcela.valor; // fatura inteira paga ao banco
    final titular = (k == null ? null : titularDe(k))?.id;
    var v = 0;
    for (final e in dividir(i.parcela.valor, i.compra.para)) {
      if (i.anterior || (e.key != titular && parcelaPaga(i, fatura, e.key))) v += e.value;
    }
    return v;
  }

  int pendente(int fatura, String pessoaId) => pendenteNo(cartao, fatura, pessoaId);
  bool acertado(int fatura, String pessoaId) => pendente(fatura, pessoaId) == 0;

  Future<void> iniciar() async {
    // Ao puxar para atualizar, mantém a tela na frente em vez de mostrar a tela de carregando
    carregando = familia == null;
    erro = null;
    notifyListeners();
    try {
      final uid = sb.auth.currentUser!.id;
      final m = await sb.from('membros').select('familia_id').eq('user_id', uid).limit(1).maybeSingle();
      if (m == null) {
        semFamilia = true;
        carregando = false;
        notifyListeners();
        return;
      }
      semFamilia = false;
      final fid = m['familia_id'] as String;
      final f = await sb.from('familias').select().eq('id', fid).single();
      familia = Familia.de(f);
      _assinar(fid);
    } catch (e) {
      erro = 'Não consegui carregar os dados. Verifique a internet.\n($e)';
      carregando = false;
      notifyListeners();
    }
  }

  void _assinar(String fid) {
    _cancelar();
    var faltam = 8;
    void pronto() {
      if (faltam > 0 && --faltam == 0) carregando = false;
      notifyListeners();
      if (!carregando) _agendarVencimentos();
    }

    void falhou(Object e) {
      erro = 'A conexão ao vivo caiu. Puxe para atualizar.';
      carregando = false;
      notifyListeners();
    }

    _subs.add(sb.from('pessoas').stream(primaryKey: ['id']).eq('familia_id', fid).listen((r) {
      pessoas = r.map(Pessoa.de).toList()
        ..sort((a, b) => a.isDono != b.isDono ? (a.isDono ? -1 : 1) : a.ordem.compareTo(b.ordem));
      pronto();
    }, onError: falhou));
    _subs.add(sb.from('familias').stream(primaryKey: ['id']).eq('id', fid).listen((r) {
      if (r.isNotEmpty) {
        familia = Familia.de(r.first);
        Nativo.setModulos(cartao: familia!.usarCartao, dinheiro: familia!.usarDinheiro);
      }
      pronto();
    }, onError: falhou));
    _subs.add(sb.from('parcelas_pagas').stream(primaryKey: ['id']).eq('familia_id', fid).listen((r) {
      parcelasPagas = {
        for (final x in r)
          '${x['compra_id']}|${x['mes']}|${x['pessoa_id']}': DateTime.tryParse((x['created_at'] as String?) ?? '')?.toLocal() ?? DateTime.now(),
      };
      pronto();
    }, onError: falhou));
    _subs.add(sb.from('movimentos').stream(primaryKey: ['id']).eq('familia_id', fid).listen((r) {
      movimentos = r.map(Movimento.de).toList()..sort((a, b) => b.data.compareTo(a.data));
      pronto();
    }, onError: falhou));
    _subs.add(sb.from('rendas').stream(primaryKey: ['id']).eq('familia_id', fid).listen((r) {
      rendas = r.map(Renda.de).toList()..sort((a, b) => a.dia.compareTo(b.dia));
      pronto();
    }, onError: falhou));
    _subs.add(sb.from('cartoes').stream(primaryKey: ['id']).eq('familia_id', fid).listen((r) {
      cartoes = r.map(Cartao.de).toList()..sort((a, b) => a.ordem.compareTo(b.ordem));
      pronto();
    }, onError: falhou));
    _subs.add(sb.from('compras').stream(primaryKey: ['id']).eq('familia_id', fid).listen((r) {
      compras = r.map(Compra.de).toList();
      pronto();
    }, onError: falhou));
    _subs.add(sb.from('acertos').stream(primaryKey: ['id']).eq('familia_id', fid).listen((r) {
      final novo = <String, Map<String, Map<String, bool>>>{};
      final em = <String, Map<String, Map<String, DateTime>>>{};
      for (final a in r) {
        final cid = a['cartao_id'] as String, mes = a['mes'] as String, pid = a['pessoa_id'] as String;
        novo.putIfAbsent(cid, () => {}).putIfAbsent(mes, () => {})[pid] = a['pago'] as bool;
        em.putIfAbsent(cid, () => {}).putIfAbsent(mes, () => {})[pid] =
            DateTime.tryParse((a['updated_at'] as String?) ?? '')?.toLocal() ?? DateTime.now();
      }
      acertos = novo;
      acertoEm = em;
      pronto();
    }, onError: falhou));
  }

  void _cancelar() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  // ---------- Família ----------
  Future<void> criarFamilia(String seuNome, List<String> nomes,
      {String cartao = 'Nubank', int fechamento = 3, int vencimento = 10, bool usarCartao = true, bool usarDinheiro = false}) async {
    final fid = await sb.rpc('criar_familia', params: {
      'p_seu_nome': seuNome,
      'p_pessoas': nomes,
      'p_cartao': cartao,
      'p_fechamento': fechamento,
      'p_vencimento': vencimento,
    });
    await sb.from('familias').update({'usar_cartao': usarCartao, 'usar_dinheiro': usarDinheiro}).eq('id', fid as String);
    await Nativo.setModulos(cartao: usarCartao, dinheiro: usarDinheiro);
  }

  // ---------- Módulos ----------
  bool get usarCartao => familia?.usarCartao ?? true;
  bool get usarDinheiro => familia?.usarDinheiro ?? false;

  Future<void> setModulos({required bool cartao, required bool dinheiro}) async {
    familia = familia!.com(usarCartao: cartao, usarDinheiro: dinheiro); // mostra na hora
    notifyListeners();
    await Nativo.setModulos(cartao: cartao, dinheiro: dinheiro);
    await sb.from('familias').update({'usar_cartao': cartao, 'usar_dinheiro': dinheiro}).eq('id', _fid);
    _agendarVencimentos();
  }

  // ---------- Saldo ----------
  /// Guarda quanto a pessoa tem agora; o saldo passa a contar a partir daqui.
  Future<void> definirSaldo(int centavos) async {
    final agora = DateTime.now();
    familia = familia!.com(saldoInicial: centavos, saldoEm: agora);
    notifyListeners();
    await sb.from('familias').update({
      'saldo_inicial_centavos': centavos,
      'saldo_inicial_em': agora.toUtc().toIso8601String(),
    }).eq('id', _fid);
  }

  /// Extrato entre duas datas (inclusive).
  List<Transacao> transacoes(DateTime de, DateTime ate) {
    final out = <Transacao>[];
    final ini = DateTime(de.year, de.month, de.day), fim = DateTime(ate.year, ate.month, ate.day, 23, 59, 59);
    bool dentro(DateTime d) => !d.isBefore(ini) && !d.isAfter(fim);

    if (usarDinheiro) {
      for (final r in rendas) {
        for (final d in r.ocorrencias(ini, fim)) {
          out.add(Transacao(d, r.descricao, 'Renda · ${Renda.frequencias[r.frequencia]?.toLowerCase()}', r.valor, true, 'renda',
              Icons.work_outline, ref: r));
        }
      }
      for (final m in movimentos) {
        if (!dentro(m.data)) continue;
        final quem = m.contraparte.isEmpty ? '' : (m.entrada ? ' · de ${m.contraparte}' : ' · para ${m.contraparte}');
        out.add(Transacao(m.data, m.descricao.isNotEmpty ? m.descricao : m.titulo, '${Movimento.formas[m.forma]}$quem', m.valor,
            m.entrada, 'movimento', Movimento.icones[m.forma] ?? Icons.more_horiz,
            ref: m, criado: m.criado));
      }
    }

    if (usarCartao) {
      final eu = dono;
      // compras no crédito (informativo: o dinheiro sai quando a fatura vence)
      for (final c in compras) {
        if (!dentro(c.data)) continue;
        final k = cartaoPorId(c.cartaoId);
        final nomes = c.para.map((id) => pessoa(id)?.nome).whereType<String>().join(', ');
        final parc = c.parcelas > 1 ? ' · ${c.parcelas}x' : '';
        final fat = k == null ? '' : ' · fatura de ${nomeFatura(faturaDaData(c.data, k.fechamento), k).split(' ').first}';
        out.add(Transacao(c.data, c.titulo, 'Crédito · ${k?.nome ?? 'cartão'}$fat$parc · para $nomes', c.valor, false, 'credito',
            Icons.credit_card, contaNoSaldo: false, ref: c, nota: 'sai na fatura'));
      }
      // Faturas: no seu cartão a fatura inteira sai no vencimento (você paga o banco).
      // Acertos: entram (seu cartão) ou saem (cartão de outra pessoa) no dia em que foram marcados.
      for (final k in cartoes) {
        final meu = ehMeu(k);
        final t = titularDe(k);
        for (var mes = indiceMes(ini) - 6; mes <= indiceMes(fim) + 1; mes++) {
          final f = faturaQueVenceNoMes(k, mes);
          final venc = vencimentoDa(f, k);
          final r = ResumoFatura.calcular(compras, f, k.fechamento, cartaoId: k.id);
          if (r.total == 0) continue;
          final nomeF = nomeFatura(f, k).split(' ').first;
          // marcada como paga: sai no dia em que marcou; senão, no vencimento
          final pagaEm = faturaPagaEm(k, f);
          final diaFatura = pagaEm == null ? venc : DateTime(pagaEm.year, pagaEm.month, pagaEm.day);
          if (meu && dentro(diaFatura)) {
            out.add(Transacao(diaFatura, pagaEm == null ? 'Fatura ${k.nome}' : 'Paguei a fatura ${k.nome}',
                'Cartão de crédito · fatura de $nomeF', r.total, false, 'fatura', Icons.credit_score,
                ref: (k.id, f), criado: pagaEm));
          }
          final quem = meu ? pessoas.where((p) => p.id != eu?.id) : [?eu];
          for (final p in quem) {
            final porDia = <DateTime, (int, DateTime)>{};
            var falta = 0;
            for (final i in r.itens) {
              final parte = i.parteDe(p.id);
              if (parte == 0 || i.anterior) continue;
              final q = quandoPago(i, f, p.id);
              if (q == null) {
                falta += parte;
                continue;
              }
              final dia = DateTime(q.year, q.month, q.day);
              final antes = porDia[dia];
              porDia[dia] = (
                (antes?.$1 ?? 0) + parte,
                antes == null || q.isAfter(antes.$2) ? q : antes.$2,
              );
            }
            for (final e in porDia.entries) {
              if (!dentro(e.key)) continue;
              out.add(meu
                  ? Transacao(e.key, '${p.nome} pagou', 'Acerto · ${k.nome} · fatura de $nomeF', e.value.$1, true, 'recebido',
                      Icons.handshake_outlined, ref: (k.id, f), criado: e.value.$2)
                  : Transacao(e.key, 'Paguei a ${t?.nome}', 'Sua parte · ${k.nome} · fatura de $nomeF', e.value.$1, false, 'fatura',
                      Icons.credit_score, ref: (k.id, f), criado: e.value.$2));
            }
            if (!meu && falta > 0 && dentro(venc)) {
              out.add(Transacao(venc, 'Pagar a ${t?.nome}', 'Sua parte · ${k.nome} · fatura de $nomeF', falta, false, 'fatura',
                  Icons.schedule, ref: (k.id, f), contaNoSaldo: false, nota: 'a pagar'));
            }
          }
        }
      }
    }
    out.sort((a, b) => b.data.compareTo(a.data));
    return out;
  }

  /// Dinheiro que a pessoa tem agora: saldo informado + tudo que entrou − tudo que saiu depois disso.
  int saldoAgora() {
    final agora = DateTime.now();
    final em = familia?.saldoEm;
    var de = em ?? _primeiroRegistro();
    var saldo = familia?.saldoInicial ?? 0;
    for (final t in transacoes(de, agora)) {
      if (!t.contaNoSaldo || t.data.isAfter(agora)) continue;
      if (em != null && _mesmoDia(t.data, em)) {
        // no dia em que informou o saldo, só conta o que foi lançado depois
        if (t.criado == null || !t.criado!.isAfter(em)) continue;
      }
      saldo += t.entrada ? t.valor : -t.valor;
    }
    return saldo;
  }

  bool _mesmoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  DateTime _primeiroRegistro() {
    var d = DateTime.now();
    for (final r in rendas) {
      if (r.inicio.isBefore(d)) d = r.inicio;
    }
    for (final m in movimentos) {
      if (m.data.isBefore(d)) d = m.data;
    }
    for (final c in compras) {
      if (c.data.isBefore(d)) d = c.data;
    }
    return d;
  }

  // ---------- Renda e movimentos ----------
  Future<void> salvarRenda({
    String? id,
    required String descricao,
    required int valor,
    required int dia,
    String frequencia = 'mensal',
    int? dia2,
    int? diaSemana,
    required DateTime inicio,
  }) async {
    final dados = {
      'familia_id': _fid,
      'descricao': descricao.trim(),
      'valor_centavos': valor,
      'dia': dia,
      'frequencia': frequencia,
      'dia2': dia2,
      'dia_semana': diaSemana,
      'inicio': '${inicio.year}-${dd(inicio.month)}-${dd(inicio.day)}',
    };
    if (id == null) {
      await sb.from('rendas').insert(dados);
    } else {
      await sb.from('rendas').update(dados).eq('id', id);
    }
  }

  Future<void> excluirRenda(String id) async {
    await sb.from('rendas').delete().eq('id', id);
    rendas = rendas.where((r) => r.id != id).toList();
    notifyListeners();
  }

  Future<void> salvarMovimento(Movimento m) async {
    final dados = m.paraBanco(_fid);
    if (m.id == null) {
      await sb.from('movimentos').insert(dados);
    } else {
      await sb.from('movimentos').update(dados).eq('id', m.id!);
    }
  }

  Future<void> excluirMovimento(String id) async {
    await sb.from('movimentos').delete().eq('id', id);
    movimentos = movimentos.where((m) => m.id != id).toList();
    notifyListeners();
  }

  // ---------- Cartões ----------
  static const _coresCartao = ['#820ad1', '#ec7000', '#cc092f', '#0a5eb0', '#1f1f1f', '#00a868', '#f2b705', '#6b7280'];

  Future<void> adicionarCartao(String nome, int fechamento, int vencimento, {String? titularId, int? limite}) async {
    final usadas = cartoes.map((c) => Cores.paraHex(c.cor)).toSet();
    final cor = _coresCartao.firstWhere((c) => !usadas.contains(c), orElse: () => _coresCartao.last);
    final ordem = cartoes.fold<int>(0, (a, c) => c.ordem > a ? c.ordem : a) + 1;
    final r = await sb
        .from('cartoes')
        .insert({
          'familia_id': _fid,
          'nome': nome.trim(),
          'fechamento': fechamento,
          'vencimento': vencimento,
          'cor': cor,
          'ordem': ordem,
          'titular_id': titularId,
          'limite_centavos': limite,
        })
        .select('id')
        .single();
    cartaoSelecionado = r['id'] as String;
  }

  Future<void> editarCartao(String id, String nome, int fechamento, int vencimento, {String? titularId, int? limite}) async {
    await sb
        .from('cartoes')
        .update({
          'nome': nome.trim(),
          'fechamento': fechamento,
          'vencimento': vencimento,
          'titular_id': titularId,
          'limite_centavos': limite,
        })
        .eq('id', id);
  }

  bool pessoaEhTitular(String pessoaId) => cartoes.any((c) => c.titularId == pessoaId);

  // ---------- Lembretes de vencimento ----------
  Timer? _timerVenc;
  void _agendarVencimentos() {
    _timerVenc?.cancel();
    _timerVenc = Timer(const Duration(seconds: 2), () => Nativo.sincronizarVencimentos(vencimentosPendentes()));
  }

  /// Faturas que vencem (ou já venceram) com alguém ainda sem pagar.
  /// No seu cartão: quem ainda não te pagou. No cartão de outra pessoa: quanto você deve a ela.
  List<Map<String, Object>> vencimentosPendentes() {
    final eu = dono;
    if (eu == null || !usarCartao) return [];
    final agora = DateTime.now();
    final out = <Map<String, Object>>[];
    for (final c in cartoes) {
      final titular = titularDe(c) ?? eu;
      final meu = titular.id == eu.id;
      final atual = faturaDaData(agora, c.fechamento);
      for (var f = atual - 3; f <= atual + 1; f++) {
        final venc = vencimentoDa(f, c);
        final quando = DateTime(venc.year, venc.month, venc.day, 9);
        if (quando.difference(agora).inDays > 40 || agora.difference(quando).inDays > 60) continue;
        final r = ResumoFatura.calcular(compras, f, c.fechamento, cartaoId: c.id);
        if (r.total == 0) continue;
        final dia = '${dd(venc.day)}/${dd(venc.month)}';
        String titulo, texto;
        if (meu) {
          final falta = {for (final p in pessoas) if (p.id != eu.id) p: pendenteNo(c, f, p.id)}..removeWhere((_, v) => v == 0);
          // faturas antigas, de antes de existir o botão "Fatura paga", não viram cobrança
          final paga = faturaPaga(c, f) || agora.difference(quando).inDays > 10;
          if (falta.isEmpty && paga) continue;
          final total = falta.values.fold<int>(0, (a, v) => a + v);
          final quem = falta.entries.map((e) => '${e.key.nome}: ${brl(e.value)}').join(' · ');
          if (!paga) {
            titulo = 'Fatura ${c.nome} vence $dia: ${brl(r.total)}';
            texto = falta.isEmpty
                ? 'Toque e marque "Fatura paga" quando pagar.'
                : 'Falta receber ${brl(total)} ($quem). Toque e marque "Fatura paga" quando pagar.';
          } else {
            titulo = '${c.nome} vence $dia: falta receber ${brl(total)}';
            texto = '$quem. Toque para marcar quem pagou.';
          }
        } else {
          final v = pendenteNo(c, f, eu.id);
          if (v == 0) continue;
          titulo = 'Você deve ${brl(v)} para ${titular.nome}';
          texto = 'Fatura do ${c.nome} de ${titular.nome}, vence $dia. Toque e marque quando pagar.';
        }
        out.add({'id': '${c.id}|$f', 'quando': quando.millisecondsSinceEpoch, 'titulo': titulo, 'texto': texto, 'abrir': '${c.id}|$f'});
      }
    }
    return out;
  }

  bool cartaoTemCompras(String id) => compras.any((c) => c.cartaoId == id);

  Future<void> excluirCartao(String id) async {
    await sb.from('cartoes').delete().eq('id', id);
    if (_cartaoId == id) _cartaoId = null;
    cartoes = cartoes.where((c) => c.id != id).toList();
    acertos.remove(id);
    notifyListeners();
    _agendarVencimentos();
  }

  // ---------- Pessoas ----------
  Future<void> adicionarPessoa(String nome) async {
    final usadas = pessoas.map((p) => p.cor.toARGB32()).toSet();
    final cor = Cores.paleta.firstWhere((c) => !usadas.contains(c.toARGB32()),
        orElse: () => Cores.paleta[pessoas.length % Cores.paleta.length]);
    final ordem = pessoas.fold<int>(0, (a, p) => p.ordem > a ? p.ordem : a) + 1;
    await sb.from('pessoas').insert({
      'familia_id': _fid,
      'nome': nome.trim(),
      'cor': Cores.paraHex(cor),
      'ordem': ordem,
    });
  }

  Future<void> renomearPessoa(String id, String nome) async {
    await sb.from('pessoas').update({'nome': nome.trim()}).eq('id', id);
  }

  bool pessoaTemCompras(String id) => compras.any((c) => c.para.contains(id));

  // O Supabase não avisa exclusões em escutas filtradas: tira da tela na hora.
  Future<void> excluirPessoa(String id) async {
    await sb.from('pessoas').delete().eq('id', id);
    pessoas = pessoas.where((p) => p.id != id).toList();
    notifyListeners();
  }

  // ---------- Compras ----------
  Future<void> salvarCompra(Compra c) async {
    final dados = c.paraBanco(_fid);
    if (c.id == null) {
      await sb.from('compras').insert(dados);
    } else {
      await sb.from('compras').update(dados).eq('id', c.id!);
    }
  }

  Future<void> excluirCompra(String id) async {
    await sb.from('compras').delete().eq('id', id);
    compras = compras.where((c) => c.id != id).toList();
    notifyListeners();
    _agendarVencimentos();
  }

  // ---------- Acertos ----------
  /// Marcar tudo (ou desmarcar tudo) da pessoa nesta fatura do cartão selecionado.
  Future<void> marcarAcerto(int fatura, String pessoaId, bool pago) async {
    final mes = chaveMes(fatura), cid = cartao.id;
    acertos.putIfAbsent(cid, () => {}).putIfAbsent(mes, () => {})[pessoaId] = pago; // mostra na hora
    final ids = [for (final c in compras) if (c.cartaoId == cid && c.id != null) c.id!];
    if (pago) acertoEm.putIfAbsent(cid, () => {}).putIfAbsent(mes, () => {})[pessoaId] = DateTime.now();
    if (!pago) parcelasPagas.removeWhere((k, _) => k.endsWith('|$mes|$pessoaId') && ids.contains(k.split('|').first));
    notifyListeners();
    _agendarVencimentos();
    await _gravarAcerto(cid, mes, pessoaId, pago);
    if (!pago && ids.isNotEmpty) {
      await sb.from('parcelas_pagas').delete().eq('familia_id', _fid).eq('mes', mes).eq('pessoa_id', pessoaId).inFilter('compra_id', ids);
    }
  }

  Future<void> _gravarAcerto(String cid, String mes, String pessoaId, bool pago) => sb.from('acertos').upsert(
        {'familia_id': _fid, 'cartao_id': cid, 'mes': mes, 'pessoa_id': pessoaId, 'pago': pago, 'updated_at': DateTime.now().toIso8601String()},
        onConflict: 'familia_id,cartao_id,mes,pessoa_id',
      );

  /// Marca ou desmarca uma compra (a parcela desta fatura) como paga por esta pessoa.
  Future<void> marcarParcela(ItemFatura item, int fatura, String pessoaId, bool pago) async {
    final mes = chaveMes(fatura), cid = item.compra.cartaoId, compraId = item.compra.id!;
    final linhas = <Map<String, dynamic>>[];
    if (pago) {
      parcelasPagas['$compraId|$mes|$pessoaId'] = DateTime.now();
      linhas.add({'familia_id': _fid, 'compra_id': compraId, 'mes': mes, 'pessoa_id': pessoaId});
    } else if (acertos[cid]?[mes]?[pessoaId] == true) {
      // estava tudo marcado de uma vez: passa a valer compra por compra, menos esta
      final k = cartaoPorId(cid) ?? cartao;
      for (final i in ResumoFatura.calcular(compras, fatura, k.fechamento, cartaoId: cid).itens) {
        if (i.compra.id == compraId || i.parteDe(pessoaId) == 0) continue;
        // mantém a data em que tinha marcado tudo
        parcelasPagas['${i.compra.id}|$mes|$pessoaId'] = acertoEm[cid]?[mes]?[pessoaId] ?? DateTime.now();
        linhas.add({'familia_id': _fid, 'compra_id': i.compra.id, 'mes': mes, 'pessoa_id': pessoaId});
      }
      acertos[cid]![mes]![pessoaId] = false;
    }
    if (!pago) parcelasPagas.remove('$compraId|$mes|$pessoaId');
    notifyListeners();
    _agendarVencimentos();
    if (linhas.isNotEmpty) await sb.from('parcelas_pagas').upsert(linhas, onConflict: 'compra_id,mes,pessoa_id');
    if (!pago) {
      if (acertos[cid]?[mes]?[pessoaId] == false) await _gravarAcerto(cid, mes, pessoaId, false);
      await sb.from('parcelas_pagas').delete().eq('compra_id', compraId).eq('mes', mes).eq('pessoa_id', pessoaId);
    }
  }

  Future<void> sair() async {
    _cancelar();
    await Nativo.sincronizarVencimentos(const []);
    await sairDoGoogle();
    await sb.auth.signOut();
  }

  /// Apaga a conta e todos os dados dela (exigência da Play Store).
  Future<void> excluirConta() async {
    _cancelar();
    await Nativo.sincronizarVencimentos(const []);
    await sb.rpc('excluir_conta');
    await sairDoGoogle();
    await sb.auth.signOut();
  }

  @override
  void dispose() {
    _timerVenc?.cancel();
    _cancelar();
    super.dispose();
  }
}
