package re.turnie

import android.os.SystemClock
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource as s
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp

@Composable fun Settings(store: CompanionStore) {
    val nav = LocalNavigation.current
    val web = LocalUriHandler.current
    var switch by remember { mutableStateOf(false) }
    Column(Modifier.widthIn(max = 630.dp).fillMaxWidth().verticalScroll(rememberScrollState()).padding(margins),
        verticalArrangement = gaps) {
        if (store.playerFeatures) Panel {
            Heading(s(R.string.account_title))
            Caption(s(if (store.server == Server.Live) R.string.account_production else R.string.account_beta))
            FilledTonalButton({ store.playerError = null; nav.open(Page.Account) }, Modifier.testTag("account")) {
                Text(s(if (store.signedIn) R.string.account_title else R.string.account_sign_in))
            }
        }
        Panel {
            Heading(s(R.string.settings_appearance))
            Appearance.entries.forEach { mode ->
                val selected = store.appearance == mode
                Row(Modifier.fillMaxWidth().testTag(mode.name).clickable { store.setMode(mode) }.heightIn(min = 48.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    RadioButton(selected, null)
                    Spacer(Modifier.width(14.dp))
                    Text(s(when (mode) {
                        Appearance.System -> R.string.theme_system
                        Appearance.Dark -> R.string.theme_dark
                        Appearance.Light -> R.string.theme_light
                    }))
                }
            }
        }
        Panel {
            Heading(s(R.string.settings_about))
            Caption(s(R.string.settings_local))
            Caption(s(R.string.settings_refresh))
            listOf(R.string.link_support to "support", R.string.link_privacy to "app-privacy",
                R.string.link_legal to "imprint").forEach { (label, path) ->
                TextButton({ web.openUri("https://turnie.re/$path") }) { Text(s(label)) }
            }
            val gesture = if (BuildConfig.DEBUG) Modifier.pointerInput(Unit) {
                var count = 0
                var last = 0L
                detectTapGestures(onTap = {
                    val now = SystemClock.uptimeMillis()
                    count = if (now - last < 500) count + 1 else 1
                    if (count == 3) { switch = true; count = 0 }
                    last = now
                })
            } else Modifier
            Caption(s(R.string.version, "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})"),
                gesture.testTag("version").padding(vertical = 12.dp))
        }
    }
    if (BuildConfig.DEBUG && switch) {
        AlertDialog(onDismissRequest = { switch = false }, title = { Text(s(R.string.server_title)) },
            text = { Text(s(R.string.server_hint)) }, confirmButton = {
                Button({ switch = false; store.toggleBeta() }, Modifier.testTag("server-switch"), enabled = !store.playerBusy) {
                    Text(s(if (store.server == Server.Live) R.string.server_beta else R.string.server_restore))
                }
            }, dismissButton = { TextButton({ switch = false }) { Text(s(R.string.action_cancel)) } })
    }
}

@Composable fun Account(store: CompanionStore, onSignedIn: () -> Unit) {
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    Column(Modifier.widthIn(max = 620.dp).verticalScroll(rememberScrollState()).padding(margins),
        verticalArrangement = gaps) {
        Panel {
            Caption(s(if (store.server == Server.Live) R.string.account_production else R.string.account_beta))
            store.playerError?.let { Text(s(it), color = colors.error) }
            if (store.signedIn) {
                Heading(s(R.string.account_signed_in))
                Button(store::signOut, Modifier.testTag("logout"), enabled = !store.playerBusy) {
                    Text(s(R.string.account_sign_out))
                }
            } else {
                Text(s(R.string.account_existing))
                OutlinedTextField(email, { email = it }, Modifier.fillMaxWidth().testTag("email"),
                    singleLine = true, label = { Text(s(R.string.account_email)) },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email))
                OutlinedTextField(password, { password = it }, Modifier.fillMaxWidth().testTag("password"),
                    singleLine = true, label = { Text(s(R.string.account_password)) },
                    visualTransformation = PasswordVisualTransformation(),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password))
                Button({ store.signIn(email, password, onSignedIn); password = "" }, Modifier.fillMaxWidth().testTag("login"),
                    enabled = !store.playerBusy && email.isNotBlank() && password.isNotEmpty()) {
                    Text(s(R.string.account_sign_in))
                }
            }
            if (store.playerBusy) LinearProgressIndicator(Modifier.fillMaxWidth())
        }
    }
}

@Composable fun Proposals(store: CompanionStore) {
    val nav = LocalNavigation.current
    LazyColumn(contentPadding = margins, verticalArrangement = gaps) {
        item { Caption(s(R.string.proposal_explanation)) }
        store.playerError?.let { item { Notice(s(it)) } }
        if (!store.signedIn) item {
            Button({ store.playerError = null; nav.open(Page.Account) }, Modifier.testTag("sign-in")) { Text(s(R.string.account_sign_in)) }
        } else {
            item {
                TextButton(store::loadScores, enabled = !store.playerBusy) { Text(s(R.string.label_refresh)) }
                if (store.playerBusy) LinearProgressIndicator(Modifier.fillMaxWidth())
                if (store.playerGames?.isEmpty() == true) Caption(s(R.string.proposal_empty))
            }
            items(store.playerGames.orEmpty(), key = { it.id }) { game ->
                ProposalCard(store, game)
            }
        }
    }
}

@Composable private fun ProposalCard(store: CompanionStore, game: PlayerGame) {
    fun values(points: Map<Int, Int?>) = game.teams.joinToString(" : ") { points[it.id]?.toString() ?: "–" }
    val eligible = game.teams.filter { it.id in game.eligible }
    val official = store.data?.games?.find { it.id == game.id }
    Panel {
        Heading(game.teams.joinToString(" · ") { it.name })
        official?.court?.let { Caption(it) }
        if (official?.decider == true) Caption(s(R.string.match_decider))
        Caption(s(R.string.proposal_official))
        Text(values(game.official), Modifier.testTag("official-${game.id}"), style = type.headlineMedium,
            fontWeight = FontWeight.Bold)
        game.teams.forEach { team ->
            val proposal = game.proposals[team.id]
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Caption(s(R.string.proposal_from, team.name), Modifier.weight(1f))
                Text(if (proposal == null) s(R.string.proposal_pending) else values(proposal), style = type.titleSmall)
            }
        }
        when {
            game.locked -> Text(s(R.string.proposal_locked), Modifier.testTag("locked-${game.id}"), color = colors.tertiary)
            !game.accepting || eligible.isEmpty() || game.teams.size != 2 -> Caption(s(R.string.proposal_closed))
            else -> {
                var team by remember(game.id, game.eligible) { mutableIntStateOf(eligible.first().id) }
                Caption(s(R.string.proposal_team))
                eligible.forEach { option ->
                    FilterChip(team == option.id, { team = option.id }, label = { Text(option.name) })
                }
                var drafts by remember(game.id, game.revision, team) {
                    mutableStateOf(game.proposals[team].orEmpty().mapValues { it.value?.toString().orEmpty() })
                }
                game.teams.forEach { side ->
                    OutlinedTextField(drafts[side.id].orEmpty(), {
                        if (it.length <= 4 && it.all { c -> c in '0'..'9' }) drafts = drafts + (side.id to it)
                    }, Modifier.fillMaxWidth().testTag("score-${side.id}"), singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        label = { Text(s(R.string.proposal_points_for, side.name)) })
                }
                val valid = game.teams.all { drafts[it.id]?.toIntOrNull() in 0..1000 }
                if (!valid && drafts.size == 2) Caption(s(R.string.proposal_invalid))
                Button({ store.submit(game, team, drafts) }, Modifier.fillMaxWidth().testTag("submit-${game.id}"),
                    enabled = valid && !store.playerBusy) { Text(s(R.string.proposal_submit)) }
            }
        }
    }
}
