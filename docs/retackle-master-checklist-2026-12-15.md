# Scout Capture retackle checklist — December 15, 2026

This is the complete work list from the earlier 16-item handoff. A short implementation order must not replace this list. Keep code presence, phone observation, and end-to-end verification distinct.

## Starting points and checkpoint rule

- iOS cumulative branch: `codex/ios-clean-cumulative-205b6`, based on `9ea3040` (2.0.5 build 6, no client camera lease). iOS `main` / `origin/main` is later and contains the camera lease.
- Android cumulative branch: `codex/android-clean-cumulative-204b14`, based on `56d44a0` (2.0.4 build 14, no client camera lease). This repository has no `main` branch.
- These base commits match the release version/build settings and pre-lock app source. Exact store-binary-to-commit identity has not been independently proved.
- Each next fix goes on top of the previous checkpoint in these same branches. Do not merge either branch to `main` before Brian directs it. Preserve older branches as references and all phone drafts.

## The original 16 items

1. **iOS startup/property list — release baseline, regression gate.** The 2.0.5 build 6 startup change addressed Loading / No Properties flashes. Verify it remains stable after later changes, including offline and reconnect behavior; do not redo it without a reproduced defect.
2. ~~**Residential/Commercial switch — redo on both apps.** Allow switching after photos for future shot lists. Keep earlier photo classifications and report labels. Check that opening/closing camera still works.~~
3. **Retakes — redo and verify on both apps.** A same-session retake replaces and removes the unwanted original from current draft, Previous, upload, and report. A later completed session may append follow-up shots; do not delete earlier completed-session photos. Verify shot count, upload retry, final report, and gallery against the server.
4. ~~**Supabase migration ledger — completed backend work.** All 91 migrations were reconciled and a clean database rebuild matched live schema/permissions. This is not an app feature to reimplement.~~
5. ~~**Supabase access controls — deployed backend work.** Original-photo Storage access was limited to the user's property and anonymous access removed from elevated helpers. Keep as a regression consideration for upload, restore, and report flows.~~
6. **Guided counts and follow-up angles — redo/verify parity.** Show stable counts and carry forward valid original and follow-up angles. Online completed history comes from the server; current unsynced draft stays local.
7. **Previous gallery and duplicate angles — redo/verify parity.** One server shot appears once. Compare iOS, Android, and reports, including the duplicate Angle 1 case and QA 10.30's five-photo history.
8. **Flagged / Active Issues — redo/verify parity.** Counts, observations, and photos must agree with server history and the current local draft. Verify on both phones.
9. **Move Draft — open defect.** QA 10.30 moved, QA 10.31 failed on the prior Debug pair. Preserve QA 10.31. Find the concrete failure before retrying it. Verify both directions, cloud originals, ownership after exit/reopen, and no false Move Draft or Draft Locked state. Device-only photos must not be claimed as transferred.
10. **One-account camera lock — later app work.** Both devices may stay signed in, but only one may enter capture. Block the second device before the session picker, show a concise Camera in use message, retain per-property locks, and use the existing server lease with approximately two-minute abandonment recovery. Verify both platforms and lost-network behavior.
11. **Long property names — redo/verify on both apps.** Keep the cloud check visible with a long name in Session View and the camera header; check common text sizes.
12. **Photo orientation — investigate.** Reproduce upside-down upright captures and inspect orientation handling on iOS and Android before changing code.
13. **Guided notes and portal Notes page — future feature.** Allow notes on Guided photos; show Guided and Active Issue notes with their photos on a portal Notes page, with add/edit behavior.
14. **Property briefly disappeared — monitor.** One long-name property vanished from iPhone Session View after the first overview photo and returned after relaunch. Investigate if repeated; collect property/session/network details then.
15. **Property report improvements — deferred discussion.** Review notes presentation, duplicate angles, and retake/follow-up representation after capture data is stable.
16. **Residential/Commercial plus Move Draft — dedicated regression.** A draft made after switching must transfer both ways with its photos and original labels. This test was explicitly deferred until Move Draft is addressed.

## Cross-cutting release checks from the conversation

- After cumulative changes, exercise draft save/resume, cloud original upload, export/report processing, offline Session View behavior, and cross-device handoff on both apps. A passing isolated checkpoint does not establish the combined build works.
- Compare server rows, iOS UI, Android UI, and generated report separately for the same fresh test properties. Avoid using old properties with mixed test history as the only evidence.
- Do not reinstall or downgrade the current Debug apps while they may hold local-only drafts. No current app branch is a release sign-off.

## Separate topics, outside this app retackle

- A backup method for uploaded Storage files remains a separate infrastructure decision. Migration rebuilds do not back up customer data or Storage originals.
- Pilot signup, payments, social materials, and onboarding were discussed separately and are not included in the 16 app/backend items above.

## Checkpoint 1 evidence — Residential/Commercial switch

- iOS `8aacf0f` builds for simulator and signed device. Installed over the existing Debug app on BB iPhone without deleting app data. Brian confirmed switching in a property with an existing photo and exiting camera normally.
- Android `ff7569b` builds as Debug and OptimizedTest. Installed over the existing red Debug app after backing its local data up to the Samsung SSD. Brian confirmed Residential → Commercial → Residential and Save Draft & Exit on QA 10.30 without taking a new photo. The separate OptimizedTest app used briefly was removed; production and red Debug are the only two Android Scout apps left.
- QA 10.31 showed Draft Locked in red Android Debug. No attempt was made to move, clear, or reopen it. This remains under item 9.
- No `main` merge or push. Item 16's draft-transfer interaction remains open.

## Checkpoint 2 evidence — retakes (in progress)

- The iOS and Android retake changes are layered on the same cumulative branches after checkpoint 1. The backend `202612140001_current_session_retakes` migration is already recorded in production, and the live report worker matches the cleanup source in this checkpoint. Nothing was redeployed for this checkpoint.
- Android focused retake, draft upload, and upload intent unit tests pass. The iOS simulator build and 51 focused retake, Previous, lifecycle, and upload intent tests pass. The report history test passes.
- Android device check (red Debug, 2.0.4 build 14): created fresh Test Org property `QA Retake Android 12.15`. A full session with one photo completed and its report became ready. In a follow-up, captured Angle 1, retook that same-session photo, and verified the local draft had exactly one shot and one original file: the rejected shot ID and its file were absent. The follow-up upload completed; its report had one Angle 1 page and the portal showed one original in that package. The earlier completed session remained a separate ready package with one original.
- Android interrupted-network check on the same QA property: in another follow-up, captured and retook Angle 2. The local draft contained one surviving shot. With airplane mode temporarily enabled, Complete Session failed with “Could not queue upload. Your photos remain saved.” Restored the phone's original network state, tapped Complete Session again, and observed upload and report processing finish with a blue check and Pending Export 0. The server-backed portal showed three ready session packages, each with one original.
- Android queued-upload retry check on that QA property: retook Angle 3 in a later follow-up. The session summary showed 1 new and 0 updated photos, and the local draft held one original. I interrupted network after Complete Session queued the upload; the saved upload record entered `retry`. On reconnect the worker completed, and the server Reports page showed a ready package with 1 original. The downloaded four-page PDF listed Angles 1, 2, and 3 once each; Angle 3 appeared once on page 4.
- Android visible Retry action check: retook Angle 4 in another follow-up, interrupted network after queueing, and confirmed the saved upload record again entered `retry`. After reconnecting, opened the Session View “Upload paused” dialog and tapped its separate “Retry” action. The upload record reached `complete`, Pending Export returned to 0, the property showed a blue check, and the server Reports page showed the new ready package with 1 original. QA 10.30 and QA 10.31 were untouched. The phone's network was restored.
- The armed retake tile briefly showed a gallery placeholder glyph immediately after selecting Retake. The Android UI decodes that local photo asynchronously; after four seconds in a repeat check, the glyph was gone and the tile showed the saved photo. Brian correctly identified the glyph as a confusing blank-looking preview. Android `3408fdd` replaces the glyph with a loading indicator while a reference photo is being fetched or decoded. The Debug build passed and was installed over the red app; the device visual check of the new indicator is still pending.
- **Android item 3 is verified** for same-session replacement, local original count, queued upload recovery, the separate Retry action, server package count, and generated report. This is Android-only evidence; item 3 remains open for iPhone.
- iPhone device check: pending. The retake code builds and focused tests pass, but the updated Debug app has not been installed or tested on BB iPhone since Brian left. Item 3 stays open; do not strike it through.
- Draft-transfer count/lineage finding for item 9: the current Android draft can have one surviving retake with `supersedesShotId` pointing to a photo from a prior completed session. `IosCheckpointEligibility.hasValidGuidedRetakeLineage` rejects any predecessor absent from the current local draft. This can block Android-to-iPhone checkpoint publication even when the current draft has one photo and one original. Treat transfer as unverified and address this concrete gate under item 9; do not infer that matching counts alone proves transfer works.

## Checkpoint 3 evidence — Guided history (Android side only)

- Android `2507f9d` is cumulative on checkpoint 2. Its Guided reader now selects the latest visible server photo for each canonical slot across completed sessions, so a shorter follow-up can add an angle without removing earlier angles or counting a superseded retake twice. Current draft photos remain a local overlay. The focused `CompletedGuidedHistoryTest` passed and the 2.0.4 build 14 red Debug APK built and was installed over the existing app without clearing data.
- Android device check on `QA Retake Android 12.15`: the completed visits had Angle 1 and Angle 2 in separate follow-ups. A new empty follow-up showed a Guided badge of 2 and exactly those two pending angles. Exiting without a photo returned to Session View with the existing draft count unchanged. QA 10.30 and QA 10.31 drafts were not opened or changed.
- Android `a5c1bab` additionally filters superseded lifecycle photos even if a hidden flag is stale and keeps valid retired slots. The focused `CompletedGuidedHistoryTest` passed; the cumulative Debug APK built and was installed. After completed follow-ups added Angles 3 and 4, a new empty follow-up showed Guided badge 4 and exactly Angles 1, 2, 3, and 4, each once. Exiting without a photo left the draft count at 1, with only QA 10.30 counted; the QA retake property returned to its blue check. QA 10.31 was not opened.
- **Android item 6 is verified** for the completed follow-up angle set and the tested retired/superseded selection rules. iPhone implementation and device verification are pending, so item 6 remains open.

## Checkpoint 4 evidence — Previous gallery (Android side only)

- Android `805a4fd` was the first attempt, cumulative on checkpoint 3. It read all completed sessions but incorrectly kept an older Angle 1 alongside its later replacement, showing three tiles. Brian clarified that Previous should show only the latest photo for each Guided angle.
- Android `3eb2378` corrects that rule on top of `805a4fd`: the latest visible completed server photo wins for each canonical Guided slot. Older completed-session photos remain in their historical server packages, but no longer appear alongside their replacement in Previous. Distinct flagged issues retain separate photos. Unfinished/deleted sessions, discarded or hidden shots, and reference photos are excluded.
- The corrected `CompletedPreviousShotsTest` passed. The red Debug 2.0.4 build 14 APK built and was installed over the existing app without clearing data. In a new empty follow-up for `QA Retake Android 12.15`, Guided showed Angle 1 and Angle 2 (2), and Previous showed two tiles. Exiting without a photo left the draft count unchanged.
- On the cumulative Android `3408fdd` Debug build, the QA retake property had four completed follow-up angles. Previous showed four tiles; opening each confirmed labels Angle 1, 2, 3, and 4 exactly once. The empty verification session was exited without creating a draft.
- Android QA 10.30 was inspected read-only after backing up the Debug app's local files to the external SSD. Current still had its one draft photo. Previous showed five distinct photos, and opening each confirmed Angle 1 through Angle 5 exactly once. The existing five-page Property Report downloaded from the signed-in portal had an index and photo pages listing those same five angles once each. QA 10.30 was exited as a draft; Session View still showed Drafts 1 and Pending Export 0. QA 10.31 was untouched. The report replacement-chain test passed.
- **Android item 7 is verified** for the four-angle follow-up and QA 10.30 five-angle histories, plus the existing QA 10.30 PDF comparison. iPhone implementation and device comparison remain pending, so item 7 stays open.
