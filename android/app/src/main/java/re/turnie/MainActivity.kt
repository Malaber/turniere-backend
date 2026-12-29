@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package re.turnie

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.navigation.compose.rememberNavController
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.core.view.WindowCompat
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource as s
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import java.time.OffsetDateTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.ZoneId
import java.text.DateFormat

class MainActivity : ComponentActivity() {
    private val store by viewModels<CompanionStore>()
    override fun attachBaseContext(base: android.content.Context) {
        super.attachBaseContext(AppServices.localized(base))
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { Turniere(store, window) }
    }
}

private val light = lightColorScheme(
    primary = Color(0xFF154FAD), onPrimary = Color.White, primaryContainer = Color(0xFFDCE8FF),
    onPrimaryContainer = Color(0xFF092958), secondaryContainer = Color(0xFFDCE8FF),
    onSecondaryContainer = Color(0xFF0F428D), secondary = Color(0xFF485F83),
    tertiary = Color(0xFF006C50), surface = Color(0xFFF6F8FD), background = Color(0xFFF6F8FD),
    surfaceContainer = Color(0xFFEBF0FA), surfaceContainerLow = Color.White,
    surfaceContainerHigh = Color(0xFFE6ECF7), surfaceContainerHighest = Color(0xFFDFE7F5),
    onSurface = Color(0xFF102445), onSurfaceVariant = Color(0xFF4A5C75), outlineVariant = Color(0xFFD5DFEF)
)
private val dark = darkColorScheme(
    primary = Color(0xFFA8C8FF), onPrimary = Color(0xFF062C62), primaryContainer = Color(0xFF193D70),
    onPrimaryContainer = Color(0xFFDBE9FF), secondaryContainer = Color(0xFF1F4071),
    onSecondaryContainer = Color(0xFFDFEBFF), secondary = Color(0xFFB6CAE8),
    tertiary = Color(0xFF7EE3BA), surface = Color(0xFF0C1422), background = Color(0xFF0C1422),
    surfaceContainer = Color(0xFF142237), surfaceContainerLow = Color(0xFF16263D),
    surfaceContainerHigh = Color(0xFF1D314E), surfaceContainerHighest = Color(0xFF213855),
    onSurface = Color(0xFFE3EDFF), onSurfaceVariant = Color(0xFFB5C6E0), outlineVariant = Color(0xFF344966)
)
val colors @Composable get() = MaterialTheme.colorScheme
val type @Composable get() = MaterialTheme.typography
val gold = Color(0xFFFFD570)

@Composable fun Turniere(store: CompanionStore, window: android.view.Window) {
    val night = when (store.appearance) {
        Appearance.System -> isSystemInDarkTheme()
        Appearance.Light -> false
        Appearance.Dark -> true
    }
    val view = LocalView.current
    SideEffect {
        WindowCompat.getInsetsController(window, view).apply {
            isAppearanceLightStatusBars = !night
            isAppearanceLightNavigationBars = !night
        }
    }
    MaterialTheme(colorScheme = if (night) dark else light) {
        key(store.server) {
            val controller = rememberNavController()
            BoxWithConstraints(Modifier.fillMaxSize()) {
                CompanionNavHost(controller, store, wide = maxWidth >= 720.dp)
            }
        }
    }
}

@Composable
fun Destination(store: CompanionStore, page: Page, id: Int?, wide: Boolean, onSignedIn: () -> Unit) {
    val owner = LocalLifecycleOwner.current
    val team = if (page == Page.Team) store.data?.teams?.find { it.id == id } else null
    LaunchedEffect(owner, store.signedIn) {
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            // Wait for Back to finish. A cancelled gesture still needs the tournament.
            if (page.root) store.leaveTournament()
            if (page in listOf(Page.Tournament, Page.Groups, Page.Playoffs, Page.Team, Page.Schedule, Page.Proposals)) {
                // Opening a tournament already starts a request. Keep its refresh
                // cadence when moving between sections.
                val age = System.currentTimeMillis() - store.updated
                val wait = if (store.updated == 0L || store.error != null) 20_000L
                    else (20_000L - age).coerceIn(0L, 20_000L)
                if (store.playerFeatures && page == Page.Proposals && store.signedIn && wait > 0) store.loadScores()
                delay(wait)
                while (true) {
                    store.refresh()
                    if (store.playerFeatures && page == Page.Proposals && store.signedIn) store.loadScores()
                    delay(20_000)
                }
            }
        }
    }
    Row {
        if (wide && page.root) NavigationRail(Modifier.fillMaxHeight().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Start))) {
            NavigationItems(page, null)
        }
        Scaffold(
            topBar = { AppBar(store, page, team) },
            bottomBar = {
                if (page.root && !wide) NavigationBar { NavigationItems(page, this) }
            }
        ) { insets ->
            Column(Modifier.fillMaxSize().padding(insets).consumeWindowInsets(insets).imePadding(),
                horizontalAlignment = Alignment.CenterHorizontally) {
                if (store.server == Server.Beta) Notice(s(R.string.account_beta))
                store.storageError?.let { Notice(s(it)) }
                Box(Modifier.widthIn(max = if (wide) 1120.dp else 680.dp).fillMaxSize()) {
                    when (page) {
                        Page.Saved, Page.Discover -> Home(store, wide, page)
                        Page.Settings -> Settings(store)
                        Page.Account -> Account(store, onSignedIn)
                        Page.Proposals -> Proposals(store)
                        else -> TournamentScreen(store, wide, page, id, team)
                    }
                }
            }
        }
    }
}

@Composable private fun NavigationItems(selected: Page, bar: RowScope?) {
    val nav = LocalNavigation.current
    listOf(Page.Discover, Page.Saved).forEach { page ->
        val discover = page == Page.Discover
        val label = s(if (discover) R.string.tab_discover else R.string.tab_saved)
        val icon: @Composable () -> Unit = {
            Icon(if (discover) Icons.Default.Search else Icons.Default.Star, null)
        }
        val text: @Composable () -> Unit = { Text(label, maxLines = 2, overflow = TextOverflow.Ellipsis) }
        val click = { if (selected != page) nav.home(page) }
        val modifier = Modifier.testTag(page.name)
        if (bar == null) NavigationRailItem(selected == page, click, icon, modifier, label = text)
        else bar.NavigationBarItem(selected == page, click, icon, modifier, label = text)
    }
}

@Composable private fun AppBar(store: CompanionStore, page: Page, team: Team?) {
    val nav = LocalNavigation.current
    val context = LocalContext.current
    val title = when (page) {
        Page.Discover -> s(R.string.app_name)
        Page.Saved -> s(R.string.tab_saved)
        Page.Account -> s(R.string.account_title)
        Page.Settings -> s(R.string.settings_title)
        Page.Proposals -> s(R.string.proposal_title)
        Page.Choose -> s(R.string.favorite_choose)
        Page.Teams -> s(R.string.team_browse)
        Page.Schedule -> s(R.string.all_games)
        Page.Team -> team?.name ?: s(R.string.team_browse)
        Page.Tournament, Page.Groups, Page.Playoffs -> store.data?.info?.name ?: s(R.string.tournament_title)
    }
    TopAppBar(
        title = { Text(title, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis) },
        navigationIcon = {
            if (!page.root) IconButton(onClick = nav::back, modifier = Modifier.testTag("back")) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, s(R.string.nav_back))
            }
        },
        actions = {
            if (page in listOf(Page.Tournament, Page.Groups, Page.Playoffs) && store.data != null) {
                IconButton({ nav.open(Page.Teams) }, Modifier.testTag("teams")) {
                    Icon(Icons.Default.Search, s(R.string.team_search))
                }
                IconButton({
                    val link = "https://${store.server.web}/t/${store.data?.info?.id}"
                    context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND)
                        .setType("text/plain").putExtra(Intent.EXTRA_TEXT, link), null))
                }) { Icon(Icons.Default.Share, s(R.string.share)) }
            } else if (page.root) {
                IconButton({ nav.open(Page.Settings) }, Modifier.testTag("settings")) {
                    Icon(Icons.Default.Settings, s(R.string.settings_title))
                }
            }
        }
    )
}

@Composable fun Notice(text: String, retry: (() -> Unit)? = null) {
    Surface(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
        shape = RoundedCornerShape(14.dp), color = colors.secondaryContainer) {
        Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(text, Modifier.weight(1f), style = type.bodyMedium)
            if (retry != null) TextButton(retry) { Text(s(R.string.action_retry)) }
        }
    }
}

@Composable fun Panel(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Surface(modifier.fillMaxWidth(), shape = RoundedCornerShape(22.dp), color = colors.surfaceContainerLow) {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp), content = content)
    }
}

@Composable fun Heading(text: String) {
    Text(text, style = type.titleMedium, fontWeight = FontWeight.Bold, color = colors.onSurface,
        modifier = Modifier.padding(top = 6.dp))
}

@Composable fun Caption(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier, style = type.bodyMedium, color = colors.onSurfaceVariant)
}

@Composable fun BrandPanel(content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp))
        .background(Brush.linearGradient(listOf(Color(0xFF155CC8), Color(0xFF0B357E), Color(0xFF071F4B))))
        .padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        CompositionLocalProvider(LocalContentColor provides Color.White) { content() }
    }
}

@Composable fun updatedDate(time: Long): String {
    val locale = LocalConfiguration.current.locales[0]
    return DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.SHORT, locale).format(java.util.Date(time))
}

@Composable fun shortDate(value: String?): String? {
    val locale = LocalConfiguration.current.locales[0]
    return runCatching {
        OffsetDateTime.parse(value).atZoneSameInstant(ZoneId.systemDefault())
            .format(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT).withLocale(locale))
    }.getOrNull()
}

val margins = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 28.dp)
val gaps = Arrangement.spacedBy(12.dp)

@Composable private fun Home(store: CompanionStore, wide: Boolean, page: Page) {
    val nav = LocalNavigation.current
    val discover = page == Page.Discover
    var search by rememberSaveable { mutableStateOf("") }
    var code by rememberSaveable { mutableStateOf("") }
    var remove by remember { mutableStateOf<Int?>(null) }
    val open = { if (store.open(code)) nav.open(Page.Tournament) }
    val rows = if (discover) store.index.filter { it.name.contains(search,true) ||
        it.code.contains(search,true) || it.location?.contains(search,true) == true } else emptyList()
    val intro: @Composable () -> Unit = {
        if (discover) {
            BrandPanel {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(s(R.string.home_title), Modifier.weight(1f), style = type.headlineSmall,
                        fontWeight = FontWeight.Bold, lineHeight = 29.sp)
                    Image(painterResource(R.drawable.medal), null, Modifier.size(68.dp).clip(RoundedCornerShape(17.dp)))
                }
                Text(s(R.string.home_subtitle), style = type.bodyMedium)
                Surface(shape = RoundedCornerShape(16.dp), color = Color.White, contentColor = Color(0xFF0C254B)) {
                    OutlinedTextField(code, { code = it }, singleLine = true,
                        modifier = Modifier.fillMaxWidth().testTag("code"),
                        placeholder = { Text(s(R.string.code_hint), color = Color(0xFF50627E)) },
                        shape = RoundedCornerShape(16.dp),
                        colors = OutlinedTextFieldDefaults.colors(focusedTextColor = Color(0xFF0C254B),
                            unfocusedTextColor = Color(0xFF0C254B), cursorColor = Color(0xFF154FAD),
                            unfocusedBorderColor = Color.Transparent),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go),
                        keyboardActions = KeyboardActions(onGo = { open() }),
                        trailingIcon = {
                            FilledIconButton(open, Modifier.testTag("open")) {
                                Icon(Icons.AutoMirrored.Filled.ArrowForward, s(R.string.home_open))
                            }
                        })
                }
            }
            store.indexError?.let { Notice(s(it), store::discover) }
        } else if (store.playerFeatures && !store.signedIn && !store.dismissed) {
            Panel {
                Heading(s(R.string.account_nudge_title))
                Caption(s(R.string.account_nudge_body))
                Button({ nav.open(Page.Account) }) { Text(s(R.string.account_sign_in)) }
                TextButton(store::dismissNudge, Modifier.testTag("dismiss")) { Text(s(R.string.account_nudge_dismiss)) }
            }
        }
    }
    val list: @Composable () -> Unit = {
        LazyColumn(contentPadding = margins, verticalArrangement = gaps) {
            if (!wide || !discover) item { intro() }
            if (discover) {
                item {
                    Heading(s(R.string.home_public))
                    Spacer(Modifier.height(10.dp))
                    OutlinedTextField(search, { search = it }, Modifier.fillMaxWidth().testTag("discover-search"), singleLine = true,
                        shape = RoundedCornerShape(28.dp), placeholder = { Text(s(R.string.home_search)) },
                        leadingIcon = { Icon(Icons.Default.Search, null) })
                }
                if (rows.isEmpty() && !store.discovering && store.indexError == null)
                    item { Caption(s(if (search.isEmpty()) R.string.home_empty else R.string.no_results)) }
                items(rows, key = { it.id }) { row -> CupRow(row, null, null, store) }
            } else {
                if (store.saved.isEmpty()) item {
                    Panel {
                        Heading(s(R.string.saved_empty_title))
                        Caption(s(R.string.saved_empty_body))
                        FilledTonalButton({ nav.home(Page.Discover) }, Modifier.testTag("find-tournament")) {
                            Text(s(R.string.find_tournament))
                        }
                    }
                }
                items(store.saved, key = { it.info.id }) { saved ->
                    CupRow(saved.info, saved, { remove = saved.info.id }, store)
                }
            }
        }
    }
    if (discover) PullToRefreshBox(store.discovering, store::discover, Modifier.fillMaxSize()) {
        if (wide) Row {
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(margins)) { intro() }
            Box(Modifier.weight(1f)) { list() }
        } else list()
    } else list()
    remove?.let { id ->
        AlertDialog(onDismissRequest = { remove = null }, text = {
            Text(s(R.string.remove_confirm, store.saved.find { it.info.id == id }?.info?.name.orEmpty()))
        }, confirmButton = {
            TextButton({ store.remove(id); remove = null }) { Text(s(R.string.action_remove)) }
        }, dismissButton = { TextButton({ remove = null }) { Text(s(R.string.action_cancel)) } })
    }
}

@Composable private fun CupRow(row: Summary, saved: Saved?, remove: (() -> Unit)?, store: CompanionStore) {
    val nav = LocalNavigation.current
    Surface({ if (store.open(row.code, row)) nav.open(Page.Tournament) }, Modifier.fillMaxWidth().testTag("cup-${row.id}"),
        color = colors.surfaceContainerLow, shape = RoundedCornerShape(20.dp)) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Text(row.name, style = type.titleMedium, fontWeight = FontWeight.Bold)
                row.location?.let { Caption(it) }
                if (saved != null) {
                    saved.team?.let { Text("★ ${it.name}", color = colors.primary, fontWeight = FontWeight.Bold) }
                    Caption(s(R.string.updated, updatedDate(saved.updated)))
                } else shortDate(row.start)?.let { Caption(it) }
            }
            if (remove != null) IconButton(remove) { Icon(Icons.Default.Delete, s(R.string.action_remove)) }
            else Text(row.code.uppercase(), style = type.labelLarge, color = colors.primary)
        }
    }
}
