# Edge cases

- A zero amount is rejected by `stake`, `withdraw`, `claim`, `stakeBatch`, and `fundRewards`.
- `withdraw` does not auto-claim; accrued rewards remain in `rewards` until `claim`.
- A claim larger than `availableRewards()` reverts with `BudgetTooLow`.
- `earned` keeps returning pending rewards after a full withdrawal.
- `setRewardRate` checkpoints the accumulator before changing the rate.
- `earnedBatch` accepts an empty array and returns an empty array.
- `transferOwnership` rejects the zero address.
- Pausing blocks stake, withdraw, claim, and stakeBatch; views remain available.
