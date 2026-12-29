package re.turnie

import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.MediaType.Companion.toMediaType
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

class HttpFailure(val status: Int) : IOException()
class InvalidResponse : IOException()
data class Session(val token: String, val client: String, val uid: String)

interface SessionVault {
    var session: Session?
}

interface Api {
    val signedIn: Boolean
    fun index(): List<Summary>
    fun detail(id: Int): String
    fun signIn(email: String, password: String)
    fun signOut()
    fun games(id: Int): List<PlayerGame>
    fun submit(game: PlayerGame, team: Int, inputs: Map<Int, String>): PlayerGame
}

// Only anonymous reads are exposed. A future regression in navigation cannot send credentials
// or score proposals when this API is selected by a viewer-only build.
class ViewerApi(private val source: Api) : Api {
    override val signedIn = false
    override fun index() = source.index()
    override fun detail(id: Int) = source.detail(id)
    override fun signIn(email: String, password: String): Unit = disabled()
    override fun signOut() = Unit
    override fun games(id: Int): List<PlayerGame> = disabled()
    override fun submit(game: PlayerGame, team: Int, inputs: Map<Int, String>): PlayerGame = disabled()
    private fun disabled(): Nothing = error("Player features are disabled in this release")
}

class RailsApi internal constructor(private val base: String, private val vault: SessionVault) : Api {
    constructor(server: Server, vault: SessionVault) : this(server.host, vault)

    private val http = OkHttpClient.Builder()
        .callTimeout(20, TimeUnit.SECONDS)
        .followRedirects(false)
        .followSslRedirects(false)
        .retryOnConnectionFailure(false)
        .build()

    override val signedIn get() = vault.session != null
    override fun index() = decodeIndex(request("GET", "tournaments"))
    override fun detail(id: Int) = request("GET", "tournaments/$id")
    override fun signIn(email: String, password: String) {
        val body = JSONObject().put("email", email.trim()).put("password", password)
        request("POST", "users/sign_in", body.toString(), signingIn = true)
    }
    override fun signOut() {
        try {
            if (signedIn) request("DELETE", "users/sign_out", authenticated = true)
        } finally {
            vault.session = null
        }
    }
    override fun games(id: Int): List<PlayerGame> {
        val data = request("GET", "tournaments/$id/player_score_matches", authenticated = true)
        return JSONObject(data).items("matches").map(::decodePlayerGame)
    }
    override fun submit(game: PlayerGame, team: Int, inputs: Map<Int, String>): PlayerGame {
        val json = request("PATCH", "matches/${game.id}/score_proposal",
            game.submission(team, inputs), authenticated = true)
        return decodePlayerGame(JSONObject(json)).also { if (it.id != game.id) throw InvalidResponse() }
    }

    private fun request(method: String, path: String, body: String? = null,
                        authenticated: Boolean = false, signingIn: Boolean = false): String {
        val builder = Request.Builder().url("$base/$path")
            .header("Accept", "application/json")
            .method(method, body?.toRequestBody("application/json".toMediaType()))
        val old = if (authenticated) vault.session ?: throw HttpFailure(401) else null
        if (old != null) {
            builder.header("access-token", old.token).header("client", old.client).header("uid", old.uid)
        }
        http.newCall(builder.build()).execute().use { response ->
            if (authenticated && response.code == 401) {
                vault.session = null
            } else if (authenticated || (signingIn && response.isSuccessful)) {
                val token = response.header("access-token")?.takeIf { it.isNotBlank() }
                if (token != null) {
                    val client = response.header("client")?.takeIf { it.isNotBlank() } ?: old?.client
                    val uid = response.header("uid")?.takeIf { it.isNotBlank() } ?: old?.uid
                    vault.session = Session(token, client ?: throw InvalidResponse(), uid ?: throw InvalidResponse())
                } else if (signingIn) throw InvalidResponse()
            }
            if (!response.isSuccessful) throw HttpFailure(response.code)
            return response.body?.string().orEmpty()
        }
    }
}

// A six-digit public code can also parse as an ID. Resolve and verify it before using numeric fallback.
fun resolve(reference: String, index: List<Summary>): Pair<Int, String?> {
    index.firstOrNull { it.code == reference }?.let { return it.id to it.code }
    return (reference.toIntOrNull()?.takeIf { it > 0 } ?: throw HttpFailure(404)) to null
}

fun verified(json: String, id: Int, code: String?): Tournament {
    val data = decodeTournament(json)
    if (data.info.id != id || (code != null && data.info.code != code)) throw InvalidResponse()
    return data
}
