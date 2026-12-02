package br.com.faturafamilia.fatura_familia

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * Lembretes de vencimento de fatura ("Nubank vence hoje: falta receber R$ 350").
 * O app calcula a lista e manda para cá; aqui ficam salvos, são agendados e
 * reaparecem todo dia às 9h até tudo estar marcado como pago.
 */
object Vencimentos {
    const val CANAL = "vencimentos"
    const val ACAO_ALARME = "br.com.faturafamilia.VENCIMENTO"
    private const val PREFS = "fatura_vencimentos"
    private const val KEY = "lista"
    private const val HORA = 9

    fun ler(ctx: Context): List<JSONObject> {
        val raw = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]") ?: "[]"
        val arr = try { JSONArray(raw) } catch (e: Exception) { JSONArray() }
        return (0 until arr.length()).map { arr.getJSONObject(it) }
    }

    fun sincronizar(ctx: Context, lista: List<Map<String, Any?>>) {
        val antigos = ler(ctx).map { it.optString("id") }.toSet()
        val arr = JSONArray()
        lista.forEach { arr.put(JSONObject(it)) }
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, arr.toString()).apply()
        val novos = lista.map { it["id"].toString() }.toSet()
        val nm = ctx.getSystemService(NotificationManager::class.java)
        (antigos - novos).forEach { nm.cancel(notifId(it)) } // já foi pago: some da barra
        processar(ctx)
    }

    private fun notifId(id: String) = 100_000 + Math.floorMod(id.hashCode(), 1_000_000)

    /** Mostra os que já venceram e agenda o próximo aviso. */
    fun processar(ctx: Context) {
        val agora = System.currentTimeMillis()
        val lista = ler(ctx)
        var proximo = Long.MAX_VALUE
        var algumVencido = false
        for (v in lista) {
            val q = v.optLong("quando")
            if (q <= agora) {
                mostrar(ctx, v)
                algumVencido = true
            } else if (q < proximo) {
                proximo = q
            }
        }
        if (algumVencido) proximo = minOf(proximo, amanhaAs9())
        agendar(ctx, proximo)
    }

    private fun amanhaAs9(): Long = Calendar.getInstance().apply {
        add(Calendar.DAY_OF_YEAR, 1)
        set(Calendar.HOUR_OF_DAY, HORA)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    private fun agendar(ctx: Context, quando: Long) {
        val am = ctx.getSystemService(AlarmManager::class.java)
        val pi = PendingIntent.getBroadcast(
            ctx, 9, Intent(ctx, LembreteReceiver::class.java).setAction(ACAO_ALARME),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        am.cancel(pi)
        if (quando != Long.MAX_VALUE) am.set(AlarmManager.RTC_WAKEUP, quando, pi)
    }

    private fun mostrar(ctx: Context, v: JSONObject) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CANAL) == null) {
            val c = NotificationChannel(CANAL, "Vencimento de fatura", NotificationManager.IMPORTANCE_HIGH)
            c.description = "Lembra no dia do vencimento até tudo estar marcado como pago"
            nm.createNotificationChannel(c)
        }
        val id = v.optString("id")
        val texto = v.optString("texto")
        val abrir = Lembrete.abrirApp(ctx, "fatura", v.optString("abrir"), notifId(id))
        val n = Notification.Builder(ctx, CANAL)
            .setSmallIcon(R.drawable.ic_stat_fatura)
            .setColor(0xFF00463C.toInt())
            .setContentTitle(v.optString("titulo"))
            .setContentText(texto)
            .setStyle(Notification.BigTextStyle().bigText(texto))
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(abrir)
            .addAction(Notification.Action.Builder(null, "Abrir e marcar pago", abrir).build())
            .build()
        try {
            nm.notify(notifId(id), n)
        } catch (e: SecurityException) {
            // sem permissão de notificação
        }
    }
}
