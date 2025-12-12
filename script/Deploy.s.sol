//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Script} from "../lib/forge-std/src/Script.sol";
import {DSCEngine} from "../src/DSCEngine.sol";
import {StableCoin} from "../src/StableCoin.sol";
import {HelperConfig} from "./HelperConfig.s.sol";

contract Deploy is Script {
    address[] public s_allowedTokens;
    address[] public s_priceFeeds;
    address public s_stablecoin;
    uint256 public s_deployerKey;

    function run() external returns (DSCEngine, StableCoin, HelperConfig) {
        HelperConfig helperConfig = new HelperConfig();
        (address wethUsdPriceFeed, address wbtcUsdPriceFeed, address weth, address wbtc, uint256 deployerKey) =
            helperConfig.activeNetworkConfig();
        s_allowedTokens = [weth, wbtc];
        s_priceFeeds = [wethUsdPriceFeed, wbtcUsdPriceFeed];
        vm.startBroadcast();
        StableCoin stablecoin = new StableCoin();
        s_stablecoin = address(stablecoin);
        s_deployerKey = deployerKey;
        DSCEngine engine = new DSCEngine(s_allowedTokens, s_priceFeeds, s_stablecoin);
        stablecoin.transferOwnership(address(engine));
        vm.stopBroadcast();
        return (engine, stablecoin, helperConfig);
    }
}
