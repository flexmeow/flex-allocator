// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {StrategyFactory} from "../src/StrategyFactory.sol";
import {StrategyAprOracle} from "../src/periphery/StrategyAprOracle.sol";

import "./Base.s.sol";

// ---- Usage ----

// deploy:
// forge script script/DeployStrategyFactory.s.sol:DeployStrategyFactory --verify --slow --etherscan-api-key $KEY --rpc-url $RPC_URL --broadcast

contract DeployStrategyFactory is BaseScript {

    bool public isTest;
    address public deployerAddress;

    // Deployed contracts
    StrategyFactory public strategyFactory;
    StrategyAprOracle public strategyAprOracle;

    function run() public {
        uint256 _pk = isTest ? 42_069 : _deployerKey();

        // Derive deployer address from private key
        deployerAddress = vm.addr(_pk);

        vm.startBroadcast(_pk);

        // Deploy the StrategyFactory. Outside of tests, reuse the live StrategyAprOracle
        strategyFactory = new StrategyFactory();
        strategyAprOracle = isTest ? new StrategyAprOracle() : StrategyAprOracle(STRATEGY_APR_ORACLE);

        if (isTest) {
            vm.label({account: address(strategyFactory), newLabel: "StrategyFactory"});
            vm.label({account: address(strategyAprOracle), newLabel: "StrategyAprOracle"});
        } else {
            console2.log("---------------------------------");
            console2.log("Strategy Factory: ", address(strategyFactory));
            console2.log("Strategy APR Oracle: ", address(strategyAprOracle));
            console2.log("---------------------------------");
        }

        vm.stopBroadcast();
    }

}
