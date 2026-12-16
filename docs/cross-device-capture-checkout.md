# Cross-device capture checkout

The cumulative iOS and Android Debug branches add one camera checkout per signed-in user. They do not change sign-in, property locks, or release versions.

## Contract

- `claim_user_capture_lease` verifies the actor may write the target property. It returns the current owner label if another device holds the checkout.
- One row per user is serialized with a row lock. The checkout expires two minutes after the last successful renewal; an open picker or foreground camera renews every 20 seconds. A force-closed or crashed app stops renewing, so another device may claim after two minutes.
- Each successful claim and release advances the generation. An expired lease needs a new claim. A stale device with an older generation cannot renew or release the newer checkout.
- Session View claims the camera slot before showing the session picker or opening a local draft. The picker renews while visible and returns the slot on Cancel. Online shutters renew the lease. An already-open camera with a locally held lease may keep saving photos offline. A device cannot start a new camera while offline.
- After two minutes offline, another device may claim the expired lease. The offline device cannot know this until it reconnects. On reconnect it checks ownership, closes if another device claimed, and keeps any offline photos only on the original device for recovery. Those photos are not represented as transferred or uploaded from the new owner.
- Save Draft & Exit releases the account checkout after saving the local draft. Existing Move Draft verification still checks the cloud checkpoint and originals. The receiving device claims the account checkout before changing property draft ownership.
- The server lease never copies local-only photos. The existing verified draft handoff remains the condition for transfer.

## Property checkout after lost connection or force-close

- If a camera that was opened online stops checking in because of lost internet or a force-close, the account camera checkout expires after two minutes. Other properties can then be opened on a second device.
- The original property remains occupied until the original device reconnects, confirms its local photos have synced, and finishes the session. Reconnection by itself does not release the property.
- On Session View, the originating device shows **Resume Session** for an occupied property. Other devices show **Checked Out**. Tapping Checked Out explains that the session must be finished on the original device. The other device cannot see or count device-only photos. After the original device reconnects, syncs, and chooses Save Draft & Exit, a verified cloud draft may show Move Draft on the other device. If another device currently holds the account camera checkout, the original device waits for that checkout to be released before reopening capture.
- A connected, heartbeating session remains Occupied and locked elsewhere. A force-close does not release the property, including a session with no photos. The originating device must reopen it and exit explicitly. A zero-photo server count cannot authorize release, because offline photos would be invisible there.
- Do not automatically release an occupied property because the server sees no photo rows. Photos captured offline are invisible to that check. Do not offer cloud recovery for a draft whose photos are only on the original device.
- The server keeps an occupied property with an active session checked out after its heartbeat stops. The originating device may resume that session. Both clients keep the other device blocked before the session picker. Device behavior still needs verification after the migration is deployed.

## Current verification

- Android Debug reopened an interrupted draft as **Resume Session**, then an explicit online Save Draft & Exit changed it to **Draft**. iPhone Debug showed **Checked Out** while Android had that camera open.
- The updated iPhone Debug 2.0.5 build 6 passed Brian's offline force-close, online force-close, and offline Save Draft & Exit checks on QA Test 10.32: it showed **Resume Session** and reopened the camera without a stuck camera-access message.
- Earlier Android and iPhone recovery checks used properties that already had drafts. A fresh no-photo property check is pending on both apps. The iPhone empty-session change is installed in red Debug, but must not be treated as verified until that check passes.
- The iPhone change removes automatic draft publication during startup, foreground refresh, property tap, and first-photo save. Only an explicit online Save Draft & Exit may publish Draft and release that property's occupancy. The camera view now receives the lease generation already granted by Session View and clears the checking message after successful renewal.

## Rollout limit

The two-minute lease migration is already deployed. The cumulative branches include its source so a database rebuild remains possible. The App Store and Play Store builds do not call these RPCs and can still capture without this checkout. The new clients fence their camera entry and shutter, while direct shot-row and storage writes are not fenced by the lease. A server write fence would need a version cutoff and an allowance for background uploads of photos already saved before Save Draft & Exit. Do not treat successful compilation as proof of cross-device behavior.

## Required device test

1. On iPhone A, open a test property's session picker. On Android B with the same account, tap a different test property. Android must show the owner device on Session View without opening its picker or camera. Repeat in reverse. Cancel the first picker and verify the other device can then enter.
2. Save Draft & Exit on the source, confirm its photo uploads are cloud-backed, then Move Draft on the target. Verify the source becomes read-only and the target captures.
3. Interrupt network on a camera that was opened online. Both apps must still save photos locally. After two minutes, the second device can claim the expired lease. Restore the first device's connection; it must close if the lease was taken and keep its local-only photos for recovery.
4. Force-close the holder. After lease expiry, the other device can claim. Relaunch the old device and verify it cannot continue capture or release the new generation.
5. Exercise Android's external camera fallback, rapid shutter taps, report completion, and draft photo upload around handoff. Check server rows and storage for duplicate or stale writes.
