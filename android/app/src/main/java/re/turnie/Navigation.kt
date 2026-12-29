package re.turnie

import androidx.compose.animation.*
import androidx.compose.animation.core.tween
import androidx.compose.runtime.*
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.navArgument

enum class Page(val requiresId: Boolean = false) {
    Discover, Saved, Settings, Account, Tournament, Groups(true), Playoffs(true),
    Choose, Teams, Team(true), Schedule, Proposals;

    val root get() = this == Discover || this == Saved
    val route get() = if (requiresId) "$name/{id}" else name
    fun address(id: Int? = null): String {
        require(requiresId == (id != null))
        return if (id == null) name else "$name/$id"
    }
}

val LocalNavigation = staticCompositionLocalOf<Navigation> { error("Missing navigation host") }

// Only the controller owns history. A destination's local filters and scroll position
// live with its back stack entry, including while another destination is on top.
class Navigation(private val controller: NavHostController, private val playerFeatures: Boolean) {
    private fun allowed(page: Page) = playerFeatures || (page != Page.Account && page != Page.Proposals)
    private val current get() = controller.currentBackStackEntry
    fun back() {
        if (controller.previousBackStackEntry != null) controller.popBackStack()
    }

    fun open(page: Page, id: Int? = null) {
        if (!allowed(page)) return
        val route = page.address(id)
        if (current?.destination?.route == page.route &&
            (id == null || current?.arguments?.getInt("id") == id)) return
        // SingleTop would replace the previous match for two instances of Playoffs/{id}.
        controller.navigate(route)
    }

    fun home(page: Page) {
        require(page.root)
        if (page == Page.Discover) controller.popBackStack(Page.Discover.name, false)
        else open(Page.Saved)
    }

    // Tabs are peers. Explicit links (a standings row, qualifying team or game)
    // instead push a detail so Back can retrace the actual path.
    fun section(page: Page, id: Int? = null) {
        if (!allowed(page)) return
        if (page == Page.Tournament) {
            controller.popBackStack(Page.Tournament.name, false)
        } else {
            controller.navigate(page.address(id)) {
                popUpTo(Page.Tournament.name)
                launchSingleTop = true
            }
        }
    }
}

@Composable
fun CompanionNavHost(controller: NavHostController, store: CompanionStore, wide: Boolean) {
    val navigation = remember(controller, store.playerFeatures) { Navigation(controller, store.playerFeatures) }
    val currentWide by rememberUpdatedState(wide)
    val forward = AnimatedContentTransitionScope.SlideDirection.Start
    val backward = AnimatedContentTransitionScope.SlideDirection.End
    CompositionLocalProvider(LocalNavigation provides navigation) {
        NavHost(controller, startDestination = Page.Discover.name,
            enterTransition = {
                if (targetState.destination.route == Page.Saved.name) fadeIn(tween(180))
                else slideIntoContainer(forward, tween(280)) { it / 5 } + fadeIn(tween(220))
            },
            exitTransition = { fadeOut(tween(130)) },
            popEnterTransition = { fadeIn(tween(200)) },
            popExitTransition = {
                if (initialState.destination.route == Page.Saved.name) fadeOut(tween(150))
                else slideOutOfContainer(backward, tween(240)) { it / 5 } + fadeOut(tween(180))
            }
        ) {
            Page.entries.forEach { page ->
                val arguments = if (page.requiresId) listOf(navArgument("id") { type = NavType.IntType }) else emptyList()
                composable(page.route, arguments = arguments) { entry ->
                    val id = if (page.requiresId) entry.arguments?.getInt("id") else null
                    // An update from build 8 can restore a previously open player route.
                    // Keep the route registered, but render the corresponding viewer page instead.
                    val visiblePage = if (store.playerFeatures) page else when (page) {
                        Page.Account -> Page.Settings
                        Page.Proposals -> Page.Tournament
                        else -> page
                    }
                    Destination(store, visiblePage, id, currentWide) {
                        if (controller.currentBackStackEntry == entry) navigation.back()
                    }
                }
            }
        }
    }
}
