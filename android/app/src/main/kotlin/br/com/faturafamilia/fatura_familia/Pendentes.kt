package br.com.faturafamilia.fatura_familia

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import org.json.JSONArray
import org.json.JSONObject
import java.text.NumberFormat
import java.util.Locale
import java.util.UUID

/** Compras avisadas pelo Nubank que ainda não foram registradas no app. Ficam salvas no aparelho. */
object PendentesStore {
    private const val PREFS = "fatura_pendentes"
    private const val KEY = "lista"
    private const val KEY_FIXO = "lembrete_fixo"

    fun listar(ctx: Context): List<JSONObject> {
        val raw = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]") ?: "[]"
        val arr = try { JSONArray(raw) } catch (e: Exception) { JSONArray() }
        return (0 until arr.length()).map { arr.getJSONObject(it) }
    }

    private fun salvar(ctx: Context, lista: List<JSONObject>) {
        val arr = JSONArray()
        lista.forEach { arr.put(it) }
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, arr.toString()).apply()
    }

    fun adicionar(ctx: Context, valorCentavos: Int, loja: String, quando: Long, texto: String, tipo: String = "credito") {
        val lista = listar(ctx).toMutableList()
        // O Nubank às vezes repete o mesmo aviso: ignora duplicado em até 2 minutos
        val dup = lista.any {
            it.optInt("valor") == valorCentavos && it.optString("loja") == loja &&
                it.optString("tipo", "credito") == tipo &&
                Math.abs(it.optLong("quando") - quando) < 120_000
        }
        if (dup) return
        lista.add(JSONObject().apply {
            put("id", UUID.randomUUID().toString())
            put("valor", valorCentavos)
            put("loja", loja)
            put("quando", quando)
            put("texto", texto)
            put("tipo", tipo)
        })
        salvar(ctx, lista)
    }

    fun remover(ctx: Context, id: String) {
        salvar(ctx, listar(ctx).filter { it.optString("id") != id })
    }

    fun lembreteFixo(ctx: Context) =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_FIXO, true)

    /** Módulos ligados: "cartao" (compras no crédito) e "dinheiro" (pix, débito, pagamentos). */
    fun usa(ctx: Context, modulo: String) =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean("usar_$modulo", modulo == "cartao")

    fun setModulos(ctx: Context, cartao: Boolean, dinheiro: Boolean) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putBoolean("usar_cartao", cartao).putBoolean("usar_dinheiro", dinheiro).apply()
        // tira da lista o que pertence a um módulo desligado
        salvar(ctx, listar(ctx).filter {
            if (it.optString("tipo", "credito") == "credito") cartao else dinheiro
        })
    }

    fun setLembreteFixo(ctx: Context, v: Boolean) =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_FIXO, v).apply()
}

/**
 * Lê os avisos do Nubank:
 *  credito      "Compra de R$ 47,90 APROVADA em PADARIA REAL para o cartão com final 1234"
 *  debito       "Compra no débito de R$ 20,00 aprovada em MERCADO"
 *  pix_enviado  "Você enviou R$ 50,00 para MARIA SILVA" / "Transferência enviada"
 *  pix_recebido "Você recebeu uma transferência de R$ 100,00 de JOÃO"
 *  pagamento    "Pagamento de R$ 89,90 realizado" (boleto/conta; pagamento da fatura é ignorado)
 */
object NubankParser {
    private val valorRe = Regex("""R\$\s*([\d.]+,\d{2})""")

    /** Espaços "especiais" que os bancos usam (R$ 10,00 com espaço fixo) viram espaço normal. */
    fun normalizar(s: String) = s.replace(' ', ' ').replace(' ', ' ').replace(' ', ' ')

    /** Para apps fora da lista de bancos (SMS, outros bancos): precisa ter cara de aviso de compra no cartão. */
    fun pareceAvisoDeCartao(s: String): Boolean {
        val b = normalizar(s).lowercase(Locale("pt", "BR"))
        return b.contains("r$") && b.contains("compra") &&
            (b.contains("cartão") || b.contains("cartao") || b.contains("final ") || b.contains("crédito") || b.contains("credito")) &&
            (b.contains("aprovad") || b.contains("realizada") || b.contains("efetuada") || b.contains("final "))
    }
    private val lojaRe = Regex("""\s(?:em|no|na)\s+(.+?)(?:\s+(?:para|no|com)\s+(?:o\s+)?cart[aã]o.*|\s*\.\s*$|$)""", RegexOption.IGNORE_CASE)
    private val deRe = Regex("""\s(?:de|do|da)\s+(.+?)(?:\s+(?:via|pelo|pela|no|na)\s.*|\s*\.\s*$|$)""", RegexOption.IGNORE_CASE)
    private val paraRe = Regex("""\s(?:para|pra)\s+(.+?)(?:\s+(?:via|pelo|pela)\s.*|\s*\.\s*$|$)""", RegexOption.IGNORE_CASE)

    data class Resultado(val valorCentavos: Int, val loja: String, val tipo: String)

    fun ler(titulo: String, texto: String): Resultado? {
        val tudo = normalizar("$titulo $texto")
        val baixo = tudo.lowercase(Locale("pt", "BR"))
        if (listOf("recusad", "negad", "estorn", "cancelad", "agendad", "não foi", "nao foi", "falhou", "devolvid")
                .any { baixo.contains(it) }) return null
        val v = valorRe.find(tudo) ?: return null
        val centavos = v.groupValues[1].replace(".", "").replace(",", "").toIntOrNull() ?: return null
        val depois = tudo.substring(v.range.last + 1)

        val tipo = when {
            baixo.contains("recebeu") || baixo.contains("recebida") || baixo.contains("recebido") -> "pix_recebido"
            baixo.contains("compra") && (baixo.contains("débito") || baixo.contains("debito")) -> "debito"
            baixo.contains("compra") -> "credito"
            (baixo.contains("cartão") || baixo.contains("cartao") || baixo.contains("crédito") || baixo.contains("credito")) &&
                (baixo.contains("aprovad") || baixo.contains("final ")) -> "credito"
            baixo.contains("enviou") || baixo.contains("enviad") || baixo.contains("transferência realizada") ||
                baixo.contains("transferencia realizada") || baixo.contains("pix realizado") -> "pix_enviado"
            baixo.contains("pagamento") || baixo.contains("boleto") || baixo.contains("pagou") -> {
                if (baixo.contains("fatura")) return null // pagamento da própria fatura já está no app
                "pagamento"
            }
            else -> return null
        }
        val re = when (tipo) {
            "pix_recebido" -> deRe
            "pix_enviado" -> paraRe
            else -> lojaRe
        }
        // Se o nome veio depois do valor ("em LOJA"), usa; senão tenta antes ("... final 1234 - LOJA valor R$ ...")
        var nome = re.find(depois)?.groupValues?.get(1)?.trim()?.trimEnd('.', ',') ?: ""
        if (nome.isEmpty() || nome.first().isDigit()) {
            nome = Regex("""final\s+\d{4}\s*[-–:]\s*(.+?)\s*(?:valor|-|$)""", RegexOption.IGNORE_CASE)
                .find(tudo.substring(0, v.range.first))?.groupValues?.get(1)?.trim() ?: ""
        }
        if (nome.length > 40 || nome.firstOrNull()?.isDigit() == true) nome = ""
        nome = if (nome.isEmpty()) "" else capitalizar(nome)
        return Resultado(centavos, nome, tipo)
    }

    private fun capitalizar(s: String): String =
        s.lowercase(Locale("pt", "BR")).split(" ").joinToString(" ") { p ->
            p.replaceFirstChar { it.titlecase(Locale("pt", "BR")) }
        }
}

/** A notificação fixa "R$ 47,90 na Padaria Real: de quem foi?" */
object Lembrete {
    const val CANAL = "compras_sem_dono"
    const val NOTIF_ID = 4821
    const val ACAO_REPOR = "br.com.faturafamilia.REPOR_LEMBRETE"
    const val ACAO_APAGADO = "br.com.faturafamilia.LEMBRETE_APAGADO"
    private const val MINUTOS_PARA_VOLTAR = 5L

    private val brl = NumberFormat.getCurrencyInstance(Locale("pt", "BR"))

    private fun garantirCanal(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CANAL) == null) {
            val c = NotificationChannel(CANAL, "Movimentos para registrar", NotificationManager.IMPORTANCE_HIGH)
            c.description = "Lembra de registrar cada compra, pix e pagamento avisado pelo banco"
            c.setShowBadge(true)
            nm.createNotificationChannel(c)
        }
    }

    fun abrirApp(ctx: Context, acao: String, id: String?, req: Int): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("fatura_acao", acao)
            if (id != null) putExtra("fatura_pendente", id)
        }
        return PendingIntent.getActivity(ctx, req, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun atualizar(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val lista = PendentesStore.listar(ctx)
        if (lista.isEmpty()) {
            nm.cancel(NOTIF_ID)
            return
        }
        garantirCanal(ctx)
        val fixo = PendentesStore.lembreteFixo(ctx)
        val apagado = PendingIntent.getBroadcast(
            ctx, 7, Intent(ctx, LembreteReceiver::class.java).setAction(ACAO_APAGADO),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val b = Notification.Builder(ctx, CANAL)
            .setSmallIcon(R.drawable.ic_stat_fatura)
            .setColor(0xFF00463C.toInt())
            .setOngoing(fixo)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setDeleteIntent(apagado)

        if (lista.size == 1) {
            val p = lista[0]
            val id = p.optString("id")
            val tipo = p.optString("tipo", "credito")
            b.setContentTitle(titulo(p))
                .setContentText("Fica aqui até você registrar.")
                .setContentIntent(abrirApp(ctx, "registrar", id, 1))
                .addAction(Notification.Action.Builder(null, "Registrar", abrirApp(ctx, "registrar", id, 2)).build())
            if (tipo == "credito") {
                b.addAction(Notification.Action.Builder(null, "É minha", abrirApp(ctx, "minha", id, 3)).build())
            }
        } else {
            val estilo = Notification.InboxStyle()
            lista.take(5).forEach { estilo.addLine(linha(it)) }
            if (lista.size > 5) estilo.setSummaryText("e mais ${lista.size - 5}")
            b.setContentTitle("${lista.size} movimentos para registrar")
                .setContentText("Toque para dizer de quem foi cada uma.")
                .setStyle(estilo)
                .setNumber(lista.size)
                .setContentIntent(abrirApp(ctx, "pendentes", null, 4))
                .addAction(Notification.Action.Builder(null, "Registrar", abrirApp(ctx, "pendentes", null, 5)).build())
        }
        try {
            nm.notify(NOTIF_ID, b.build())
        } catch (e: SecurityException) {
            // Sem permissão de notificação: o app mostra o alerta na tela inicial
        }
    }

    private fun valor(p: JSONObject) = brl.format(p.optInt("valor") / 100.0)

    private fun titulo(p: JSONObject): String {
        val nome = p.optString("loja")
        return when (p.optString("tipo", "credito")) {
            "debito" -> "${valor(p)} no débito${if (nome.isBlank()) "" else " em $nome"}: registre o gasto"
            "pix_enviado" -> "Pix de ${valor(p)}${if (nome.isBlank()) "" else " para $nome"}: registre"
            "pix_recebido" -> "Você recebeu ${valor(p)}${if (nome.isBlank()) "" else " de $nome"}: registre"
            "pagamento" -> "Pagamento de ${valor(p)}: registre o gasto"
            else -> "${valor(p)} em ${nome.ifBlank { "compra no cartão" }}: de quem foi?"
        }
    }

    private fun linha(p: JSONObject): String {
        val nome = p.optString("loja")
        val tipo = when (p.optString("tipo", "credito")) {
            "debito" -> "débito"
            "pix_enviado" -> "pix enviado"
            "pix_recebido" -> "pix recebido"
            "pagamento" -> "pagamento"
            else -> "crédito"
        }
        return "${valor(p)} · $tipo${if (nome.isBlank()) "" else " · $nome"}"
    }

    /** Android 14+ deixa apagar até notificação fixa: se ainda houver pendência, ela volta depois de alguns minutos. */
    fun agendarRetorno(ctx: Context) {
        if (PendentesStore.listar(ctx).isEmpty() || !PendentesStore.lembreteFixo(ctx)) return
        val am = ctx.getSystemService(AlarmManager::class.java)
        val pi = PendingIntent.getBroadcast(
            ctx, 8, Intent(ctx, LembreteReceiver::class.java).setAction(ACAO_REPOR),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        am.set(AlarmManager.ELAPSED_REALTIME, SystemClock.elapsedRealtime() + MINUTOS_PARA_VOLTAR * 60_000, pi)
    }
}

class LembreteReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            Lembrete.ACAO_APAGADO -> Lembrete.agendarRetorno(ctx)
            Lembrete.ACAO_REPOR -> Lembrete.atualizar(ctx)
            Vencimentos.ACAO_ALARME -> Vencimentos.processar(ctx)
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                Lembrete.atualizar(ctx)
                Vencimentos.processar(ctx)
            }
        }
    }
}
