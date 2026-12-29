// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {FlexLenderStrategy} from "../src/Strategy.sol";
import {IStrategy} from "../src/interfaces/IStrategy.sol";

import {InfinifiFlexLenderStrategy} from "../src/integrations/InfinifiStrategy.sol";
import {LidoFlexLenderStrategy} from "../src/integrations/LidoStrategy.sol";

import "./Base.s.sol";

// ---- Usage ----

// deploy:
// forge script script/RedeployStrategies.s.sol:RedeployStrategies --verify --slow -g 250 --etherscan-api-key $KEY --rpc-url $RPC_URL --broadcast

contract RedeployStrategies is BaseScript {

    // Assets
    address public constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address public constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    address public constant SUSDS = 0xa3931d71877C0E7a3148CB7Eb4463524FEc27fbD;

    // Flex Lenders
    address public constant YVUSD_LENDER = 0xD93Dade7Ac8b5d1687da5d074835cB4404Dee8bA; // yvUSD/USDC
    address public constant YVCRVUSD2_LENDER = 0xc1f281A3643F219636F97F6E687A33704950eC84; // yvcrvUSD-2/USDC
    address public constant STCUSD_LENDER = 0x25E69d5256b7c47541C203d2324BE2CD0898b507; // stcUSD/USDC
    address public constant SIUSD_LENDER = 0xd3E15f39A381620c1400cEBd06CF92AD100E0071; // siUSD/USDC
    address public constant YVWETH2_LENDER = 0x0d57098e501D68905fC4B0A3397f7D4Aa4889E36; // yvWETH-2/WETH
    address public constant WSTETH_LENDER = 0xa411c4D26EF24e8A727F1cdeeabf85F1fA50498D; // wstETH/WETH
    address public constant YVUSDS1_LENDER = 0x6aE851335311E76F57D2B5719FA3eB3EA12f7d1e; // yvUSDS-1/sUSDS

    // Ecosystem vaults
    address public constant YVFLEXCAPUSDC = 0x9A0a81c331f34825baeBb180832A659a6Aa5F38C; // yvFlexCapUSDC mainnet
    address public constant YVFLEXINFINIFIUSDC = 0x495A949d8b37AcCC28607CaFd02Cb600d9D90bfe; // yvFlexInfiniFiUSDC mainnet
    address public constant YVFLEXOSEROSUSDS = 0x3F21eef29B4330F400b264a26772cd0B6C495835; // yvFlexOserosUSDS mainnet

    // Deployed contracts
    StrategyFactory public strategyFactory;

    function run() public {
        vm.startBroadcast(_deployerKey());

        // New factory, without the exit router
        strategyFactory = new StrategyFactory();
        console2.log("Strategy Factory: ", address(strategyFactory));

        // yvFlexUSDC. No ysyBOLD, its lender comes with the new market
        _setUp(_deploy(USDC, YVUSD_LENDER, "Flex yvUSD/USDC Lender"), YVFLEXUSDC);
        _setUp(_deploy(USDC, YVCRVUSD2_LENDER, "Flex yvcrvUSD-2/USDC Lender"), YVFLEXUSDC);

        // yvFlexWETH
        _setUp(_deploy(WETH, YVWETH2_LENDER, "Flex yvWETH-2/WETH Lender"), YVFLEXWETH);
        _setUp(new LidoFlexLenderStrategy(WSTETH_LENDER, "Flex wstETH/WETH Lender"), YVFLEXWETH);

        // Ecosystem vaults
        _setUp(_deploy(USDC, STCUSD_LENDER, "Flex stcUSD/USDC Lender"), YVFLEXCAPUSDC);
        _setUp(new InfinifiFlexLenderStrategy(SIUSD_LENDER, "Flex siUSD/USDC Lender"), YVFLEXINFINIFIUSDC);
        _setUp(_deploy(SUSDS, YVUSDS1_LENDER, "Flex yvUSDS-1/sUSDS Lender"), YVFLEXOSEROSUSDS);

        // yvUSDC-1
        _setUp(new InfinifiFlexLenderStrategy(SIUSD_LENDER, "Flex siUSD/USDC Lender"), YVUSDC1);
        _setUp(_deploy(USDC, STCUSD_LENDER, "Flex stcUSD/USDC Lender"), YVUSDC1);

        // yvWETH-1
        _setUp(new LidoFlexLenderStrategy(WSTETH_LENDER, "Flex wstETH/WETH Lender"), YVWETH1);

        vm.stopBroadcast();
    }

    /// @notice Deploy through the factory. It can't deploy the wstETH and siUSD lenders
    function _deploy(
        address _asset,
        address _lender,
        string memory _name
    ) internal returns (FlexLenderStrategy) {
        address _strategy = strategyFactory.deploy(_asset, _lender, DEPLOYER, KEEPER, ACCOUNTANT, _name);
        IStrategy(_strategy).acceptManagement();
        return FlexLenderStrategy(_strategy);
    }

    function _setUp(
        FlexLenderStrategy _newStrategy,
        address _vault
    ) internal {
        IStrategy _strategy = IStrategy(address(_newStrategy));

        // Set up the Strategy. The deployer is management, keeper, and fee recipient until set below
        _strategy.setKeeper(KEEPER);
        _strategy.setPerformanceFeeRecipient(ACCOUNTANT);
        _strategy.setProfitMaxUnlockTime(0 days);
        _strategy.setAllowed(_vault, true);
        _strategy.setPerformanceFee(0);
        _strategy.setPendingManagement(SMS);

        // Set APR oracle for the strategy
        CENTRAL_APR_ORACLE.setOracle(address(_strategy), STRATEGY_APR_ORACLE);

        // Set report trigger for the strategy
        COMMON_REPORT_TRIGGER.setCustomStrategyTrigger(address(_strategy), FIXED_REPORT_TRIGGER);

        // Name, vault, strategy
        console2.log(_strategy.name(), _vault, address(_strategy));
    }

}
