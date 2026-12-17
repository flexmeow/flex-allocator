// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.30;

interface IAllocatorVault {

    struct StrategyParams {
        uint256 activation;
        uint256 last_report;
        uint256 current_debt;
        uint256 max_debt;
    }

    function strategies(
        address strategy
    ) external view returns (StrategyParams memory);

    function redeem(
        uint256 shares,
        address receiver,
        address owner,
        uint256 max_loss
    ) external returns (uint256);

}
