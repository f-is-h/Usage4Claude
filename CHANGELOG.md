# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [3.6.0] - 2026-12-17

### Added
- **Pace markers on the popover rings**: Each usage ring gets a station marker at the share of its limit window that has elapsed, so the arc passing it means usage is ahead of an even pace. The thick ring uses an 11pt marker (12pt without a thin ring) with a 1.5pt border and a 4pt core, the thin ring a 5.5pt marker with a 1pt border; both follow the arc's current color, and a mask punches the station's inside out of the ring so the popover material shows through. The elapsed ratio is shared with the pace graph, weekdays-only included. A Display setting turns the markers off (on by default), and the weekdays-only toggle now shows whenever the markers are on. Marker geometry and visibility rules are unit-tested
- **Switch between Ring and Pace views from the menus**: "Switch to Pace View" / "Switch to Ring View" in the popover's three-dot menu and the status item menu write the same graph style setting as Display settings. The graph style is now passed into the Codex column so both columns follow the switch
- **One-time hint for upgraders**: A bar at the bottom of the popover explains the markers and where to switch views (in pace view it only covers the view switch), with a red dot on the three-dot button and a rainbow NEW after the view switch item in both menus while it is unseen. It is marked seen when the bar is closed, either menu is opened or the view is switched; closing the popover does not count

### Changed
- **External termination message names storage cleanup**: On macOS 26, when the disk is nearly full, CacheDelete purges app container caches and SIGKILLs menu bar apps to do it (termination code `0xBADDD15C`, `CacheDeleteAppContainerCaches` in the runningboardd log), which leaves no `.ips`. That was the actual cause behind #79, but the "terminated externally" verdict only listed crash, force quit or memory pressure, so everyone looked in the wrong place. The diagnostic report and the startup log line now list storage cleanup too, and the report suggests checking free disk space first when there is no crash report. The sandbox keeps the app from reading the system log, so it still cannot tell which cause applied (diagnosed by @olliiiver, #79)

### Fixed
- **Claude reset times disappeared**: The OAuth usage API started returning `resets_at` without fractional seconds and with a `+00:00` offset (e.g. `2026-12-17T07:30:00+00:00`). Both date parsers required fractional seconds, so every reset time decoded to nil and the popover showed percentages with no reset times. The two duplicate parsers are merged into one `parseResetDate` that tries the fractional format first, then the plain one. `UsageResponseTests` covers the real response, a plain `Z` timestamp, scoped limits and unparseable strings
- **Launch at login showed a red "Not Found" on a fresh install**: Before the app has ever called `register()`, `SMAppService.mainApp.status` reports `.notFound`; it only becomes `.notRegistered` after a register/unregister round trip. The settings page rendered `.notFound` as an error (red cross, "Not Found"), so every new user saw what looked like a failure for the normal initial state, and it only turned into "Disabled" after toggling the setting on and off once. Both states now display as "Disabled". Genuine registration failures are unaffected: they surface when `register()` throws, through the existing error alert, and never depended on this label. The now-unused `launch.status.not_found` string is removed from all 7 languages

## [3.5.0] - 2026-09-24

### Added
- **Pace graph**: A second graph style that plots each limit against the elapsed share of its window, next to a dotted diagonal marking even consumption, so being ahead of or behind pace reads at a glance. It works for both Claude and Codex, draws each point with its limit's row shape so similar colors stay distinguishable, plots the third and later weekly models, and leaves out Claude extra usage, which is a spend cap without a reset window. Labels follow the used/remaining toggle while points stay on used % to remain comparable with the diagonal, and placement keeps each label next to its dot when a stacked column would push it away. Weekly limits can pace against weekday time only. The pace math lives in the unit-tested `UsagePaceGraphMath`. Selected in Settings → Display → Graph Style; the types were renamed from linear/circular to pace/ring while keeping the stored raw values and the `linearGraphWeekdaysOnly` key, so existing choices carry over (#85)
- **Customizable notification thresholds**: The 5-hour limit gets one threshold slider, and weekly limits and extra usage get two-thumb sliders (50-100% in 5% steps), shared by Claude and Codex. Defaults keep the previous 90% and 75%/90%, and extra usage gains a 75% early reminder. `NotificationDecisionEngine` evaluates any number of thresholds per limit and sends one notification when several are crossed at once, decouples reset detection from user thresholds, silently marks thresholds already below current usage when settings change so they do not fire after relaunch or an account switch, re-arms extra usage thresholds once usage drops below them, keeps evaluating while notifications are off so re-enabling does not replay old crossings, names every per-model weekly limit by its real model, and migrates stored records to per-threshold keys
- **Menu bar icon follows the used/remaining toggle**: The flag moved from `UsageDetailView` state into `UserSettings`, reusing the existing `@AppStorage` key, and `UsageDisplayMode` became the single source for the conversion. The icon animates the flip frame by frame along the popover's spring (response 0.42, damping 0.78), hand-evaluated since AppKit has no equivalent; the arc keeps the overshoot and the number does not. Colors still key off the used figure, so a 90% used limit stays red while reading 10. The frame timer runs in `.common` mode against `systemUptime`, and the popover rings now use the same `UsageDisplayMode.Spring`
- **Fetch error indicator**: A transient failure shows a small orange indicator next to the provider title instead of a banner that grew the popover by 53pt. Clicking it opens a native popover with the error and when the displayed data was fetched. Closing a detail popover by clicking outside the main popover now closes both, and the event monitors are removed only after the popover has actually closed
- **Codex token diagnostics**: The diagnostic report shows the Codex access token's expiry and the outcome of refresh attempts (#88)

### Changed
- **Settings reorganized into five tabs**: Display, Data, Accounts, General and About replace the single General tab, with tab indices in a `SettingsTab` enum. Sections were renamed ("Menu Bar Appearance", "Limit Types"), the reset button reads "Reset All to Defaults", the menu entries became "Settings" and "Accounts", and the sponsorship links moved above the service status links with a pink GitHub Sponsor heart. The window no longer drops a cursor into the alias field or takes stray focus rings, and its size and position are pinned synchronously instead of fighting `setFrameAutosaveName` behind a 50ms delay
- **Codex credits shown as a balance**: Credits are a prepaid wallet with no limit, so the old percentage could only be 0 or 100. The hexagon now draws the balance itself (250, 2.5k, 25k; "<1" below one; ∞ for unlimited plans), solves its font size from the hexagon geometry, and uses two colors, healthy and exhausted. The percentage survives only as a binary signal for notifications
- **Codex reset announcement moved into the column header**: The badge sits next to the Codex title with a fixed row height, so it no longer pushes the graph around, and uses a megaphone icon instead of an arrow that read as a second refresh button. Clicking it opens a popover with the expected time, the quoted announcement and "Beta · Source: codex-reset.com", with the countdown updating every minute; the details used to live in a tooltip that never appeared inside the popover. French titles shortened to "Usage Claude" / "Usage Codex" to make room
- **Refresh timing**: Every request pushes the main timer back a full interval, so a popover open, manual refresh, ring tap or wake can no longer be followed seconds later by a scheduled fetch. Opening the popover always refreshes, including during a backoff, unless a request went out in the last 10 seconds (previously 30). Changing the refresh mode or interval no longer fetches immediately
- **Debug features gated behind the debug toggle**: Every debug control appears only while the master toggle is on, and simulated update, individual shape icons and keep-detail-window-open go through `effective*` accessors that also require it. In debug mode the Codex reset announcement comes solely from the debug scenario
- **Diagnostic step notes kept out of the UI**: They are developer-facing English and bypassed localization; they still go into the exported report
- **Documentation**: The README was rewritten in all 7 languages, with contributor avatar walls rendered by `scripts/render_contributors.py` from `docs/contributors.json`, which also covers translators and issue reporters. README images are now rendered offscreen from the real SwiftUI views by `scripts/render_docs_images.sh` through `DocsRenderMode` stand-ins for AppKit controls, and the screenshot skill was rewritten around it. The website was brought up to date with 3.4.1, and outdated guides moved to `docs/archive`

### Fixed
- **Bursts of requests triggering HTTP 429**: A smart monitoring mode change restarted the refresh timer, and `startRefreshing()` fetches immediately, so every mode change sent a second usage request within a few hundred milliseconds; Codex rounds were also counted twice, flipping the mode back and forth. Anthropic answered those bursts with 429 and `Retry-After: 0`, and the next tick retried at the normal interval, which kept the limit renewing for hours. Mode and interval changes now only reschedule the timer, each combined round is counted once, and automatic fetches back off per provider after 429, 5xx, network errors and Cloudflare blocks (1, 2, 4, 8, 16 then 30 minutes; 5 minutes for network errors; 1.0-1.2 jitter; positive `Retry-After` honored up to an hour). Manual refresh bypasses the backoff, a cancelled request no longer counts as a failure, and switching accounts clears that provider's backoff (#86, #90)
- **Codex asking to sign in again, especially with Advanced Security**: Codex OAuth access tokens are now reused until expiry and persisted in the Keychain across restarts, so launches no longer spend a refresh token. A 401 from the usage endpoint renews the access token and retries once before asking for a re-login, and credential failures that survive the retry trigger the re-login notification. A 429 or 5xx from the tier 1 SSR refresh backs off instead of escalating to the hidden WebView, which hit the same site and could flag healthy credentials as needing a re-login (#87, #88)
- **Codex data cleared by transient errors**: A rate limit, network error or 5xx replaced the Codex column with a full-screen error. Cached data now stays with the same indicator as Claude, and only credential errors clear it and offer "Go to Settings"
- **Menu bar numbers unreadable on a dark menu bar**: Percentages were hard-coded black, and nothing observed the menu bar's appearance, which follows the wallpaper rather than the system setting. Every colored renderer now takes its text and background colors from `button.effectiveAppearance`, observed via KVO with a 200ms debounce, and Color with Background uses a dark 0.30-alpha backdrop on a dark menu bar
- **Codex reset announcements missed**: The badge stayed hidden through the Watch raised before the Sep 12 reset, because 3.4.x read `/api/timeline`, the site's curated history. It now reads `latest_alert` from `/api/forecast` (about 6KB instead of 119KB), shows announcements without a stated time, keeps an overdue line past the stated time, and logs a warning when the site reports a signal the parser cannot read
- **Onboarding failed after a successful browser login**: The welcome screen fed the returned OAuth refresh token to `fetchOrganizations` as if it were a cookie, so sign-in ended with "failed to fetch organization ID". Browser login now finishes onboarding directly, Codex can be signed in during onboarding, Skip is offered on every page, a failed organization fetch keeps the window open, and finishing no longer opens the settings window
- **Onboarding and sign-in windows covering the browser**: They were `.floating` and drew above the browser they asked the user to switch to; they are ordinary windows now
- **Provider icons flickering in the popover header**: SwiftUI compares `Image(nsImage:)` by identity and the header built a new `NSImage` on every evaluation, so animated transactions crossfaded the icons. Icons are cached per size and backing scale
- **Ring toggle animation leaving stray marks**: Arcs shorter than 0.2% are skipped, so the spring settle no longer flashes a dot on an empty ring, and the outer sweep highlight that read as a phantom thin ring is removed

### Security
- **API responses no longer written to disk**: Sessions built on `URLSessionConfiguration.default` stored responses in the app's `Cache.db` despite `reloadIgnoringLocalCacheData`, which only skips reading the cache; a 3.4.1 install held cached claude.ai usage and chatgpt.com responses. All services now use `URLSessionConfiguration.uncached` (`.default` without a URL cache, since Codex token rotation needs the shared cookie storage), the reset announcement session is ephemeral, and `NetworkCachePolicy.applyAtLaunch` purges existing cached responses before zeroing the shared `URLCache` capacity

## [3.4.1] - 2026-09-04

### Fixed
- **Menu bar right-click menu lost every icon on macOS 27**: Starting in macOS 27, AppKit decides whether a menu item image is shown and hides it by default, which stripped the icons from the status item menu and made the new-version badge disappear with them. Icons are now assigned through `assignIcon(_:to:)`, which sets `preferredImageVisibility` to visible. That property is annotated `API_AVAILABLE(macos(27.0))` and so exists only in the macOS 27 SDK, while release builds are pinned to Xcode 26.6 on purpose, so it is set through KVC guarded by `responds(to:)` — `#available` gates runtime availability and cannot conjure a symbol the compiler never saw. Worth returning to the typed property once CI moves to an Xcode carrying that SDK. The popover's three-dot menu is a SwiftUI `Menu` with no equivalent API, so its icons stay hidden for now
- **Release builds failed with nothing but an exit code**: `build.sh` writes `xcodebuild` output to `build.log` rather than stdout, so a compile failure surfaced in CI as bare "exit code 65" and the cause had to be inferred from a local reproduction — which is unreliable when the local SDK differs from the pinned one. The release workflow now prints that log when the build step fails
- **A revoked Claude OAuth login offered "run diagnostics" instead of "sign in again"**: Refresh tokens are single-use, and RFC 6749 §5.2 reports a spent or revoked one as HTTP 400 `invalid_grant`, which Anthropic follows. Both services only recognised HTTP 401, so a dead Claude grant fell through to a generic `httpError` and `requiresAuthAction` returned false, sending users to a diagnostic that cannot revive a revoked grant. `OAuthGrantFailure` now decides from the response rather than the status code alone, and both services map a dead grant to `sessionExpired`; transient failures and unrelated 400s stay generic so a blip does not push anyone into re-authenticating
- **Diagnostics tested the wrong auth path and blamed the credentials**: The runner assumed Claude always authenticates with a sessionKey cookie and Codex with a next-auth session-token, so for an OAuth account it sent the refresh_token as a cookie. claude.ai answered HTTP 403 `account_session_invalid` and chatgpt.com answered HTTP 200 with an empty session, every time, for accounts that were refreshing perfectly well — and the report then blamed expired credentials and told people to re-authenticate something that was never broken. The service layer dispatched on the credential prefix correctly; the diagnostic had copied that rule and copied it wrong. The decision now lives once in `ProviderAuthPath`, which both layers consult, and OAuth accounts are diagnosed by running the service's own fetch rather than a request built in the diagnostic — refresh_tokens are single-use and only the `OAuthTokenCache` path writes the rotated value back, so a diagnostic that exchanges tokens itself would discard it and kill the login it was asked to check. Multi-step paths also require every step to pass, where the verdict previously came from the first step alone (reported by @pkakr, #84)
- **Expired credentials reported as "Data Parsing Error" and "Unknown error"**: Any body that failed to decode into the success shape was filed as a parse failure, so Claude's structured 403 error body was never parsed and a signed-out ChatGPT session (HTTP 200 carrying only `WARNING_BANNER`) decoded into a nil `accessToken` and was still treated as unparsable. That cascaded through `diagnoseCodex` into "Unknown error occurred, please share this report with developers" at Low confidence, which is how the report came to send users to file an issue. Both now resolve to an authentication failure with a "log in again" instruction, worded for the account's actual auth path, and the Codex verdict falls back to the SSR probe's result instead of Unknown. Classification moved into the pure, unit-tested `DiagnosticResponseClassifier` (reported by @pkakr, #84)
- **Running a connection test signed the Codex account out permanently**: chatgpt.com issues a fresh anonymous `session-token` cookie when nobody is signed in, and three refresh paths persisted any token that merely differed from the stored one — writing that anonymous token over the user's real credential. The SSR path wrote before parsing the bootstrap that reports `authStatus=logged_out`, the session endpoint wrote before decoding the `accessToken`, and the hidden-WebView path never validated at all. The diagnostic's SSR probe runs the same path, so clicking "Test Connection" destroyed the login every time. Persisting a rotated token now requires the `accessToken` from the same session as proof that it was authenticated, enforced through `CodexSessionTokenRotation` rather than three independent orderings; the WebView path validates its candidate before writing it

### Changed
- **Logging rebuilt as one system**: The app ran two parallel loggers — `Logger` (OSLog) with 205 call sites, and a file logger with zero, which is the one the "Open Log Folder" button opened, so that folder was empty for everyone. Measured against the real unified log, only about 22% of those 205 calls produced anything a user could export: 64 sat at `.debug`, which never reaches disk, and 122 interpolated a string, which OSLog redacts to `<private>` by default. Both are replaced by `AppLog`, a single entry point writing to the unified log and to a file. Messages are redacted at the entry point and then written with `privacy: .public`, so an exported log is readable instead of a column of `<private>`. Levels collapse from six to four (`trace`/`event`/`warning`/`error`), each with a stated contract, and all 205 messages were rewritten in English (reported by @vyrti, #79)
- **Log files have a hard disk ceiling**: The previous design opened a 5 MB file per day and pruned only `.old` archives, leaving the daily files to grow without bound. Logs now live in two fixed files of 256 KB each — a 512 KB ceiling, covered by a test that sustains 8,000 writes and asserts the cap holds. Repeated messages collapse into a count instead of one line per repeat, single messages are truncated at 512 characters, `trace` never touches disk in a release build, and debug builds write to their own files so they cannot corrupt a release instance's log

### Added
- **Diagnostics report how the previous session ended**: The app never calls `exit()` and a silent quit leaves no `.ips`, which left nothing to go on for reports of the app vanishing on its own. A clean-exit marker is now written on `applicationWillTerminate`; its absence on the next launch means the process was killed externally (crash, force quit, or the system reclaiming memory) rather than quitting. The diagnostic report carries that verdict, the recent log, and current log disk usage (reported by @vyrti, #79)

### Security
- **Response bodies in exported diagnostics are redacted**: The report embeds the first 500 characters of each response and is meant to be pasted into a public issue, but `redactText` only recognised session keys and Organization IDs. `SensitiveDataRedactor.redactBodyPreview` now also strips JSON token fields (`accessToken`, `refresh_token`, …) and bare JWTs, and is applied to every body preview in the report

## [3.4.0] - 2026-09-04

### Added
- **Menu bar icon size setting**: Choose Compact / Standard / Prominent for menu bar icons; one setting drives the rings, Opus/Sonnet/Extra Usage shapes, the no-data placeholder, and the Claude/Codex brand logos. Shape-icon drawing parameters are now derived from the canvas instead of being absolutes tuned on an 18pt canvas
- **Codex reset announcement badge (Beta)**: Show a badge next to the Codex ring when OpenAI has publicly announced a still-pending global usage reset, sourced from the third-party codex-reset.com. Deliberately surfaces announcements only, never a probability number. Two-stage probing keeps traffic low, fetch cadence lives in the testable `CodexAnnouncementFetchPolicy`, and every failure path is silent by design. Enabled by default, switchable off, and the settings card appears only once a Codex account exists

### Changed
- **Transient errors keep showing cached data**: A failed refresh no longer replaces the popover with a full-screen error when usable data is cached; it renders the normal view with a compact "showing last fetched data" banner instead. The full-screen error is reserved for having no cached data or for errors needing user action (thanks @KurtGood, #75)
- **Sponsorship links carry attribution metadata**: Added GitHub Sponsors transaction metadata to all 14 sponsorship links across READMEs, website footers, and in-app entry points
- **Documentation**: Overhauled the French README with proper accented orthography and the missing sections, moved localization credits inline, added the Cmd-U shortcut to the usage guides, and bumped the copyright year. Added `CLAUDE.md`, `scripts/check_l10n.py` for localization key verification (wired into CI), and archived four one-off planning documents (thanks @schaitl, #70)

### Fixed
- **Free Tier and Team accounts reported as credential errors**: Accounts without a usage dashboard answer with HTTP 200 and every limit window null, which aborted the whole decode and surfaced as "credentials are incorrect", sending users to re-authenticate credentials that were never the problem. `five_hour` is now optional and these plans get a dedicated "usage dashboard unavailable" error plus a matching diagnostic verdict (thanks @yairixStudio, #80; reported by @genu, #74 and @Yohan-Janolin, #83)
- **Rotated OAuth tokens written to the wrong account**: Token write-backs targeted whichever account was selected when the async callback landed, so switching accounts mid-refresh put one account's new token into another's entry. Because refresh_tokens rotate and the old one is invalidated immediately, this signed both accounts out permanently. Write-backs now locate the account by the token held when the refresh started, and drop the write when that account is gone
- **Codex OAuth callback refused by the browser**: The login view owned the OAuth coordinator, so tearing down the progress window stopped the callback listener before the browser could reach it. The coordinator is now app-owned and survives view recreation, with a manual paste fallback that still enforces PKCE and state validation (thanks @realjoenguyen, #77)
- **"Go to Settings" button missing in most languages**: The error view matched localized message text, so the button only appeared in English and Chinese; error kind is now tracked explicitly
- **Single-provider refresh discarding cached data**: `fetchClaudeOnly` no longer clears cached usage on failure, matching the combined refresh path
- **Menu bar icon size jump when data arrived**: The no-data placeholder was 22pt while data-bearing icons were 18pt, so the icon visibly shrank the moment data loaded
- **Settings tab stability**
- **Ko-fi handle typo**: All 7 READMEs pointed at `ko-fi.com/1attle` instead of `ko-fi.com/1atte`

### Internal
- Reverted the redundant `ENABLE_INCOMING_NETWORK_CONNECTIONS` build setting introduced by #77: the target signs with the static entitlements file, which has carried `com.apple.security.network.server` since the browser-based OAuth flow shipped
- Extracted `AccountTokenRotation` as a pure resolver with 10 tests, and removed the current-account token-write API entirely so the pitfall cannot be reintroduced
- `ShapeIconRenderer` takes the canvas size as a parameter and holds no size state

## [3.3.0] - 2026-07-14

### Added
- **German localization**: Full German UI translation, README with language switcher entry, and polished wording for reset-time strings
- **Per-model weekly usage rows**: Show weekly usage for any number of models returned by the API (e.g. Opus, Sonnet, Fable), no longer limited to two fixed slots
- **Claude OAuth manual paste fallback**: Paste the callback link to complete sign-in when the local server doesn't receive the browser redirect

### Fixed
- **Codex rate limit window mislabeling**: Classify the 5-hour/7-day window by its actual duration instead of JSON field position
- **Missed usage warning notifications**: Notifications now show while the app is in the foreground, instead of being silently dropped
- **Codex token expiry miscalculation**: Decode JWT payloads using the base64url alphabet, fixing expiry checks for tokens containing `-` or `_`
- **Stuck OAuth retry after failed login**: Reset the callback flag on retry so a second sign-in attempt is no longer silently dropped
- **Stale menu bar icon after appearance change**: Invalidate the icon cache when switching between light and dark mode
- **Claude account intermittent auth errors**: Retry the usage fetch once after an unexpected 401 by refreshing the access token, matching existing Codex behavior

## [3.2.2] - 2026-06-19

### Fixed
- **Sparkle update version comparison**: Build number now tracks the marketing version so the updater recognizes newer releases, preventing repeated update prompts for an already-installed version

## [3.2.1] - 2026-06-19

### Fixed
- **Codex OAuth via system browser**: Sign in to Codex through the system browser, supporting Google, Microsoft SSO, enterprise SSO, and passkeys
- **Claude OAuth via system browser**: Sign in to Claude through the system browser for improved compatibility and reliability

## [3.2.0] - 2026-06-10

### Added
- **In-app updates via Sparkle**: The app now checks for and installs updates
automatically using the Sparkle framework
- **Codex session auto-renewal**: Automatically renews expired Codex sessions using a
three-level fallback chain without requiring manual re-login
- **Custom display scope**: Option to restrict custom display configuration to the menu
bar only

### Fixed
- **Multi-account OAuth stability**: Prevent auto-SSO triggering and token corruption
when managing multiple accounts
- **Codex outer ring rendering**: Remove jagged dash segments from the Codex ring stroke
for a clean continuous ring
- **Multi-provider icon-only display**: Show a single representative icon when multiple
providers are configured in icon-only mode

## [3.1.0] - 2026-05-24

### Added
- **Remaining-mode ring sync**: Detail rings now fill from the available-quota direction when the view is in remaining display mode
- **Conditional status page links**: Menu shows "Claude Status" or "OpenAI Status" only when the corresponding account type is configured, replacing the static usage link

### Fixed
- **Web login session persistence**: Browser login sessions now persist across app launches
- **Google login in browser view**: Fixed Google sign-in failure in the embedded browser login view
- **403 error classification**: Corrected 403 HTTP responses being misclassified as authentication errors

## [3.0.1] - 2026-05-15

### Added
- **Silent Codex token refresh**: Automatically refresh Codex access tokens in the background via SSR bootstrap without requiring manual re-login
- **Codex support in diagnostics**: The built-in diagnostic tool now tests Codex connectivity alongside Claude
- **Codex 7-day reset time precision**: Display Codex 7-day window reset time with minute-level precision

### Fixed
- **Codex browser login reliability**: Harden cookie detection and session validation for
more consistent sign-in
- **Japanese hour unit**: Use correct kanji for the hour unit in reset time display

## [3.0.0] - 2026-05-03

### Added
- **Codex usage monitoring**: Track Codex 5-hour, 7-day, and Extra Usage credits with dedicated colors, notifications, and refresh behavior
- **Codex account management**: Add, delete, switch, alias, and authenticate Codex accounts independently from Claude accounts
- **Dual-provider display**: Show Claude and Codex usage together in the menu bar and side by side in the detail view
- **French localization**: Add French app strings, README, language selection, and localized release screenshots

### Fixed
- **Wake refresh reliability**: Refresh shortly after system wake and restart the active timer when leaving idle mode
- **Smart display baseline limits**: Always show 5-hour and 7-day limits in smart display mode
- **Debug and Release account state**: Isolate account selection storage across build configurations and fall back to the first account when needed
- **Detail popover presentation**: Show the detail popover from the status bar button and use compact localized row labels

## [2.6.1] - 2026-04-14

### Fixed
- **HTTP/3 disabled to prevent proxy bypass**: Disable HTTP/3 on all network
  sessions to ensure UDP traffic routes through the proxy correctly
- **Extra usage currency symbol**: Display the correct currency symbol for
  extra usage amounts based on locale
- **Extra usage cents precision**: Show extra usage amounts with cents
  precision instead of rounding to whole numbers

## [2.6.0] - 2026-03-24

### Added
- **Percentage display in detail view mini icons**: Each usage row in the
  detail popover now shows the current percentage number inside the limit
  type icon, consistent with menu bar icon style
- **75% early warning for 7-day usage**: Warning indicator when 7-day
  usage reaches 75% threshold(Align with official behavior)

### Fixed
- **ExtraUsage API schema mismatch**: Update ExtraUsageResponse model to
  match current API response format
- **Time display mode not persisted**: Remaining/reset time toggle
  preference now persists across popover sessions
- **Percentage text overflow at 100%**: Fix gauge icon text overflowing
  the shape boundary at full usage

## [2.5.0] - 2026-02-25

### Added
- **Built-in browser login**: Embedded WKWebView for in-app Claude sign-in
  - Auto-detect sessionKey cookie and validate via API to create account
  - Non-persistent WebView data store for clean session isolation
  - Safari UA and domain whitelist for Cloudflare compatibility
  - Floating login window with progress bar and status indicators
  - Browser login entry points in AuthSettings and WelcomeView
  - Manual SessionKey input preserved as fallback option
- **Appearance settings**: System / light / dark appearance modes for all UI
  windows
  - Apply NSApp.appearance for settings window and welcome window
  - Set popover.appearance explicitly on each open
  - Listen for AppleInterfaceThemeChangedNotification to sync "follow system"
  mode
  - Fix isDarkMode to read system AppleInterfaceStyle directly
- **Usage notification system**: Native macOS notifications for usage
  monitoring
  - Warning notification when usage crosses 90%
  - Reset notification when quota resets (percentage drop or resetsAt change)
  - Each limit type (5-hour, 7-day, opus, sonnet, extra) tracked independently
  - Notification toggle in general settings

### Fixed
- **Potential background timer stall**: Fix an issue where macOS could suspend
  background refresh timers, causing data to stop updating
- **TimerManager race condition**: Use synchronous barrier dispatch for timer
invalidation
- **SettingCard dark mode**: Fix hardcoded Color.black to Color.primary for
proper dark mode adaptation

### Changed
- **General settings layout**: Reorder settings cards by importance (display
settings at top, launch at login at bottom)

## [2.1.1] - 2026-02-09

### Improved
- **Multi-organization support per Session Key**: Automatically create accounts for all organizations under a single Session Key
  - WelcomeView and AuthSettings iterate all returned organizations instead of only the first
  - Duplicate organization ID detection to prevent repeated account creation
  - Info banner when multiple organizations are detected, guiding users to set aliases in account details
  - Alias input ignored for multi-organization additions to avoid ambiguity

## [2.1.0] - 2026-02-06

### Added
- **Multi-account management**: Support for multiple Claude accounts
  - Account data model with UUID, session key, organization ID, and alias
  - Account list storage with JSON-encoded Keychain
  - Automatic migration from single-account to multi-account on first launch
- **Account management UI**: Full account lifecycle in Authentication settings
  - Account list with add, delete, and alias editing
  - API validation before adding new accounts
  - Account switching from menu bar right-click menu and popover three-dot
  menu
  - Multi-account hint in Welcome view authentication setup
- **Unified time format preference**: Consistent time display across the app
  - TimeFormatPreference setting (System / 12-hour / 24-hour)
  - TimeFormatHelper for centralized time formatting
  - Time format setting in General Settings


## [2.0.0] - 2026-01-01

### Added
- **Multi-limit type support**: Now supports displaying 5 types of usage limits
  - 5-hour limit (circle icon)
  - 7-day limit (circle icon with dashed border)
  - Extra usage (hexagon icon)
  - 7-day Opus limit (rounded square icon)
  - 7-day Sonnet limit (rounded square icon with top-right corner cut)
- **Smart/Custom display modes**: Flexible display options
  - Smart mode: Automatically detects and displays all limit types with data
  - Custom mode: Manually select which limit types to display, supports any combination
  - At least one circular icon (5-hour or 7-day) must be kept
- **Auto-fetch Organization ID**: Simplified configuration process
  - Only Session Key input required, Organization ID fetched automatically
  - Reduced Keychain prompts from 2 to 1
  - Lowered configuration barrier, improved user experience
- **Enhanced welcome flow**: Guided configuration experience
  - All configuration options displayed on second page
  - Real-time menu bar icon preview
  - Auto-configuration and localization support
- **Enhanced detail window**: Supports displaying 1-5 limit types
  - Two-column layout (limit name | reset time/remaining quota)
  - Click to toggle display mode (reset time ↔ remaining time/quota)
  - Dynamic window height adaptation
  - Smooth vertical slide transition animation
- **Monochrome theme icon display**: Removed icon display restrictions in monochrome theme
  - Added reverse app icon
  - Users can freely choose display mode (percentage/icon/combined)
  - All themes support all display content
- **7-day limit visual distinction**: Dashed border style
  - 7-day limit circle uses dashed border
  - Supported in both color and monochrome modes
  - Distinguish 5-hour and 7-day limits at a glance
- **Korean language support**: Added Korean interface
  - Complete Korean translations
  - Korean date format support (M월d일)
  - System language auto-detection for Korean
- **GitHub Sponsor support**: Added sponsorship links
  - Added "GitHub Sponsor" option in popover menu
  - Added "GitHub Sponsor" option in right-click context menu
  - Added "GitHub Sponsor" button in About page
  - Uses heart icon for identification

### Changed
- **Data storage strategy**: Organization ID migrated from Keychain to UserDefaults
  - Reduced sensitive data storage, simplified access flow
  - Automatic data migration (v1.x → v2.0)
  - Organization ID is just an identifier, doesn't require high-security storage
- **Detail window layout**: Multi-limit scenarios changed from two-row to multi-row text layout
  - Up to 5 rows of limit information
  - Two-column alignment (name | time/quota)
  - Window width adjusted from 280pt to 290pt
  - Horizontal padding adjusted from 16pt to 14pt
- **Menu bar icon spacing**: Reduced from 4pt to 3pt
  - More compact multi-icon combination display
  - Maximum total width: 102pt (18×5 + 3×4)
- **Configuration flow**: Simplified welcome and settings interfaces
  - Removed manual Organization ID input
  - Unified automatic fetching mechanism

### Improved
- **Debug mode optimization**: Enhanced performance and responsiveness
  - Added debounce mechanism (50ms) to prevent task accumulation
  - Removed 500ms artificial delay for instant data fetching
  - Simplified UI, removed scenario picker, direct slider control for 5 limits
  - Smooth slider response, no lag
  - Final slider values accurately reflected in menu bar icons
- **Code quality**: Eliminated code duplication
  - Extracted IconShapePaths shared utility class to eliminate duplicate icon drawing logic
  - Extracted ShapeIconRenderer helper class
  - Split UsageRowComponents and UsageDetailView+Helpers
  - Removed unused legacy methods (6 v1.0 methods from MenuBarIconRenderer)
  - All files comply with 650-line limit (v2-Pragmatic spec)

### Fixed
- **Language switching**: Fixed settings window title not updating in real-time when switching languages, optimized settings window title bar height
- **Settings responsiveness**: Removed debounce delay for menu bar icon updates, icon now updates immediately after settings change
- **Reset to defaults**: Improved reset functionality
  - Added missing icon style mode reset (colorTranslucent)
  - Added missing display mode reset (smart display)
  - Added missing custom display types reset (including extra usage)
  - Language reset now uses system language detection instead of hardcoded Chinese
- **Settings focus state**: Removed unwanted focus rings from settings controls when window first opens
  - Theme picker, display mode picker, refresh mode picker, language picker
  - Icon and percentage checkboxes

### Security
- **Credential storage optimization**: Minimized sensitive data
  - Session Key strictly protected in Keychain
  - Organization ID reasonably protected in UserDefaults (non-sensitive identifier)
  - Organization ID cannot be used alone for account operations
  - Reduced Keychain access frequency, improved user convenience

## [1.6.0] - 2025-12-01

### Added
- **Menu Bar Icon Themes**: Three theme options for menu bar icon display
  - Color Translucent (default): Colored rings with transparent background
  - Color with Background: Colored rings with semi-transparent white background for better visibility on dark wallpapers
  - Monochrome: Template mode that automatically adapts to system menu bar style
- **Detail Window Auto Close**: Use global event monitor for better click detection outside app

### Changed
- **Icon size**: Increased from 18px to 20px for better readability
- **Text size**: Increased from 6-7pt to 8pt
- **Background ring opacity**: Increased from 0.3 to 0.7 for better contrast
- **5-hour limit color**: Updated to darker green (#28B446)
- **7-day limit colors**: Enhanced purple tones - medium purple (#B450F0) and deep magenta (#B41EA0)
- **Update badge**: Smaller and more compact positioning (2px radius)
- **Auto active**: Activate detail window when showing popover for proper focus management

### Improved
- **Settings UI**: Separated icon settings into "Theme" and "Display Content" sections with helpful descriptions
- **Menu bar display**: Fully optimize the display of existing menu bars

## [1.5.1] - 2025-11-27

### Fixed
- Fixed JSON decoding error for accounts with 7-day usage limits
- API now correctly handles floating-point usage percentages (e.g., `54.0` instead of `54`)
- Added support for new API fields (`seven_day_sonnet`, `seven_day_oauth_apps`)

### Technical Details
- Changed `utilization` field type from `Int` to `Double` to match actual API response format
- This fix resolves the "Data Parsing Error" issue reported by users with newer Claude Pro accounts

## [1.5.0] - 2025-11-27

### Added
- Dual limit support: 5-hour and 7-day limits can now be displayed
  simultaneously
- Dual-circle menu bar icon showing both limits with color-coded
  indicators
- Debug mode settings for development: toggle fake data, simulated
  updates, and instant refresh
- Unified color scheme management via ColorScheme.swift for consistent
  colors across UI

### Improved
- Enhanced color transparency in detail view for softer appearance

## [1.4.1] - 2025-11-22

### Fixed
- Critical crash caused by force unwrapping `NSApp.currentEvent` in menu bar click handler
- Four unsafe force cast operations that could crash under memory pressure
- Improved icon handling safety with proper nil checking

### Added
- Diagnostic logging system with automatic error/warning capture
- "Open Log Folder" button in diagnostics view for easy log access
- Automatic log sanitization to protect sensitive information (Session
Key, Organization ID)

### Changed
- Release builds now only log Error and Warning levels (minimal disk usage)
- Debug builds continue to log all levels for development
- Log files auto-rotate at 5MB with maximum 5 archives retained

## [1.4.0] - 2025-11-20

### Added
- **Launch at Login**: Option to automatically start app when macOS boots
  - Toggle in General Settings
  - Uses macOS ServiceManagement framework for native integration
- **Manual Refresh Button**: On-demand data refresh with visual feedback
  - Animated refresh icon during data fetching
  - 10-second debounce protection to prevent excessive API calls
  - Instant refresh capability for checking status before important tasks
- **Enhanced Menu UI**: SF Symbols icons and keyboard shortcuts throughout
  - Visual icons for all menu items (Refresh: ↻, Settings: ⚙️, Updates: 🔔)
  - Keyboard shortcuts: ⌘R (refresh), ⌘, (settings), ⌘⇧A (auth), ⌘Q (quit)
  - More professional and native macOS appearance
- **Connection Diagnostics Tool**: Built-in diagnostic system to troubleshoot connection issues
  - One-click connection testing with detailed technical analysis
  - Automatic error detection and classification (Cloudflare blocks, auth failures, network errors)
  - Privacy-safe diagnostic reports with automatic credential redaction
  - Export functionality for sharing reports with developers
  - Localized suggestions for different error types across all supported languages
  - Detects HTTP status codes, response types, and Cloudflare challenges

### Improved
- **Update Notification System**: Enhanced visual feedback for available updates
  - Menu bar badge indicator with rainbow gradient animation effect
  - Rainbow-colored text in menu items to highlight new versions
  - Multilingual notification messages (en/ja/zh-Hans/zh-Hant)
  - User acknowledgment tracking to avoid repetitive notifications
  - Clear visual distinction between up-to-date and update-available states
- **Dark Mode Compatibility**: Three-dot menu and all UI elements fully adapt to dark mode
  - Proper contrast and visibility in both light and dark themes
  - Consistent visual appearance across system theme changes
  - SwiftUI native appearance handling for automatic theme switching
- **Performance Optimization**: Significant improvements in speed and resource usage
  - Icon caching system: 80% faster rendering, 45% lower CPU usage
  - Background I/O operations: Non-blocking Keychain and settings saves
  - Optimized refresh scheduling with smart mode improvements
- **Stability Enhancements**: Critical fixes for long-term reliability
  - Fixed race condition in launch-at-login causing infinite loop (Thread-safe flag handling)
  - Memory leak prevention: Proper cleanup of Observers, Timers, and Combine subscriptions
  - Thread-safe I/O operations: Keychain saves moved to background threads
  - Observer accumulation fix: Remove old observers before adding new ones
- **Code Quality**: Major refactoring for better maintainability
  - Created `ImageHelper` utility class to eliminate code duplication (24 lines reduced to 0)
  - Complex methods split into smaller, testable functions (Average method size: 28→12 lines)
  - Migrated from NotificationCenter to Combine framework for better resource management
  - Improved code documentation with comprehensive inline comments
  - Method complexity reduced by 75% (Cyclomatic complexity: 8→2)

### Changed
- **Debug Mode Development**: Development builds now use UserDefaults for faster iteration
  - Production builds continue using secure Keychain storage
  - Improves developer experience without compromising user security in release builds

### Fixed
- **Memory Management**: Fixed potential memory leaks that could cause crashes
  - Event monitors properly removed when not needed
  - Timers invalidated and set to nil on cleanup
  - Combine subscriptions automatically managed with `Set<AnyCancellable>`
- **Settings Responsiveness**: Fixed occasional UI lag when changing settings
  - I/O operations moved to background threads (75% faster response time)
  - Main thread no longer blocked by Keychain or file operations

### Security
- **Diagnostic Reports**: All sensitive information automatically redacted
  - Organization ID masked (e.g., `1234...cdef`)
  - Session Key masked (e.g., `sk-ant-***...*** (128 chars)`)
  - Safe to share publicly without exposing credentials
- **Code Signing**: Improved stability with consistent signing across builds

## [1.3.0] - 2025-11-05

### Added
- **System Language Detection**: App now automatically detects and uses system language on first launch at Welcome Window
  - Intelligent language mapping for macOS system preferences
  - Supports English, Japanese, Simplified Chinese, and Traditional Chinese
  - Falls back to English for unsupported languages

### Changed
- **Real-Time Language Switching**: Language changes now take effect immediately without app restart
  - Redesigned localization system with reactive architecture
  - All UI elements update instantly when language is changed
  - Improved user experience for multilingual testing and usage

## [1.2.0] - 2025-11-04

### Changed
- **Settings UI Redesign**: Modern card-based layout for better visual hierarchy
  - Card-style design for each settings section
  - Toolbar-style navigation with icon and text labels
  - Elegant gradient dividers between navigation tabs

### Improved
- **Window Management**: Settings and Welcome windows now appear as independent apps in Dock
  - Windows display in Dock when opened for easy Cmd+Tab switching
  - Automatically hide from Dock when windows are closed
  - Popover remains as lightweight menu bar element

## [1.1.2] - 2025-11-01

### Fixed
- **Error Message Localization**: Fixed issue where error messages were displayed in system language instead of user's selected language
  - Network request failures now show localized error messages
  - Authentication/decoding failures now show localized error messages instead of cryptic system errors
  - Added `networkError` and `decodingError` cases to error handling system
- **Improved Error Clarity**: Users with incorrect credentials now see clear, actionable error messages
  - Before: "The data couldn't be read because it is missing" (system error)
  - After: "Failed to parse response data. Please check if your credentials are correct" (localized)
- Updated all 4 language files with new error message translations (English, Japanese, Simplified Chinese, Traditional Chinese)

## [1.1.1] - 2025-10-31

### Improved
- **Smart Reset Time Verification**: Intelligent verification system for quota reset detection
  - Automatic verification at 1/10/30 second after reset time
- **Intelligent Verification Cancellation**: Automatically cancels remaining verifications when reset is detected
  - Detects reset completion by monitoring reset time changes
  - Avoids unnecessary API calls when reset is confirmed

## [1.1.0] - 2025-10-26

### Added
- **Smart Refresh Frequency**: Intelligent 4-level progressive refresh rate adjustment
  - Active mode (1 min): When usage is detected
  - Short-term idle (3 min): After 3 consecutive no-change detections
  - Medium-term idle (5 min): After 6 consecutive no-change detections
  - Long-term idle (10 min): After 12 consecutive no-change detections
- User-selectable refresh modes: Smart Frequency or Fixed Frequency
- Fixed refresh frequency options expanded to 4 levels (1/3/5/10 minutes)
- Automatic frequency recovery to active mode when usage changes are detected

### Changed
- Default refresh mode changed from fixed to smart frequency
- Refresh settings UI redesigned with mode selection and conditional fixed interval picker
- All localization files updated for smart refresh frequency feature (English, Japanese, Simplified Chinese, Traditional Chinese)

### Improved
- Significantly reduced API calls during idle periods (up to 10x reduction)
- Better responsiveness during active usage with 1-minute refresh
- Smoother transition between different monitoring modes
- Enhanced user experience with intelligent resource management

## [1.0.1] - 2025-10-24

### Fixed
- Fixed potential "Request Exceeded" errors by optimizing refresh intervals
- Adjusted default refresh interval from 1 minute to 3 minutes for better API rate limit compliance
- Modified available refresh options to more conservative values (1min, 3min, 5min)
- Updated all localization files for adjusted refresh interval options

## [1.0.0] - 2025-10-22

### Added

**Core Features**
- Real-time monitoring of Claude AI 5-hour usage quota
- Smart color-coded progress ring (green/orange/red)
- Precise reset time display with countdown
- Auto-refresh with configurable intervals (30s/1min/5min)
- Native macOS menu bar integration

**Personalization**
- Three display modes (percentage/icon/combined)
- Multi-language support (English, Japanese, Simplified Chinese, Traditional Chinese)
- Visual settings interface
- First-launch welcome wizard

**Convenience**
- Automatic update checking
- One-click access to Claude usage page
- Detailed usage view window

**Security**
- macOS Keychain encryption for sensitive data
- App Sandbox protection
- Local-only data storage
- Self-signed code signing

### Technical

- Built with Swift 5.0+ and SwiftUI
- MVVM architecture
- Combine framework for reactive programming
- Minimum macOS 13.0 support

### Known Issues

- App not notarized by Apple (requires manual authorization on first launch)
- Authentication credentials must be obtained manually from browser developer tools

---

[3.6.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.6.0
[3.5.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.5.0
[3.4.1]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.4.1
[3.4.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.4.0
[3.3.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.3.0
[3.2.2]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.2.2
[3.2.1]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.2.1
[3.2.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.2.0
[3.1.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.1.0
[3.0.1]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.0.1
[3.0.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v3.0.0
[2.6.1]: https://github.com/f-is-h/Usage4Claude/releases/tag/v2.6.1
[2.6.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v2.6.0
[2.5.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v2.5.0
[2.1.1]: https://github.com/f-is-h/Usage4Claude/releases/tag/v2.1.1
[2.1.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v2.1.0
[2.0.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v2.0.0
[1.6.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.6.0
[1.5.1]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.5.1
[1.5.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.5.0
[1.4.1]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.4.1
[1.4.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.4.0
[1.3.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.3.0
[1.2.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.2.0
[1.1.2]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.1.2
[1.1.1]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.1.1
[1.1.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.1.0
[1.0.1]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.0.1
[1.0.0]: https://github.com/f-is-h/Usage4Claude/releases/tag/v1.0.0
