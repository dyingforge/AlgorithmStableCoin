//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {StableCoin} from "./StableCoin.sol";
import {ReentrancyGuard} from "../lib/openzepplin-contracts/contracts/security/ReentrancyGuard.sol";
import {IERC20} from "../lib/openzepplin-contracts/contracts/token/ERC20/IERC20.sol";
import {AggregatorV3Interface} from
    "../lib/chainlink-brownie-contracts/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import {OracleLib} from "./library/OracleLib.sol";

contract DSCEngine is ReentrancyGuard {
    error DSCEngine__AmountMustBeGreaterThanZero();
    error DSCEngine__TokenNotAllowed();
    error DSCEngine__InvalidLengthWithAllowedTokensMappings();
    error DSCEngine__TransferFailed();
    error DSCEngine__HealthFactorNotSufficient();
    error DSCEngine__MintFailed();
    error DSCEngine__BurnFailed();
    error DSCEngine__HealthFactorNotImproved();

    event CollateralDeposited(address indexed user, address indexed asset, uint256 indexed amount);
    event CollateralRedeemed(address from, address indexed to, address indexed asset, uint256 indexed amount);
    event StablecoinBurned(address indexed onBehalfOf, uint256 indexed amount);

    mapping(address => mapping(address => uint256)) private s_collateralDeposits;
    mapping(address => address) private s_allowedTokens;
    mapping(address => uint256) private s_userMintedAmounts;

    address[] private s_allowedTokensArray;

    address private immutable i_stablecoin;

    uint256 private constant _PRICE_PRECISION = 1e10;
    uint256 private constant _TOKEN_PRECISION = 1e18;
    uint256 private constant _MIN_HEALTH_FACTOR = 100;
    uint256 private constant _LIQUIDATION_THRESHOLD = 50;
    uint256 private constant _LIQUIDATION_PRECISION = 100;
    uint256 private constant _LIQUIDATION_BONUS = 10;

    using OracleLib for AggregatorV3Interface;

    // Modifiers
    /**
     * @notice Checks if the amount is greater than zero
     * @param amount The amount to check
     */
    modifier moreThanZero(uint256 amount) {
        require(amount > 0, DSCEngine__AmountMustBeGreaterThanZero());
        _;
    }

    /**
     * @notice Checks if the token is allowed
     * @param asset The address of the token
     */
    modifier onlyAllowedTokens(address asset) {
        require(s_allowedTokens[asset] != address(0), DSCEngine__TokenNotAllowed());
        _;
    }

    /**
     * @notice Constructor
     * @dev Initializes the allowed tokens
     */
    constructor(address[] memory allowedTokens, address[] memory priceFeeds, address stablecoin) {
        if (allowedTokens.length != priceFeeds.length) {
            revert DSCEngine__InvalidLengthWithAllowedTokensMappings();
        }
        for (uint256 i = 0; i < allowedTokens.length; i++) {
            s_allowedTokens[allowedTokens[i]] = priceFeeds[i];
            s_allowedTokensArray.push(allowedTokens[i]);
        }
        i_stablecoin = stablecoin;
    }

    /**
     * @notice Deposits collateral and mints stablecoin
     * @param asset The address of the collateral asset
     * @param amount The amount of collateral to deposit
     * @param amountToMint The amount of stablecoin to mint
     */
    function depositCollateralAndMint(address asset, uint256 amount, uint256 amountToMint) external {
        depositCollateral(asset, amount);
        mintStablecoin(amountToMint);
    }

    /**
     * @notice Deposits collateral into the engine
     * @param asset The address of the collateral asset
     * @param amount The amount of collateral to deposit
     */
    function depositCollateral(address asset, uint256 amount)
        public
        moreThanZero(amount)
        onlyAllowedTokens(asset)
        nonReentrant
    {
        _depositCollateral(asset, amount, msg.sender);
    }

    /**
     * @notice Redeems collateral and burns stablecoin
     * @param asset The address of the collateral asset
     * @param amount The amount of collateral to redeem
     */
    function redeemCollateralForStablecoin(address asset, uint256 amount) external moreThanZero(amount) nonReentrant {
        redeemCollateral(asset, amount);
        burnStablecoin(amount);
    }

    /**
     * @notice Redeems collateral and burns stablecoin
     * @param asset The address of the collateral asset
     * @param amount The amount of collateral to redeem
     */
    function redeemCollateral(address asset, uint256 amount) public moreThanZero(amount) nonReentrant {
        _redeemCollateral(asset, amount, msg.sender, msg.sender);
        _assertIsHealthFactorInsufficient(msg.sender);
    }

    /**
     * @notice Burns stablecoin
     * @param amount The amount of stablecoin to burn
     */
    function burnStablecoin(uint256 amount) public moreThanZero(amount) nonReentrant {
        _burnStablecoin(amount, msg.sender, msg.sender);
        _assertIsHealthFactorInsufficient(msg.sender);
    }

    /**
     * @notice Mints stablecoin
     * @param amount The amount of stablecoin to mint
     */
    function mintStablecoin(uint256 amount) public moreThanZero(amount) {
        _mintStablecoin(amount, msg.sender);
        _assertIsHealthFactorInsufficient(msg.sender);
    }

    function _depositCollateral(address asset, uint256 amount, address onBehalfOf) private {
        s_collateralDeposits[onBehalfOf][asset] += amount;
        emit CollateralDeposited(onBehalfOf, asset, amount);
        bool success = IERC20(asset).transferFrom(onBehalfOf, address(this), amount);
        require(success, DSCEngine__TransferFailed());
    }   
    /**
     * @notice Liquidates a debtor's position
     * @param debtor The address of the debtor
     * @param asset The address of the collateral asset
     * @param amount The amount of collateral to liquidate
     */
    function liquidate(address debtor, address asset, uint256 amount) public moreThanZero(amount) nonReentrant {
        _liquidate(debtor, msg.sender, asset, amount);
        _assertIsHealthFactorInsufficient(debtor);
    }

    //Private functions
    /**
     * @notice Calculates the health factor of a user
     * @param user The address of the user
     * @return The health factor of the user
     */
    function _healthFactor(address user) private view returns (uint256) {
        (uint256 stablecoinAmount, uint256 totalCollateralValueInUSD) = getAccountInformation(user);
        uint256 collateralValue = (totalCollateralValueInUSD * _LIQUIDATION_THRESHOLD);
        if (stablecoinAmount == 0) {
            return type(uint256).max;
        }
        uint256 healthFactor = (collateralValue) / stablecoinAmount;
        return healthFactor;
    }

    /**
     * @notice Checks if the health factor of a user is insufficient
     * @param user The address of the user
     */
    function _assertIsHealthFactorInsufficient(address user) private view {
        uint256 healthFactor = _healthFactor(user);
        require(healthFactor >= _MIN_HEALTH_FACTOR, DSCEngine__HealthFactorNotSufficient());
    }

    /**
     * @notice Burns stablecoin
     * @param amount The amount of stablecoin to burn
     * @param onBehalfOf The address of the user on behalf of which the stablecoin is burned
     */
    function _burnStablecoin(uint256 amount, address onBehalfOf,address from) private {
        s_userMintedAmounts[onBehalfOf] -= amount;
        IERC20(i_stablecoin).transferFrom(from, address(this), amount);
        StableCoin(i_stablecoin).burn(amount);
        emit StablecoinBurned(onBehalfOf, amount);
    }

    /**
     * @notice Redeems collateral
     * @param asset The address of the collateral asset
     * @param amount The amount of collateral to redeem
     * @param from The address of the user from which the collateral is redeemed
     * @param to The address of the user to which the collateral is redeemed
     */
    function _redeemCollateral(address asset, uint256 amount, address from, address to) private {
        s_collateralDeposits[from][asset] -= amount;
        emit CollateralRedeemed(from, to, asset, amount);
        bool success = IERC20(asset).transfer(to, amount);
        require(success, DSCEngine__TransferFailed());
    }

    /**
     * @notice Mints stablecoin
     * @param amount The amount of stablecoin to mint
     * @param to The address of the user to which the stablecoin is minted
     */
    function _mintStablecoin(uint256 amount, address to) private {
        s_userMintedAmounts[to] += amount;
        bool success = StableCoin(i_stablecoin).mint(to, amount);
        require(success, DSCEngine__MintFailed());
    }

    /**
     * @notice Liquidates a debtor's position
     * @param debtor The address of the debtor
     * @param creditor The address of the creditor
     * @param asset The address of the collateral asset
     * @param debtToCover The amount of debt to cover
     */
    function _liquidate(address debtor, address creditor, address asset, uint256 debtToCover) private {
        uint256 startingHealthFactor = _healthFactor(debtor);
        require(startingHealthFactor < _MIN_HEALTH_FACTOR, DSCEngine__HealthFactorNotSufficient());
        uint256 tokenAmount = getTokenAmountFromUSD(asset, debtToCover);
        uint256 bonus = (tokenAmount * _LIQUIDATION_BONUS) / _LIQUIDATION_PRECISION;
        uint256 totalCollateralToRedeem = tokenAmount + bonus;
        _redeemCollateral(asset, totalCollateralToRedeem, debtor, creditor);
        _burnStablecoin(debtToCover, debtor, creditor);
        uint256 endingHealthFactor = _healthFactor(debtor);
        require(endingHealthFactor > startingHealthFactor, DSCEngine__HealthFactorNotImproved());
    }

    //public view functions
    /**
     * @notice Gets the health factor of a user
     * @param user The address of the user
     * @return The health factor of the user
     */
    function getHealthFactor(address user) public view returns (uint256) {
        return _healthFactor(user);
    }

    /**
     * @notice Gets the account information of a user
     * @param user The address of the user
     * @return stablecoinAmount The amount of stablecoin minted by the user
     * @return totalCollateralValueInUSD The total collateral value of the user in USD
     */
    function getAccountInformation(address user)
        public
        view
        returns (uint256 stablecoinAmount, uint256 totalCollateralValueInUSD)
    {
        stablecoinAmount = s_userMintedAmounts[user];
        totalCollateralValueInUSD = getTotalCollateralValueInUSD(user);
    }
    /**
     * @notice Gets the total collateral value of a user in USD
     * @param user The address of the user
     * @return totalCollateralValueInUSD The total collateral value of the user in USD
     */
    function getTotalCollateralValueInUSD(address user) public view returns (uint256 totalCollateralValueInUSD) {
        address[] memory allowedTokens = s_allowedTokensArray;
        for (uint256 i = 0; i < allowedTokens.length; i++) {
            address token = allowedTokens[i];
            uint256 amount = s_collateralDeposits[user][token];
            totalCollateralValueInUSD += getUSDValueOfToken(token, amount);
        }
        return totalCollateralValueInUSD;
    }

    /**
     * @notice Gets the USD value of a token
     * @param token The address of the token
     * @param amount The amount of the token
     * @return The USD value of the token
     */
    function getUSDValueOfToken(address token, uint256 amount) public view returns (uint256) {
        (, int256 answer,,,) = AggregatorV3Interface(s_allowedTokens[token]).stableCheckLatestRoundData();
        return (uint256(answer) * _PRICE_PRECISION * amount) / _TOKEN_PRECISION;
    }

    function calculateHealthFactor(address user) public view returns (uint256) {
        (uint256 stablecoinAmount, uint256 totalCollateralValueInUSD) = getAccountInformation(user);
        uint256 collateralValue = (totalCollateralValueInUSD * _LIQUIDATION_THRESHOLD);
        if (stablecoinAmount == 0) {
            return type(uint256).max;
        }
        uint256 healthFactor = (collateralValue) / stablecoinAmount;
        return healthFactor;
    }

    function getCollateralTokenPrice(address token) public view returns (uint256) {
        (, int256 answer,,,) = AggregatorV3Interface(s_allowedTokens[token]).stableCheckLatestRoundData();
        return uint256(answer);
    }
    
    function getCollateralTokens() public view returns (address[] memory) {
        return s_allowedTokensArray;
    }

    /**
     * @notice Gets the token amount from USD
     * @param token The address of the token
     * @param usdAmount The amount of USD
     * @return The token amount
     */
    function getTokenAmountFromUSD(address token, uint256 usdAmount) public view returns (uint256) {
        (, int256 answer,,,) = AggregatorV3Interface(s_allowedTokens[token]).stableCheckLatestRoundData();
        return (usdAmount * _TOKEN_PRECISION) / (uint256(answer) * _PRICE_PRECISION);
    }
}
