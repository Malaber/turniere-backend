package re.turnie

import java.net.URI
import org.json.JSONArray
import org.json.JSONObject

enum class Server(val host: String, val web: String) {
    Live("https://api.turnie.re", "turnie.re"),
    Beta("https://beta.api.turnie.re", "beta.turnie.re");

    fun reference(input: String): String {
        val text = input.trim()
        val value = if ("://" in text) {
            val url = URI.create(text)
            require(url.scheme == "https" && url.host == web && url.port == -1 && url.userInfo == null)
            require(url.path.startsWith("/t/"))
            url.path.removePrefix("/t/").substringBefore('/')
        } else text
        require(value.matches(Regex("[a-fA-F0-9]{6}|[0-9]{1,10}")))
        return value.lowercase()
    }
}

data class Team(val id: Int, val name: String)
data class Summary(val id: Int, val code: String, val name: String, val location: String?, val start: String?)
data class Score(val team: Team?, val points: Int?, val hidden: Int?)
data class Game(
    val id: Int, val level: Int, val position: Int, val state: String, val decider: Boolean,
    val court: String?, val time: String?, val notes: String?, val winner: Team?, val scores: List<Score>
) {
    fun involves(team: Int?) = team != null && scores.any { it.team?.id == team }
    val live get() = state == "in_progress"
    val third get() = level == 0 && position == 1
    fun points(score: Score): String {
        if (!live && state != "finished" && state != "undecided") return "–"
        return (if (decider) score.hidden else score.points)?.toString() ?: "–"
    }
}

data class Standing(
    val team: Team, val rank: Int, val points: Int, val scored: Int,
    val conceded: Int, val difference: Int, val needsDecider: Boolean,
    val comparedWith: String?, val settledByDecider: Boolean
)
data class Group(val id: Int, val number: Int, val level: Int, val rows: List<Standing>, val games: List<Game>) {
    fun contains(id: Int?) = rows.any { it.team.id == id } || games.any { it.involves(id) }
}

data class Tournament(
    val info: Summary, val teams: List<Team>, val games: List<Game>, val groups: List<Group>,
    val bracket: List<Game>, val proposals: Boolean, val description: String?,
    val timer: String?, val countUp: Boolean, val reason: String?
) {
    fun next(id: Int) = games.firstOrNull { it.live && it.involves(id) }
        ?: games.firstOrNull { it.state == "not_started" && it.involves(id) }
    private val groupByGame by lazy { groups.flatMap { group -> group.games.map { it.id to group } }.toMap() }
    fun groupFor(gameId: Int): Group? = groupByGame[gameId]
    fun ownGroup(id: Int?) = groups.lastOrNull { it.contains(id) && it.games.any { g -> g.live } }
        ?: groups.lastOrNull { it.contains(id) }
    fun feeders(game: Game): List<Game> {
        val level = bracket.lastOrNull { it.level > game.level }?.level ?: return emptyList()
        return bracket.filter { it.level == level && it.position / 2 == (if (game.third) 0 else game.position) }
    }
    fun destinations(game: Game): List<Game> {
        val level = bracket.firstOrNull { it.level < game.level }?.level ?: return emptyList()
        return bracket.filter { it.level == level && (it.position == game.position / 2 || (game.level == 1 && it.third)) }
    }
    fun initialGame(id: Int?) = bracket.firstOrNull { it.live && it.involves(id) }
        ?: bracket.lastOrNull { it.involves(id) }
        ?: bracket.firstOrNull { it.level == 0 && !it.third && it.state == "finished" }
        ?: bracket.firstOrNull { it.live } ?: bracket.firstOrNull { it.state == "not_started" }
        ?: bracket.firstOrNull()
}

fun JSONObject.text(key: String) = if (isNull(key)) null else getString(key).takeIf { it.isNotBlank() }
fun JSONObject.number(key: String) = if (isNull(key)) null else getInt(key)
internal fun JSONArray.objects() = List(length()) { getJSONObject(it) }
internal fun JSONObject.items(key: String) = getJSONArray(key).objects()
internal fun JSONObject.team() = Team(getInt("id"), getString("name"))
private fun JSONObject.summary() = Summary(getInt("id"), getString("code").lowercase(), getString("name"),
    text("location"), text("starts_at"))
fun decodeIndex(json: String) = JSONArray(json).objects().map { it.summary() }.sortedByDescending { it.id }

private fun JSONObject.games(level: Int) = items("matches").map { g ->
    Game(g.getInt("id"), level, g.getInt("position"), g.getString("state"), g.getBoolean("decider"),
        g.text("location"), g.text("start_time"), g.text("notes"), g.optJSONObject("winner")?.team(),
        g.items("match_scores").map { Score(it.optJSONObject("team")?.team(), it.number("points"), it.number("hidden_points")) })
}.sortedWith(compareBy(Game::position, Game::id))

// Rails includes player profiles for the web editor. The Android cache only needs teams.
fun viewerSnapshot(json: String): String {
    val root = JSONObject(json)
    root.remove("owner_username")
    root.remove("team_action_lists")
    fun strip(value: Any?) {
        when (value) {
            is JSONObject -> {
                value.remove("players")
                value.keys().forEach { strip(value.opt(it)) }
            }
            is JSONArray -> for (i in 0 until value.length()) strip(value.opt(i))
        }
    }
    strip(root)
    return root.toString()
}

fun decodeTournament(json: String): Tournament {
    val root = JSONObject(json)
    val groups = mutableListOf<Group>()
    val matches = mutableListOf<Game>()
    val bracket = mutableListOf<Game>()
    val stages = root.items("stages").sortedBy {
        when (val level = it.getInt("level")) {
            -1 -> Int.MIN_VALUE
            in Int.MIN_VALUE..-2 -> Int.MIN_VALUE + 1
            else -> -level
        }
    }
    for (stage in stages) {
        val level = stage.getInt("level")
        val games = stage.games(level)
        if (level >= 0) bracket.addAll(games)
        val pools = stage.items("groups").sortedBy { it.getInt("number") }.map { group ->
            val rows = group.items("group_scores").map {
                val scored = it.getInt("scored_points")
                val conceded = it.getInt("received_points")
                val decision = it.optJSONObject("ranking_decision")
                Standing(it.getJSONObject("team").team(), it.getInt("position"), it.getInt("group_points"),
                    scored, conceded, it.optInt("difference_in_points", scored - conceded),
                    decision?.optBoolean("needs_decider_match") == true,
                    decision?.text("compared_with_team_name"), decision?.text("resolved_by") == "hidden_points")
            }.sortedBy { it.rank }
            Group(group.getInt("id"), group.getInt("number"), level, rows, group.games(level))
        }
        groups.addAll(pools)
        matches.addAll((games + pools.flatMap { it.games }).sortedWith(compareBy(Game::position, Game::id)))
    }
    return Tournament(root.summary(), root.items("teams").map { it.team() }, matches.distinctBy { it.id },
        groups, bracket, root.optBoolean("player_score_proposals_enabled"), root.text("description"),
        root.text("timestamp"), root.text("timer_mode") == "countup", root.text("timer_reason_text"))
}

data class PlayerGame(
    val id: Int, val teams: List<Team>, val eligible: List<Int>, val accepting: Boolean,
    val locked: Boolean, val revision: Int, val official: Map<Int, Int?>, val proposals: Map<Int, Map<Int, Int?>>
) {
    fun submission(team: Int, inputs: Map<Int, String>): String {
        require(accepting && !locked && team in eligible && teams.any { it.id == team })
        require(teams.size == 2 && inputs.size == 2 && teams.map { it.id }.toSet() == inputs.keys)
        val scores = JSONObject()
        inputs.forEach { (id, value) ->
            require(value.matches(Regex("[0-9]{1,4}")) && value.toInt() in 0..1000)
            scores.put(id.toString(), value.toInt())
        }
        return JSONObject().put("team_id", team).put("scores", scores).toString()
    }
}

fun decodePlayerGame(g: JSONObject): PlayerGame {
    val teams = g.items("teams").map { it.team() }
    val eligible = g.getJSONArray("eligible_team_ids")
    fun points(json: JSONObject) = teams.associate { it.id to json.number(it.id.toString()) }
    return PlayerGame(g.getInt("match_id"), teams, List(eligible.length()) { eligible.getInt(it) },
        g.getBoolean("accepting"), g.getBoolean("locked"), g.getInt("revision"),
        points(g.getJSONObject("official_scores")),
        g.items("proposals").associate { it.getInt("team_id") to points(it.getJSONObject("scores")) })
}
