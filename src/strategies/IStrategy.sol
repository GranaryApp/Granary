// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @title IStrategy
/// @notice Common interface for every Granary yield strategy.
/// @dev Every strategy keeps a separate accounting balance per Silo. Funds are
///      returned only to the Silo that deposited them.
interface IStrategy {
    /// @notice Returns the asset this strategy accepts from Silos.
    /// @return The asset token address.
    function asset() external view returns (address);

    /// @notice Deposits Silo funds into the strategy.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @param amount The amount of the strategy asset to deposit.
    /// @return accepted The amount actually accepted by the strategy.
    function deposit(address silo, uint256 amount) external returns (uint256 accepted);

    /// @notice Withdraws Silo funds from the strategy back to the Silo.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @param amount The amount of the strategy asset requested.
    /// @return returned The amount actually returned to the Silo.
    function withdraw(address silo, uint256 amount) external returns (uint256 returned);

    /// @notice Withdraws the full Silo balance from the strategy back to the Silo.
    /// @param silo The Silo that owns the funds. The caller must be this Silo.
    /// @return returned The amount actually returned to the Silo.
    function withdrawAll(address silo) external returns (uint256 returned);

    /// @notice Returns the current value of a Silo position, in strategy asset terms.
    /// @param silo The Silo to query.
    /// @return The Silo balance held by this strategy.
    function balanceOf(address silo) external view returns (uint256);
}
