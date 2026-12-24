@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package re.turnie

import androidx.compose.animation.AnimatedContent
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items as gridItems
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource as s
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import java.time.Instant
import java.util.Locale
import kotlin.math.max

@Composable fun TournamentScreen(store: CompanionStore, wide: Boolean) {
    val cup = store.data
    if (cup == null) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            store.error?.let { Notice(s(it), store::refresh) } ?: CircularProgressIndicator()
        }
        return
    }
    val sections = buildList {
        add(Section.Overview)
        if (cup.groups.isNotEmpty()) add(Section.Groups)
        if (cup.bracket.isNotEmpty()) add(Section.Playoffs)
    }
    val active = store.section.takeIf { it in sections } ?: Section.Overview
    Column {
        if (store.page == Page.Tournament && sections.size > 1) {
            PrimaryTabRow(selectedTabIndex = sections.indexOf(active)) {
                sections.forEach { part ->
                    Tab(active == part, { store.show(part) }, Modifier.testTag(part.name), text = {
                        Text(s(when (part) {
                            Section.Overview -> R.string.section_overview
                            Section.Groups -> R.string.section_groups
                            Section.Playoffs -> R.string.section_playoffs
                        }), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    })
                }
            }
        }
        store.error?.let { Notice(s(R.string.offline, s(it)), store::refresh) }
        PullToRefreshBox(store.busy && store.updated == 0L, store::refresh, Modifier.fillMaxSize()) {
            when (store.page) {
                Page.Teams -> Teams(store, cup)
                Page.Team -> Schedule(store, cup, store.team, wide)
                Page.Schedule -> Schedule(store, cup, null, wide)
                else -> when (active) {
                    Section.Overview -> Overview(store, cup, wide)
                    Section.Groups -> Groups(store, cup, wide)
                    Section.Playoffs -> Bracket(store, cup, wide)
                }
            }
        }
    }
}

@Composable private fun stageTitle(game: Game): String = when {
    game.third -> s(R.string.stage_third)
    game.level == -1 -> s(R.string.stage_groups)
    game.level < -1 -> s(R.string.stage_intermediate)
    game.level == 0 -> s(R.string.stage_final)
    game.level == 1 -> s(R.string.stage_semi)
    game.level == 2 -> s(R.string.stage_quarter)
    game.level == 3 -> s(R.string.stage_last16)
    game.level == 4 -> s(R.string.stage_last32)
    else -> s(R.string.stage_knockout, 1L shl (game.level + 1).coerceAtMost(60))
}

@Composable private fun GameCard(game: Game, favorite: Int?, modifier: Modifier = Modifier,
                                 action: (() -> Unit)? = null) {
    val status = when (game.state) {
        "in_progress" -> R.string.status_live
        "finished" -> R.string.status_finished
        "not_started" -> R.string.status_scheduled
        "single_team" -> R.string.status_bye
        "undecided" -> R.string.status_draw
        else -> R.string.status_pending
    }
    Panel(if (action != null) modifier.clickable(onClick = action) else modifier) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(if (game.live) "●  " + s(status) else s(status),
                color = if (game.live) colors.tertiary else colors.onSurfaceVariant,
                style = type.labelLarge, fontWeight = FontWeight.Bold)
            Text(listOfNotNull(if (game.decider) s(R.string.match_decider) else null, game.court)
                .joinToString("  ·  "), Modifier.weight(1f), style = type.labelMedium, color = colors.onSurfaceVariant)
            if (action != null) Icon(Icons.AutoMirrored.Filled.ArrowForward, null, Modifier.size(18.dp), tint = colors.primary)
        }
        game.scores.forEach { score ->
            val selected = favorite != null && score.team?.id == favorite
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (selected) Icon(Icons.Default.Star, s(R.string.favorite_label), Modifier.size(20.dp), tint = colors.primary)
                Text(score.team?.name ?: s(R.string.team_pending), Modifier.weight(1f).padding(horizontal = 4.dp),
                    fontWeight = if (selected || score.team != null && score.team == game.winner) FontWeight.Bold else FontWeight.Medium,
                    color = if (selected) colors.primary else colors.onSurface)
                Text(game.points(score), style = type.titleLarge, fontWeight = FontWeight.Bold)
            }
        }
        if (game.scores.size < 2) Caption(s(if (game.state == "single_team") R.string.match_bye else R.string.match_opponent_pending))
        game.notes?.let { Caption(it) }
        shortDate(game.time)?.let { Caption(it) }
    }
}

@Composable private fun Favorite(store: CompanionStore, cup: Tournament) {
    val team = store.favorite
    val game = team?.let { cup.next(it.id) }
    val group = cup.ownGroup(team?.id)
    val standing = group?.rows?.find { it.team.id == team?.id }
    BrandPanel {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Default.Star, null, Modifier.size(19.dp), tint = gold)
            Text(s(R.string.favorite_title), Modifier.weight(1f).padding(start = 7.dp), style = type.labelLarge, color = gold)
            if (team != null) TextButton({ store.go(Page.Teams) }, Modifier.testTag("choose"),
                colors = ButtonDefaults.textButtonColors(contentColor = Color.White)) { Text(s(R.string.team_change)) }
        }
        if (team == null) {
            Text(s(R.string.favorite_hint), style = type.titleLarge)
            FilledTonalButton({ store.go(Page.Teams) }, Modifier.testTag("choose")) { Text(s(R.string.favorite_choose)) }
        } else {
            Text(team.name, style = type.headlineMedium, fontWeight = FontWeight.Bold)
            if (game != null) {
                val opponent = game.scores.firstOrNull { it.team?.id != team.id }?.team?.name ?: s(R.string.team_pending)
                Text(s(if (game.live) R.string.match_now else R.string.match_next) + "  ·  " + opponent)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Surface(color = gold, contentColor = Color(0xFF102445), shape = RoundedCornerShape(14.dp)) {
                        Text(game.court ?: s(R.string.team_court_pending), Modifier.padding(horizontal = 14.dp, vertical = 10.dp)
                            .testTag("court"), style = type.titleMedium, fontWeight = FontWeight.Bold)
                    }
                    if (game.live) Text(game.scores.sortedByDescending { it.team?.id == team.id }.joinToString(" : ") { game.points(it) },
                        style = type.headlineMedium, fontWeight = FontWeight.Bold)
                }
            } else Text(s(if (standing?.needsDecider == true) R.string.group_needed else R.string.match_no_next))
            if (group != null) {
                Surface({ store.show(Section.Groups, group.id) }, Modifier.fillMaxWidth().testTag("my-group"),
                    shape = RoundedCornerShape(14.dp), color = Color.White.copy(alpha = .14f), contentColor = Color.White) {
                    Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(listOfNotNull(s(R.string.group_number, group.number), standing?.let { s(R.string.rank, it.rank) },
                            standing?.let { s(R.string.standings_points, it.points) }).joinToString("  ·  "), Modifier.weight(1f))
                        Icon(Icons.AutoMirrored.Filled.ArrowForward, s(R.string.team_standings))
                    }
                }
            }
            TextButton({ store.showTeam(team) }, Modifier.testTag("my-games"),
                colors = ButtonDefaults.textButtonColors(contentColor = Color.White)) { Text(s(R.string.team_all_matches)) }
        }
    }
}

@Composable private fun Overview(store: CompanionStore, cup: Tournament, wide: Boolean) {
    val web = LocalUriHandler.current
    val primary: @Composable () -> Unit = {
        Favorite(store, cup)
        if (cup.proposals) FilledTonalButton({ store.go(Page.Proposals) },
            Modifier.fillMaxWidth().heightIn(min = 52.dp).testTag("proposals")) { Text(s(R.string.proposal_title)) }
        Timer(cup)
    }
    val info: @Composable () -> Unit = {
        val final = cup.bracket.firstOrNull { it.level == 0 && !it.third && it.state == "finished" }
        val winner = final?.winner
        if (final != null && winner != null && cup.games.none { it.live && it.level < 0 }) {
            Panel(Modifier.clickable { store.show(Section.Playoffs, final.id) }) {
                Caption(s(R.string.playoff_winner))
                Text("★  " + winner.name, style = type.titleLarge, color = colors.primary)
            }
        }
        Panel {
            Heading(s(R.string.tournament_info))
            cup.info.location?.let { Caption(it) }
            shortDate(cup.info.start)?.let { Caption(it) }
            cup.description?.let { Text(it) }
            Caption(s(R.string.updated, updatedDate(store.updated)))
            TextButton({ web.openUri("https://${store.server.web}/t/${cup.info.id}") }) { Text(s(R.string.link_browser)) }
        }
    }
    val games: @Composable () -> Unit = {
        LazyColumn(contentPadding = margins, verticalArrangement = gaps) {
            if (!wide) item { Column(verticalArrangement = gaps) { primary() } }
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(s(R.string.matches_live), Modifier.weight(1f), style = type.titleMedium, fontWeight = FontWeight.Bold)
                    TextButton({ store.go(Page.Schedule) }, Modifier.testTag("schedule")) { Text(s(R.string.all_games)) }
                }
            }
            val live = cup.games.filter { it.live }
            if (live.isEmpty()) item { Caption(s(R.string.no_live)) }
            items(live, key = { it.id }) { GameCard(it, store.favorite?.id) }
            if (!wide) item { Column(verticalArrangement = gaps) { info() } }
        }
    }
    if (wide) Row {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(margins), verticalArrangement = gaps) { primary(); info() }
        Box(Modifier.weight(1f)) { games() }
    } else games()
}

@Composable private fun Timer(cup: Tournament) {
    val end = remember(cup.timer) { runCatching { Instant.parse(cup.timer).epochSecond }.getOrNull() } ?: return
    var now by remember { mutableLongStateOf(Instant.now().epochSecond) }
    LaunchedEffect(end) { while (true) { now = Instant.now().epochSecond; delay(1000) } }
    val seconds = max(0, if (cup.countUp) now - end else end - now)
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Caption(cup.reason ?: s(R.string.timer_title), Modifier.weight(1f))
        Text(String.format(Locale.ROOT, "%02d:%02d", seconds / 60, seconds % 60), style = type.headlineSmall)
    }
}

@Composable private fun Teams(store: CompanionStore, cup: Tournament) {
    var query by rememberSaveable { mutableStateOf("") }
    Column(Modifier.padding(horizontal = 16.dp)) {
        OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth(), singleLine = true,
            label = { Text(s(R.string.team_search)) }, shape = RoundedCornerShape(20.dp))
        LazyColumn {
            items(cup.teams.filter { it.name.contains(query, true) }.sortedBy { it.name.lowercase() }, key = { it.id }) { team ->
                ListItem(modifier = Modifier.clickable { store.showTeam(team) }.testTag("team-${team.id}"),
                    headlineContent = { Text(team.name) }, trailingContent = {
                        val selected = team.id == store.favorite?.id
                        IconButton({ store.follow(if (selected) null else team) }, Modifier.testTag("follow-${team.id}")) {
                            Icon(if (selected) Icons.Default.Star else Icons.Default.Add,
                                s(if (selected) R.string.favorite_remove else R.string.team_follow), tint = colors.primary)
                        }
                    })
            }
        }
    }
}

@Composable private fun Schedule(store: CompanionStore, cup: Tournament, team: Team?, wide: Boolean) {
    val games = if (team == null) cup.games else cup.games.filter { it.involves(team.id) }
    val pools = remember(cup.groups) {
        cup.groups.flatMap { group -> group.games.map { it.id to group } }.toMap()
    }
    LazyVerticalGrid(columns = GridCells.Fixed(if (wide) 2 else 1), contentPadding = margins,
        verticalArrangement = gaps, horizontalArrangement = gaps) {
        if (team != null) item(span = { GridItemSpan(maxLineSpan) }) {
            val selected = store.favorite?.id == team.id
            FilledTonalButton({ store.follow(if (selected) null else team) }, Modifier.testTag("follow-team")) {
                Text(s(if (selected) R.string.favorite_remove else R.string.team_follow))
            }
        }
        if (games.isEmpty()) item { Caption(s(R.string.matches_empty)) }
        gridItems(games, key = { it.id }) { game ->
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                val group = pools[game.id]
                val open: (() -> Unit)? = when {
                    game.level >= 0 -> { { store.show(Section.Playoffs, game.id) } }
                    group != null -> { { store.show(Section.Groups, group.id) } }
                    else -> null
                }
                Heading(if (group == null) stageTitle(game) else s(R.string.stage_pool, stageTitle(game), s(R.string.group_number, group.number)))
                GameCard(game, store.favorite?.id, action = open)
            }
        }
    }
}

@Composable private fun Groups(store: CompanionStore, cup: Tournament, wide: Boolean) {
    val mine = cup.ownGroup(store.favorite?.id)
    val group = cup.groups.find { it.id == store.groupId } ?: mine ?: cup.groups.first()
    val current = cup.groups.indexOf(group)
    var choose by remember { mutableStateOf(false) }
    val table: @Composable () -> Unit = {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton({ store.groupId = cup.groups[current-1].id }, enabled = current > 0) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, s(R.string.nav_previous))
            }
            FilledTonalButton({ choose = true }, Modifier.weight(1f).testTag("choose-group")) {
                Text(s(R.string.group_number, group.number))
                Icon(Icons.Default.ArrowDropDown, s(R.string.group_choose))
            }
            IconButton({ store.groupId = cup.groups[current+1].id }, enabled = current < cup.groups.lastIndex) {
                Icon(Icons.AutoMirrored.Filled.ArrowForward, s(R.string.nav_next))
            }
        }
        if (mine != null && mine != group) TextButton({ store.groupId = mine.id }) { Text(s(R.string.group_mine)) }
        Panel {
            Heading(s(R.string.section_standings))
            Row {
                Caption(s(R.string.team_table), Modifier.weight(1f))
                Caption(s(R.string.goal_diff), Modifier.width(55.dp))
                Caption(s(R.string.points_short), Modifier.width(38.dp))
            }
            group.rows.forEach { row ->
                val selected = row.team.id == store.favorite?.id
                Surface({ store.showTeam(row.team) }, Modifier.fillMaxWidth().testTag("standing-${row.team.id}"),
                    shape = RoundedCornerShape(14.dp), color = if (selected) colors.primaryContainer else Color.Transparent) {
                    Row(Modifier.heightIn(min = 52.dp).padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(row.rank.toString(), Modifier.width(28.dp), fontWeight = FontWeight.Bold)
                        Column(Modifier.weight(1f)) {
                            Text((if (selected) "★ " else "") + row.team.name, fontWeight = FontWeight.SemiBold)
                            Caption("${row.scored} : ${row.conceded}")
                            if (row.needsDecider) {
                                Caption(row.comparedWith?.let { s(R.string.group_against, it) } ?: s(R.string.group_needed))
                            } else if (row.settledByDecider) Caption(s(R.string.group_resolved))
                        }
                        Text(String.format(Locale.getDefault(), "%+d", row.difference), Modifier.width(55.dp))
                        Text(row.points.toString(), Modifier.width(32.dp), style = type.titleMedium, fontWeight = FontWeight.Bold)
                    }
                }
            }
            val regular = group.games.filterNot { it.decider }
            Caption(androidx.compose.ui.res.pluralStringResource(R.plurals.group_progress, regular.size,
                regular.count { it.state == "finished" }, regular.size))
        }
    }
    val matches: @Composable () -> Unit = {
        LazyColumn(contentPadding = margins, verticalArrangement = gaps) {
            if (!wide) item { Column(verticalArrangement = gaps) { table() } }
            val deciders = group.games.filter { it.decider }
            if (deciders.isNotEmpty()) item { Heading(s(R.string.group_deciders)) }
            items(deciders, key = { it.id }) { GameCard(it, store.favorite?.id) }
            val advancing = group.rows.mapNotNull { row ->
                cup.bracket.firstOrNull { it.involves(row.team.id) }?.let { row.team to it }
            }
            if (advancing.isNotEmpty()) item {
                Panel {
                    Heading(s(R.string.group_next))
                    advancing.forEach { (team, first) ->
                        TextButton({ store.show(Section.Playoffs, first.id) },
                            Modifier.fillMaxWidth().testTag("advance-${team.id}")) {
                            Text(team.name, Modifier.weight(1f))
                            Text(stageTitle(first))
                            Icon(Icons.AutoMirrored.Filled.ArrowForward, s(R.string.playoff_open))
                        }
                    }
                }
            }
            val games = group.games.filterNot { it.decider }
            if (games.isNotEmpty()) item { Heading(s(R.string.group_games)) }
            items(games, key = { it.id }) { GameCard(it, store.favorite?.id) }
        }
    }
    key(group.id) {
        if (wide) Row {
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(margins), verticalArrangement = gaps) { table() }
            Box(Modifier.weight(1f)) { matches() }
        } else matches()
    }
    if (choose) {
        var query by rememberSaveable { mutableStateOf("") }
        ModalBottomSheet({ choose = false }) {
            Column(Modifier.fillMaxWidth().padding(16.dp).imePadding()) {
                OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().testTag("group-search"),
                    label = { Text(s(R.string.group_search)) }, singleLine = true)
                LazyColumn {
                    items(cup.groups.filter { it.number.toString().contains(query) ||
                        it.rows.any { row -> row.team.name.contains(query, true) } }) { entry ->
                        ListItem(headlineContent = { Text(s(R.string.group_number, entry.number)) },
                            supportingContent = { Text(entry.rows.joinToString(" · ") { it.team.name }, maxLines = 2,
                                overflow = TextOverflow.Ellipsis) },
                            modifier = Modifier.testTag("group-${entry.id}").clickable { store.groupId = entry.id; choose = false })
                    }
                }
            }
        }
    }
}

@Composable private fun Bracket(store: CompanionStore, cup: Tournament, wide: Boolean) {
    val current = cup.bracket.firstOrNull { it.id == store.gameId } ?: cup.initialGame(store.favorite?.id) ?: return
    val focused: @Composable () -> Unit = {
        AnimatedContent(current, label = "playoff") { game ->
            Column(verticalArrangement = gaps) {
                val peers = cup.bracket.filter { it.level == game.level }
                val index = peers.indexOfFirst { it.id == game.id }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconButton({ store.gameId = peers[index - 1].id }, enabled = index > 0) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, s(R.string.nav_previous))
                    }
                    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                        Heading(stageTitle(game))
                        if (game.level > 0) Caption(s(R.string.match_number, game.position + 1))
                    }
                    IconButton({ store.gameId = peers[index + 1].id }, enabled = index in 0 until peers.lastIndex) {
                        Icon(Icons.AutoMirrored.Filled.ArrowForward, s(R.string.nav_next))
                    }
                }
                GameCard(game, store.favorite?.id, Modifier.testTag("focused-${game.id}"))
                val feeders = cup.feeders(game)
                if (feeders.isNotEmpty()) {
                    Text(stageTitle(feeders.first()), style = type.labelLarge, color = colors.primary)
                    feeders.forEach { Branch(it, store) }
                }
                if (feeders.isEmpty()) game.scores.forEach { score ->
                    val team = score.team
                    val group = cup.ownGroup(team?.id)
                    if (group != null && team != null) {
                        TextButton({ store.show(Section.Groups, group.id) }, Modifier.testTag("origin-${team.id}")) {
                            Text(s(R.string.group_number, group.number) + "  ·  " + team.name)
                        }
                    }
                }
                cup.destinations(game).forEach {
                    Caption(s(if (it.third) R.string.playoff_loss else R.string.playoff_win))
                    Branch(it, store)
                }
                val favorite = store.favorite
                if (favorite != null && cup.bracket.any { it.involves(favorite.id) }) {
                    FilledTonalButton({ store.showTeam(favorite) }, Modifier.testTag("playoff-path")) {
                        Icon(Icons.Default.Star, null)
                        Spacer(Modifier.width(8.dp))
                        Text(s(R.string.playoff_path))
                    }
                }
            }
        }
    }
    val rounds: @Composable () -> Unit = {
        val visible = (cup.feeders(current) + cup.destinations(current) + current).map { it.id }.toSet()
        val others = if (wide) cup.bracket else cup.bracket.filterNot { it.id in visible }
        LazyColumn(contentPadding = margins, verticalArrangement = gaps) {
            if (!wide) item { focused() }
            if (others.isNotEmpty()) item { Heading(s(R.string.playoff_choose)) }
            others.groupBy { it.level }.values.forEach { games ->
                if (games.first().level > 0) item { Caption(stageTitle(games.first())) }
                items(games) { Branch(it, store, "round") }
            }
        }
    }
    if (wide) Row {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(margins)) { focused() }
        Box(Modifier.weight(1f)) { rounds() }
    } else key(current.id) { rounds() }
}

@Composable private fun Branch(game: Game, store: CompanionStore, prefix: String = "branch") {
    Surface({ store.gameId = game.id }, Modifier.fillMaxWidth().testTag("$prefix-${game.id}"),
        color = if (game.involves(store.favorite?.id)) colors.primaryContainer else colors.surfaceContainerLow,
        shape = RoundedCornerShape(16.dp)) {
        Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                if (game.third || game.level == 0) Text(stageTitle(game), style = type.labelMedium)
                game.scores.forEach { Text(it.team?.name ?: s(R.string.team_pending), style = type.titleSmall) }
                if (game.scores.isEmpty()) Text(s(R.string.team_pending))
            }
            Text(game.scores.joinToString(" : ") { game.points(it) }, style = type.titleMedium, fontWeight = FontWeight.Bold)
            Icon(Icons.AutoMirrored.Filled.ArrowForward, s(R.string.playoff_open), Modifier.padding(start = 10.dp).size(18.dp))
        }
    }
}
