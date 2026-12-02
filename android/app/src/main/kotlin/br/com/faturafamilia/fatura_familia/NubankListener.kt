package br.com.faturafamilia.fatura_familia

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

/** Escuta os avisos dos apps de banco e SMS (com a permissão da pessoa) e guarda os movimentos. */
class NubankListener : NotificationListenerService() {

    companion object {
        /** Apps de banco conhecidos: deles aceitamos crédito, débito, pix e pagamentos. */
        val BANCOS = setOf(
            "com.nu.production", "com.itau", "com.itau.empresas", "br.com.itau.personnalite", "com.itau.iti", "br.com.itau.iti",
            "br.com.intermedium", "com.c6bank.app", "br.com.bb.android", "br.com.gabba.Caixa", "br.gov.caixa.tem",
            "com.bradesco", "br.com.bradesco.next", "com.santander.app", "br.com.santander.way", "com.picpay",
            "com.mercadopago.wallet", "br.com.uol.ps.myaccount", "com.neon", "br.com.original.bank", "com.btg.pactual.banking",
            "br.com.xp.carteira", "br.com.digio", "com.bancopan.app", "br.com.bancopan.cartoes", "com.willbank",
            "br.com.sicoobnet", "br.com.sicredi.app", "com.porto.cartoes", "br.com.banrisul", "com.ame.digital",
        )
        /** Apps de SMS: muitos bancos mandam o aviso da compra por mensagem. */
        val SMS = setOf("com.google.android.apps.messaging", "com.samsung.android.messaging", "com.android.mms")

        /** Chamado quando chega movimento novo, para o app aberto atualizar a tela na hora. */
        var aoMudar: (() -> Unit)? = null

        fun pedirReconexao(ctx: Context) {
            try {
                NotificationListenerService.requestRebind(ComponentName(ctx, NubankListener::class.java))
            } catch (e: Exception) {
            }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        try {
            processar(sbn)
        } catch (e: Exception) {
            // nunca derrubar o serviço por causa de um aviso estranho
        }
    }

    private fun processar(sbn: StatusBarNotification) {
        val pacote = sbn.packageName
        if (pacote == packageName) return
        val n = sbn.notification
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val extras = n.extras
        val titulo = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val partes = mutableListOf<String>()
        (extras.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: extras.getCharSequence(Notification.EXTRA_TEXT))
            ?.let { partes.add(it.toString()) }
        extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.forEach { partes.add(it.toString()) }
        if (partes.isEmpty()) n.tickerText?.let { partes.add(it.toString()) }
        val texto = partes.distinct().joinToString(" ")

        val tudo = "$titulo $texto"
        if (!tudo.contains("R$")) return // só interessa aviso com valor

        val banco = pacote in BANCOS
        val r = NubankParser.ler(titulo, texto)
        // Fora dos bancos conhecidos (SMS ou outro banco), só aceita compra no cartão com cara de aviso de banco
        val aceito = r != null && (banco || NubankParser.pareceAvisoDeCartao(tudo))
        Diagnostico.registrar(this, pacote, titulo, texto, if (aceito) r!!.tipo else null)
        if (!aceito) return
        if (!PendentesStore.usa(this, if (r!!.tipo == "credito") "cartao" else "dinheiro")) return
        PendentesStore.adicionar(this, r.valorCentavos, r.loja, sbn.postTime, "$titulo — $texto", r.tipo)
        Lembrete.atualizar(this)
        aoMudar?.invoke()
    }

    override fun onListenerConnected() {
        Lembrete.atualizar(this)
    }

    override fun onListenerDisconnected() {
        // O Android (principalmente Samsung) às vezes desliga o serviço: pede para religar
        pedirReconexao(this)
    }
}

/** Últimos avisos com valor que o app viu, para descobrir por que algum não virou lembrete. Fica só no aparelho. */
object Diagnostico {
    private const val PREFS = "fatura_diagnostico"
    private const val KEY = "vistos"
    private const val MAX = 20

    fun registrar(ctx: Context, pacote: String, titulo: String, texto: String, tipo: String?) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val arr = try { JSONArray(p.getString(KEY, "[]")) } catch (e: Exception) { JSONArray() }
        val novo = JSONArray()
        novo.put(JSONObject().apply {
            put("pacote", pacote)
            put("app", nomeDoApp(ctx, pacote))
            put("titulo", titulo.take(120))
            put("texto", texto.take(300))
            put("tipo", tipo ?: "")
            put("quando", System.currentTimeMillis())
        })
        for (i in 0 until minOf(arr.length(), MAX - 1)) novo.put(arr.get(i))
        p.edit().putString(KEY, novo.toString()).apply()
    }

    fun listar(ctx: Context): List<Map<String, Any>> {
        val raw = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]") ?: "[]"
        val arr = try { JSONArray(raw) } catch (e: Exception) { JSONArray() }
        return (0 until arr.length()).map {
            val o = arr.getJSONObject(it)
            mapOf(
                "app" to o.optString("app"),
                "titulo" to o.optString("titulo"),
                "texto" to o.optString("texto"),
                "tipo" to o.optString("tipo"),
                "quando" to o.optLong("quando"),
            )
        }
    }

    fun limpar(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(KEY).apply()

    private fun nomeDoApp(ctx: Context, pacote: String): String = try {
        val pm = ctx.packageManager
        pm.getApplicationLabel(pm.getApplicationInfo(pacote, 0)).toString()
    } catch (e: Exception) {
        pacote
    }
}
