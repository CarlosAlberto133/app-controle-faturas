import 'package:fatura_familia/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final nubank = Cartao('n', 'Nubank', 3, 10);

  test('compra antes do fechamento fica no mês; no dia do fechamento ou depois vai para o seguinte', () {
    expect(faturaDaData(DateTime(2026, 11, 2), 3), indiceMes(DateTime(2026, 11)));
    expect(faturaDaData(DateTime(2026, 11, 3), 3), indiceMes(DateTime(2026, 12)));
    expect(faturaDaData(DateTime(2026, 12, 25), 3), indiceMes(DateTime(2027, 1)));
  });

  test('nome e vencimento da fatura', () {
    final f = faturaDaData(DateTime(2026, 11, 25), 3);
    expect(nomeFatura(f, nubank), 'dezembro 2026');
    expect(vencimentoDa(f, nubank), DateTime(2026, 12, 10));
    final itau = Cartao('i', 'Itaú', 25, 5); // vence no mês seguinte ao fechamento
    expect(vencimentoDa(indiceMes(DateTime(2026, 11)), itau), DateTime(2026, 12, 5));
  });

  test('parcelas somam exatamente o total e caem nos meses certos', () {
    final c = Compra(cartaoId: 'n', descricao: 'Tênis', estabelecimento: '', valor: 59900, data: DateTime(2026, 11, 25), parcelas: 7, para: ['a']);
    final primeira = faturaDaData(c.data, 3);
    var soma = 0;
    for (var k = 0; k < 7; k++) {
      final p = parcelaNaFatura(c, primeira + k, 3)!;
      expect(p.k, k);
      soma += p.valor;
    }
    expect(soma, 59900);
    expect(parcelaNaFatura(c, primeira - 1, 3), isNull);
    expect(parcelaNaFatura(c, primeira + 7, 3), isNull);
  });

  test('divisão entre pessoas não perde centavos', () {
    final d = dividir(1001, ['a', 'b', 'c']);
    expect(d.map((e) => e.value).toList(), [334, 334, 333]);
  });

  test('resumo soma por pessoa', () {
    final compras = [
      Compra(cartaoId: 'n', descricao: 'Mercado', estabelecimento: '', valor: 41230, data: DateTime(2026, 11, 22), parcelas: 1, para: ['ela', 'marido']),
      Compra(cartaoId: 'n', descricao: 'Remédio', estabelecimento: '', valor: 8640, data: DateTime(2026, 11, 27), parcelas: 1, para: ['mae']),
    ];
    final r = ResumoFatura.calcular(compras, faturaDaData(DateTime(2026, 11, 22), 3), 3);
    expect(r.porPessoa, {'ela': 20615, 'marido': 20615, 'mae': 8640});
    expect(r.total, 49870);
    expect(r.itens.first.compra.descricao, 'Remédio');
  });

  test('compra já em andamento: TV 10x de R\$ 100, começando na parcela 4', () {
    final hoje = DateTime(2026, 11, 20);
    final tv = Compra(cartaoId: 'n', descricao: 'TV', estabelecimento: '', valor: 100000, data: hoje, parcelas: 10, parcelaInicial: 4, para: ['a']);
    final f0 = faturaDaData(hoje, 3);
    expect(parcelaNaFatura(tv, f0 - 1, 3)!.k, 2); // 3/10 na fatura anterior (já paga)
    expect(parcelaNaFatura(tv, f0 - 3, 3)!.k, 0); // 1/10
    expect(parcelaNaFatura(tv, f0 - 4, 3), isNull);
    expect(ItemFatura(tv, parcelaNaFatura(tv, f0 - 1, 3)!).anterior, isTrue);
    expect(ItemFatura(tv, parcelaNaFatura(tv, f0, 3)!).anterior, isFalse);
    expect(parcelaNaFatura(tv, f0, 3)!.k, 3); // mostra 4/10
    expect(parcelaNaFatura(tv, f0 + 6, 3)!.k, 9); // 10/10
    expect(parcelaNaFatura(tv, f0 + 7, 3), isNull);
    var soma = 0;
    for (var i = 0; i < 7; i++) {
      soma += parcelaNaFatura(tv, f0 + i, 3)!.valor;
    }
    expect(soma, 70000); // 7 parcelas de R\$ 100 que faltam
  });

  test('fatura separada por cartão', () {
    final d = DateTime(2026, 11, 20);
    final compras = [
      Compra(cartaoId: 'n', descricao: 'A', estabelecimento: '', valor: 1000, data: d, parcelas: 1, para: ['a']),
      Compra(cartaoId: 'i', descricao: 'B', estabelecimento: '', valor: 5000, data: d, parcelas: 1, para: ['a']),
    ];
    final f = faturaDaData(d, 3);
    expect(ResumoFatura.calcular(compras, f, 3, cartaoId: 'n').total, 1000);
    expect(ResumoFatura.calcular(compras, f, 3, cartaoId: 'i').total, 5000);
  });

  test('limite usado conta parcelas futuras e ignora faturas já vencidas', () {
    final c = Cartao('n', 'Nubank', 3, 10, limite: 500000);
    final hoje = DateTime(2026, 11, 20);
    final compras = [
      Compra(cartaoId: 'n', descricao: 'TV', estabelecimento: '', valor: 100000, data: hoje, parcelas: 10, para: ['a']),
      Compra(cartaoId: 'n', descricao: 'Antiga', estabelecimento: '', valor: 5000, data: DateTime(2026, 10, 1), parcelas: 1, para: ['a']),
      Compra(cartaoId: 'x', descricao: 'Outro cartão', estabelecimento: '', valor: 9999, data: hoje, parcelas: 1, para: ['a']),
    ];
    expect(limiteUsado(compras, c, hoje), 100000);
  });

  test('fatura que vence no mês', () {
    final nubank = Cartao('n', 'Nubank', 3, 10); // fecha e vence no mesmo mês
    final itau = Cartao('i', 'Itaú', 25, 5); // vence no mês seguinte ao fechamento
    final dez = indiceMes(DateTime(2026, 12));
    expect(vencimentoDa(faturaQueVenceNoMes(nubank, dez), nubank), DateTime(2026, 12, 10));
    expect(vencimentoDa(faturaQueVenceNoMes(itau, dez), itau), DateTime(2026, 12, 5));
  });

  test('salário mensal, quinzenal, semanal e diário caem nos dias certos', () {
    final ini = DateTime(2026, 11, 1);
    final dez1 = DateTime(2026, 12, 1), dez31 = DateTime(2026, 12, 31);
    expect(Renda('a', 'Salário', 300000, 5, ini).ocorrencias(dez1, dez31), [DateTime(2026, 12, 5)]);
    expect(Renda('b', 'Q', 150000, 5, ini, frequencia: 'quinzenal', dia2: 20).ocorrencias(dez1, dez31),
        [DateTime(2026, 12, 5), DateTime(2026, 12, 20)]);
    // sextas de dezembro/2026: 4, 11, 18, 25
    expect(Renda('c', 'S', 50000, 1, ini, frequencia: 'semanal', diaSemana: 5).ocorrencias(dez1, dez31).map((d) => d.day), [4, 11, 18, 25]);
    expect(Renda('d', 'D', 10000, 1, ini, frequencia: 'diario').ocorrencias(dez1, dez31).length, 31);
    // dia 31 em fevereiro vira dia 28; nada antes do início
    expect(Renda('e', 'X', 1, 31, DateTime(2027, 2, 1)).ocorrencias(DateTime(2027, 1, 1), DateTime(2027, 2, 28)), [DateTime(2027, 2, 28)]);
  });

  test('compra em andamento cai na fatura escolhida (cartão que fecha 28 e vence 5)', () {
    final mor = Cartao('m', 'Mor', 28, 5);
    final dezembro = faturaDaData(DateTime(2026, 11, 20), 28); // fechou 28/11, vence 05/12
    expect(vencimentoDa(dezembro, mor), DateTime(2026, 12, 5));
    final d = dataNaFatura(dezembro, mor);
    expect(faturaDaData(d, 28), dezembro);
    final pedal = Compra(cartaoId: 'm', descricao: 'Pedal', estabelecimento: '', valor: 100000, data: d, parcelas: 10, parcelaInicial: 4, para: ['eu']);
    final item = ItemFatura(pedal, parcelaNaFatura(pedal, dezembro, 28)!);
    expect(item.parcela.k, 3); // 4/10 em dezembro
    expect(item.anterior, isFalse); // não aparece como paga
    expect(faturaDaData(dataNaFatura(dezembro, Cartao('x', 'X', 1, 10)), 1), dezembro); // fechamento dia 1
  });

  test('lê valores digitados', () {
    expect(lerCentavos(r'R$ 47,90'), 4790);
    expect(lerCentavos('1.234,56'), 123456);
  });
}
