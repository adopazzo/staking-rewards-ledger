# staking-rewards-ledger

A self-contained staking rewards ledger written for solc 0.8.x. Rewards accrue per second against each account's staked balance; this repository models accounting only and leaves token transfers to the integrating contract.

## Quick start

Compile the contract with the bundled helper:

```sh
git clone https://github.com/adopazzo/staking-rewards-ledger.git
cd staking-rewards-ledger
./scripts/compile.sh build StakingRewards
```

The helper expects `solc` on `PATH` and writes `<Contract>.abi` and `<Contract>.bin` into the output directory.

## Flags

| Flag / argument | Default | Meaning |
| --- | --- | --- |
| `$1` output dir | `build` | Directory where ABI and bytecode files are written. Created when missing. |
| `$2` contract name | `StakingRewards` | Contract name used in the artifact path message. |
| `--optimize` | always on | Enabled by the compile helper for smaller deployment bytecode. |
| `--bin --abi` | always on | Both artifacts are emitted; neither is optional. |
| `--help` | not implemented | The helper has no help flag; inspect the script directly. |

Environment:

| Variable | Default | Meaning |
| --- | --- | --- |
| `SOLC_BIN` | `solc` | Optional path to a specific solc executable. |
| `OUT_DIR` | first argument | Can override the output directory for wrapper scripts. |

Exit codes:

| Code | Meaning |
| --- | --- |
| `0` | Compilation finished and artifacts were written. |
| `1` | `solc` reported a compilation error. |
| `2` | Invalid argument or missing output directory permission. |
| `3` | `solc` executable was not found. |

## Sample input and output

```text
$ ./scripts/compile.sh build StakingRewards
solc, the solidity compiler commandline interface
Version: 0.8.24+commit.e11b9ed9.Linux.g++
wrote build/StakingRewards.abi and build/StakingRewards.bin
```

The emitted ABI includes `stake(uint256)`, `withdraw(uint256)`, `claim()`, `earned(address)`, and the batch view helper `earnedBatch(address[])`.

## Contract calls

```text
stake(1000)        -> records 1000 units for the caller
setRewardRate(10)  -> owner sets 10 reward units per second
claim()            -> pays accrued units from the funded reward budget
earned(account)    -> view of the current accrued amount
```

## Tests

There is no external test framework in this repository. Validate the source with:

```sh
solc --bin --abi StakingRewards.sol
```

For local checks, run `bash -n scripts/compile.sh` and compile with your preferred solc 0.8.x binary.
