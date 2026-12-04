// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Initializable} from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IGranaryFactory, IYieldReserve, IWETH} from "./interfaces/Interfaces.sol";
import {IStrategy} from "./strategies/IStrategy.sol";

/// @title Silo
/// @notice One isolated vault per depositor and risk profile.
/// @dev Only the owner can deposit, withdraw, claim yield, recall all funds,
///      and set the claim schedule. The executor may deploy and recall capital
///      within the immutable deployment cap and may credit yield from the
///      pre-funded reserve. Withdrawals always go to the owner. Withdrawals,
///      recalls, and yield claims are never pausable. A withdrawal that would
///      push deployed funds above the cap reverts; the owner recalls first and
///      then withdraws. When a strategy returns more than the amount deployed
///      to it, the excess is folded into principal so that earnings are always
///      withdrawable by the owner.
contract Silo is Initializable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /// @notice The contract version.
    uint256 public constant VERSION = 1;

    /// @notice The maximum number of strategies one Silo may use.
    uint256 public constant MAX_STRATEGIES = 8;

    /// @notice The basis point denominator.
    uint256 public constant BPS_DENOMINATOR = 10_000;

    /// @notice The yield claim schedule chosen by the owner.
    enum ClaimSchedule {
        Manual,
        Weekly,
        Monthly
    }

    /// @notice The Silo owner. Immutable after initialization.
    address public owner;

    /// @notice The deposit asset. For native ETH Silos this is the WETH address.
    address public asset;

    /// @notice The WETH address used to wrap native ETH deposits.
    address public weth;

    /// @notice The factory that created this Silo.
    address public factory;

    /// @notice The risk profile identifier. Immutable after initialization.
    uint8 public profileId;

    /// @notice The deployment cap in basis points, snapshotted at creation.
    uint16 public deployCapBps;

    /// @notice The minimum deposit snapshotted at creation.
    uint256 public minDeposit;

    /// @notice The total principal, including folded strategy earnings.
    uint256 public principal;

    /// @notice The amount currently deployed across all strategies.
    uint256 public deployed;

    /// @notice The credited but unclaimed yield, backed by the yield reserve.
    uint256 public creditedYield;

    /// @notice The current claim schedule.
    ClaimSchedule public claimSchedule;

    /// @notice The timestamp of the last yield claim. Zero before the first claim.
    uint256 public lastClaimAt;

    /// @notice The amount deployed to each strategy.
    mapping(address strategy => uint256 amount) public deployedPerStrategy;

    /// @notice Whether a strategy is already tracked by this Silo.
    mapping(address strategy => bool tracked) public isTrackedStrategy;

    /// @notice Every strategy this Silo has deployed to.
    address[] public strategiesUsed;

    /// @notice Emitted when the owner deposits.
    /// @param amount The amount actually received.
    event Deposited(uint256 amount);

    /// @notice Emitted when the owner withdraws principal.
    /// @param amount The amount withdrawn.
    event Withdrawn(uint256 amount);

    /// @notice Emitted when capital is deployed to a strategy.
    /// @param strategy The strategy that received the capital.
    /// @param amount The amount deployed.
    event Deployed(address indexed strategy, uint256 amount);

    /// @notice Emitted when capital is recalled from a strategy.
    /// @param strategy The strategy that returned the capital.
    /// @param amount The amount actually returned.
    event Recalled(address indexed strategy, uint256 amount);

    /// @notice Emitted when a strategy returns less than the settled amount and the shortfall is booked as a loss.
    /// @param strategy The strategy that returned less than settled.
    /// @param loss The shortfall deducted from principal.
    event LossRealized(address indexed strategy, uint256 loss);

    /// @notice Emitted alongside LossRealized when the strategy still holds residual value for this Silo.
    /// @dev The loss amount is identical to the LossRealized amount: the loss
    ///      booking itself is unchanged and is never reduced by this label.
    ///      This event only marks the loss as provisional because the strategy
    ///      still reports value for this Silo after the recall (for example
    ///      WETH proceeds an exit could not swap yet), which is recovered as
    ///      earnings on a later recall. UIs should show such a loss as
    ///      temporary until the residual is recovered or finally settled.
    /// @param strategy The strategy that returned less than settled.
    /// @param loss The shortfall deducted from principal (same as LossRealized).
    /// @param residualValue The value the strategy still reports for this Silo.
    event LossProvisional(address indexed strategy, uint256 loss, uint256 residualValue);

    /// @notice Emitted when recallAll skips a strategy whose exit call failed.
    /// @param strategy The strategy that could not be recalled.
    event RecallSkipped(address indexed strategy);

    /// @notice Emitted when yield is credited from the reserve.
    /// @param amount The amount credited.
    event YieldCredited(uint256 amount);

    /// @notice Emitted when the owner claims yield.
    /// @param amount The amount claimed.
    event YieldClaimed(uint256 amount);

    /// @notice Emitted when the owner sets the claim schedule.
    /// @param schedule The new claim schedule.
    event ClaimScheduleSet(ClaimSchedule schedule);

    /// @notice Thrown when a zero address is supplied where an address is required.
    error ZeroAddress();

    /// @notice Thrown when a zero amount is supplied where an amount is required.
    error ZeroAmount();

    /// @notice Thrown when the caller is not the Silo owner.
    error NotOwner();

    /// @notice Thrown when the caller is neither the owner nor the executor.
    error NotOwnerOrExecutor();

    /// @notice Thrown when the caller is not the executor.
    error NotExecutor();

    /// @notice Thrown when new deposits and deployments are paused.
    error DepositsPaused();

    /// @notice Thrown when a deposit is below the minimum.
    error BelowMinimum();

    /// @notice Thrown when a deposit would exceed the per-Silo cap.
    error AboveSiloCap();

    /// @notice Thrown when a withdrawal exceeds the free principal.
    error ExceedsFree();

    /// @notice Thrown when a withdrawal would push deployed funds above the cap.
    error WithdrawBreachesCap();

    /// @notice Thrown when a deployment would exceed the deployment cap.
    error ExceedsCap();

    /// @notice Thrown when a deployment would exceed the per-strategy weight.
    error ExceedsStrategyWeight();

    /// @notice Thrown when a strategy is not approved for this profile.
    error StrategyNotApproved();

    /// @notice Thrown when a strategy asset does not match the Silo asset.
    error StrategyAssetMismatch();

    /// @notice Thrown when a strategy accepts a different amount than requested.
    error StrategyAcceptedMismatch();

    /// @notice Thrown when a strategy reports a returned amount that differs from what it actually sent.
    error StrategyReturnMismatch();

    /// @notice Thrown when a self-call-only function is called by another account.
    error NotSelf();

    /// @notice Thrown when a recall exceeds the amount deployed to a strategy.
    error ExceedsDeployed();

    /// @notice Thrown when this Silo already tracks the maximum number of strategies.
    error TooManyStrategies();

    /// @notice Thrown when native ETH is used with a non-WETH Silo.
    error NotNativeSilo();

    /// @notice Thrown when the yield reserve has not been configured.
    error ReserveNotSet();

    /// @notice Thrown when there is no credited yield to claim.
    error NoYield();

    /// @notice Thrown when the claim schedule does not yet allow a claim.
    error ClaimTooEarly();

    /// @notice Thrown when native ETH arrives from an unexpected sender.
    error StrayEth();

    /// @notice Thrown when sending native ETH to the owner fails.
    error EthSendFailed();

    /// @notice Disables initializers on the implementation contract.
    constructor() {
        _disableInitializers();
    }

    /// @notice Initializes a Silo clone. Callable exactly once.
    /// @param owner_ The Silo owner.
    /// @param asset_ The deposit asset. For native ETH Silos this is the WETH address.
    /// @param weth_ The WETH address.
    /// @param profileId_ The risk profile identifier.
    /// @param deployCapBps_ The deployment cap in basis points.
    /// @param factory_ The factory that created this Silo.
    function initialize(
        address owner_,
        address asset_,
        address weth_,
        uint8 profileId_,
        uint16 deployCapBps_,
        address factory_
    ) external initializer {
        if (owner_ == address(0) || asset_ == address(0) || weth_ == address(0) || factory_ == address(0)) {
            revert ZeroAddress();
        }
        owner = owner_;
        asset = asset_;
        weth = weth_;
        profileId = profileId_;
        deployCapBps = deployCapBps_;
        factory = factory_;
        minDeposit = IGranaryFactory(factory_).minDeposit(asset_);
        claimSchedule = ClaimSchedule.Manual;
    }

    /// @notice Accepts native ETH only from the WETH contract during unwrapping.
    receive() external payable {
        if (msg.sender != weth) revert StrayEth();
    }

    /// @notice Deposits the Silo asset. Owner only.
    /// @dev The received amount is measured by balance difference.
    /// @param amount The amount to deposit.
    function deposit(uint256 amount) external nonReentrant {
        _onlyOwner();
        _requireNotPaused();
        if (amount == 0) revert ZeroAmount();
        uint256 balanceBefore = IERC20(asset).balanceOf(address(this));
        IERC20(asset).safeTransferFrom(msg.sender, address(this), amount);
        uint256 received = IERC20(asset).balanceOf(address(this)) - balanceBefore;
        _recordDeposit(received);
    }

    /// @notice Deposits native ETH into a WETH Silo by wrapping it. Owner only.
    function depositETH() external payable nonReentrant {
        _onlyOwner();
        _requireNotPaused();
        if (asset != weth) revert NotNativeSilo();
        if (msg.value == 0) revert ZeroAmount();
        IWETH(weth).deposit{value: msg.value}();
        _recordDeposit(msg.value);
    }

    /// @notice Withdraws free principal to the owner. Owner only. Never pausable.
    /// @param amount The amount to withdraw.
    function withdraw(uint256 amount) external nonReentrant {
        _onlyOwner();
        _withdraw(amount);
        IERC20(asset).safeTransfer(owner, amount);
    }

    /// @notice Withdraws free principal as native ETH to the owner. Owner only. Never pausable.
    /// @param amount The amount to withdraw.
    function withdrawETH(uint256 amount) external nonReentrant {
        _onlyOwner();
        if (asset != weth) revert NotNativeSilo();
        _withdraw(amount);
        IWETH(weth).withdraw(amount);
        (bool success,) = owner.call{value: amount}("");
        if (!success) revert EthSendFailed();
    }

    /// @notice Deploys capital to an approved strategy. Executor only.
    /// @param strategy The strategy to deploy to.
    /// @param amount The amount to deploy.
    function deploy(address strategy, uint256 amount) external nonReentrant {
        _onlyExecutor();
        _requireNotPaused();
        if (strategy == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        IGranaryFactory factory_ = IGranaryFactory(factory);
        if (!factory_.isStrategyApprovedForProfile(profileId, strategy)) revert StrategyNotApproved();
        if (IStrategy(strategy).asset() != asset) revert StrategyAssetMismatch();
        if (deployed + amount > (principal * deployCapBps) / BPS_DENOMINATOR) revert ExceedsCap();
        uint256 maxForStrategy = (principal * factory_.strategyMaxWeightBps(profileId, strategy)) / BPS_DENOMINATOR;
        if (deployedPerStrategy[strategy] + amount > maxForStrategy) revert ExceedsStrategyWeight();
        if (amount > free()) revert ExceedsFree();
        if (!isTrackedStrategy[strategy]) {
            if (strategiesUsed.length >= MAX_STRATEGIES) revert TooManyStrategies();
            isTrackedStrategy[strategy] = true;
            strategiesUsed.push(strategy);
        }
        deployed += amount;
        deployedPerStrategy[strategy] += amount;
        IERC20(asset).forceApprove(strategy, amount);
        uint256 accepted = IStrategy(strategy).deposit(address(this), amount);
        IERC20(asset).forceApprove(strategy, 0);
        if (accepted != amount) revert StrategyAcceptedMismatch();
        emit Deployed(strategy, amount);
    }

    /// @notice Recalls capital from a strategy. Owner or executor. Never pausable.
    /// @param strategy The strategy to recall from.
    /// @param amount The amount requested.
    function recall(address strategy, uint256 amount) external nonReentrant {
        _onlyOwnerOrExecutor();
        if (strategy == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (amount > deployedPerStrategy[strategy]) revert ExceedsDeployed();
        _recall(strategy, amount, false);
    }

    /// @notice Recalls all capital from one strategy. Owner or executor. Never pausable.
    /// @dev Full exit for a single strategy, including any residual value the
    ///      strategy still reports after the recorded position is settled.
    /// @param strategy The strategy to exit fully.
    function recallAllFrom(address strategy) external nonReentrant {
        _onlyOwnerOrExecutor();
        if (strategy == address(0)) revert ZeroAddress();
        _recall(strategy, 0, true);
    }

    /// @notice Recalls all capital from every strategy. Owner only. Never pausable.
    /// @dev Also calls strategies whose recorded position is fully settled but which
    ///      still report residual value (e.g. leftover proceeds inside a strategy),
    ///      so residual funds stay claimable and are booked as earnings on return.
    ///      Each strategy is exited through a self-call inside try/catch, so one
    ///      failing strategy emits RecallSkipped and never blocks the rest.
    function recallAll() external nonReentrant {
        _onlyOwner();
        uint256 count = strategiesUsed.length;
        for (uint256 i = 0; i < count; i++) {
            address strategy = strategiesUsed[i];
            // slither-disable-next-line calls-loop
            try this.recallOneExternal(strategy) {} catch {
                emit RecallSkipped(strategy);
            }
        }
    }

    /// @notice Self-call target used by recallAll to isolate one strategy exit.
    /// @dev Callable only by this Silo itself, while recallAll holds the
    ///      reentrancy guard. A revert inside this frame rolls back only this
    ///      strategy's accounting, leaving the remaining exits untouched.
    /// @param strategy The strategy to exit fully.
    function recallOneExternal(address strategy) external {
        if (msg.sender != address(this)) revert NotSelf();
        if (deployedPerStrategy[strategy] > 0 || IStrategy(strategy).balanceOf(address(this)) > 0) {
            _recall(strategy, 0, true);
        }
    }

    /// @notice Credits yield from the pre-funded reserve. Executor only.
    /// @param amount The amount to credit.
    function creditYield(uint256 amount) external nonReentrant {
        _onlyExecutor();
        if (amount == 0) revert ZeroAmount();
        address reserve = IGranaryFactory(factory).yieldReserve();
        if (reserve == address(0)) revert ReserveNotSet();
        creditedYield += amount;
        IYieldReserve(reserve).credit(amount);
        emit YieldCredited(amount);
    }

    /// @notice Claims all credited yield to the owner. Owner only. Never pausable.
    function claimYield() external nonReentrant {
        _onlyOwner();
        uint256 amount = creditedYield;
        if (amount == 0) revert NoYield();
        if (lastClaimAt != 0) {
            if (claimSchedule == ClaimSchedule.Weekly && block.timestamp < lastClaimAt + 7 days) {
                revert ClaimTooEarly();
            }
            if (claimSchedule == ClaimSchedule.Monthly && block.timestamp < lastClaimAt + 30 days) {
                revert ClaimTooEarly();
            }
        }
        address reserve = IGranaryFactory(factory).yieldReserve();
        if (reserve == address(0)) revert ReserveNotSet();
        creditedYield = 0;
        lastClaimAt = block.timestamp;
        IYieldReserve(reserve).payout(owner, amount);
        emit YieldClaimed(amount);
    }

    /// @notice Sets the yield claim schedule. Owner only.
    /// @param schedule The new claim schedule.
    function setClaimSchedule(ClaimSchedule schedule) external {
        _onlyOwner();
        claimSchedule = schedule;
        emit ClaimScheduleSet(schedule);
    }

    /// @notice Returns the free principal that is not deployed.
    /// @return The free amount.
    function free() public view returns (uint256) {
        return principal - deployed;
    }

    /// @notice Returns the maximum additional amount the executor may deploy.
    /// @return The deployable amount under the cap and the free balance.
    function maxDeployable() external view returns (uint256) {
        uint256 capAmount = (principal * deployCapBps) / BPS_DENOMINATOR;
        uint256 byCap = capAmount > deployed ? capAmount - deployed : 0;
        uint256 freeAmount = free();
        return byCap < freeAmount ? byCap : freeAmount;
    }

    /// @notice Returns the number of strategies this Silo has deployed to.
    /// @return The strategy count.
    function strategiesUsedCount() external view returns (uint256) {
        return strategiesUsed.length;
    }

    /// @notice Returns residual value a strategy still holds for this Silo after a full exit.
    /// @dev Zero while any amount is still recorded as deployed to the
    ///      strategy, and zero when the strategy balance read fails. UIs can
    ///      use this to label a booked loss as provisional while the residual
    ///      is still recoverable through a later recall. This view never
    ///      changes accounting; LossRealized amounts are never adjusted.
    /// @param strategy The strategy to query.
    /// @return The residual value, in asset terms.
    function residualValue(address strategy) external view returns (uint256) {
        if (deployedPerStrategy[strategy] != 0) return 0;
        return _strategyBalance(strategy);
    }

    /// @notice Records a deposit after the funds have arrived.
    /// @param received The amount actually received.
    function _recordDeposit(uint256 received) internal {
        if (received < minDeposit) revert BelowMinimum();
        uint256 cap = IGranaryFactory(factory).siloCap(asset);
        if (cap != 0 && principal + received > cap) revert AboveSiloCap();
        principal += received;
        IGranaryFactory(factory).recordDeposit(asset, received);
        emit Deposited(received);
    }

    /// @notice Applies withdrawal accounting shared by both withdrawal paths.
    /// @param amount The amount to withdraw.
    function _withdraw(uint256 amount) internal {
        if (amount == 0) revert ZeroAmount();
        if (amount > free()) revert ExceedsFree();
        if (deployed > ((principal - amount) * deployCapBps) / BPS_DENOMINATOR) revert WithdrawBreachesCap();
        principal -= amount;
        IGranaryFactory(factory).recordWithdraw(asset, amount);
        emit Withdrawn(amount);
    }

    // Slither `reentrancy-balance` flags the balance read before the strategy
    // call in _recall. Accepted false positive; see KNOWN-ISSUES.md.
    // slither-disable-start reentrancy-balance
    /// @notice Recalls from one strategy and applies the accounting.
    /// @dev Checks-effects-interactions: the settled amount leaves `deployed`
    ///      before the external strategy call, so the books are already
    ///      consistent while control is outside this contract (every entry
    ///      point is also nonReentrant). The returned amount is measured by
    ///      balance difference and must match the amount the strategy reports,
    ///      so a strategy can never silently keep part of a recall. Any excess
    ///      over the amount deployed to the strategy is folded into principal.
    /// @param strategy The strategy to recall from.
    /// @param amount The amount requested. Ignored when all is true.
    /// @param all True to withdraw the full strategy balance.
    function _recall(address strategy, uint256 amount, bool all) internal {
        // The principal this call settles: `amount` for recall(), or the whole recorded
        // position for a full exit. Exactly the settled amount leaves `deployed`,
        // whatever the strategy actually returns.
        uint256 deployedHere = deployedPerStrategy[strategy];
        uint256 settled = all ? deployedHere : amount;
        deployedPerStrategy[strategy] = deployedHere - settled;
        deployed -= settled;

        uint256 balanceBefore = IERC20(asset).balanceOf(address(this));
        uint256 reported = all
            ? IStrategy(strategy).withdrawAll(address(this))
            : IStrategy(strategy).withdraw(address(this), amount);
        uint256 returned = IERC20(asset).balanceOf(address(this)) - balanceBefore;
        if (reported != returned) revert StrategyReturnMismatch();

        if (returned > settled) {
            uint256 earnings = returned - settled;
            principal += earnings;
            IGranaryFactory(factory).recordEarnings(asset, earnings);
        } else if (returned < settled) {
            // Realized loss: the shortfall reduces principal instead of staying in
            // `deployed` forever, which would block owner withdrawals via the cap.
            uint256 loss = settled - returned;
            principal -= loss;
            IGranaryFactory(factory).recordWithdraw(asset, loss);
            emit LossRealized(strategy, loss);
            // Label only: when the strategy still reports value for this
            // Silo, the booked loss may be recovered as earnings on a later
            // recall. The LossRealized amount above is never reduced.
            uint256 residual = _strategyBalance(strategy);
            if (residual > 0) {
                emit LossProvisional(strategy, loss, residual);
            }
        }

        emit Recalled(strategy, returned);
    }
    // slither-disable-end reentrancy-balance

    /// @notice Returns the value a strategy reports for this Silo, or zero when the read fails.
    /// @dev A reverting or misbehaving balanceOf must never break a recall, so
    ///      the read is isolated and any failure is treated as no residual.
    /// @param strategy The strategy to query.
    /// @return The reported balance, or zero on failure.
    function _strategyBalance(address strategy) internal view returns (uint256) {
        try IStrategy(strategy).balanceOf(address(this)) returns (uint256 balance) {
            return balance;
        } catch {
            return 0;
        }
    }

    /// @notice Reverts unless the caller is the owner.
    function _onlyOwner() internal view {
        if (msg.sender != owner) revert NotOwner();
    }

    /// @notice Reverts unless the caller is the executor.
    function _onlyExecutor() internal view {
        if (msg.sender != IGranaryFactory(factory).executor()) revert NotExecutor();
    }

    /// @notice Reverts unless the caller is the owner or the executor.
    function _onlyOwnerOrExecutor() internal view {
        if (msg.sender != owner && msg.sender != IGranaryFactory(factory).executor()) {
            revert NotOwnerOrExecutor();
        }
    }

    /// @notice Reverts when new deposits and deployments are paused.
    function _requireNotPaused() internal view {
        if (IGranaryFactory(factory).depositsPaused()) revert DepositsPaused();
    }
}
