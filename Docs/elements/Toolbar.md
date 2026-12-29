# toolbar, ToolbarItem, ToolbarItemGroup, searchable

Apple docs: [toolbar(content:)](https://developer.apple.com/documentation/swiftui/view/toolbar(content:)-5w0tj),
[ToolbarItem](https://developer.apple.com/documentation/swiftui/toolbaritem),
[ToolbarItemGroup](https://developer.apple.com/documentation/swiftui/toolbaritemgroup),
[ToolbarItemPlacement](https://developer.apple.com/documentation/swiftui/toolbaritemplacement),
[toolbar(_:for:)](https://developer.apple.com/documentation/swiftui/view/toolbar(_:for:)),
[searchable(text:placement:prompt:)](https://developer.apple.com/documentation/swiftui/view/searchable(text:placement:prompt:)-18a8f).

## API surface

| API | Notes |
|---|---|
| `toolbar(content:)`, `toolbar(id:content:)` with `ToolbarContentBuilder` | implemented; a customisable toolbar (2026-10-11) keeps `ToolbarItem(id:showsByDefault: false)` items out until shown, a secondary click on the bar's empty part opens a menu of every item with a check to show or hide it, and `Runtime.setToolbarItem(_:visible:in:)` / `isToolbarItemVisible` hold the choices for the session (Apple's palette sheet is not drawn) |
| `ToolbarItem(placement:content:)`, `ToolbarItem(id:placement:showsByDefault:content:)`, `ToolbarItemGroup(placement:content:)` | implemented |
| `ToolbarItemPlacement` (`automatic`, `principal`, `navigation`, `primaryAction`, `secondaryAction`, `status`, `confirmationAction`, `cancellationAction`, `destructiveAction`, `keyboard`, `bottomBar`, `topBar*`, `navigationBar*`) | implemented: `navigation`/leading placements lead, `principal`/`status` centre, the rest trail; `keyboard` is dropped, and `bottomBar` on macOS. On iOS (2026-10-12, sw-ios-sheet-nav) the items go to the nearest `NavigationStack`'s bar as 36 pt pills, `cancellationAction` leading and `confirmationAction` semibold (Docs/elements/iOS.md "Navigation bar items"); an iOS window has no toolbar. On iOS `bottomBar` items (2026-11-11, SimpleToDo) sit in a row of pills across a 76 pt band at the bottom of the stack's top screen, above the search field's band, while their content shows anything (unmeasured: the row centred where the search field rests). Items read the environment where `toolbar` sits, so an `environment(\.editMode, …)` outside it reaches an `EditButton` in the bar |
| `toolbar(_:for:)` with `Visibility` and `ToolbarPlacement` | implemented for the window toolbar |
| `toolbarBackground(_ style:for:)`, `toolbarBackground(_ visibility:for:)` | implemented 2026-10-11: the window toolbar's painted chrome takes the style (or paints no ground and hairline when hidden); the iOS navigation bar's band fills with the style or the window colour (`.visible`) and loses its collapsed glass when hidden; the iOS tab bar's capsule takes the style or goes bare when hidden (unmeasured) |
| `toolbarRole`, `ToolbarRole` | implemented: `.editor` leads with the title before the navigation items; the others keep the navigation items first |
| `toolbarTitleDisplayMode`, `ToolbarTitleDisplayMode` | implemented as `navigationBarTitleDisplayMode`: `.inline` inline, `.large` and `.inlineLarge` the large title (iOS); the macOS bar's title is inline either way |
| Sheet toolbars | implemented 2026-10-11: a `toolbar` inside a sheet (or an in-host window) shows its items in a 52 pt bar across the sheet's top, the panel grown by it (unmeasured: a macOS sheet's bar is the window toolbar's) |
| Custom `ToolbarContent` types with a `body` | implemented |
| `searchable(text:placement:prompt:)` (`Text`, key and string prompts), `SearchFieldPlacement` | implemented: a search field at the trailing end of the bar on macOS, at the bottom of an iOS navigation stack (iOS 26, "iOS" below); every placement lands there |
| `searchable(text:isPresented:…)` | implemented (2026-10-04): the presentation is the field's focus; the binding follows and drives it |
| `isSearching`, `dismissSearch` environment | implemented inside the searchable view: `isSearching` while the field is presented (focused) or the query is non-empty; `dismissSearch` clears the query and ends the presentation |
| `searchSuggestions(_:)`, `searchCompletion(_ String)`, `searchCompletion(_ token:)` | implemented: the rows show while the search is presented, in place of the content on iOS (a plain list in the accent colour) and in a menu under the field on macOS (approximate); a completion row sets the query or adds the token |
| `searchSuggestions(_:for:)`, `SearchSuggestionsPlacement` | accepted without effect |
| `searchScopes(_:scopes:)`, `searchScopes(_:activation:scopes:)`, `SearchScopeActivation` | implemented: a segmented control of the tagged scopes; iOS shows it in a 44 pt band under the hidden bar while presented, macOS in a 30 pt row under the toolbar (approximate); `.automatic` is on text entry on iOS and on presentation on macOS |
| `searchable(text:tokens:…)` (with `isPresented`, `suggestedTokens`), `token` builder | implemented: tokens precede the text as grey tags (iOS 26's 28.5 pt tags; small ones in the macOS field); `suggestedTokens` is accepted without effect |
| `searchPresentationToolbarBehavior(_:)` | implemented: `.avoidHidingContent` keeps the iOS bar while presented (unmeasured); the automatic behaviour hides it |
| `searchToolbarBehavior(.minimize)` (iOS 26), `SearchFieldPlacement.navigationBarDrawer` | accepted without effect |
| `ToolbarCommands` | compiles (sw-windows: a `Commands` conformance contributing nothing; the painted chrome has no Show/Hide Toolbar menu) |
| A real `NSToolbar` in the native host | open: the items are arbitrary views, so a real bar needs them hosted as `NSView`s (`ix-appkit`); the native host paints the chrome bar meanwhile |

## Behaviour

On macOS the toolbar belongs to the window: SwiftUI hands the items to the window's unified
toolbar, above the content view. A browser page has no window chrome, so the runtime draws one
when the host asks (`Runtime.paintsWindowChrome`; the browser host does, the native host does too
but keeps the title out of it, `chromeShowsTitle`, since its window has a title bar; fixture pages
in the gallery leave it off unless opened with `?chrome=1`).

`ToolbarNode` (`toolbar`) is transparent to layout and registers its items with the runtime
while mounted (`Runtime.toolbarItems`, in tree order); `ToolbarVisibilityNode` (`toolbar(.hidden,
for:)`) hides the bar. In `layout(in:)` the runtime builds `ToolbarChromeNode` from `_ToolbarBarView`
(an `HStack`: leading items, the `navigationTitle` in 15 pt bold, a spacer, principal items, a
spacer, trailing items, 8 pt apart with an 8 pt margin) across the top of the window at
`Runtime.toolbarHeight` (52 pt), and lays the root content out in the rest of the window; the bar
paints after the content (window background, a 12 % ink hairline at its bottom, then the items),
before presentations, and is hit tested before the content. Buttons in the bar take
`_ToolbarButtonStyle`: the label in 13 pt semibold, 8 pt horizontal padding, a 36 pt capsule
platter (a 12 % grey standing in for the glass pill, 30 % while pressed). Groups are laid out as
their views, so each button in a group gets its own platter as on macOS. Hovering and keyboard
focus reach the bar through `interactiveNodes`.

`searchable` is `SearchableNode` (Runtime/SearchNodes.swift), also transparent: it registers
its binding, prompt, tokens and presentation (`Runtime.searchField`, the first mounted one) and
hands its content `isSearching` and `dismissSearch`. The presentation is the field's focus: the
field view's `FocusState` turns it on and off, and an `isPresented` binding (read where the
modifier is built, so observation tracks it) drives the focus. `searchSuggestions`,
`searchScopes` and `searchCompletion` are transparent nodes registering with the runtime; the
chrome reads them. On macOS the bar shows `_SearchFieldView` after the trailing items: a
magnifier symbol, the token tags and a plain-style `TextField` in a 36 pt capsule, 120–325 pt
wide with layout priority over the spacers; an active scope bar adds a 30 pt row with a centred
segmented picker under the bar, and the suggestions open in a `.menu` presentation anchored to
the field while it is presented. Typing goes through the host's text input overlay as for any
text field, into the binding, so the searchable view's body filters on it.

## Measured (macOS 26.2, a titled `NSWindow` with an `NSHostingView`, 2026-09-04)

| Property | Value |
|---|---|
| Title bar + toolbar height | 52 pt (`NSTitlebarContainerView`; the content view starts below it) |
| Item platters | 36 pt tall, 8 pt from the bar's top, trailing group right-aligned with 8 pt gaps and an 8 pt margin (`NSToolbarPlatterView` frames 550.5–592 in a 600 pt window) |
| Item widths | the label plus 8 pt each side ("Action" 56, "One" 41.5, a symbol 37.5) |
| Navigation placement | leading, after the window buttons (x 96 with the traffic lights; this bar has none, so 8) |
| Title | after the leading items, bold, in the same row |
| Groups | `ToolbarItemGroup { One; Two }` produces two separate platters |
| Title font | 15 pt semibold (`_NSToolbarTitleField`), baseline 31.5 from the bar's top (macOS 27.0.1, 2026-12-29) |
| Subtitle (`navigationSubtitle`, 2026-12-29) | the title drops to 13 pt bold at 24, the subtitle under it is 11 pt regular in the secondary label colour at 38; both truncate at the tail, and an empty subtitle is none |
| Title's leading edge (2026-12-29) | 16 into its area, 12 after a leading item's platter (it was 16 here) |
| Which title, which subtitle (2026-12-29) | the innermost title and the outermost subtitle, the first among siblings; of a stack's top screen, whose missing title falls back to the one below and whose missing subtitle does not; of a split view's detail, never its sidebar |
| Search field | a 36 pt platter at the trailing end after a flexible space, 264 pt wide in a 600 pt window (36.5–325 allowed), 13 pt text, the magnifier 10 pt in |

The measurement comes from an on-screen window (the window server composites the toolbar; a
`cacheDisplay` capture holds only the content view), so no golden can include the bar:
`toolbar/basic` records the content alone and hosts without chrome match it.

The 2026-12-29 rows were read from the views of a window that was never shown or activated
(`NSHostingView` with `sceneBridgingOptions`), twice with the same result, and `ToolbarTests` hold
them. Not measured: the title's distance from a split view's sidebar (Apple left 32 after the toggle
in the probe, whose sidebar was collapsed; ours leaves 16), and a window without a toolbar, whose
title bar reads "Inbox – 3 unread" and which our chrome does not draw. The document's title is still
the last `navigationTitle` applied.

## Verification (2026-09-04)

`toolbar/basic` and `toolbar/searchable`: Tier A exact, Tier C 0.00 % and Tier B exact frames
(the bar off, as in the capture). `Playwright/toolbar-probe.mjs` opens the fixtures with `?chrome=1`
and checks the bar's 52 pt height, the 36 pt platters, the leading and trailing placement, the
content below the bar, that toolbar and group buttons run their actions, and that typing in the
search field filters the list. `ToolbarTests` cover item collection and
placement, the bar's frame and painting, the content's remaining area, hit testing, chrome off,
`toolbar(.hidden)`, items disappearing with their view, and the search field's placement,
binding and `isSearching`.

## iOS (iPhone SE simulator, iOS 26, `ios/search/*`, 2026-10-04)

iOS 26 puts a navigation stack's search field at the bottom of the screen. `NavigationStackNode`
finds the `searchable` in its top screen and takes the bands from the content; the field is
`_IOSSearchBarView` (a `TextField` in a capsule) laid out in the bottom band, and the scope bar
`_IOSSearchScopeBarView` (a segmented `Picker` with `_inSearchScopeBar`) in its own band.

| Property | Value |
|---|---|
| At rest (`basic`) | the content ends 76 above the window's bottom (the list 287.5 tall under the large title in 480); the field is a 46 pt capsule 28 in from both sides (264 wide in 320), 405–451, fill (250, 251, 254) over the grey ground (white at 80 %) with a soft shadow below; the magnifier 20 in (a 16 × 16.5 glyph), the 17 pt prompt 48 in in the secondary colour, its line centred |
| Presented (`active` `present`) | the bar hides and the content starts 10 down (the list keeps no top inset); the field moves to 420.5–466.5, 12 in and 236 wide, next to a 48 pt cancel circle at (260, 420) with a 17 pt `xmark`; the caret is 26 pt tall at the text's start; the content ends 60 above the bottom |
| Suggestions | replace the content: a plain list with a top separator 16 in from both sides, rows 56 apart with their text 16 in, in the accent colour (0, 136, 255) |
| Scope bar (`activation: .onSearchPresentation`) | a 44 pt band (10–54, about (248) over white) holding a 288 × 32 segmented control 16 in from 12: fill (252), the selected segment (234) 2 in, 15 pt regular labels in the label colour, a soft shadow under the control; the content starts at 54 |
| Typed (`typed`) | the suggestions filter; a 17 pt grey clear circle (142, 142, 147) with a white cross ends the text 21 before the capsule's right edge |
| Tokens (`tokens`) | grey (142, 142, 147) tags 28.5 tall with 17 pt white text 4.5 in each side, 3 apart, starting where the text would (48 in); the text follows 4 after the last; the clear circle is nearly invisible at rest |
| Automatic scope activation | on text entry: the bar is absent while the field is empty (`active` `present` was measured with `.onSearchPresentation`; the automatic fixture showed none) |

UIKit scrolls the hidden content list while the search presents (its rows report 54 higher in
`present`, their normal place in `typed`), so those probes are ignored in every tier.

### iOS 27.2 (`ios/search/*` recaptured 2026-12-24, iPhone simulator 24B8117)

The table above is iOS 26.0's and stays in force for fixtures on the previous baseline
(`PlatformMetricsPrevious.swift`). iOS 27.2 changed the field:

| Property | iOS 27.2 | 26.0 |
|---|---|---|
| Band at rest | 86 pt (the list 277.5 tall under the large title in 480) | 76 |
| Field | a 48 pt capsule at 404–452, 28 in from both sides | 46 pt at 405–451 |
| Glass | fill (247, 247, 252) over the grey ground and 253 over white (253, 253, 254 at 0.5); a 0.5 pt dark edge just outside the capsule, (176, 177, 182) at its ends and (221, 222, 226) at its top and bottom over the grey ground (black at 0.25 and 0.08); a 1 pt white rim inside the top and bottom; the shadow below is barely there (239 for 241, black at 0.02) | white at 0.8, a soft shadow at 0.08 |
| Magnifier | black, heavier (a 1.85 pt stroke: the stand-in at 15.5 pt semibold), its ink from 42 to 58 (13 in) | secondary grey, regular, 20 in |
| Prompt | (146, 145, 150) over the field ((60, 60, 67) at 0.54), its text 40.5 in | (189, 189, 190), 48 in |
| Presented | the field stays 28 in at 404–452 and ends 12 before a 48 pt cancel circle at (244, 404); the band stays 86 pt | 12 in, 420.5–466.5, the circle at (260, 420), a 60 pt band |
| Presented, no scopes (`presented`) | the bar hides, the list starts 10 down and gets a grouped list's own 35 pt top inset (first row text at 60.75); the grouped ground fills the window | not measured |
| Scope band (`active`) | the list starts 36 lower (at 46) and has no top inset; the capture draws nothing in the band | a 44 pt band with the segmented control |
| Clear button (`typed`) | a black 17 pt circle ending 15 before the capsule's right edge | grey (142, 142, 147), 21 before |
| Tokens | the first tag starts 42 in, 1.5 after the text's start | at the text's start |

The scope band is the one place ours and the capture differ on purpose: iOS 27.2's capture
reserves the 36 pt and shows no control in it (three captures agree; whether a device with the
keyboard up shows the scopes there is not measured), and ours keeps drawing the segmented
control in that band so the scopes stay reachable. Tier C still passes (`active` `present`
0.94 %). The glass's inner shading (a slightly darker zone 7 to 15 pt down and at the ends) is
not drawn, and the dark appearance is not measured.

Verification (2026-12-24): the four `ios/search/` fixtures on the 27.2 goldens, Tier A exact
(the hidden rows of `active` `present` ignored as before), Tier C 0.35–1.22 %; Tier B not run.

## Verification (2026-10-04)

`ios/search/basic`, `ios/search/active` (`present`, `typed`) and `ios/search/tokens`: Tier A
exact (the hidden rows ignored), Tier C 0.4–1.0 %, Tier B exact frames. `SearchTests` cover the
band at rest, focus presenting the search (the bar hidden, the scope band, the cancel button
ending it and clearing the text), completions setting the query or adding a token, scope
selection, `isSearching`, `avoidHidingContent`, text-entry activation, and the macOS toolbar's
scope row and suggestion menu.

`ToolbarTests.backgroundsRolesCustomisationAndSheetBars` covers the backgrounds, the editor
role, customisation (the default visibility, the runtime's switch, the bar's menu) and a
sheet's bar.

## Not yet covered

Toolbar customisation and identifiers, `ToolbarCommands`, toolbars of sheets and popovers,
`toolbarBackground` materials, the sidebar toggle item, a real `NSToolbar` in the native host,
the macOS scope row and suggestion menu's real look (uncapturable), the iOS field minimising on
scroll (`searchToolbarBehavior`), suggested tokens, the keyboard's room under a presented search.

## iOS bar items by placement (iOS 27.2, `ios/nav/toolbar-items`, `-principal`, `-large`, 2026-12-27)

Three fixtures, two identical captures each (320 × 300, light). Read from the goldens at 2×.

| What | iOS 27.2 | Ours before |
|---|---|---|
| A button's frame | the label and 12 either side, 36 high, at least 36 wide, 14 below the bar's top, 20 from the window's side (`ios/sheet/nav`'s probe: 116.5 × 36 at 238.5, 14) | the same |
| The glass under it | a capsule 4.5 past the frame's sides and 4 above and below: 44 high, 15.5 from the window's side | the 36 pt frame itself |
| A title's weight | medium: stems 1.81 pt at 17 pt (body regular 1.45, the inline title's semibold 2.07); a confirmation action semibold | regular |
| A symbol alone | centred in the 36 pt frame (a 44 pt circle of glass), drawn at the large image scale (a plus's ink is 17.5 wide) | the symbol and 12 either side, medium scale (14 wide) |
| A `ToolbarItemGroup` | its buttons share one capsule, 16 apart, each symbol its width and 6.75 either side (three pluses: 37 wide each, the capsule 152.5 … 304.5) | a pill each, 8 apart |
| A principal item | centred in the bar, whatever is either side (ink 127.5 … 192 between a 44 pt and a 75 pt capsule) | centred between the two groups |
| An inline title beside items | centred, unless the trailing glass would be nearer than about 12: then it starts 11.5 after the leading glass (at 80 after glass ending 68.5, the trailing glass at 199.5; and at 114 after 102.5 in an earlier capture) | always centred, under the items |
| The bottom bar | frames 32 from the window's sides; the glass 48 high (6 above and below the frame), 28 above the window's bottom; the band is 86 | 20 from the sides, 36 high |
| The glass, on white | a one-pixel rim inside its edge: 237 along the flat top, 234 along the bottom, 190 where the edge is vertical, about 223 to 236 over two pixels round the ends; the interior 249 at the top to 253 at the bottom; a shadow of 3 levels fading over 7 pt below | white at 45 %, a 6 % rim, a wider shadow |
| The glass, on the grouped background (242) | rim 224 / 221 / 177; interior 243 to 248; a highlight line of 254 inside the top and bottom rims | |

The rim is drawn as a half-point stroke whose alpha runs from 65/255 at the capsule's ends to
18/255 over the flat part; the fill is a vertical gradient (244 to 251.5 at 58 %). The highlight
line inside the rim is not drawn.

A cancellation action's title is medium like every other bar button's (the `ios/sheet/nav`
goldens' "Dismiss" has 1.8 pt stems and its glass is 97.5 wide). It was held at regular until
the iOS text metrics recorded "Dismiss" and "Save" at the medium weight (2026-12-28).

Groups and neighbours (`ios/nav/toolbar-groups`, iOS 27.2, two identical captures, 2026-12-27):

| Case | Apple | Here |
|---|---|---|
| Titles in a `ToolbarItemGroup` ("All", "Red") | one capsule 15.5 to 121; each title in a cell of its width plus 7 either side, at least 36 wide, cells 16 apart ("All" ink 28.5 to 46.5, "Red" 80.5 to 108.5) | the same (was a title's 12 either side: 15.5 to 139) |
| Separate `ToolbarItem`s side by side at one placement ("Bold", a plus) | one shared capsule, 193 to 304.5, laid out as a group's buttons | the same (was a capsule each, 8 apart) |
| A bottom bar group without a spacer ("First", "Second") | one capsule in the middle of the bar, 84.5 to 235.5 of 320: the same cells, the glass 6.5 past them at the sides and 6 above and below | the same (was two capsules from the leading inset) |

`ios/nav/toolbar-groups` 1.96 % to 0.27 %. Whether a bottom bar's items space themselves is
read off their content's type (a `Spacer` in it); a spacer hidden inside a custom view is not
seen and such a bar is centred.

A confirmation action beside another trailing item (`ios/nav/toolbar-confirm`, two identical
captures): it shares the neighbour's capsule like any other item (a plus and "Bold" on one
capsule, 192.5 to 304.5), its title semibold and in the label colour, with no tint on the
glass. 0.72 % to 0.12 % (it had a capsule of its own).

Not measured: a confirmation action in a bottom bar, the distance at which a title
leaves the centre (taken as the same 11.5), a title beside a back button, a principal item that
does not fit between the groups, and the glass while pressed.

For the symbol table: iOS 27.2's `gear` at this scale is 24.5 wide and a different drawing from
ours (23.5), and the group's spacing implies it is 6 pt wider than `plus` (ours: 3.5); bar
symbols are drawn heavier than ours (the plus's stroke about 2 pt against 1.5).

Since the symbol table took iOS 27's sizes (2026-12-28, #1321) a plus at the large scale is
22.5 wide here and a gear 28.5, and a group's cells had become 1 pt too narrow each. Apple's
cells are 37 for a plus and 43 for a gear in every capture (`ios/nav/toolbar-items`: the capsule
199.5 to 304.5; `-large`: three pluses 53 apart, the capsule from 152.5), so the padding either
side of a symbol in a shared capsule is 7.25, not 6.75. A principal item's width is taken up
to whole points before it is centred (`ios/nav/toolbar-principal`: the 66.5 pt title's ink
starts at 127.5, as the inline title's does; it was 128).
Tier C: `ios/nav/toolbar-large` 0.26 % to 0.14 %, `-groups` 0.42 % to 0.27 %, `-confirm` 0.19 %
to 0.11 %, `-items` 0.58 % to 0.49 %, `-principal` 0.65 % to 0.42 %, `ios/nav/rtl-toolbar`
0.54 % to 0.49 %.

Tier C: `ios/nav/toolbar-items` 1.97 % to 0.58 %, `ios/nav/toolbar-principal` 1.05 % to 0.64 %,
`ios/nav/toolbar-large` 0.35 % to 0.15 %, `ios/sheet/nav` and `ios/sheet/nav-titled` 0.02 % to
0.01 %; no other iOS fixture moved.
