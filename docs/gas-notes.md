# Gas and storage notes

`StakingRewards` is intentionally accounting-only. It stores staked balances and reward debt, not token balances.

## Storage layout

- `owner`, `paused`, and the reward-rate fields occupy fixed slots.
- Each account uses three mapping entries: `stakedBalance`, `userRewardPerTokenPaid`, and `rewards`.
- `rewardBudget` and `rewardsPaid` track the funded reward pool without token transfers.

## Accrual path

The accumulator scales by `1e18`. A write path updates `rewardPerTokenStored`, checkpoints the caller, and then applies the balance change. A claim checks `availableRewards()` before zeroing the account reward.

## Bounds

- Per-account stake is capped by `MAX_ACCOUNT_STAKE`.
- Total stake is capped by `MAX_TOTAL_STAKE`.
- Reward rate is capped by `MAX_REWARD_RATE`.
- The funded budget is capped by `MAX_REWARD_BUDGET`.

## Batching

`stakeBatch` sums amounts before a single storage update. `earnedBatch` is view-only and returns one entry per account. Batch length is not capped; callers should keep arrays small enough for the block gas limit.
