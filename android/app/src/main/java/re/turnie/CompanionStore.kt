package re.turnie

import android.app.Application
import android.content.Context
import androidx.compose.runtime.*
import androidx.core.content.edit
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.SavedStateHandle
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.io.FileNotFoundException
import java.io.IOException

enum class Appearance { System, Light, Dark }

class CompanionStore(app: Application, private val state: SavedStateHandle) : AndroidViewModel(app) {
    // Fixed for the lifetime of this activity's store; release is viewer-only.
    val playerFeatures = AppServices.playerFeatures
    private val options = app.getSharedPreferences(AppServices.storage("appearance"), Context.MODE_PRIVATE)
    var appearance by mutableStateOf(Appearance.entries.getOrNull(options.getInt("mode", 0)) ?: Appearance.System)
        private set
    var server by mutableStateOf(if (BuildConfig.DEBUG && options.getBoolean("beta", false)) Server.Beta else Server.Live)
        private set
    private fun library() = Library(getApplication(), AppServices.storage("library-" + server.name))
    private fun api() = AppServices.create(getApplication(), server)
    private var cache = library()
    private var remote = api()
    private val disk = Mutex()
    var index by mutableStateOf<List<Summary>>(emptyList())
        private set
    var saved by mutableStateOf<List<Saved>>(emptyList())
        private set
    var data by mutableStateOf<Tournament?>(null)
        private set
    var favorite by mutableStateOf<Team?>(null)
        private set
    var updated by mutableLongStateOf(0L)
    var error by mutableStateOf<Int?>(null)
    var indexError by mutableStateOf<Int?>(null)
    var storageError by mutableStateOf<Int?>(null)
    var busy by mutableStateOf(false)
    var discovering by mutableStateOf(false)
    var signedIn by mutableStateOf(false)
    var playerBusy by mutableStateOf(false)
    var playerError by mutableStateOf<Int?>(null)
    var playerGames by mutableStateOf<List<PlayerGame>?>(null)
    var dismissed by mutableStateOf(cache.prefs.getBoolean("dismissed", false))

    private var detailJob: Job? = null
    private var indexJob: Job? = null
    private var reference: String? = state["reference"]
    private var selected: Pair<Int, String?>? = state.get<Int>("tournamentId")?.let { it to reference }

    init {
        start()
        if (reference != null) refresh()
    }

    private fun start() {
        saved = runCatching { cache.index() }.getOrElse { storageError = R.string.error_storage_read; emptyList() }
        val source = remote
        if (playerFeatures) viewModelScope.launch {
            val current = withContext(Dispatchers.IO) { source.signedIn }
            if (source === remote && !playerBusy) signedIn = current
        }
        discover()
    }

    fun setMode(value: Appearance) {
        appearance = value
        options.edit { putInt("mode", value.ordinal) }
    }

    fun toggleBeta() {
        if (!BuildConfig.DEBUG || playerBusy) return
        leaveTournament()
        indexJob?.cancel()
        server = if (server == Server.Live) Server.Beta else Server.Live
        options.edit { putBoolean("beta", server == Server.Beta) }
        cache = library()
        remote = api()
        signedIn = false
        dismissed = cache.prefs.getBoolean("dismissed", false)
        storageError = null
        index = emptyList()
        start()
    }

    fun dismissNudge() {
        dismissed = true
        cache.prefs.edit { putBoolean("dismissed", true) }
    }

    fun leaveTournament() {
        detailJob?.cancel()
        reference = null
        state.remove<String>("reference")
        state.remove<Int>("tournamentId")
        busy = false
        data = null
        error = null
        playerError = null
        playerGames = null
        favorite = null
        selected = null
    }

    fun discover() {
        if (indexJob?.isActive == true) return
        val source = remote
        indexJob = viewModelScope.launch {
            discovering = true
            indexError = null
            try { index = withContext(Dispatchers.IO) { source.index() } }
            catch (e: CancellationException) { throw e }
            catch (_: Exception) { indexError = R.string.error_network }
            finally { if (source === remote) discovering = false }
        }
    }

    fun open(value: String, known: Summary? = null): Boolean {
        reference = try { server.reference(value) } catch (_: IllegalArgumentException) {
            indexError = R.string.error_code
            return false
        }
        selected = known?.let { it.id to it.code }
        state["reference"] = reference
        state["tournamentId"] = known?.id
        error = null
        indexError = null
        updated = 0
        refresh()
        return true
    }

    private fun display(value: Tournament, timestamp: Long) {
        data = value
        updated = timestamp
        val id = saved.firstOrNull { it.info.id == value.info.id }?.team?.id
        favorite = value.teams.find { it.id == id }
    }

    fun refresh() {
        if (detailJob?.isActive == true) return
        val source = remote
        val store = cache
        val code = reference ?: return
        detailJob = viewModelScope.launch {
            busy = true
            try {
                if (data == null) {
                    val entry = saved.firstOrNull { if (selected == null) it.info.code == code else it.info.id == selected?.first }
                        ?: saved.firstOrNull { code == it.info.id.toString() && code.length != 6 }
                    if (entry != null) {
                        try {
                            display(withContext(Dispatchers.IO) { disk.withLock { store.read(entry.info.id) } }, entry.updated)
                        } catch (_: FileNotFoundException) { /* Fetch fresh data. */ }
                        catch (e: CancellationException) { throw e }
                        catch (_: Exception) { storageError = R.string.error_storage_read }
                    }
                }
                val (id, expected) = selected ?: withContext(Dispatchers.IO) {
                    resolve(code, if (code.length == 6) source.index() else emptyList())
                }
                val (json, value) = withContext(Dispatchers.IO) {
                    val raw = source.detail(id)
                    raw to verified(raw, id, expected)
                }
                selected = value.info.id to value.info.code
                display(value, System.currentTimeMillis())
                error = null
                try {
                    withContext(Dispatchers.IO) { disk.withLock { store.save(id, json) } }
                    remember()
                } catch (e: CancellationException) { throw e }
                catch (_: Exception) { storageError = R.string.error_storage_write }
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) {
                error = when {
                    e is HttpFailure && e.status == 404 -> R.string.error_not_found
                    e is InvalidResponse -> R.string.error_response
                    else -> R.string.error_network
                }
            } finally { if (isActive) busy = false }
        }
    }

    private fun remember() {
        val info = data?.info ?: return
        cache.remember(info, favorite, updated)
        saved = listOf(Saved(info, favorite, updated)) + saved.filterNot { it.info.id == info.id }
    }
    fun follow(value: Team?) {
        favorite = value
        remember()
    }
    fun remove(id: Int) {
        saved = saved.filterNot { it.info.id == id }
        val store = cache
        viewModelScope.launch(Dispatchers.IO) { disk.withLock { store.remove(id) } }
    }

    // Only one authenticated operation may rotate credentials at a time.
    private fun playerAction(login: Boolean = false, logout: Boolean = false,
                             writing: Boolean = false, block: suspend (Api) -> Unit) {
        if (!playerFeatures || playerBusy) return
        val source = remote
        playerBusy = true
        playerError = null
        viewModelScope.launch {
            try { block(source) }
            catch (e: CancellationException) { throw e }
            catch (e: Exception) {
                playerError = when {
                    logout -> R.string.account_sign_out_offline
                    e is HttpFailure && e.status == 401 -> if (login) R.string.account_invalid else R.string.account_expired
                    e is HttpFailure && e.status == 403 -> R.string.proposal_forbidden
                    e is HttpFailure && e.status == 409 -> R.string.proposal_conflict
                    writing -> R.string.session_error
                    else -> R.string.error_network
                }
            } finally {
                signedIn = withContext(Dispatchers.IO) { source.signedIn }
                if (!signedIn) playerGames = null
                playerBusy = false
            }
        }
    }

    fun signIn(email: String, password: String, onSuccess: () -> Unit) = playerAction(login = true) { source ->
        withContext(Dispatchers.IO) { source.signIn(email, password) }
        onSuccess()
    }
    fun signOut() = playerAction(logout = true) { source ->
        withContext(Dispatchers.IO) { source.signOut() }
    }

    fun loadScores() {
        val cup = data?.takeIf { it.proposals && signedIn } ?: return
        playerAction { source ->
            val list = withContext(Dispatchers.IO) { source.games(cup.info.id) }
            if (data?.info?.id == cup.info.id) playerGames = list
        }
    }

    fun submit(game: PlayerGame, teamId: Int, inputs: Map<Int, String>) {
        val id = data?.takeIf { it.proposals && signedIn }?.info?.id ?: return
        if (game !in playerGames.orEmpty()) return
        playerAction(writing = true) { source ->
            try {
                val result = withContext(Dispatchers.IO) { source.submit(game, teamId, inputs) }
                if (data?.info?.id == id) playerGames = playerGames?.map { if (it.id == result.id) result else it }
            } catch (e: IOException) {
                // A failed response can follow a committed PATCH. Read back once, never replay the write.
                if (e !is HttpFailure || e.status != 401) {
                    val fresh = withContext(Dispatchers.IO) { runCatching { source.games(id) }.getOrNull() }
                    if (data?.info?.id == id) playerGames = fresh
                }
                throw e
            }
        }
    }
}
