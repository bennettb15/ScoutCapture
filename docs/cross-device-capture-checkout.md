# Cross-device capture checkout (staged)

This branch stages one camera checkout per signed-in user across iOS and Android. It does not change sign-in, property locks, or release versions.

## Contract

- `claim_user_capture_lease` verifies the actor may write the target property. It returns the current owner label if another device holds the checkout.
- One row per user is serialized with a row lock. The checkout expires two minutes after the last successful renewal; an open picker or foreground camera renews every 20 seconds. A force-closed or crashed app stops renewing, so another device may claim after two minutes.
- Each successful claim and release advances the generation. An expired lease needs a new claim. A stale device with an older generation cannot renew or release the newer checkout.
- Session View claims the camera slot before showing the session picker or opening a local draft. The picker renews while visible and returns the slot on Cancel. Every shutter in the new clients performs an online renewal. If renewal fails, new capture pauses. A device that loses connectivity cannot take new photos under the strict one-device rule.
- Save Draft & Exit releases the account checkout after saving the local draft. Existing Move Draft verification still checks the cloud checkpoint and originals. The receiving device claims the account checkout before changing property draft ownership.
- The server lease never copies local-only photos. The existing verified draft handoff remains the condition for transfer.

## Rollout limit

The migration is deployed to the live Supabase project (`chlvazmtucoszicehtnm`) for device testing. The production push dry run listed only `202612130001_user_capture_lease.sql`; the applied migration record, table, RLS, three functions, two-minute claim/renew expiry, and authenticated/anonymous permissions were verified afterward. The lease table had zero rows at verification. This branch is not ready to merge or ship until both updated clients pass device testing. The published iOS and Android builds do not call these RPCs, so they retain their previous capture behavior.

The updated clients save each captured photo to the local draft and start an asynchronous upload. That upload may finish after Save Draft & Exit or Move Draft releases the camera slot. The one-camera workflow therefore gates **new capture** at Session View and shutter, while allowing previously saved draft photos to finish uploading. It does not require a per-photo capture ticket. A stronger server rule that rejects shot-row or storage writes from older or untrusted clients would require capture-time authorization evidence and a minimum-version cutoff; that is separate from this camera checkout.

Coordinate a minimum supported version and both store releases before enabling this gate in production. Do not treat successful compilation as proof of cross-device behavior.

## Required device test

1. On iPhone A, open a test property's session picker. On Android B with the same account, tap a different test property. Android must show the owner device on Session View without opening its picker or camera. Repeat in reverse. Cancel the first picker and verify the other device can then enter.
2. Save Draft & Exit on the source, confirm its photo uploads are cloud-backed, then Move Draft on the target. Verify the source becomes read-only and the target captures.
3. Interrupt network on the holder before shutter and during heartbeat. The shutter must pause; saved local photos must remain. Restore network and verify the holder can renew if the lease was not taken.
4. Force-close the holder. After lease expiry, the other device can claim. Relaunch the old device and verify it cannot continue capture or release the new generation.
5. Exercise Android's external camera fallback, rapid shutter taps, report completion, and draft photo upload around handoff. Check server rows and storage for duplicate or stale writes.
