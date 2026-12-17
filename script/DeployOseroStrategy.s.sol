// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IStrategy} from "../src/interfaces/IStrategy.sol";

import {IVault} from "./interfaces/IVault.sol";
import {IVaultFactory} from "./interfaces/IVaultFactory.sol";

import "./Base.s.sol";

// ---- Usage ----

// deploy:
// forge script script/DeployOseroStrategy.s.sol:DeployOseroStrategy --verify --slow --etherscan-api-key $KEY --rpc-url $RPC_URL --broadcast

contract DeployOseroStrategy is BaseScript {

    // Market params
    string public constant NAME = "Flex yvUSDS-1/sUSDS Lender";
    address public constant ASSET = 0xa3931d71877C0E7a3148CB7Eb4463524FEc27fbD; // sUSDS
    address public constant LENDER = 0x6aE851335311E76F57D2B5719FA3eB3EA12f7d1e; // Flex v2 yvUSDS-1/sUSDS Lender

    // Vault params
    string private constant VAULT_NAME = "Flex Osero sUSDS yVault";
    string private constant VAULT_SYMBOL = "yvFlexOserosUSDS";

    // 3.0.4 Vault Factory
    IVaultFactory private constant VAULT_FACTORY = IVaultFactory(0x770D0d1Fb036483Ed4AbB6d53c1C88fb277D812F);

    function run() public {
        vm.startBroadcast(_deployerKey());

        // Deploy the Osero ecosystem vault. No buffer and no auto allocate, idle sUSDS already earns the savings rate
        IVault _vault = IVault(VAULT_FACTORY.deploy_new_vault(ASSET, VAULT_NAME, VAULT_SYMBOL, DEPLOYER, 4 days));
        _vault.set_role(DEPLOYER, 16383); // ADD_STRATEGY_MANAGER/DEPOSIT_LIMIT_MANAGER/MAX_DEBT_MANAGER/DEBT_MANAGER
        _vault.set_role(SMS, 16383); // ADD_STRATEGY_MANAGER/DEPOSIT_LIMIT_MANAGER/MAX_DEBT_MANAGER/DEBT_MANAGER
        _vault.set_role(KEEPER, 32); // REPORTING_MANAGER
        _vault.set_deposit_limit(100_000_000_000 ether); // 100 billion
        _vault.set_use_default_queue(true);

        // Deploy a Strategy for the new vault
        address _vaultStrategy = _deployStrategy(address(_vault));

        // Add the new vault's Strategy to it
        _vault.add_strategy(_vaultStrategy);
        _vault.update_max_debt_for_strategy(_vaultStrategy, 10_000_000_000 ether); // 10 billion

        // Hand the vault over to Yearn's role manager
        _vault.transfer_role_manager(YEARN_ROLE_MANAGER);
        _vault.set_role(DEPLOYER, 0);

        console2.log("---------------------------------");
        console2.log("Vault: ", address(_vault));
        console2.log("yvFlexOserosUSDS Strategy: ", _vaultStrategy);
        console2.log("---------------------------------");

        vm.stopBroadcast();
    }

    function _deployStrategy(
        address _vault
    ) internal returns (address) {
        // Deploy the Strategy
        IStrategy _strategy = IStrategy(STRATEGY_FACTORY.deploy(ASSET, LENDER, DEPLOYER, KEEPER, ACCOUNTANT, NAME));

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
