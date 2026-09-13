# Timer, rewards, and recovery rules

This document records the product rules implemented by the timer settlement seam.

## Recovery and lifecycle

- A persisted focus, break-ready, active-break, or paused-break session remains unfinished after process restart. The app pauses the recovered state and requires an explicit `이어하기` or `종료하고 저장` choice; it never auto-settles merely because the process restarted.
- Today's Records projects the unfinished session separately from settled history. This projection includes the current focus/break actuals and is explicitly marked as not yet reflected in rewards or missions.
- Snapshot v3 stores the exact phase, remaining time, cycle configuration, primary and group goals, ordered focus/break timeline, current break duration, and stable settlement ID. Snapshot v1 and v2 remain readable and migrate missing fields.
- An active focus that passed its recorded deadline receives only the remainder of that already-started focus interval. A paused focus and the restart-choice wait never accrue unattended time.
- An active break may accrue only until its recorded deadline. If it expires while the process is absent, the completed break is retained and a fresh full focus interval is staged without crediting post-deadline absence as focus.
- In the ordinary same-process background flow, an expired break starts a new full focus interval when the app returns. Time after the break deadline is never retroactively counted as focus.
- Final settlement records any positive focus duration, including sub-minute sessions; gem thresholds still apply naturally and no artificial one-minute credit is added.
- Session history is written only by final settlement. Recovery preserves the original settlement ID, so replay does not duplicate StudyData, quest counters, rewards, or history.

## Gem economy (ledger v2)

- Base reward: 5 gems for each cumulative 5 focused minutes per user/day, capped at 120 base gems/day.
- Goal completion bonus (no partial payout):
  - 15 to under 30 minutes: 10 gems
  - 30 to under 60 minutes: 15 gems
  - 1 to under 3 hours: 20 gems
  - 3 to under 6 hours: 30 gems
  - 6 hours or more: 40 gems
- Each stable goal identity can claim one completion bonus per day even if its target changes. Combined goal bonuses are capped at 60 gems/day, including group goals. Attendance remains a separate idempotent claim.
- A 25-minute session therefore earns 25 base gems and, when it completes an eligible 15-to-30-minute goal, 10 additional goal gems. Daily missions remain a separate explicit 15 gems each.
- Existing theme/accessory prices are unchanged.

### Upgrade tradeoff

Ledger v1 balances and receipts are preserved; no gems are removed. On the first v2 settlement, persisted v1 daily point credits (or daily EXP credits when point credits are unavailable) establish the historical focused-minute baseline. The settlement pays only the base-gem difference between that baseline and current cumulative focus, so a new session completed after upgrade is paid without re-paying older focus. The EXP fallback remains sufficient when capped at 120 minutes because the v2 base-gem entitlement also reaches its cap at 120 focused minutes.

If v1 already recorded any goal entitlement that day, that day is treated as having exhausted the new goal-bonus pool. The old partial-payout records cannot reliably reveal which stable goal identities already received value under the new completion-only schedule, so this deliberately favors avoiding duplicate upgrade windfalls. This limitation affects only same-day goal bonuses during migration, not base gems, balances, or receipts.

## Missions and notifications

- Mission 1 focused minutes are projected from the day's authoritative `StudyData`, not accumulated from truncated per-session minute counters. Mission 2 and 3 remain final-settlement counters.
- Refresh, claim, date reset, and settlement-counter updates run through `DailyQuestStore`'s shared queue. Timer settlement must call `recordSettlement`; it must not reset or increment quest keys directly. Otherwise a refresh that observed yesterday can reset after a timer increment and lose the new session/interval, or a midnight refresh can erase a valid prior-day claim that was already requested.
- Garden state refreshes from Hive changes and whenever the cached Garden tab becomes active. Claims re-check persisted completion/claim state before adding 15 gems.
- iOS does not post the Android-style ongoing local notification because Darwin notifications cannot show the Android chronometer. Completion alerts remain local notifications.
- iOS ongoing state uses one serialized ActivityKit upsert/end stream. ActivityKit authorization is a typed status separate from local-notification permission, and ActivityKit content is marked stale at its timer deadline.
- Background notification cancellation/scheduling runs in a serialized, generation-guarded queue so an older lifecycle transition cannot overwrite the latest one.
