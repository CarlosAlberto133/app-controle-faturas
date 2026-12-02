import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Compra avisada pelo Nubank que ainda não foi registrada.
class Pendente {
  final String id, loja, texto;
  /// credito | debito | pix_enviado | pix_recebido | pagamento
  final String tipo;
  final int valor;
  final DateTime quando;
  Pendente(this.id, this.valor, this.loja, this.quando, this.texto, [this.tipo = 'credito']);

  bool get ehCredito => tipo == 'credito';
  bool get ehEntrada => tipo == 'pix_recebido';

  String get rotulo => switch (tipo) {
        'debito' => 'Débito',
        'pix_enviado' => 'Pix enviado',
        'pix_recebido' => 'Pix recebido',
        'pagamento' => 'Pagamento',
        _ => 'Cartão de crédito',
      };

  /// Forma do movimento quando não é compra no crédito.
  String get forma => switch (tipo) {
        'debito' => 'debito',
        'pagamento' => 'boleto',
        _ => 'pix',
      };
}

class AcaoNotificacao {
  final String acao; // registrar | minha | pendentes
  final String? id;
  AcaoNotificacao(this.acao, this.id);
}

/// Ponte com o código Android (leitura dos avisos do Nubank e notificação fixa).
class Nativo {
  static const _ch = MethodChannel('fatura/nativo');
  static final pendentes = ValueNotifier<List<Pendente>>([]);
  static final _acoes = StreamController<AcaoNotificacao>.broadcast();
  static Stream<AcaoNotificacao> get acoes => _acoes.stream;
  static bool _iniciado = false;

  static void iniciar() {
    if (_iniciado) return;
    _iniciado = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'pendentesMudaram') await atualizarPendentes();
      if (call.method == 'acao') {
        final m = Map<String, dynamic>.from(call.arguments as Map);
        await atualizarPendentes();
        _acoes.add(AcaoNotificacao(m['acao'] as String, m['id'] as String?));
      }
    });
  }

  static Future<T?> _chamar<T>(String m, [Map<String, dynamic>? a]) async {
    try {
      return await _ch.invokeMethod<T>(m, a);
    } on MissingPluginException {
      return null; // fora do Android
    } on PlatformException {
      return null;
    }
  }

  static Future<void> atualizarPendentes() async {
    final r = await _chamar<List<dynamic>>('pendentes') ?? const [];
    pendentes.value = r.map((e) {
      final m = Map<String, dynamic>.from(e as Map);
      return Pendente(
        m['id'] as String,
        (m['valor'] as num).toInt(),
        (m['loja'] as String?) ?? '',
        DateTime.fromMillisecondsSinceEpoch((m['quando'] as num).toInt()),
        (m['texto'] as String?) ?? '',
        (m['tipo'] as String?) ?? 'credito',
      );
    }).toList()
      ..sort((a, b) => b.quando.compareTo(a.quando));
  }

  static Future<AcaoNotificacao?> acaoInicial() async {
    final r = await _chamar<Map<dynamic, dynamic>>('acaoInicial');
    if (r == null) return null;
    return AcaoNotificacao(r['acao'] as String, r['id'] as String?);
  }

  static Future<void> removerPendente(String id) async {
    await _chamar('removerPendente', {'id': id});
    await atualizarPendentes();
  }

  static Future<bool> leituraAtiva() async => await _chamar<bool>('leituraAtiva') ?? false;
  static Future<bool> podeNotificar() async => await _chamar<bool>('podeNotificar') ?? false;
  static Future<void> abrirPermissaoLeitura() => _chamar('abrirPermissaoLeitura');
  static Future<void> pedirPermissaoNotificar() => _chamar('pedirPermissaoNotificar');
  static Future<bool> lembreteFixo() async => await _chamar<bool>('lembreteFixo') ?? true;
  static Future<void> setLembreteFixo(bool v) => _chamar('setLembreteFixo', {'valor': v});
  static Future<void> atualizarLembrete() => _chamar('atualizarLembrete');
  static Future<void> setModulos({required bool cartao, required bool dinheiro}) =>
      _chamar('setModulos', {'cartao': cartao, 'dinheiro': dinheiro});
  static Future<void> sincronizarVencimentos(List<Map<String, Object>> lista) =>
      _chamar('sincronizarVencimentos', {'lista': lista});

  static Future<bool> bateriaLivre() async => await _chamar<bool>('bateriaLivre') ?? true;
  static Future<void> abrirBateria() => _chamar('abrirBateria');
  static Future<void> limparAvisosVistos() => _chamar('limparAvisosVistos');

  /// Últimos avisos com valor que o app leu (para diagnóstico). tipo vazio = não virou lembrete.
  static Future<List<Map<String, dynamic>>> avisosVistos() async {
    final r = await _chamar<List<dynamic>>('avisosVistos') ?? const [];
    return [for (final e in r) Map<String, dynamic>.from(e as Map)];
  }

  static Future<void> simularAviso({String tipo = 'credito'}) async {
    final exemplo = switch (tipo) {
      'pix_enviado' => {'valor': 5000, 'loja': 'Maria Souza'},
      'pix_recebido' => {'valor': 150000, 'loja': 'Empresa Ltda'},
      _ => {'valor': 4790, 'loja': 'Padaria Real'},
    };
    await _chamar('simularAviso', {...exemplo, 'tipo': tipo});
    await atualizarPendentes();
  }
}
