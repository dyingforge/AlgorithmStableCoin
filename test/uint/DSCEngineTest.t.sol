//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "../../lib/forge-std/src/Test.sol";
import {Deploy} from "../../script/Deploy.s.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {StableCoin} from "../../src/StableCoin.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {console} from "../../lib/forge-std/src/console.sol";
import {ERC20Mock} from "../../lib/openzepplin-contracts/contracts/mocks/ERC20Mock.sol";
import {MockV3Aggregator} from "../mocks/MockAggregator.sol";

contract DSCEngineTest is Test {
    DSCEngine public engine;
    StableCoin public stablecoin;
    HelperConfig public helperConfig;
    address public weth;
    address public wbtc;
    address public wethUsdPriceFeed;
    address public wbtcUsdPriceFeed;
    uint256 public deployerKey;
    address public priceUpdater = makeAddr("priceUpdater");
    address public liquidator = makeAddr("liquidator");
    address public user = makeAddr("user");
    uint256 public constant AMOUNT = 10 ether;

    function setUp() public {
        Deploy deployer = new Deploy();
        (engine, stablecoin, helperConfig) = deployer.run();
        (
            wethUsdPriceFeed,
            wbtcUsdPriceFeed,
            weth,
            wbtc,
            deployerKey
        ) = helperConfig.activeNetworkConfig();
        ERC20Mock(weth).mint(user, AMOUNT);
        ERC20Mock(weth).mint(liquidator, AMOUNT);
    }

    function testRevertIfDepositCollateralIsZero() public {
        vm.prank(user);
        vm.expectRevert(
            DSCEngine.DSCEngine__AmountMustBeGreaterThanZero.selector
        );
        engine.depositCollateral(weth, 0);
    }

    function testRevertIfPriceFeedsAreNotMatchingAllowedTokens() public {
        address[] memory tokenAddresses = new address[](1);
        tokenAddresses[0] = weth;
        address[] memory priceFeedAddresses = new address[](2);
        priceFeedAddresses[0] = wethUsdPriceFeed;
        priceFeedAddresses[1] = wbtcUsdPriceFeed;
        vm.prank(user);
        vm.expectRevert(
            DSCEngine.DSCEngine__InvalidLengthWithAllowedTokensMappings.selector
        );
        new DSCEngine(tokenAddresses, priceFeedAddresses, address(stablecoin));
    }

    //mock price
    //int256 public constant WETH_INITAL_PRICE = 1000;
    // int256 public constant WBTC_INITAL_PRICE = 2000;
    function testGetTokenAmountFromUSD() public {
        uint256 ethAmount = 10 ether;
        uint256 tokenAmount = engine.getTokenAmountFromUSD(weth, ethAmount);
        uint256 expectedTokenAmount = ethAmount / 1000;
        assertEq(tokenAmount, expectedTokenAmount);
    }

    function testGetUSDValueOfToken() public {
        uint256 ethAmount = 10 ether;
        uint256 usdValue = engine.getUSDValueOfToken(weth, ethAmount);
        assertEq(usdValue, ethAmount * 1000);
    }

    function testRevertIfDepositNotAllowedToken() public {
        ERC20Mock token = new ERC20Mock("Token", "TKN", user, 10 ether);
        vm.prank(user);
        vm.expectRevert(
            DSCEngine.DSCEngine__TokenNotAllowed.selector
        );
        engine.depositCollateral(address(token), 10 ether);
    }

    modifier depositedWeth(uint256 amount) {
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(engine), amount);
        engine.depositCollateral(weth, amount);
        vm.stopPrank();
        _;
    }

    function testDepositCollateralAndGetAccountInformation() public depositedWeth(AMOUNT) {
        (uint256 stablecoinAmount, uint256 totalCollateralValueInUSD) = engine.getAccountInformation(user);
        uint256 expectedTotalCollateralValueInUSD = engine.getUSDValueOfToken(weth, AMOUNT);
        assertEq(stablecoinAmount, 0);
        assertEq(totalCollateralValueInUSD, expectedTotalCollateralValueInUSD);
    }
    
    function testMintRevertIfMintStablecoinIsZero() public {
        vm.prank(user);
        vm.expectRevert(
            DSCEngine.DSCEngine__AmountMustBeGreaterThanZero.selector
        );
        engine.mintStablecoin(0);
    }

    function testMintRevertIfNotEnoughCollateral() public {
        vm.prank(user);
        vm.expectRevert(
            DSCEngine.DSCEngine__HealthFactorNotSufficient.selector
        );
        engine.mintStablecoin(1 ether);
    }

    function testMintStablecoin() public depositedWeth(AMOUNT) {
        vm.prank(user);
        engine.mintStablecoin(5000 ether);
        (uint256 stablecoinAmount, uint256 totalCollateralValueInUSD) = engine.getAccountInformation(user);
        uint256 expectedTotalCollateralValueInUSD = engine.getUSDValueOfToken(weth, AMOUNT);
        assertEq(stablecoinAmount, 5000 ether);
        assertEq(totalCollateralValueInUSD, expectedTotalCollateralValueInUSD);
    }

    function testBurnRevertIfBurnAmountIsZero() public depositedWeth(AMOUNT) {
        vm.prank(user);
        vm.expectRevert(
            DSCEngine.DSCEngine__AmountMustBeGreaterThanZero.selector
        );
        engine.burnStablecoin(0);
    }

    function testBurnStablecoin() public {
        testMintStablecoin();
        vm.startPrank(user);
        ERC20Mock(address(stablecoin)).approve(address(engine), 5000 ether);
        engine.burnStablecoin(5000 ether);
        vm.stopPrank();
        (uint256 stablecoinAmount, uint256 totalCollateralValueInUSD) = engine.getAccountInformation(user);
        assertEq(stablecoinAmount, 0);
    }
    
    function testRedeemCollateralRevertIfRedeemAmountIsZero() public depositedWeth(AMOUNT) {
        vm.prank(user);
        vm.expectRevert(
            DSCEngine.DSCEngine__AmountMustBeGreaterThanZero.selector
        );
        engine.redeemCollateral(weth, 0);
    }

    function testRedeemCollateralRevertIfNotEnoughCollateral() public {
        testMintStablecoin();
        vm.prank(user);
        vm.expectRevert(
            DSCEngine.DSCEngine__HealthFactorNotSufficient.selector
        );
        engine.redeemCollateral(weth, AMOUNT);
    }
    
    function testGetHealthFactor() public {
        uint256 healthFactor = engine.getHealthFactor(user);
        assertEq(healthFactor, type(uint256).max);
    }

    function testGetHealthFactorWithCollateral() public depositedWeth(AMOUNT) {
        uint256 healthFactor = engine.getHealthFactor(user);
        assertEq(healthFactor, type(uint256).max);
    }

    function testGetHealthFactorWithDebt() public {
        testMintStablecoin();
        uint256 healthFactor = engine.getHealthFactor(user);
        assertGe(healthFactor, 100);
    }


    function testLiquidateRevertIfHealthFactorNotLowEnough() public depositedWeth(AMOUNT) {
        vm.prank(liquidator);
        vm.expectRevert(
            DSCEngine.DSCEngine__HealthFactorNotSufficient.selector
        );  
        engine.liquidate(user, weth, 1 ether);
    }

    function testLiquidateRevertIfAmountIsZero() public {
        vm.prank(liquidator);
        vm.expectRevert(
            DSCEngine.DSCEngine__AmountMustBeGreaterThanZero.selector
        );
        engine.liquidate(user, weth, 0);
    }
    //5000000000000000000000
    //5000000000000000000
    function testLiquidate() public depositedWeth(AMOUNT) {
        vm.startPrank(user);
        engine.mintStablecoin(5000 ether);
        vm.stopPrank();

        vm.startPrank(liquidator);
        ERC20Mock(weth).approve(address(engine), AMOUNT);
        engine.depositCollateral(weth, AMOUNT);
        engine.mintStablecoin(5000 ether);
        vm.stopPrank();

        vm.startPrank(priceUpdater);
        MockV3Aggregator(wethUsdPriceFeed).updateAnswer(900e8);
        vm.stopPrank();
        (,int256 answer,,,) = MockV3Aggregator(wethUsdPriceFeed).latestRoundData();
        assertEq(answer, 900e8);
    
        console.log("liquidator weth balance:", ERC20Mock(weth).balanceOf(liquidator));
        vm.startPrank(liquidator);
        uint256 healthFactorBefore = engine.getHealthFactor(user);
        console.log("health factor before:", healthFactorBefore);
        uint256 liquidatorWethBalanceBefore = ERC20Mock(weth).balanceOf(liquidator);
        uint256 debtToCover = 5000 ether;
        ERC20Mock(address(stablecoin)).approve(address(engine), debtToCover);
        engine.liquidate(user, address(weth), debtToCover);
        
        uint256 liquidatorWethBalanceAfter = ERC20Mock(weth).balanceOf(liquidator);
        assertGt(liquidatorWethBalanceAfter, liquidatorWethBalanceBefore);
        
        uint256 healthFactorAfter = engine.getHealthFactor(user);
        assertGt(healthFactorAfter, healthFactorBefore);
        
        vm.stopPrank();
    }
}
