package tr.edu.ikcu.kcu_navigasyon

import android.content.Intent
import android.nfc.NdefMessage
import android.nfc.NfcAdapter
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Uygulama kapalıyken (veya arka plandayken) bir etiket okutulursa Android uygulamayı açar.
 * Etiketin bağlantısı (…?e=HZ72) ya da UID'si Flutter tarafına "ikcu/nfc_baslangic" kanalından iletilir.
 * Uygulama öndeyken etiketleri nfc_manager okur, bu sınıf devreye girmez.
 */
class MainActivity : FlutterActivity() {
    private var bekleyen: String? = null
    private var kanal: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        kanal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ikcu/nfc_baslangic").also { k ->
            k.setMethodCallHandler { call, result ->
                if (call.method == "bekleyenEtiket") {
                    result.success(bekleyen)
                    bekleyen = null
                } else {
                    result.notImplemented()
                }
            }
        }
        etiketiAl(intent, canli = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        etiketiAl(intent, canli = true)
    }

    private fun etiketiAl(i: Intent?, canli: Boolean) {
        val eylem = i?.action ?: return
        if (eylem != NfcAdapter.ACTION_TECH_DISCOVERED &&
            eylem != NfcAdapter.ACTION_NDEF_DISCOVERED &&
            eylem != NfcAdapter.ACTION_TAG_DISCOVERED
        ) return

        var veri: String? = null
        // 1) Etikete yazılı bağlantı
        @Suppress("DEPRECATION")
        val mesajlar = i.getParcelableArrayExtra(NfcAdapter.EXTRA_NDEF_MESSAGES)
        mesajlar?.forEach { m ->
            (m as? NdefMessage)?.records?.forEach { r ->
                val u = r.toUri()?.toString()
                if (u != null && u.contains("e=")) veri = u
            }
        }
        // 2) Yoksa UID
        if (veri == null) {
            val id = i.getByteArrayExtra(NfcAdapter.EXTRA_ID)
            if (id != null) veri = id.joinToString("") { "%02X".format(it) }
        }
        val sonuc = veri ?: return
        // Aynı etiket tekrar işlenmesin
        i.action = null
        if (canli && kanal != null) kanal?.invokeMethod("etiket", sonuc) else bekleyen = sonuc
    }
}
