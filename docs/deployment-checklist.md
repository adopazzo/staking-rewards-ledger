# Deployment checklist

1. Compile with `solc --bin --abi StakingRewards.sol` using a 0.8.20 or newer compiler.
2. Confirm the deployed bytecode matches the audited commit.
3. Call `fundRewards` before enabling a non-zero reward rate.
4. Set a conservative `setRewardRate` value and verify `earned` on a test account.
5. Decide whether `paused` should start true for the launch window.
6. Publish the ABI and the reward-rate policy alongside the address.
7. Keep the owner key in a multisig or guarded deployer.
8. Re-run `scripts/compile.sh` after any source change.
