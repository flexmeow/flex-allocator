// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IStrategy} from "../src/interfaces/IStrategy.sol";

import {IVault} from "./interfaces/IVault.sol";

import "./Base.s.sol";

// ---- Usage ----

// forge script script/AddLiquidityBuffers.s.sol:AddLiquidityBuffers --slow --rpc-url $RPC_URL --broadcast

contract AddLiquidityBuffers is BaseScript {

    // yvFlexCapUSDC
    IVault private constant CAP_VAULT = IVault(0x9A0a81c331f34825baeBb180832A659a6Aa5F38C);
    address private constant CAP_STRATEGY = 0x077E765b771c60bf008bbF7Ff06aDd4A03bE2fa3;
    address private constant CAP_BUFFER = 0x89C5B5b72Bf405f70F1369B7e801bC5555f4a797; // USDC to yvUSDS-1 Depositor

    // yvFlexInfiniFiUSDC
    IVault private constant INFINIFI_VAULT = IVault(0x495A949d8b37AcCC28607CaFd02Cb600d9D90bfe);
    address private constant INFINIFI_STRATEGY = 0x08293f210A0ad93CE3C5f11809E43AbA8007F88f;
    address private constant INFINIFI_BUFFER = 0xf57cC63fcFE95c4063bd15110bD581846a43479D; // USDC to yvUSDS-1 Depositor

    function run() public {
        vm.startBroadcast(_deployerKey());

        _addBuffer(CAP_VAULT, CAP_BUFFER, CAP_STRATEGY);
        _addBuffer(INFINIFI_VAULT, INFINIFI_BUFFER, INFINIFI_STRATEGY);

        vm.stopBroadcast();
    }

    function _addBuffer(
        IVault _vault,
        address _buffer,
        address _strategy
    ) internal {
        // Make sure the buffer was deployed for this vault and handed to SMS
        require(IStrategy(_buffer).allowed(address(_vault)), "!buffer");
        require(IStrategy(_buffer).pendingManagement() == SMS || IStrategy(_buffer).management() == SMS, "!sms");

        // The deployer is still the role manager, so it can take its roles back
        _vault.set_role(DEPLOYER, 16383); // ADD_STRATEGY_MANAGER/MAX_DEBT_MANAGER/QUEUE_MANAGER

        // Add the buffer to the vault
        _vault.add_strategy(_buffer);
        _vault.update_max_debt_for_strategy(_buffer, 10_000_000_000 ether); // 10 billion

        // Put it first in the queue, so deposits land in it and withdrawals leave from it
        address[] memory _queue = new address[](2);
        _queue[0] = _buffer;
        _queue[1] = _strategy;
        _vault.set_default_queue(_queue);

        _vault.set_role(DEPLOYER, 0);
    }

}
