import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

// ---------- Cores do app (mesmas do design) ----------
class Cores {
  static const verde = Color(0xFF00463C);
  static const verdeNoite = Color(0xFF0B2A24);
  static const lima = Color(0xFFE6F5C8);
  static const coral = Color(0xFFFF6F59);
  static const tinta = Color(0xFF0F1F1B);
  static const suave = Color(0xFF5B6B66);
  static const linha = Color(0xFFE2E8E5);
  static const painel = Color(0xFFF5F8F6);
  static const textoClaro = Color(0xFFCFE3DC);

  static const paleta = [
    Color(0xFF9BE7C4), Color(0xFFFFD166), Color(0xFFA5B4FC), Color(0xFFF9A8D4),
    Color(0xFF7DD3FC), Color(0xFFD9F99D), Color(0xFFFDBA74), Color(0xFFC4B5FD),
  ];

  static Color deHex(String hex) {
    final h = hex.replaceFirst('#', '');
    return Color(int.tryParse('FF$h', radix: 16) ?? 0xFF9BE7C4);
  }

  static String paraHex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
}

// ---------- Formatação ----------
final _brl = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$', decimalDigits: 2);
String brl(int centavos) => _brl.format(centavos / 100);

const meses = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho',
  'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
];
String mesCurto(int m) => meses[m - 1].substring(0, 3);
String dd(int n) => n.toString().padLeft(2, '0');

// ---------- Dados ----------
class Familia {
  final String id;
  /// Módulos ligados: cartão de crédito e/ou renda e gastos fora do cartão.
  final bool usarCartao, usarDinheiro;
  /// Quanto a pessoa tinha (conta + dinheiro em mãos) no momento [saldoEm].
  final int? saldoInicial;
  final DateTime? saldoEm;
  Familia(this.id, {this.usarCartao = true, this.usarDinheiro = false, this.saldoInicial, this.saldoEm});
  factory Familia.de(Map<String, dynamic> m) => Familia(
        m['id'] as String,
        usarCartao: (m['usar_cartao'] as bool?) ?? true,
        usarDinheiro: (m['usar_dinheiro'] as bool?) ?? false,
        saldoInicial: (m['saldo_inicial_centavos'] as num?)?.toInt(),
        saldoEm: DateTime.tryParse((m['saldo_inicial_em'] as String?) ?? '')?.toLocal(),
      );
  Familia com({bool? usarCartao, bool? usarDinheiro, int? saldoInicial, DateTime? saldoEm}) => Familia(
        id,
        usarCartao: usarCartao ?? this.usarCartao,
        usarDinheiro: usarDinheiro ?? this.usarDinheiro,
        saldoInicial: saldoInicial ?? this.saldoInicial,
        saldoEm: saldoEm ?? this.saldoEm,
      );
}

class Cartao {
  final String id, nome;
  final int fechamento, vencimento, ordem;
  final Color cor;
  /// Pessoa dona do cartão. Nulo = o cartão é seu.
  final String? titularId;
  /// Limite do cartão em centavos (opcional).
  final int? limite;
  Cartao(this.id, this.nome, this.fechamento, this.vencimento,
      {this.ordem = 0, this.cor = const Color(0xFF820AD1), this.titularId, this.limite});
  factory Cartao.de(Map<String, dynamic> m) => Cartao(
        m['id'] as String,
        (m['nome'] as String?) ?? 'Cartão',
        (m['fechamento'] as num?)?.toInt() ?? 3,
        (m['vencimento'] as num?)?.toInt() ?? 10,
        ordem: (m['ordem'] as num?)?.toInt() ?? 0,
        cor: Cores.deHex((m['cor'] as String?) ?? '#820ad1'),
        titularId: m['titular_id'] as String?,
        limite: (m['limite_centavos'] as num?)?.toInt(),
      );
  bool get ehNubank => nome.toLowerCase().contains('nubank') || nome.toLowerCase().contains('roxinho');
}

class Pessoa {
  final String id, nome;
  final Color cor;
  final bool isDono;
  final int ordem;
  Pessoa(this.id, this.nome, this.cor, this.isDono, this.ordem);
  factory Pessoa.de(Map<String, dynamic> m) => Pessoa(
        m['id'] as String,
        m['nome'] as String,
        Cores.deHex((m['cor'] as String?) ?? '#9be7c4'),
        (m['is_dono'] as bool?) ?? false,
        (m['ordem'] as num?)?.toInt() ?? 0,
      );
}

class Compra {
  final String? id;
  final String descricao, estabelecimento;
  final int valor; // centavos
  final DateTime data;
  final int parcelas;
  /// Compra que já estava em andamento: a fatura da [data] traz esta parcela (1 = compra nova).
  final int parcelaInicial;
  final String cartaoId;
  final List<String> para;
  Compra({
    this.id,
    required this.cartaoId,
    this.parcelaInicial = 1,
    required this.descricao,
    required this.estabelecimento,
    required this.valor,
    required this.data,
    required this.parcelas,
    required this.para,
  });

  String get titulo => descricao.isNotEmpty ? descricao : (estabelecimento.isNotEmpty ? estabelecimento : 'Compra');

  factory Compra.de(Map<String, dynamic> m) => Compra(
        id: m['id'] as String,
        descricao: (m['descricao'] as String?) ?? '',
        estabelecimento: (m['estabelecimento'] as String?) ?? '',
        valor: (m['valor_centavos'] as num).toInt(),
        data: DateTime.parse(m['data'] as String),
        parcelas: (m['parcelas'] as num?)?.toInt() ?? 1,
        parcelaInicial: (m['parcela_inicial'] as num?)?.toInt() ?? 1,
        cartaoId: (m['cartao_id'] as String?) ?? '',
        para: ((m['para'] as List?) ?? const []).map((e) => e.toString()).toList(),
      );

  Map<String, dynamic> paraBanco(String familiaId) => {
        'familia_id': familiaId,
        'descricao': descricao,
        'estabelecimento': estabelecimento,
        'valor_centavos': valor,
        'data': '${data.year}-${dd(data.month)}-${dd(data.day)}',
        'parcelas': parcelas,
        'parcela_inicial': parcelaInicial,
        'cartao_id': cartaoId,
        'para': para,
      };
}

/// Dinheiro que entrou ou saiu fora do cartão de crédito.
class Movimento {
  final String? id;
  final bool entrada;
  final String forma, descricao, contraparte;
  final int valor;
  final DateTime data;
  final DateTime? criado;
  Movimento({
    this.id,
    this.criado,
    required this.entrada,
    required this.forma,
    required this.descricao,
    required this.contraparte,
    required this.valor,
    required this.data,
  });

  static const formas = {
    'pix': 'Pix',
    'debito': 'Débito',
    'boleto': 'Boleto',
    'dinheiro': 'Dinheiro',
    'transferencia': 'Transferência',
    'outro': 'Outro',
  };

  static const icones = {
    'pix': Icons.pix,
    'debito': Icons.credit_card_outlined,
    'boleto': Icons.receipt_long_outlined,
    'dinheiro': Icons.payments_outlined,
    'transferencia': Icons.swap_horiz,
    'outro': Icons.more_horiz,
  };

  String get titulo => descricao.isNotEmpty
      ? descricao
      : contraparte.isNotEmpty
          ? (entrada ? 'De $contraparte' : 'Para $contraparte')
          : (formas[forma] ?? 'Movimento');

  factory Movimento.de(Map<String, dynamic> m) => Movimento(
        id: m['id'] as String,
        entrada: (m['entrada'] as bool?) ?? false,
        forma: (m['forma'] as String?) ?? 'outro',
        descricao: (m['descricao'] as String?) ?? '',
        contraparte: (m['contraparte'] as String?) ?? '',
        valor: (m['valor_centavos'] as num).toInt(),
        data: DateTime.parse(m['data'] as String),
        criado: DateTime.tryParse((m['created_at'] as String?) ?? '')?.toLocal(),
      );

  Map<String, dynamic> paraBanco(String familiaId) => {
        'familia_id': familiaId,
        'entrada': entrada,
        'forma': forma,
        'descricao': descricao,
        'contraparte': contraparte,
        'valor_centavos': valor,
        'data': '${data.year}-${dd(data.month)}-${dd(data.day)}',
      };
}

/// Renda que se repete (salário etc.): mensal, quinzenal, semanal ou diária.
class Renda {
  final String id, descricao, frequencia;
  final int valor, dia;
  final int? dia2, diaSemana; // quinzenal: 2º dia do mês · semanal: 1 = segunda ... 7 = domingo
  final DateTime inicio;
  Renda(this.id, this.descricao, this.valor, this.dia, this.inicio,
      {this.frequencia = 'mensal', this.dia2, this.diaSemana});

  static const frequencias = {'mensal': 'Mensal', 'quinzenal': 'Quinzenal', 'semanal': 'Semanal', 'diario': 'Diário'};
  static const diasSemana = ['segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'];

  factory Renda.de(Map<String, dynamic> m) => Renda(
        m['id'] as String,
        m['descricao'] as String,
        (m['valor_centavos'] as num).toInt(),
        (m['dia'] as num?)?.toInt() ?? 5,
        DateTime.tryParse((m['inicio'] as String?) ?? (m['created_at'] as String?) ?? '') ?? DateTime(2020),
        frequencia: (m['frequencia'] as String?) ?? 'mensal',
        dia2: (m['dia2'] as num?)?.toInt(),
        diaSemana: (m['dia_semana'] as num?)?.toInt(),
      );

  String get quando => switch (frequencia) {
        'quinzenal' => 'dias $dia e ${dia2 ?? 20}',
        'semanal' => 'toda ${diasSemana[((diaSemana ?? 5) - 1).clamp(0, 6)]}',
        'diario' => 'todo dia',
        _ => 'todo dia $dia',
      };

  /// Datas em que a renda cai entre [de] e [ate] (inclusive), a partir do início.
  List<DateTime> ocorrencias(DateTime de, DateTime ate) {
    final ini = DateTime(inicio.year, inicio.month, inicio.day);
    var d = DateTime(de.year, de.month, de.day);
    if (d.isBefore(ini)) d = ini;
    final fim = DateTime(ate.year, ate.month, ate.day);
    final out = <DateTime>[];
    if (d.isAfter(fim)) return out;
    if (frequencia == 'diario' || frequencia == 'semanal') {
      final alvo = diaSemana ?? 5;
      for (var x = d; !x.isAfter(fim); x = DateTime(x.year, x.month, x.day + 1)) {
        if (frequencia == 'diario' || x.weekday == alvo) out.add(x);
      }
      return out;
    }
    final dias = frequencia == 'quinzenal' ? {dia, dia2 ?? 20} : {dia};
    for (var m = indiceMes(d); m <= indiceMes(fim); m++) {
      final ultimo = DateTime(m ~/ 12, m % 12 + 2, 0).day;
      for (final k in (dias.toList()..sort())) {
        final x = DateTime(m ~/ 12, m % 12 + 1, math.min(k, ultimo));
        if (!x.isBefore(d) && !x.isAfter(fim) && !out.contains(x)) out.add(x);
      }
    }
    return out;
  }
}

/// Uma linha do extrato.
class Transacao {
  final DateTime data;
  final String titulo, sub;
  final int valor;
  final bool entrada;
  /// renda | movimento | fatura | recebido | credito
  final String tipo;
  /// Compra no crédito só sai do saldo quando a fatura vence.
  final bool contaNoSaldo;
  final IconData icone;
  final Object? ref;
  final DateTime? criado;
  /// Texto pequeno ao lado do valor quando não conta no saldo ("sai na fatura", "a pagar").
  final String? nota;
  Transacao(this.data, this.titulo, this.sub, this.valor, this.entrada, this.tipo, this.icone,
      {this.contaNoSaldo = true, this.ref, this.criado, this.nota});
}

// ---------- Regras da fatura ----------
// Cada fatura é identificada pelo mês em que FECHA (ano*12 + mês-1).
// Compra no dia do fechamento ou depois entra na fatura seguinte (como no Nubank).
int indiceMes(DateTime d) => d.year * 12 + d.month - 1;
int faturaDaData(DateTime d, int fechamento) => indiceMes(d) + (d.day >= fechamento ? 1 : 0);
DateTime inicioDoMes(int idx) => DateTime(idx ~/ 12, idx % 12 + 1, 1);
String chaveMes(int idx) => '${idx ~/ 12}-${dd(idx % 12 + 1)}';

DateTime _diaNoMes(int idx, int dia) {
  final ultimo = DateTime(idx ~/ 12, idx % 12 + 2, 0).day;
  return DateTime(idx ~/ 12, idx % 12 + 1, math.min(dia, ultimo));
}

DateTime fechamentoDa(int fatura, Cartao f) => _diaNoMes(fatura, f.fechamento);
DateTime vencimentoDa(int fatura, Cartao f) =>
    _diaNoMes(fatura + (f.vencimento > f.fechamento ? 0 : 1), f.vencimento);

/// Nome da fatura pelo mês de vencimento, que é como as pessoas falam ("fatura de dezembro").
String nomeFatura(int fatura, Cartao f) {
  final v = vencimentoDa(fatura, f);
  return '${meses[v.month - 1]} ${v.year}';
}

class Parcela {
  final int k, n, valor;
  Parcela(this.k, this.n, this.valor);
}

Parcela? parcelaNaFatura(Compra c, int fatura, int fechamento) {
  final n = math.max(1, c.parcelas);
  // Compra já em andamento: as parcelas anteriores aparecem nas faturas passadas (já pagas)
  final int k = fatura - faturaDaData(c.data, fechamento) + math.max<int>(1, c.parcelaInicial) - 1;
  if (k < 0 || k >= n) return null;
  final base = c.valor ~/ n, resto = c.valor - base * n;
  return Parcela(k, n, base + (k < resto ? 1 : 0));
}

/// Divide um valor igualmente; os centavos que sobram vão para os primeiros.
List<MapEntry<String, int>> dividir(int valor, List<String> para) {
  final n = para.isEmpty ? 1 : para.length;
  final base = valor ~/ n, resto = valor - base * n;
  return [for (var i = 0; i < para.length; i++) MapEntry(para[i], base + (i < resto ? 1 : 0))];
}

class ItemFatura {
  final Compra compra;
  final Parcela parcela;
  ItemFatura(this.compra, this.parcela);
  /// Parcela de antes de cadastrar a compra ("4 de 10" → 1, 2 e 3): já foi paga.
  bool get anterior => parcela.k < compra.parcelaInicial - 1;
  int parteDe(String pessoaId) {
    for (final e in dividir(parcela.valor, compra.para)) {
      if (e.key == pessoaId) return e.value;
    }
    return 0;
  }
}

class ResumoFatura {
  final List<ItemFatura> itens;
  final Map<String, int> porPessoa;
  ResumoFatura(this.itens, this.porPessoa);
  int get total => porPessoa.values.fold(0, (a, b) => a + b);

  /// Resumo de um cartão. Se [cartaoId] vier nulo, considera todas as compras.
  factory ResumoFatura.calcular(List<Compra> compras, int fatura, int fechamento, {String? cartaoId}) {
    final itens = <ItemFatura>[];
    final por = <String, int>{};
    for (final c in compras) {
      if (cartaoId != null && c.cartaoId != cartaoId) continue;
      final p = parcelaNaFatura(c, fatura, fechamento);
      if (p == null) continue;
      itens.add(ItemFatura(c, p));
      for (final e in dividir(p.valor, c.para)) {
        por[e.key] = (por[e.key] ?? 0) + e.value;
      }
    }
    itens.sort((a, b) => b.compra.data.compareTo(a.compra.data));
    return ResumoFatura(itens, por);
  }
}

/// Quanto do limite está ocupado: parcelas da fatura aberta, das próximas e da fechada que ainda não venceu.
int limiteUsado(List<Compra> compras, Cartao c, DateTime hoje) {
  final atual = faturaDaData(hoje, c.fechamento);
  final dia = DateTime(hoje.year, hoje.month, hoje.day);
  final inicio = vencimentoDa(atual - 1, c).isBefore(dia) ? atual : atual - 1;
  var usado = 0;
  for (final compra in compras) {
    if (compra.cartaoId != c.id) continue;
    final ultima = faturaDaData(compra.data, c.fechamento) + compra.parcelas;
    for (var f = inicio; f <= ultima; f++) {
      usado += parcelaNaFatura(compra, f, c.fechamento)?.valor ?? 0;
    }
  }
  return usado;
}

/// Uma data que cai dentro da fatura [fatura] do cartão (véspera do fechamento).
DateTime dataNaFatura(int fatura, Cartao c) => DateTime(fatura ~/ 12, fatura % 12 + 1, c.fechamento - 1);

/// Fatura de um cartão que vence no mês [mes] (índice do mês do calendário).
int faturaQueVenceNoMes(Cartao c, int mes) => mes - (c.vencimento > c.fechamento ? 0 : 1);

/// Lê "47,90", "1.234,56" ou só dígitos (tratados como centavos).
int lerCentavos(String s) {
  final digitos = s.replaceAll(RegExp(r'[^0-9]'), '');
  return int.tryParse(digitos.isEmpty ? '0' : digitos) ?? 0;
}
