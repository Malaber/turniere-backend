# Following a tournament on Android

The overview is the starting point inside a tournament. Overview, Groups and Playoffs are peer tabs. A link inside a screen opens a detail. Back retraces those links one at a time. The toolbar arrow follows the same history. On Discover, Android controls leaving the app.

## Acceptance tests

Each story uses the demo data in [CompanionTest](app/src/androidTest/java/re/turnie/CompanionTest.kt). The emulator workflow runs these journeys on a phone and a tablet. No test sends scores to a live tournament.

| As a user, I want to… | What I should see | Automated test |
| --- | --- | --- |
| Find my first tournament without signing in | From empty My tournaments I can go to Discover, search for Summer and open Summer Cup. Back restores my search. | `discoverSearchAndTeamHistorySurviveRecreation` |
| Look up a rival without changing my favorite | Browse teams, filter for Orion and open its standings. After activity recreation, Back returns to Orion, the filtered list and the unchanged overview. | `discoverSearchAndTeamHistorySurviveRecreation` |
| See where I play, even during a network outage | Choose a team, reopen it from My tournaments offline and see the cached court, a warning and my standings. | `favoriteAndOfflineRelaunch` |
| Understand where a result came from | Open a schedule match and see its group. Back returns to the match list. The toolbar arrow then returns to the overview. | `systemBackRetracesScheduleGroupsAndPlayoffs` |
| Follow qualifiers through the bracket | Back dismisses the group picker first. From group 2 follow Orion into the semifinal and third-place game. Back returns to that semifinal, group 2 and the overview. | `systemBackRetracesScheduleGroupsAndPlayoffs`, `bracketAndPoolNavigation` |
| Use the viewer-only release without player account prompts | No account panel, sign-in prompt or proposal action appears, even on a tournament with proposals enabled. | `viewerOnlyHidesPlayerFeaturesEvenWhenServerOffersThem` |
| Leave sign-in without losing my place (debug only) | Cancel sign-in from score proposals or Settings. Back returns through the originating screen to My tournaments, then Discover. | `backReturnsToSavedAndCancelsSignIn` |
| Propose a score without confusing it with the result (debug only) | Sign in, enter both scores and submit once. The proposal locks and the official score stays separate. | `proposalsKeepOfficialScoresSeparate` |
| Recover from a bad invitation | An invalid code shows an input error. A valid but unknown tournament shows a different error. | `invalidCodeAndMissingTournament` |

## Physical device checks

- On the Android 11 Pad, use three-button Back through the qualifier story. With the keyboard open, first dismiss it, then leave the search. Check that the tournament list uses the wider layout when space allows.
- On a gesture-navigation device with predictive Back enabled, start a swipe from a match and cancel it. The match should stay visible. Complete the swipe and check the previous group or schedule.
- Rotate during team search, resize in split screen and repeat with animations disabled. Filters and selection should survive. Check for an empty frame, clipped actions or a double pop.
- With TalkBack, check that the toolbar arrow, selected section and actionable match cards have understandable labels. Use large text in both languages.
