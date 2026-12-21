// SPDX-License-Identifier: AGPL-3.0
pragma solidity 0.8.30;

import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {BaseHealthCheck, ERC20} from "@periphery/Bases/HealthCheck/BaseHealthCheck.sol";
import {BaseStrategy} from "@tokenized-strategy/BaseStrategy.sol";

import {IAuction} from "./interfaces/IAuction.sol";
import {IDutchDesk} from "./interfaces/IDutchDesk.sol";
import {ILender} from "./interfaces/ILender.sol";

/// @title Flex Lender Strategy
/// @author Flex
/// @notice Tokenized Strategy vault that is used by an allocator vault to provide liquidity to a market
contract FlexLenderStrategy is BaseHealthCheck {

    using SafeERC20 for ERC20;

    // ============================================================================================
    // Events
    // ============================================================================================

    /// @notice Emitted when management calls `forceFreeFunds`
    /// @param amount The amount of asset actually freed
    event ForceFreeFunds(uint256 amount);

    /// @notice Emitted when management calls `deployIdleFunds`
    /// @param amount The amount of asset actually deployed
    event DeployIdleFunds(uint256 amount);

    // ============================================================================================
    // Constants
    // ============================================================================================

    /// @notice Lender contract
    ILender public immutable LENDER;

    /// @notice Dutch Desk contract
    IDutchDesk public immutable DUTCH_DESK;

    /// @notice Auction contract
    IAuction public immutable AUCTION;

    // ============================================================================================
    // Constructor
    // ============================================================================================

    /// @notice Constructor
    /// @param _asset The address of the borrow token
    /// @param _lender The address of the Lender contract
    /// @param _name The name of the strategy
    constructor(
        address _asset,
        address _lender,
        string memory _name
    ) BaseHealthCheck(_asset, _name) {
        // Set Lender contract
        LENDER = ILender(_lender);
        require(LENDER.asset() == _asset, "!asset");

        // Set Dutch Desk and Auction contracts
        DUTCH_DESK = IDutchDesk(LENDER.TROVE_MANAGER().dutch_desk());
        AUCTION = IAuction(DUTCH_DESK.auction());

        // Max approve the Lender to pull the asset
        asset.forceApprove(_lender, type(uint256).max);
    }

    // ============================================================================================
    // Public view functions
    // ============================================================================================

    /// @inheritdoc BaseStrategy
    function availableDepositLimit(
        address _owner
    ) public view override returns (uint256) {
        // The Lender's deposit limit
        uint256 _lenderDepositLimit = LENDER.maxDeposit(address(this));

        // Subtract any idle asset we have
        _lenderDepositLimit -= Math.min(asset.balanceOf(address(this)), _lenderDepositLimit);

        // Cap by the base's limit
        return Math.min(super.availableDepositLimit(_owner), _lenderDepositLimit);
    }

    /// @inheritdoc BaseStrategy
    function availableWithdrawLimit(
        address /*_owner*/
    ) public view override returns (uint256) {
        // Only what can be withdrawn from idle liquidity, capped by what our Lender shares are worth
        return asset.balanceOf(address(this)) + Math.min(asset.balanceOf(address(LENDER)), LENDER.maxWithdraw(address(this)));
    }

    // ============================================================================================
    // Management functions
    // ============================================================================================

    /// @notice Force a withdrawal from the Lender
    /// @dev Only callable by management
    /// @dev Could trigger a collateral redemption, meaning assets will arrive asynchronously
    ///      and may create a loss on the collateral/asset conversion
    /// @dev Anyone can deposit and redeploy the freed asset back into the Lender, so it should be
    ///      reallocated in the same transaction
    /// @param _amount The amount of asset to free
    /// @param _minBorrowOut Minimum amount of asset delivered atomically
    /// @param _minCollateralOut Minimum amount of collateral auctioned by the redemption
    /// @return The actual amount of asset freed
    function forceFreeFunds(
        uint256 _amount,
        uint256 _minBorrowOut,
        uint256 _minCollateralOut
    ) public onlyManagement returns (uint256) {
        // Cache the next auction id, in case the redemption kicks one
        uint256 _nextAuctionId = DUTCH_DESK.nonce();

        // Cap the amount to our max redeem
        uint256 _shares = _amount == type(uint256).max
            ? LENDER.maxRedeem(address(this))
            : Math.min(LENDER.previewWithdraw(_amount), LENDER.maxRedeem(address(this)));

        // Withdraw and potentially trigger a collateral redemption
        _amount = _shares > 0 ? LENDER.redeem(_shares, address(this), address(this)) : 0;

        // Make sure we got at least the minimum amount requested
        require(_amount >= _minBorrowOut, "shrekt");

        // Make sure the redemption auctioned at least the minimum collateral requested
        require(DUTCH_DESK.nonce() == _nextAuctionId || AUCTION.auctions(_nextAuctionId).initial_amount >= _minCollateralOut, "!collateral");

        // Emit event
        emit ForceFreeFunds(_amount);

        // Return the actual amount freed
        return _amount;
    }

    /// @notice Deploy any idle funds to the Lender
    /// @dev Only callable by management
    /// @param _amount The amount of asset to deploy
    /// @return The actual amount of asset deployed
    function deployIdleFunds(
        uint256 _amount
    ) external onlyManagement returns (uint256) {
        // Cap the amount by our idle balance
        _amount = Math.min(asset.balanceOf(address(this)), _amount);

        // Cap by our max deposit
        _amount = Math.min(_amount, LENDER.maxDeposit(address(this)));

        // Deposit
        if (_amount > 0) LENDER.deposit(_amount, address(this));

        // Emit event
        emit DeployIdleFunds(_amount);

        // Return the actual amount deployed
        return _amount;
    }

    // ============================================================================================
    // Internal mutative functions
    // ============================================================================================

    /// @inheritdoc BaseStrategy
    function _deployFunds(
        uint256 _amount
    ) internal override {
        LENDER.deposit(_amount, address(this));
    }

    /// @inheritdoc BaseStrategy
    function _freeFunds(
        uint256 _amount
    ) internal override {
        // Withdraw without triggering a collateral redemption
        LENDER.redeem(LENDER.convertToShares(_amount), address(this), address(this));
    }

    /// @inheritdoc BaseStrategy
    function _harvestAndReport() internal view virtual override returns (uint256) {
        // Total assets is whatever idle asset we have + our Lender shares converted to asset
        return asset.balanceOf(address(this)) + LENDER.convertToAssets(LENDER.balanceOf(address(this)));
    }

    /// @inheritdoc BaseStrategy
    function _emergencyWithdraw(
        uint256 _amount
    ) internal override {
        // Cap the amount to our max redeem
        uint256 _shares = _amount == type(uint256).max
            ? LENDER.maxRedeem(address(this))
            : Math.min(LENDER.previewWithdraw(_amount), LENDER.maxRedeem(address(this)));

        // Withdraw everything we can, trigger a collateral redemption if needed.
        // There are no minimum amounts here, so the redemption may free less than the shares it burns.
        // Use `forceFreeFunds` for anything beyond the Lender's idle liquidity
        LENDER.redeem(_shares, address(this), address(this));
    }

}
