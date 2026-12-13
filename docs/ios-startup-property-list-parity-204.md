# iOS property-list startup parity experiment (2.0.4 build 1 source)

## Observed difference

- Android's hub stays in `Loading` while one repository call reads organization access, properties, and property status. It publishes one `Ready(HubSnapshot)` after that call returns. The empty screen is reachable only from `Ready` with an empty visible list.
- iOS has separate authentication, organization, local warmup, property-list, and row-status readiness signals. Its empty screen previously used the current list plus a generic `.loaded` flag. That flag did not say whether the completed result was empty for the **current** organization.
- The App Store 2.0.4 first-update flash was not captured in logs. The difference above is verified in code; whether it caused that particular flash remains unverified. A fresh App Store 2.0.4 installation did not reproduce it.

## Scoped test change

The foreground property fetch now publishes a verified property-list result for its organization after applying the accepted response. The iOS hub keeps showing Loading if its list is empty and no verified empty result exists for the active organization. It can show No Properties after the completed fetch confirms zero visible properties. A nonempty verified result with a temporarily empty displayed list also stays in Loading.

This changes only the startup empty-list presentation gate. It does not combine iOS authentication, local cache, status hydration, or offline behavior into Android's repository. It is a parity test of the user-visible loading decision, not a claim that the architectures or all failure modes are identical.

## Effects to verify before release

- **Truly empty organization:** after an authenticated zero-property fetch (including the existing server-count check when applicable), No Properties should appear and Add Property should remain available.
- **Organization switch and sign-out:** clear the previous organization's verified result so it cannot authorize an empty screen for the next context.
- **Network failure or timeout:** retain Loading or the existing error/offline presentation; do not report No Properties from an unverified result.
- **Cached properties:** continue showing existing rows promptly while the remote refresh proceeds. Row badges may still hydrate separately.
- **Archived-only organization:** preserve the existing No Properties behavior when archived rows are hidden.
- **Transient backend empty response:** the existing server count check rejects an empty list if the count is nonzero. A genuinely zero response followed by newly appearing properties could still briefly show No Properties; this experiment does not rule out that race.
- **iOS saved launch snapshot:** UIKit may show a saved image before SwiftUI draws this view. This change cannot prevent an old snapshot from appearing, so an update-path device test is still necessary.

## Diagnosis limit

The iOS load state begins at `.waiting` on every new process and becomes `.loaded` only after an accepted foreground property response. Therefore this candidate cannot explain away every possible first-launch flash. A verified empty first response followed by a later nonempty response would still show No Properties temporarily. The candidate only blocks a stale loaded state paired with a temporarily empty displayed list before that organization has shown its first result.

The 2.0.3 source did not call `ignoreSnapshotOnNextApplicationLaunch()`. That call was introduced by commit `70bf899` and is included in the 2.0.4 source; it runs when the scene enters the background. [Apple documents](https://developer.apple.com/documentation/uikit/uiapplication/ignoresnapshotonnextapplicationlaunch%28%29) that iOS can show a saved UI image in place of the launch screen on a later launch. A saved image may explain an image shown before the live app draws. It does **not** explain the reported Loading → No Properties → Loading → list sequence by itself.

The live iOS state machine can produce that order if an initial organization gets an accepted empty property result, then the active organization changes and its property fetch returns a nonempty list. The first result sets `.loaded`, the organization change resets `.waiting`, and the second result sets `.loaded` again. This is a demonstrated code path, not a confirmed trace of the App Store incident. Other authentication or refresh transitions may also be involved. The first incident was not logged, so its exact path is unknown.

No Android or backend code changes are part of this experiment. Do not label the App Store incident fixed until its first-launch path is reproduced and the relevant UI/log transition is observed.

## Verification so far

- Focused `PropertyListRepositoryTests` on the iPhone 17 simulator: 6 passed, 0 failed. The first attempt on a different simulator did not run because SpringBoard failed to launch the test runner; the second attempt completed.
- Adjacent `PropertyListUseCaseTests` and `Phase2C12B4BHubForegroundAccessRefreshTests`: 23 passed, 0 failed. These cover the related property fetch and organization access logic; they are not an end-to-end check of capture, drafts, or reports.
- A separate, live-backend iPhone test build named **Scout Startup Test** (2.0.4 build 1, bundle ID `com.scoutsystems.scoutcapture.v2dev`) built and installed on BB iPhone. The App Store app remains installed. On its first launch, the user observed Loading go directly to the property list with no No Properties flash. No property was opened.
- `devicectl --console` was attached for that launch, but it returned no app stdout lines while the app was open. The device result is a visual observation, not a correlated UI log trace.
- The observed App Store incident happened after an update, whereas this test was a fresh installation of the isolated test app. A clean result here does not establish that the update path is fixed.
- The isolated test app was then installed as 2.0.3 build 1, signed in, and updated in place to the 2.0.4 build 1 candidate. On the repeated update test, the user watched Loading go straight to the property list. The console trace showed `phase=loading`, a successful foreground fetch of one property, then `phase=list`; it contained no `phase=no_properties`. The first update attempt had the same trace, but the user was not watching, so the repeated attempt provides the visual observation.
- The controlled development-signed update still does not reproduce the original App Store-distributed update environment. Treat the candidate as a tested experiment, not a proven fix for that incident.
- After testing, the isolated test app was removed from BB iPhone. App Store Scout Capture 2.0.4 build 1 remains installed.

## Recommendation

Keep this candidate on its issue branch. Do not merge it or submit another App Store build on the strength of clean controlled launches alone. The candidate still permits an accepted empty first result followed by a later organization/property change, so it is not a complete fix for the reported sequence. If the symptom recurs, capture the first-launch UI phase together with organization and property-fetch transitions before changing the loading state again.
