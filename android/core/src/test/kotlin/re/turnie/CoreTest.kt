package re.turnie

import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class CoreTest {
    private fun fixture(name: String) = javaClass.getResource("/$name.json")!!.readText()
    private val tournament = decodeTournament(fixture("tournament"))
    private val match = decodePlayerGame(JSONObject(fixture("proposals")).items("matches").single())

    @Test fun resolvesPublicCodesAndChecksIdentity() {
        val summary = tournament.info.copy(code = "123456")
        assertEquals(1 to "123456", resolve("123456", listOf(summary)))
        assertEquals(123456 to null, resolve("123456", emptyList()))
        assertEquals("abc123", Server.Live.reference(" https://turnie.re/t/ABC123?share=true "))
        assertEquals("99", Server.Beta.reference("https://beta.turnie.re/t/99"))
        for (invalid in listOf("https://evil.com/t/1", "https://beta.turnie.re/t/1", "http://turnie.re/t/1",
            "https://evil@turnie.re/t/1", "1234ff0", "../../42", "https://turnie.re/a/42")) {
            assertThrows(IllegalArgumentException::class.java) { Server.Live.reference(invalid) }
        }
        assertThrows(InvalidResponse::class.java) { verified(fixture("tournament"), 2, null) }
        assertThrows(InvalidResponse::class.java) { verified(fixture("tournament"), 1, "123456") }
        assertThrows(HttpFailure::class.java) { resolve("123abc", emptyList()) }
    }

    @Test fun favoriteCourtStandingsAndDeciderPoints() {
        assertTrue(tournament.next(1)!!.live)
        assertEquals("Feld 1", tournament.next(1)!!.court)
        assertEquals(6, tournament.ownGroup(1)!!.rows.first().points)
        val decider = tournament.games.single { it.decider }
        assertEquals(listOf("2", "1"), decider.scores.map(decider::points))
        val scheduled = tournament.games.first { it.state == "not_started" }
        assertEquals("–", scheduled.points(scheduled.scores.first()))
        assertNull(tournament.next(999))
    }

    @Test fun cachesTeamsWithoutPlayerProfilesAndPreservesDecisions() {
        val data = JSONObject(fixture("tournament")).put("owner_username", "private-owner")
        val rows = data.items("stages").first().items("groups").first().items("group_scores")
        rows[0].getJSONObject("team").put("players", org.json.JSONArray().put("private-player"))
        rows[0].put("ranking_decision", JSONObject().put("needs_decider_match", true)
            .put("compared_with_team_name", "Orion"))
        rows[1].put("ranking_decision", JSONObject().put("resolved_by", "hidden_points"))
        val snapshot = viewerSnapshot(data.toString())
        assertFalse(snapshot.contains("private-"))
        val cup = decodeTournament(snapshot)
        assertEquals(decodeTournament(data.toString()), cup)
        val table = cup.groups.first().rows
        assertTrue(table[0].needsDecider)
        assertEquals("Orion", table[0].comparedWith)
        assertTrue(table[1].settledByDecider)
    }

    @Test fun preservesTiesAndDeduplicatesGames() {
        val data = JSONObject(fixture("tournament"))
        val stage = data.items("stages").first()
        val group = stage.items("groups").first()
        group.items("group_scores")[1].put("position", 1)
        stage.put("matches", group.getJSONArray("matches"))
        val result = decodeTournament(data.toString())
        assertEquals(listOf(1,2,3), result.groups.first().rows.map { it.team.id })
        assertEquals(4, result.games.size)
    }

    @Test fun scheduleLinksUseMatchIdentityEvenWhenTeamsPlayInTwoStages() {
        val group = tournament.groups.first()
        val decider = group.games.single { it.decider }
        val next = group.copy(id = 90, games = listOf(decider.copy(id = 91)))
        val cup = tournament.copy(groups = listOf(group, next))
        assertEquals(group, cup.groupFor(decider.id))
        assertEquals(next, cup.groupFor(91))
        assertNull(cup.groupFor(99))
    }

    @Test fun routesSemisToFinalAndThird() {
        val games = (0..3).map { tournament.games.first().copy(id = it, level = 1 - it / 2, position = it % 2) }
        val cup = tournament.copy(bracket = games)
        assertEquals(games.takeLast(2), cup.destinations(games.first()))
        assertEquals(games.take(2), cup.feeders(games.last()))
        assertEquals(games.first(), cup.initialGame(1))
    }

    @Test fun validatesEntireScoreAndMembership() {
        val input = mapOf(1 to "0", 2 to "1000")
        assertEquals(1000, JSONObject(match.submission(1, input)).getJSONObject("scores").getInt("2"))
        for (invalid in listOf("-1", "1.5", "1001", "٣", "", "+9")) {
            assertThrows(IllegalArgumentException::class.java) { match.submission(1, input + (1 to invalid)) }
        }
        assertThrows(IllegalArgumentException::class.java) { match.submission(2, input) }
        assertThrows(IllegalArgumentException::class.java) { match.submission(1, input - 1) }
        assertThrows(IllegalArgumentException::class.java) { match.copy(locked=true).submission(1, input) }
    }

    private fun withApi(test: (MockWebServer, RailsApi, SessionVault) -> Unit) {
        MockWebServer().use { server ->
            val vault = object : SessionVault { override var session: Session? = null }
            test(server, RailsApi(server.url("/").toString().trimEnd('/'), vault), vault)
        }
    }

    @Test fun rotatesTokenAndSubmitsOnceWithoutEditingOfficialScore() = withApi { server, api, vault ->
        server.enqueue(MockResponse().addHeader("access-token", "one").addHeader("uid", "player")
            .addHeader("client", "test"))
        api.signIn("player", "test")
        assertEquals("/users/sign_in", server.takeRequest().path)
        server.enqueue(MockResponse().setBody(fixture("proposals")).addHeader("access-token", "two"))
        assertEquals(match, api.games(1).single())
        assertEquals("one", server.takeRequest().getHeader("access-token"))
        server.enqueue(MockResponse().setBody(JSONObject(fixture("locked")).items("matches").single().toString()))
        val locked = api.submit(match, 1, mapOf(1 to "7", 2 to "10"))
        val patch = server.takeRequest()
        assertEquals("PATCH", patch.method)
        assertEquals("/matches/1/score_proposal", patch.path)
        assertEquals("two", patch.getHeader("access-token"))
        assertTrue(locked.locked)
        assertEquals(0, locked.official[1])
        assertEquals(7, locked.proposals[2]?.get(1))
        server.enqueue(MockResponse().setResponseCode(401))
        assertThrows(HttpFailure::class.java) { api.games(1) }
        assertNull(vault.session)
    }

    @Test fun publicReadsAreAnonymousAndRedirectsRejected() = withApi { server, api, vault ->
        vault.session = Session("one", "test", "guest")
        server.enqueue(MockResponse().setBody("[]"))
        api.index()
        assertNull(server.takeRequest().getHeader("access-token"))
        server.enqueue(MockResponse().setResponseCode(307).addHeader("Location", server.url("/other")))
        assertThrows(HttpFailure::class.java) { api.games(1) }
        assertEquals(2, server.requestCount)
        server.enqueue(MockResponse().setResponseCode(409).addHeader("access-token", "rotated"))
        assertThrows(HttpFailure::class.java) { api.submit(match, 1, mapOf(1 to "1", 2 to "0")) }
        assertEquals("rotated", vault.session?.token)
        assertEquals(3, server.requestCount)
        server.enqueue(MockResponse().setResponseCode(503))
        assertThrows(HttpFailure::class.java) { api.signOut() }
        assertNull(vault.session)
    }

    @Test fun viewerApiOnlyAllowsAnonymousReads() = withApi { server, api, vault ->
        // Even a delegate with stale authentication must only be used for anonymous reads.
        vault.session = Session("unused", "test", "guest")
        val viewer = ViewerApi(api)
        assertFalse(viewer.signedIn)
        server.enqueue(MockResponse().setBody("[]"))
        assertTrue(viewer.index().isEmpty())
        assertNull(server.takeRequest().getHeader("access-token"))
        server.enqueue(MockResponse().setBody(fixture("tournament")))
        assertEquals(tournament, decodeTournament(viewer.detail(1)))
        assertNull(server.takeRequest().getHeader("access-token"))
        assertThrows(IllegalStateException::class.java) { viewer.signIn("test@example.test", "sample") }
        assertThrows(IllegalStateException::class.java) { viewer.games(1) }
        assertThrows(IllegalStateException::class.java) { viewer.submit(match, 1, mapOf(1 to "1", 2 to "0")) }
        viewer.signOut()
        assertEquals(2, server.requestCount)
    }

    @Test fun optionalPublicIndexAndDetail() {
        if (System.getenv("TURNIERE_LIVE_READ_ONLY") != "1") return
        val api = RailsApi(Server.Live, object : SessionVault { override var session: Session? = null })
        val entry = api.index().first()
        val raw = api.detail(entry.id)
        val event = verified(raw, entry.id, entry.code)
        assertEquals(entry.id, event.info.id)
        assertEquals(event, decodeTournament(viewerSnapshot(raw)))
    }
}
