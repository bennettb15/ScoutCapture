# Cross-device capture checkout

The iOS and Android 2.0.6 integration builds add one camera checkout per signed-in user. They do not change sign-in or per-property locks.

## Contract

- `claim_user_capture_lease` verifies the actor may write the target property. It returns the current owner label if another device holds the checkout.
- One row per user is serialized with a row lock. The checkout expires two minutes after the last successful renewal; an open picker or foreground camera renews every 20 seconds. A force-closed or crashed app stops renewing, so another device may claim after two minutes.
- Each successful claim and release advances the generation. An expired lease needs a new claim. A stale device with an older generation cannot renew or release the newer checkout.
- Session View claims the camera slot before showing the session picker or opening a local draft. The picker renews while visible and returns the slot on Cancel. Online shutters renew the lease. An already-open camera with a locally held lease may keep saving photos offline. A device cannot start a new camera while offline.
- After two minutes offline, another device may claim the expired lease. The offline device cannot know this until it reconnects. On reconnect it checks ownership, closes if another device claimed, and keeps any offline photos only on the original device for recovery. Those photos are not represented as transferred or uploaded from the new owner.
- Save Draft & Exit releases the account checkout after saving the local draft. Existing Move Draft verification still checks the cloud checkpoint and originals. The receiving device claims the account checkout before changing property draft ownership.
- The server lease never copies local-only photos. The existing verified draft handoff remains the condition for transfer.

## Organization handoff and interrupted visits

A writer with access to the property can move a fully synced draft after an explicit online **Save Draft & Exit**. The server checks role, property access, device, lease, latest snapshot and complete photo inventory on each move. The receiving phone verifies the originals before claiming. The session ID stays the same and the previous phone loses write access. A field user who receives another person's draft cannot permanently discard it. The original creator or a manager or owner must hold the draft to discard it.

The account lease and the property checkout have separate timers. After three minutes of inactivity the next recovery pass may pause an interrupted visit, including a partially uploaded one. The original phone can resume it online when the property is free. A teammate can start a separate visit. An empty exit, a force-close or another saved draft does not supersede the first visit.

Only a later completed and exported visit redirects the earlier phone to Gallery recovery. Uploaded originals appear in the web portal Gallery while paused. The phone verifies already uploaded originals and sends missing files on return. Photos that never left the device require that device. See [checkout operations](../supabase/ops/expired-camera-checkouts.md).

## Earlier device verification

- Android Debug reopened an interrupted draft as **Resume Session**, then an explicit online Save Draft & Exit changed it to **Draft**. iPhone Debug showed **Checked Out** while Android had that camera open.
- The updated iPhone Debug 2.0.5 build 6 passed Brian's offline force-close, online force-close, and offline Save Draft & Exit checks on QA Test 10.32: it showed **Resume Session** and reopened the camera without a stuck camera-access message.
- Fresh no-photo recovery checks passed on both Debug apps for offline exit and force-close. The originating device showed Resume Session until an explicit online exit.
- The iPhone change removes automatic draft publication during startup, foreground refresh, property tap, and first-photo save. Only an explicit online Save Draft & Exit may publish Draft and release that property's occupancy. The camera view now receives the lease generation already granted by Session View and clears the checking message after successful renewal.

## Rollout limit

The two-minute lease migration is already deployed. The integration branches include its source so a database rebuild remains possible. The currently published App Store and Play Store builds do not call these RPCs and can still capture without this checkout. The new clients fence their camera entry and shutter, while direct shot-row and storage writes are not fenced by the lease. A server write fence would need a version cutoff and an allowance for background uploads of photos already saved before Save Draft & Exit.

## Required device test

1. On iPhone A, open a test property's session picker. On Android B with the same account, tap a different test property. Android must show the owner device on Session View without opening its picker or camera. Repeat in reverse. Cancel the first picker and verify the other device can then enter.
2. Save Draft & Exit on the source, confirm its photo uploads are cloud-backed, then Move Draft on the target. Verify the source becomes read-only and the target captures.
3. Interrupt network on a camera that was opened online. Both apps must still save photos locally. After two minutes, the second device can claim the expired lease. Restore the first device's connection; it must close if the lease was taken and keep its local-only photos for recovery.
4. Force-close the holder. After lease expiry, the other device can claim. Relaunch the old device and verify it cannot continue capture or release the new generation.
5. Exercise Android's external camera fallback, rapid shutter taps, report completion, and draft photo upload around handoff. Check server rows and storage for duplicate or stale writes.
