package re.turnie

import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.view.PixelCopy
import android.view.KeyEvent
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.json.JSONArray
import org.json.JSONObject
import org.junit.*
import java.io.File
import java.util.Locale

private class Demo(private val language: String) : Api {
    private val context = InstrumentationRegistry.getInstrumentation().context
    private fun read(file: String) = context.assets.open("$file.json").bufferedReader().use { it.readText() }
    private val demo = JSONObject(read("tournament")).apply {
        put("player_score_proposals_enabled", true)
        val teams = getJSONArray("teams")
        for (i in 4..6) teams.put(JSONObject().put("id", i).put("name", listOf("Atlas", "Orion", "Lions")[i-4]))
        val stages = getJSONArray("stages")
        val group = stages.getJSONObject(0).getJSONArray("groups").getJSONObject(0)
        val rows = JSONArray()
        for (i in 3..5) rows.put(JSONObject().put("team", teams.get(i)).put("position", i-2)
            .put("group_points", 0).put("scored_points", 0).put("received_points", 0))
        stages.getJSONObject(0).getJSONArray("groups").put(JSONObject()
            .put("id", 2).put("number", 2).put("matches", JSONArray()).put("group_scores", rows))
        fun game(id: Int, position: Int, a: Int, b: Int): JSONObject {
            val scores = JSONArray()
            scores.put(JSONObject().put("team", teams.get(a)).put("points", 10))
            scores.put(JSONObject().put("team", teams.get(b)).put("points", 5 + id % 5))
            return JSONObject().put("id", id).put("position", position).put("state", "finished")
                .put("winner", teams.get(a)).put("match_scores", scores).put("decider", false)
        }
        stages.put(JSONObject().put("level", 1).put("groups", JSONArray()).put("matches",
            JSONArray().put(game(11,0,0,4)).put(game(12,1,3,1))))
        stages.put(JSONObject().put("level", 0).put("groups", JSONArray()).put("matches",
            JSONArray().put(game(13,0,0,3)).put(game(14,1,4,1))))
        if (language == "en") {
            put("description", "A day of sport with your team.")
            put("location", "Riverside Park")
            put("name", "Summer Cup")
            val matches = group.getJSONArray("matches")
            for (i in 0 until matches.length()) matches.getJSONObject(i).put("location", "Court 1")
        }
    }
    var offline = false
    var locked = false
    override var signedIn = false
    override fun index() = listOf(Summary(1,"abc123",demo.getString("name"),demo.getString("location"), null))
    override fun detail(id: Int): String {
        if (offline) throw java.io.IOException()
        if (id != 1) throw HttpFailure(404)
        return demo.toString()
    }
    override fun signIn(email: String, password: String) { signedIn = true }
    override fun signOut() { signedIn = false }
    override fun games(id: Int) = JSONObject(read(if (locked) "locked" else "proposals"))
        .getJSONArray("matches").let { listOf(decodePlayerGame(it.getJSONObject(0))) }
    override fun submit(game: PlayerGame, team: Int, inputs: Map<Int, String>): PlayerGame {
        check(inputs == mapOf(1 to "7", 2 to "10") && team == 1 && !locked)
        locked = true
        return games(1).single()
    }
}

class CompanionTest {
    @get:Rule val ui = createEmptyComposeRule()
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private var scenario: ActivityScenario<MainActivity>? = null
    private lateinit var demo: Demo
    private val language = InstrumentationRegistry.getArguments().getString("locale") ?: "en"

    @Before fun setup() {
        check(BuildConfig.DEBUG && context.packageName.endsWith(".debug"))
        AppServices.playerFeatures = true
        AppServices.locale = Locale.forLanguageTag(language)
        demo = Demo(language)
        AppServices.testApi = demo
        for (key in listOf("appearance", "library-Live", "library-Beta", "sessions")) {
            context.getSharedPreferences(AppServices.storage(key), 0).edit().clear().commit()
        }
        context.getSharedPreferences(AppServices.storage("appearance"), 0).edit().putInt("mode", Appearance.Light.ordinal).commit()
        launch()
    }
    @After fun cleanup() {
        scenario?.close()
        AppServices.testApi = null
        AppServices.playerFeatures = true
        AppServices.locale = null
    }
    private fun launch() {
        scenario?.close()
        scenario = ActivityScenario.launch(MainActivity::class.java)
        await("cup-1")
    }
    private fun node(tag: String) = ui.onNodeWithTag(tag)
    private fun await(tag: String) {
        try {
            ui.waitUntil(15_000) { ui.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() }
        } catch (timeout: ComposeTimeoutException) {
            val roots = ui.onAllNodes(isRoot())
            val tree = roots.fetchSemanticsNodes().indices.joinToString("\n") { roots[it].printToString() }
            throw AssertionError("Missing $tag. Current UI: $tree", timeout)
        }
        ui.waitForIdle()
    }
    private fun tap(tag: String) { await(tag); node(tag).performClick() }
    private fun systemBack(expected: String) {
        ui.waitForIdle()
        // Compose idleness alone does not mean WindowManager has handed the
        // foreground to this activity (especially after recreation) or sheet.
        val automation = instrumentation.uiAutomation
        try {
            ui.waitUntil(10_000) { automation.rootInActiveWindow?.packageName == context.packageName }
        } catch (timeout: ComposeTimeoutException) {
            throw AssertionError("Back requires app focus, active package: ${automation.rootInActiveWindow?.packageName}", timeout)
        }
        instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        await(expected)
        node(expected).assertIsDisplayed()
    }
    private fun favorite() {
        tap("cup-1"); tap("choose"); tap("follow-1")
        await("court")
        node("court").assertTextEquals(if (language == "en") "Court 1" else "Feld 1")
    }

    @Test fun credentialsAreEncryptedAndScopedToEachServer() {
        val live = DeviceVault(context, Server.Live)
        val beta = DeviceVault(context, Server.Beta)
        val session = Session("unique-test-token", "demo", "demo@example.test")
        live.session = session
        try {
            Assert.assertEquals(session, DeviceVault(context, Server.Live).session)
            Assert.assertNull(beta.session)
            val stored = context.getSharedPreferences(AppServices.storage("sessions"), 0).all.values.joinToString()
            Assert.assertFalse(stored.contains(session.token) || stored.contains(session.uid))
            beta.session = session.copy(client = "beta")
            live.session = null
            Assert.assertNull(live.session)
            Assert.assertEquals("beta", beta.session?.client)
        } finally {
            live.session = null
            beta.session = null
        }
    }

    @Test fun favoriteAndOfflineRelaunch() {
        favorite()
        demo.offline = true
        launch()
        tap("Saved")
        tap("cup-1")
        await("court")
        ui.waitUntil(10_000) {
            ui.onAllNodesWithText(local(R.string.error_network), substring = true).fetchSemanticsNodes().isNotEmpty()
        }
        tap("my-group")
        await("standing-1")
        tap("standing-1")
        await("follow-team")
    }

    @Test fun invalidCodeAndMissingTournament() {
        tap("open")
        ui.onNodeWithText(local(R.string.error_code)).assertExists()
        node("code").performTextInput("999")
        tap("open")
        ui.waitUntil(10_000) { ui.onAllNodesWithText(local(R.string.error_not_found)).fetchSemanticsNodes().isNotEmpty() }
    }

    private fun local(id: Int) = AppServices.localized(context).getString(id)

    @Test fun dismissAndSwitchServer() {
        tap("Saved"); tap("dismiss")
        launch(); tap("Saved")
        node("dismiss").assertDoesNotExist()
        tap("settings")
        node("version").performScrollTo()
        ui.waitForIdle()
        node("version").performTouchInput { doubleClick() }
        node("server-switch").assertDoesNotExist()
        Thread.sleep(600)
        node("version").performTouchInput { click(); advanceEventTime(100); click(); advanceEventTime(100); click() }
        tap("server-switch")
        tap("Saved")
        await("dismiss")
        ui.onNodeWithText(local(R.string.account_beta)).assertExists()
    }

    @Test fun proposalsKeepOfficialScoresSeparate() {
        tap("cup-1"); tap("proposals"); tap("sign-in")
        await("email")
        node("email").performTextInput("demo@example.test")
        node("password").performTextInput("sample")
        node("login").performScrollTo().performClick()
        await("score-1")
        node("submit-1").assertIsNotEnabled()
        node("score-1").performScrollTo().performTextInput("7")
        node("score-2").performScrollTo().performTextInput("10")
        node("submit-1").performScrollTo().performClick()
        await("locked-1")
        node("official-1").assertTextEquals("0 : 0")
        node("submit-1").assertDoesNotExist()
    }

    @Test fun discoverSearchAndTeamHistorySurviveRecreation() {
        tap("Saved")
        tap("find-tournament")
        await("discover-search")
        node("discover-search").performTextInput("Summer")
        tap("cup-1")
        tap("teams")
        await("team-search")
        node("team-search").performTextInput("Orion")
        tap("team-5")
        tap("team-group")
        await("standing-5")
        requireNotNull(scenario).recreate()
        await("standing-5")
        systemBack("team-group")
        systemBack("team-5")
        node("team-search").assertTextContains("Orion")
        node("team-1").assertDoesNotExist()
        systemBack("choose")
        systemBack("cup-1")
        node("discover-search").assertTextContains("Summer")
        node("back").assertDoesNotExist()
    }

    @Test fun systemBackRetracesScheduleGroupsAndPlayoffs() {
        tap("cup-1")
        tap("schedule")
        tap("match-1")
        await("standing-1")
        systemBack("match-1")
        tap("back")
        tap("Groups")
        tap("choose-group")
        await("group-search")
        systemBack("choose-group")
        ui.waitUntil(5_000) { ui.onAllNodesWithTag("group-search").fetchSemanticsNodes().isEmpty() }
        tap("choose-group")
        tap("group-2")
        await("advance-5")
        node("advance-5").performScrollTo().performClick()
        tap("branch-14")
        await("focused-14")
        systemBack("focused-11")
        systemBack("advance-5")
        node("standing-5").assertExists()
        systemBack("choose")
        systemBack("cup-1")
    }

    @Test fun backReturnsToSavedAndCancelsSignIn() {
        favorite()
        systemBack("cup-1")
        tap("Saved")
        tap("cup-1")
        tap("proposals")
        tap("sign-in")
        await("email")
        systemBack("sign-in")
        systemBack("court")
        systemBack("cup-1")
        node("Saved").assertIsSelected()
        tap("settings")
        tap("account")
        await("email")
        systemBack("account")
        systemBack("cup-1")
        node("Saved").assertIsSelected()
        systemBack("discover-search")
        node("Discover").assertIsSelected()
    }

    @Test fun bracketAndPoolNavigation() {
        favorite()
        tap("Playoffs")
        await("focused-13"); tap("branch-11"); await("focused-11")
        tap("branch-14"); await("focused-14")
        tap("Groups"); tap("choose-group"); tap("group-2"); await("standing-4")
        await("advance-5")
        node("advance-5").performScrollTo().assertIsDisplayed()
            .assertTextContains("Orion").assertTextContains(local(R.string.stage_semi)).performClick()
        await("focused-11")
        node("focused-11").assertIsDisplayed()
        tap("origin-1")
        await("standing-1")
    }

    private fun capture(name: String) {
        ui.waitForIdle()
        instrumentation.waitForIdleSync()
        // Capture the app's edge-to-edge surface only. A device screenshot also picks
        // up launcher errors, IME windows, notifications and non-deterministic system UI.
        val copied = CountDownLatch(1)
        lateinit var shot: Bitmap
        var result = PixelCopy.ERROR_UNKNOWN
        requireNotNull(scenario).onActivity { activity ->
            val window = activity.window
            val view = window.decorView
            shot = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            PixelCopy.request(window, shot, { status ->
                result = status
                copied.countDown()
            }, Handler(Looper.getMainLooper()))
        }
        check(copied.await(10, TimeUnit.SECONDS) && result == PixelCopy.SUCCESS) {
            "Window capture failed for $name with status $result"
        }
        val dir = File(context.filesDir, "listing/$language").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { check(shot.compress(Bitmap.CompressFormat.PNG, 100, it)) }
        shot.recycle()
    }

    @Test fun viewerOnlyHidesPlayerFeaturesEvenWhenServerOffersThem() {
        AppServices.playerFeatures = false
        launch()
        tap("Saved")
        node("dismiss").assertDoesNotExist()
        tap("settings")
        node("account").assertDoesNotExist()
        node("version").performScrollTo().assertIsDisplayed()
        tap("back")
        tap("Discover")
        favorite()
        node("proposals").assertDoesNotExist()
        node("court").assertIsDisplayed()
        tap("my-group")
        await("standing-1")
        Assert.assertFalse(demo.signedIn)
    }

    @Test fun storeListing() {
        AppServices.playerFeatures = false
        launch()
        favorite()
        capture("01-team")
        tap("my-group")
        await("standing-1")
        capture("02-groups")
        tap("Playoffs")
        await("focused-13")
        capture("03-playoffs")
        tap("back"); await("court")
        tap("back"); tap("settings"); tap("Dark"); tap("back")
        tap("cup-1"); await("court")
        tap("my-games"); await("follow-team")
        capture("04-matches-dark")
    }
}
