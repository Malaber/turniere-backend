# Following a tournament on iPhone and iPad

Discover and My tournaments each keep their own place. The tournament opens on Overview. The segmented control switches between Overview, Groups and Playoffs. A team or match opens a sheet. In that sheet, Back returns one step, while Done or a downward dismissal returns to the tournament. Choosing a favorite takes you to the updated overview.

## Acceptance tests

[TurniereUITests](UITests/TurniereUITests.swift) exercises these stories with local demo data. The screenshot workflow runs the suite on iPhone and iPad. Player actions use a fake account and never write to a live tournament.

| As a user, I want to… | What I should see | Automated test |
| --- | --- | --- |
| Find my first tournament without an account | My empty library offers tournament search. I can open Sommercup and browse its teams without signing in. | `testFindTournamentAndReturnToFilteredTeams` |
| Look up a rival without changing my favorite | Filter teams by Gold, open the team and its group, then use Back twice. The filtered results remain. Done returns to the overview with no new favorite. | `testFindTournamentAndReturnToFilteredTeams` |
| Know where I play and where I stand | My favorite shows its next court. Tapping the standings shortcut opens its group with the correct points. | `testFavoriteHasCourtAndOwnStandings` |
| Follow a qualifier and return to the schedule | Open Matches, select the first match, switch to group 2 and follow Luchse into the semifinal. Back returns through group 2 to the same schedule. Done closes the sheet. | `testMatchReturnsThroughGroupToSchedule` |
| Understand how the finalists got there | Open the winner, inspect a semifinal and third place, then use the group picker and previous arrow to find a decider. | `testPlayoffBracketAndGroupNavigation` |
| Stop signing in without losing my place | From score proposals, dismiss the account sheet. I can still sign in there or go Back to the tournament. | `testCancelSignInReturnsToProposalsAndOverview` |
| Submit my score once | After sign-in both scores are required. The agreed proposal locks and the official score stays separate. | `testPlayerProposalsKeepOfficialScoreSeparate` |
| Revisit a favorite without reception | Relaunch offline and open My tournaments. The saved team, offline warning and standings remain available. | `testFavoriteSurvivesRelaunchAndStandingsRender` |
| Recover from a bad invitation | Invalid input shows a correction. A missing tournament offers Retry. | `testInvalidCodeAndMissingTournament` |

## Physical device checks

- Start and cancel a leading-edge swipe in a pushed group. The selected group should stay put. Complete the swipe to return to the team or schedule. Swipe from the middle to move between groups.
- On iPad, resize the window during a team search. Check that the search and sheet stay usable in narrow and wide layouts.
- Repeat with Reduce Motion, VoiceOver and larger text. Check that changes of section stay clear, actions have meaningful names and scores stay readable in light and dark mode.
