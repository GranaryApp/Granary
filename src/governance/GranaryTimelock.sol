// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {TimelockController} from "@openzeppelin/contracts/governance/TimelockController.sol";

/// @title GranaryTimelock
/// @notice Timelock controller that owns every Granary admin function.
/// @dev The minimum delay is fixed at 48 hours. At deployment, the proposer
///      role must be granted to a Safe multisig with at least two of three
///      signers, and the admin role must be renounced after setup so that
///      every admin change waits the full delay.
contract GranaryTimelock is TimelockController {
    /// @notice The contract version.
    uint256 public constant VERSION = 1;

    /// @notice The fixed minimum delay for every scheduled operation.
    uint256 public constant MIN_DELAY = 48 hours;

    /// @notice Creates the timelock with a fixed 48-hour minimum delay.
    /// @param proposers The addresses that may schedule operations. At deployment this must be the Safe multisig.
    /// @param executors The addresses that may execute ready operations.
    /// @param admin The temporary admin used for setup. This role must be renounced after setup.
    constructor(address[] memory proposers, address[] memory executors, address admin)
        TimelockController(MIN_DELAY, proposers, executors, admin)
    {}
}
