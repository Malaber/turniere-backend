package re.turnie

import android.content.Context
import androidx.core.content.edit
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import android.util.Base64
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

// One device-bound key and one ciphertext per origin. Passwords never enter the vault.
class DeviceVault(context: Context, server: Server) : SessionVault {
    private val alias = AppServices.storage("turniere-${server.name}")
    private val prefs = context.getSharedPreferences(AppServices.storage("sessions"), Context.MODE_PRIVATE)

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        return generator.generateKey()
    }

    override var session: Session?
        get() {
            val encoded = prefs.getString(alias, null) ?: return null
            return try {
                val data = Base64.decode(encoded, Base64.NO_WRAP)
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, data, 0, 12))
                val json = JSONObject(String(cipher.doFinal(data, 12, data.size - 12), Charsets.UTF_8))
                Session(json.getString("token"), json.getString("client"), json.getString("uid"))
            } catch (_: Exception) {
                prefs.edit { remove(alias) }
                null
            }
        }
        set(value) {
            if (value == null) {
                prefs.edit { remove(alias) }
                return
            }
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key())
            val payload = JSONObject().put("token", value.token).put("client", value.client)
                .put("uid", value.uid).toString().toByteArray()
            val encoded = Base64.encodeToString(cipher.iv + cipher.doFinal(payload), Base64.NO_WRAP)
            check(prefs.edit().putString(alias, encoded).commit())
        }
}

data class Saved(val info: Summary, val team: Team?, val updated: Long)

class Library(context: Context, key: String) {
    private val dir = File(context.noBackupFilesDir, key)
    val prefs = context.getSharedPreferences(key, Context.MODE_PRIVATE)
    private fun file(id: Int) = AtomicFile(File(dir, "$id.json"))

    fun index(): List<Saved> = prefs.all.mapNotNull { (key, value) ->
        if (!key.startsWith("entry-")) return@mapNotNull null
        val row = JSONObject(value as String)
        val info = Summary(row.getInt("id"), row.getString("code"), row.getString("name"),
            row.text("location"), row.text("starts_at"))
        val team = row.number("favorite")?.let { Team(it, row.getString("team")) }
        Saved(info, team, row.getLong("updated"))
    }.sortedByDescending { it.updated }

    fun remember(info: Summary, team: Team?, updated: Long) {
        val row = JSONObject().put("id", info.id).put("name", info.name).put("code", info.code)
            .put("location", info.location).put("starts_at", info.start)
            .put("favorite", team?.id).put("team", team?.name).put("updated", updated)
        prefs.edit { putString("entry-${info.id}", row.toString()) }
    }

    fun read(id: Int) = verified(String(file(id).readFully(), Charsets.UTF_8), id, null)

    fun save(id: Int, json: String) {
        val target = file(id)
        val output = target.startWrite()
        try {
            output.write(viewerSnapshot(json).toByteArray())
            target.finishWrite(output)
        } catch (e: Exception) {
            target.failWrite(output)
            throw e
        }
    }

    fun remove(id: Int) {
        prefs.edit { remove("entry-$id") }
        file(id).delete()
    }
}
