// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IStrategy} from "../src/interfaces/IStrategy.sol";

import "./Base.s.sol";

// ---- Usage ----

// deploy:
// forge script script/DeployStrategy.s.sol:DeployStrategy --verify --slow --etherscan-api-key $KEY --rpc-url $RPC_URL --broadcast

contract DeployStrategy is BaseScript {

    // Assets
    address public constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address public constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;

    // Flex Lenders
    address public constant YVUSD_LENDER = 0xD93Dade7Ac8b5d1687da5d074835cB4404Dee8bA; // yvUSD/USDC
    address public constant YSYBOLD_LENDER = 0xf4996Ca4190A1a3e7CF19AbE2F6eb712abd4a03C; // ysyBOLD/USDC
    address public constant YVCRVUSD2_LENDER = 0xc1f281A3643F219636F97F6E687A33704950eC84; // yvcrvUSD-2/USDC
    address public constant YVWETH2_LENDER = 0x0d57098e501D68905fC4B0A3397f7D4Aa4889E36; // yvWETH-2/WETH

    function run() public {
        vm.startBroadcast(_deployerKey());

        // Deploy a Strategy for each market, allowed for its Flex vault
        address _yvUsdStrategy = _deployStrategy("Flex yvUSD/USDC Lender", USDC, YVUSD_LENDER, YVFLEXUSDC);
        address _ysyBoldStrategy = _deployStrategy("Flex ysyBOLD/USDC Lender", USDC, YSYBOLD_LENDER, YVFLEXUSDC);
        address _yvCrvUsd2Strategy = _deployStrategy("Flex yvcrvUSD-2/USDC Lender", USDC, YVCRVUSD2_LENDER, YVFLEXUSDC);
        address _yvWeth2Strategy = _deployStrategy("Flex yvWETH-2/WETH Lender", WETH, YVWETH2_LENDER, YVFLEXWETH);

        console2.log("---------------------------------");
        console2.log("yvUSD/USDC Strategy: ", _yvUsdStrategy);
        console2.log("ysyBOLD/USDC Strategy: ", _ysyBoldStrategy);
        console2.log("yvcrvUSD-2/USDC Strategy: ", _yvCrvUsd2Strategy);
        console2.log("yvWETH-2/WETH Strategy: ", _yvWeth2Strategy);
        console2.log("---------------------------------");

        vm.stopBroadcast();
    }

    function _deployStrategy(
        string memory _name,
        address _asset,
        address _lender,
        address _vault
    ) internal returns (address) {
        // Deploy the Strategy
        IStrategy _strategy = IStrategy(STRATEGY_FACTORY.deploy(_asset, _lender, DEPLOYER, KEEPER, ACCOUNTANT, _name));

        // Set up the Strategy
        _strategy.acceptManagement();
        _strategy.setProfitMaxUnlockTime(0 days);
        _strategy.setAllowed(_vault, true);
        _strategy.setPerformanceFee(0);
        _strategy.setPendingManagement(SMS);

        // Set APR oracle for the strategy
        CENTRAL_APR_ORACLE.setOracle(address(_strategy), STRATEGY_APR_ORACLE);

        // Set report trigger for the strategy
        COMMON_REPORT_TRIGGER.setCustomStrategyTrigger(address(_strategy), FIXED_REPORT_TRIGGER);

        return address(_strategy);
    }

}
