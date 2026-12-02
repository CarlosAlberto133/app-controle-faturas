package br.com.faturafamilia.fatura_familia

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var canal: MethodChannel? = null
    private var acaoInicial: Map<String, String?>? = null
    private var pedidoNotificar: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        acaoInicial = lerAcao(intent)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fatura/nativo")
        canal = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "leituraAtiva" -> result.success(leituraAtiva())
                "abrirPermissaoLeitura" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }
                "pedirPermissaoNotificar" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                    ) {
                        // Responde só quando ela tocar em Permitir/Não permitir, para não abrir outra tela por cima
                        pedidoNotificar?.success(false)
                        pedidoNotificar = result
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 41)
                    } else {
                        result.success(true)
                    }
                }
                "podeNotificar" -> result.success(
                    Build.VERSION.SDK_INT < 33 ||
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                )
                "pendentes" -> result.success(PendentesStore.listar(this).map {
                    mapOf(
                        "id" to it.optString("id"),
                        "valor" to it.optInt("valor"),
                        "loja" to it.optString("loja"),
                        "quando" to it.optLong("quando"),
                        "texto" to it.optString("texto"),
                        "tipo" to it.optString("tipo", "credito"),
                    )
                })
                "removerPendente" -> {
                    PendentesStore.remover(this, call.argument<String>("id") ?: "")
                    Lembrete.atualizar(this)
                    result.success(null)
                }
                "simularAviso" -> {
                    val valor = call.argument<Int>("valor") ?: 4790
                    val loja = call.argument<String>("loja") ?: "Padaria Real"
                    val tipo = call.argument<String>("tipo") ?: "credito"
                    PendentesStore.adicionar(this, valor, loja, System.currentTimeMillis(), "Teste feito no app", tipo)
                    Lembrete.atualizar(this)
                    result.success(null)
                }
                "lembreteFixo" -> result.success(PendentesStore.lembreteFixo(this))
                "setLembreteFixo" -> {
                    PendentesStore.setLembreteFixo(this, call.argument<Boolean>("valor") ?: true)
                    Lembrete.atualizar(this)
                    result.success(null)
                }
                "acaoInicial" -> {
                    result.success(acaoInicial)
                    acaoInicial = null
                }
                "sincronizarVencimentos" -> {
                    Vencimentos.sincronizar(this, call.argument<List<Map<String, Any?>>>("lista") ?: emptyList())
                    result.success(null)
                }
                "setModulos" -> {
                    PendentesStore.setModulos(this, call.argument<Boolean>("cartao") ?: true, call.argument<Boolean>("dinheiro") ?: false)
                    Lembrete.atualizar(this)
                    result.success(null)
                }
                "avisosVistos" -> result.success(Diagnostico.listar(this))
                "limparAvisosVistos" -> {
                    Diagnostico.limpar(this)
                    result.success(null)
                }
                "bateriaLivre" -> result.success(
                    getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName)
                )
                "abrirBateria" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")))
                    } catch (e: Exception) {
                        startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                    }
                    result.success(null)
                }
                "atualizarLembrete" -> {
                    Lembrete.atualizar(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        NubankListener.aoMudar = {
            Handler(Looper.getMainLooper()).post { canal?.invokeMethod("pendentesMudaram", null) }
        }
    }

    override fun onResume() {
        super.onResume()
        // garante que a leitura dos avisos está ligada (o Android às vezes desconecta o serviço)
        if (leituraAtiva()) NubankListener.pedirReconexao(this)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 41) {
            pedidoNotificar?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            pedidoNotificar = null
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val acao = lerAcao(intent) ?: return
        canal?.invokeMethod("acao", acao)
    }

    override fun onDestroy() {
        NubankListener.aoMudar = null
        super.onDestroy()
    }

    private fun lerAcao(i: Intent?): Map<String, String?>? {
        val acao = i?.getStringExtra("fatura_acao") ?: return null
        return mapOf("acao" to acao, "id" to i.getStringExtra("fatura_pendente"))
    }

    private fun leituraAtiva(): Boolean {
        val ativos = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: return false
        val meu = ComponentName(this, NubankListener::class.java)
        return ativos.split(":").any { ComponentName.unflattenFromString(it) == meu }
    }
}
