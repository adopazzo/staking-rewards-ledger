// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title StakingRewards
/// @notice Accounting-only staking ledger with per-second reward accrual.
/// @dev This contract records balances and rewards but does not move tokens.
/// Integrators can wrap stake, withdraw, and claim with token transfers.
interface IStakingRewards {
    /// @notice Records a new stake for the caller.
    function stake(uint256 amount) external;

    /// @notice Removes staked units from the caller.
    function withdraw(uint256 amount) external;

    /// @notice Claims all currently accrued rewards for the caller.
    function claim() external returns (uint256 reward);

    /// @notice Returns the reward currently accrued to an account.
    function earned(address account) external view returns (uint256);

    /// @notice Returns the total number of staked units.
    function totalStaked() external view returns (uint256);
}

/// @notice Reward math shared by the staking contract.
library RewardMath {
    /// @notice Fixed-point scale used for reward-per-token accounting.
    uint256 internal constant SCALE = 1e18;

    /// @notice Computes the current global reward-per-token accumulator.
    /// @param rewardRate Reward units accrued per second.
    /// @param totalStaked_ Total staked units.
    /// @param lastUpdateTime Timestamp of the previous checkpoint.
    /// @param stored Previously checkpointed accumulator.
    /// @return updated The accumulator at block.timestamp.
    function rewardPerToken(
        uint256 rewardRate,
        uint256 totalStaked_,
        uint256 lastUpdateTime,
        uint256 stored
    ) internal view returns (uint256 updated) {
        if (totalStaked_ == 0 || block.timestamp <= lastUpdateTime) {
            return stored;
        }
        uint256 elapsed = block.timestamp - lastUpdateTime;
        return stored + (elapsed * rewardRate * SCALE) / totalStaked_;
    }

    /// @notice Computes earned rewards from an accumulator delta.
    /// @param balance Staked balance for the account.
    /// @param currentAccumulator Current global accumulator.
    /// @param paidAccumulator Last accumulator checkpoint for the account.
    /// @param pending Previously stored rewards for the account.
    /// @return amount Reward units accrued to the account.
    function earned(
        uint256 balance,
        uint256 currentAccumulator,
        uint256 paidAccumulator,
        uint256 pending
    ) internal pure returns (uint256 amount) {
        if (currentAccumulator <= paidAccumulator) {
            return pending;
        }
        uint256 delta = currentAccumulator - paidAccumulator;
        return pending + (balance * delta) / SCALE;
    }
}

/// @title StakingRewards
/// @notice Tracks staked units and per-second reward accrual for each account.
contract StakingRewards is IStakingRewards {
    uint256 public constant REWARD_PRECISION = 1e18;
    uint256 public constant MAX_REWARD_RATE = 1e18;
    uint256 public constant MAX_ACCOUNT_STAKE = 1e30;
    uint256 public constant MAX_TOTAL_STAKE = 1e36;
    uint256 public constant MAX_REWARD_BUDGET = 1e36;

    address public owner;
    bool public paused;

    uint256 public rewardRate;
    uint256 public lastUpdateTime;
    uint256 public rewardPerTokenStored;
    uint256 public override totalStaked;
    uint256 public rewardBudget;
    uint256 public rewardsPaid;

    mapping(address => uint256) public stakedBalance;
    mapping(address => uint256) public userRewardPerTokenPaid;
    mapping(address => uint256) public rewards;

    error NotOwner();
    error ContractPaused();
    error ZeroAmount();
    error InsufficientStake();
    error StakeTooLarge();
    error RateTooHigh();
    error BudgetTooLow();
    error InvalidOwner();

    event Staked(address indexed account, uint256 amount, uint256 totalStaked);
    event Withdrawn(address indexed account, uint256 amount, uint256 totalStaked);
    event RewardPaid(address indexed account, uint256 reward);
    event RewardRateUpdated(uint256 rewardRate);
    event RewardsFunded(address indexed funder, uint256 amount, uint256 budget);
    event PausedSet(bool paused);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier whenNotPaused() {
        if (paused) revert ContractPaused();
        _;
    }

    modifier updateReward(address account) {
        rewardPerTokenStored = currentRewardPerToken();
        lastUpdateTime = block.timestamp;
        if (account != address(0)) {
            rewards[account] = earned(account);
            userRewardPerTokenPaid[account] = rewardPerTokenStored;
        }
        _;
    }

    constructor() {
        owner = msg.sender;
        lastUpdateTime = block.timestamp;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    /// @notice Adds staked units for the caller.
    /// @param amount Units to add to the caller's staked balance.
    function stake(uint256 amount) external override whenNotPaused updateReward(msg.sender) {
        _stake(msg.sender, amount);
    }

    /// @notice Adds several staked amounts in one transaction.
    /// @param amounts Units to add, summed before the storage update.
    /// @return total Sum of the supplied amounts.
    function stakeBatch(uint256[] calldata amounts) external whenNotPaused updateReward(msg.sender) returns (uint256 total) {
        uint256 length = amounts.length;
        if (length == 0) revert ZeroAmount();
        for (uint256 i = 0; i < length; i++) {
            total += amounts[i];
        }
        if (total == 0) revert ZeroAmount();
        _stake(msg.sender, total);
    }

    /// @notice Removes staked units from the caller without claiming rewards.
    /// @param amount Units to remove from the caller's staked balance.
    function withdraw(uint256 amount) external override whenNotPaused updateReward(msg.sender) {
        if (amount == 0) revert ZeroAmount();
        uint256 balance = stakedBalance[msg.sender];
        if (amount > balance) revert InsufficientStake();
        unchecked {
            stakedBalance[msg.sender] = balance - amount;
            totalStaked -= amount;
        }
        emit Withdrawn(msg.sender, amount, totalStaked);
    }

    /// @notice Claims all currently accrued rewards for the caller.
    /// @return reward Accrued reward units paid from the funded budget.
    function claim() external override whenNotPaused updateReward(msg.sender) returns (uint256 reward) {
        reward = rewards[msg.sender];
        if (reward == 0) revert ZeroAmount();
        if (reward > availableRewards()) revert BudgetTooLow();
        rewards[msg.sender] = 0;
        rewardsPaid += reward;
        emit RewardPaid(msg.sender, reward);
        return reward;
    }

    /// @notice Updates the reward rate used by future accrual.
    /// @param newRate Reward units accrued per second.
    function setRewardRate(uint256 newRate) external onlyOwner updateReward(address(0)) {
        if (newRate > MAX_REWARD_RATE) revert RateTooHigh();
        rewardRate = newRate;
        emit RewardRateUpdated(newRate);
    }

    /// @notice Adds reward units to the claimable budget.
    /// @param amount Reward units to make available for claims.
    function fundRewards(uint256 amount) external onlyOwner {
        if (amount == 0) revert ZeroAmount();
        if (amount > MAX_REWARD_BUDGET - rewardBudget) revert BudgetTooLow();
        rewardBudget += amount;
        emit RewardsFunded(msg.sender, amount, rewardBudget);
    }

    /// @notice Pauses or unpauses state-changing staking calls.
    /// @param value True to block stake, withdraw, claim, and stakeBatch.
    function setPaused(bool value) external onlyOwner {
        paused = value;
        emit PausedSet(value);
    }

    /// @notice Transfers administrative control to a new owner.
    /// @param newOwner Address that will own the contract.
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert InvalidOwner();
        address previous = owner;
        owner = newOwner;
        emit OwnershipTransferred(previous, newOwner);
    }

    /// @notice Returns the reward currently accrued to an account.
    /// @param account Address to inspect.
    /// @return amount Reward units accrued but not yet claimed.
    function earned(address account) public view override returns (uint256) {
        uint256 current = currentRewardPerToken();
        return RewardMath.earned(
            stakedBalance[account],
            current,
            userRewardPerTokenPaid[account],
            rewards[account]
        );
    }

    /// @notice Returns accrued rewards for several accounts.
    /// @param accounts Addresses to inspect.
    /// @return amounts One accrued reward value per account.
    function earnedBatch(address[] calldata accounts) external view returns (uint256[] memory amounts) {
        uint256 length = accounts.length;
        amounts = new uint256[](length);
        for (uint256 i = 0; i < length; i++) {
            amounts[i] = earned(accounts[i]);
        }
    }

    /// @notice Returns the unclaimed reward budget.
    /// @return amount Reward units still available for claims.
    function availableRewards() public view returns (uint256) {
        if (rewardsPaid >= rewardBudget) {
            return 0;
        }
        return rewardBudget - rewardsPaid;
    }

    /// @notice Returns the accumulator at the current timestamp.
    /// @return amount Current global reward-per-token accumulator.
    function currentRewardPerToken() public view returns (uint256) {
        return RewardMath.rewardPerToken(
            rewardRate,
            totalStaked,
            lastUpdateTime,
            rewardPerTokenStored
        );
    }

    function _stake(address account, uint256 amount) internal {
        if (amount == 0) revert ZeroAmount();
        uint256 balance = stakedBalance[account];
        if (amount > MAX_ACCOUNT_STAKE - balance) revert StakeTooLarge();
        if (amount > MAX_TOTAL_STAKE - totalStaked) revert StakeTooLarge();
        stakedBalance[account] = balance + amount;
        totalStaked += amount;
        emit Staked(account, amount, totalStaked);
    }
}
