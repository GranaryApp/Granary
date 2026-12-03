// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Ownable2Step, Ownable} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {Silo} from "./Silo.sol";

/// @title GranaryFactory
/// @notice Creates per-user Silos and keeps the asset, strategy, and profile registries.
/// @dev This contract holds no user funds and has no withdrawal function. Every
///      admin function is owned by the timelock after setup. The guardian may
///      pause new deposits and deployments only. Revoking a strategy blocks new
///      deployments to it and never blocks recalls or withdrawals. Profile and
///      cap changes apply to new Silos and new deployments only.
contract GranaryFactory is Ownable2Step, ReentrancyGuard {
    /// @notice The contract version.
    uint256 public constant VERSION = 1;

    /// @notice The number of risk profiles.
    uint8 public constant PROFILE_COUNT = 6;

    /// @notice The deployment cap applied to every profile, in basis points.
    uint16 public constant DEPLOY_CAP_BPS = 2000;

    /// @notice The Silo implementation cloned for every new Silo.
    address public immutable siloImplementation;

    /// @notice The WETH address used for native ETH Silos.
    address public immutable weth;

    /// @notice The executor allowed to deploy, recall, and credit yield.
    address public executor;

    /// @notice The guardian allowed to pause new deposits and deployments.
    address public guardian;

    /// @notice The yield reserve used for yield credits and payouts.
    address public yieldReserve;

    /// @notice Whether new deposits and deployments are paused.
    bool public depositsPaused;

    /// @notice The total number of Silos created.
    uint256 public totalSilos;

    /// @notice Whether an asset is supported for new Silos.
    mapping(address asset => bool supported) public isAssetSupported;

    /// @notice The minimum deposit per asset.
    mapping(address asset => uint256 amount) public minDeposit;

    /// @notice The per-Silo principal cap per asset. Zero means no cap.
    mapping(address asset => uint256 amount) public siloCap;

    /// @notice The global principal cap per asset. Zero means no cap.
    mapping(address asset => uint256 amount) public globalCap;

    /// @notice The total tracked principal per asset across all Silos.
    mapping(address asset => uint256 amount) public totalPrincipal;

    /// @notice Whether an address is a Silo created by this factory.
    mapping(address silo => bool registered) public isSilo;

    /// @notice The creation nonce per owner, used in the clone salt.
    mapping(address owner => uint256 nonce) public siloNonce;

    /// @notice Whether a strategy is approved for a risk profile.
    mapping(uint8 profileId => mapping(address strategy => bool approved)) public strategyApproved;

    /// @notice The maximum weight of one strategy per risk profile, in basis points.
    mapping(uint8 profileId => mapping(address strategy => uint16 weightBps)) public strategyMaxWeight;

    /// @notice Every Silo created for an owner.
    mapping(address owner => address[] silos) internal _silosOf;

    /// @notice Emitted when a Silo is created.
    /// @param owner The Silo owner.
    /// @param silo The new Silo address.
    /// @param asset The Silo asset.
    /// @param profileId The risk profile identifier.
    /// @param deployCapBps The deployment cap in basis points.
    event SiloCreated(
        address indexed owner, address indexed silo, address indexed asset, uint8 profileId, uint16 deployCapBps
    );

    /// @notice Emitted when an asset support flag changes.
    /// @param asset The asset.
    /// @param supported The new support flag.
    event AssetSupportSet(address indexed asset, bool supported);

    /// @notice Emitted when a minimum deposit changes.
    /// @param asset The asset.
    /// @param amount The new minimum deposit.
    event MinDepositSet(address indexed asset, uint256 amount);

    /// @notice Emitted when caps change.
    /// @param asset The asset.
    /// @param siloCapAmount The new per-Silo cap.
    /// @param globalCapAmount The new global cap.
    event CapsSet(address indexed asset, uint256 siloCapAmount, uint256 globalCapAmount);

    /// @notice Emitted when a strategy approval changes.
    /// @param profileId The risk profile identifier.
    /// @param strategy The strategy.
    /// @param approved The new approval flag.
    /// @param maxWeightBps The new maximum weight in basis points.
    event StrategyApprovalSet(uint8 indexed profileId, address indexed strategy, bool approved, uint16 maxWeightBps);

    /// @notice Emitted when the executor changes.
    /// @param executor The new executor.
    event ExecutorSet(address indexed executor);

    /// @notice Emitted when the guardian changes.
    /// @param guardian The new guardian.
    event GuardianSet(address indexed guardian);

    /// @notice Emitted when the yield reserve changes.
    /// @param yieldReserve The new yield reserve.
    event YieldReserveSet(address indexed yieldReserve);

    /// @notice Emitted when the deposit pause flag changes.
    /// @param paused The new pause flag.
    event DepositsPauseSet(bool paused);

    /// @notice Thrown when a zero address is supplied where an address is required.
    error ZeroAddress();

    /// @notice Thrown when a profile identifier is out of range.
    error InvalidProfile();

    /// @notice Thrown when an asset is not supported.
    error AssetNotSupported();

    /// @notice Thrown when the caller is not a registered Silo.
    error NotSilo();

    /// @notice Thrown when the caller is not the guardian or the owner.
    error NotGuardian();

    /// @notice Thrown when a deposit would exceed the global cap.
    error AboveGlobalCap();

    /// @notice Thrown when a recorded withdrawal exceeds tracked principal.
    error WithdrawExceedsTracked();

    /// @notice Creates the factory with the two supported assets registered.
    /// @dev The owner must be the timelock after setup. Caps of zero mean no cap
    ///      and must be replaced with conservative values through the timelock
    ///      before public use.
    /// @param initialOwner The initial owner address.
    /// @param siloImplementation_ The Silo implementation address.
    /// @param weth_ The WETH address.
    /// @param usdg_ The USDG address.
    /// @param executor_ The initial executor address.
    /// @param guardian_ The initial guardian address.
    constructor(
        address initialOwner,
        address siloImplementation_,
        address weth_,
        address usdg_,
        address executor_,
        address guardian_
    ) Ownable(initialOwner) {
        if (
            initialOwner == address(0) || siloImplementation_ == address(0) || weth_ == address(0)
                || usdg_ == address(0) || executor_ == address(0) || guardian_ == address(0)
        ) {
            revert ZeroAddress();
        }
        siloImplementation = siloImplementation_;
        weth = weth_;
        executor = executor_;
        guardian = guardian_;
        isAssetSupported[weth_] = true;
        isAssetSupported[usdg_] = true;
        minDeposit[weth_] = 0.005 ether;
        minDeposit[usdg_] = 10_000_000;
    }

    /// @notice Creates a new Silo for the caller.
    /// @param asset The deposit asset. Use the WETH address for native ETH Silos.
    /// @param profileId The risk profile identifier, from 0 to 5.
    /// @return silo The new Silo address.
    function createSilo(address asset, uint8 profileId) external nonReentrant returns (address silo) {
        if (asset == address(0)) revert ZeroAddress();
        if (profileId >= PROFILE_COUNT) revert InvalidProfile();
        if (!isAssetSupported[asset]) revert AssetNotSupported();
        address owner_ = msg.sender;
        uint256 nonce = siloNonce[owner_]++;
        bytes32 salt = keccak256(abi.encode(owner_, profileId, nonce));
        silo = Clones.cloneDeterministic(siloImplementation, salt);
        isSilo[silo] = true;
        _silosOf[owner_].push(silo);
        totalSilos += 1;
        Silo(payable(silo)).initialize(owner_, asset, weth, profileId, DEPLOY_CAP_BPS, address(this));
        emit SiloCreated(owner_, silo, asset, profileId, DEPLOY_CAP_BPS);
    }

    /// @notice Returns every Silo created for an owner.
    /// @param owner_ The owner to query.
    /// @return The Silo addresses.
    function silosOf(address owner_) external view returns (address[] memory) {
        return _silosOf[owner_];
    }

    /// @notice Returns whether a strategy may be used by a risk profile.
    /// @param profileId The risk profile identifier.
    /// @param strategy The strategy address.
    /// @return True when the strategy is approved for the profile.
    function isStrategyApprovedForProfile(uint8 profileId, address strategy) external view returns (bool) {
        return strategyApproved[profileId][strategy];
    }

    /// @notice Returns the maximum weight of one strategy for a risk profile.
    /// @param profileId The risk profile identifier.
    /// @param strategy The strategy address.
    /// @return The maximum weight in basis points of Silo principal.
    function strategyMaxWeightBps(uint8 profileId, address strategy) external view returns (uint16) {
        return strategyMaxWeight[profileId][strategy];
    }

    /// @notice Records a Silo deposit against the global caps. Silos only.
    /// @param asset The deposited asset.
    /// @param amount The deposited amount.
    function recordDeposit(address asset, uint256 amount) external {
        if (!isSilo[msg.sender]) revert NotSilo();
        uint256 cap = globalCap[asset];
        if (cap != 0 && totalPrincipal[asset] + amount > cap) revert AboveGlobalCap();
        totalPrincipal[asset] += amount;
    }

    /// @notice Records a Silo withdrawal against the global caps. Silos only.
    /// @param asset The withdrawn asset.
    /// @param amount The withdrawn amount.
    function recordWithdraw(address asset, uint256 amount) external {
        if (!isSilo[msg.sender]) revert NotSilo();
        if (amount > totalPrincipal[asset]) revert WithdrawExceedsTracked();
        totalPrincipal[asset] -= amount;
    }

    /// @notice Records strategy earnings folded into Silo principal. Silos only.
    /// @param asset The asset the earnings are denominated in.
    /// @param amount The earnings amount.
    function recordEarnings(address asset, uint256 amount) external {
        if (!isSilo[msg.sender]) revert NotSilo();
        totalPrincipal[asset] += amount;
    }

    /// @notice Sets whether an asset is supported for new Silos. Owner only.
    /// @param asset The asset.
    /// @param supported The new support flag.
    function setAssetSupported(address asset, bool supported) external onlyOwner {
        if (asset == address(0)) revert ZeroAddress();
        isAssetSupported[asset] = supported;
        emit AssetSupportSet(asset, supported);
    }

    /// @notice Sets the minimum deposit for an asset. Owner only.
    /// @dev Existing Silos keep the minimum they were created with.
    /// @param asset The asset.
    /// @param amount The new minimum deposit.
    function setMinDeposit(address asset, uint256 amount) external onlyOwner {
        if (asset == address(0)) revert ZeroAddress();
        minDeposit[asset] = amount;
        emit MinDepositSet(asset, amount);
    }

    /// @notice Sets the per-Silo and global principal caps for an asset. Owner only.
    /// @dev A cap of zero means no cap. Caps never block withdrawals or recalls.
    /// @param asset The asset.
    /// @param siloCapAmount The new per-Silo cap.
    /// @param globalCapAmount The new global cap.
    function setCaps(address asset, uint256 siloCapAmount, uint256 globalCapAmount) external onlyOwner {
        if (asset == address(0)) revert ZeroAddress();
        siloCap[asset] = siloCapAmount;
        globalCap[asset] = globalCapAmount;
        emit CapsSet(asset, siloCapAmount, globalCapAmount);
    }

    /// @notice Sets a strategy approval and maximum weight for a profile. Owner only.
    /// @param profileId The risk profile identifier.
    /// @param strategy The strategy.
    /// @param approved The new approval flag.
    /// @param maxWeightBps The new maximum weight in basis points.
    function setStrategyApproval(uint8 profileId, address strategy, bool approved, uint16 maxWeightBps)
        external
        onlyOwner
    {
        if (profileId >= PROFILE_COUNT) revert InvalidProfile();
        if (strategy == address(0)) revert ZeroAddress();
        strategyApproved[profileId][strategy] = approved;
        strategyMaxWeight[profileId][strategy] = maxWeightBps;
        emit StrategyApprovalSet(profileId, strategy, approved, maxWeightBps);
    }

    /// @notice Sets the executor address. Owner only.
    /// @param executor_ The new executor.
    function setExecutor(address executor_) external onlyOwner {
        if (executor_ == address(0)) revert ZeroAddress();
        executor = executor_;
        emit ExecutorSet(executor_);
    }

    /// @notice Sets the guardian address. Owner only.
    /// @param guardian_ The new guardian.
    function setGuardian(address guardian_) external onlyOwner {
        if (guardian_ == address(0)) revert ZeroAddress();
        guardian = guardian_;
        emit GuardianSet(guardian_);
    }

    /// @notice Sets the yield reserve address. Owner only.
    /// @param yieldReserve_ The new yield reserve.
    function setYieldReserve(address yieldReserve_) external onlyOwner {
        if (yieldReserve_ == address(0)) revert ZeroAddress();
        yieldReserve = yieldReserve_;
        emit YieldReserveSet(yieldReserve_);
    }

    /// @notice Pauses or unpauses new deposits and deployments. Guardian or owner only.
    /// @dev This pause never blocks withdrawals, recalls, or yield claims.
    /// @param paused The new pause flag.
    function setDepositsPaused(bool paused) external {
        if (msg.sender != guardian && msg.sender != owner()) revert NotGuardian();
        depositsPaused = paused;
        emit DepositsPauseSet(paused);
    }
}
