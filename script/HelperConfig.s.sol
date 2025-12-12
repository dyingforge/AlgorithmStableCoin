//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Script} from "../lib/forge-std/src/Script.sol";
import {MockV3Aggregator} from "../test/mocks/MockAggregator.sol";
import {ERC20Mock} from "../lib/openzepplin-contracts/contracts/mocks/ERC20Mock.sol";

contract HelperConfig is Script {
    NetworkConfig public activeNetworkConfig;

    struct NetworkConfig {
        address wethUsdPriceFeed;
        address wbtcUsdPriceFeed;
        address weth;
        address wbtc;
        uint256 deployerKey;
    }

    int256 public constant WETH_INITAL_PRICE = 1000e8;
    int256 public constant WBTC_INITAL_PRICE = 2000e8;
    uint256 public constant PRIVATE_KEY = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;
    uint256 public constant INITIAL_SUPPLY = 1000000e18;

    constructor() {
        if (block.chainid == 11155111) {
            activeNetworkConfig = getSepoliaETHNetworkConfig();
        } else {
            activeNetworkConfig = getOrCreateAnvilConfig();
        }
    }

    function getSepoliaETHNetworkConfig() public view returns (NetworkConfig memory) {
        NetworkConfig memory sepoliaConfig = NetworkConfig({
            wethUsdPriceFeed: 0x5fb1616F78dA7aFC9FF79e0371741a747D2a7F22,
            wbtcUsdPriceFeed: 0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43,
            weth: 0xdd13E55209Fd76AfE204dBda4007C227904f0a81,
            wbtc: 0x8f3Cf7ad23Cd3CaDbD9735AFf958023239c6A063,
            deployerKey: vm.envUint("PRIVATE_KEY")
        });
        return sepoliaConfig;
    }

    function getOrCreateAnvilConfig() public returns (NetworkConfig memory) {
        if (activeNetworkConfig.wethUsdPriceFeed != address(0)) {
            return activeNetworkConfig;
        }
        vm.startBroadcast();
        ERC20Mock weth = new ERC20Mock("Wrapped Ether", "WETH", vm.addr(PRIVATE_KEY), INITIAL_SUPPLY);
        ERC20Mock wbtc = new ERC20Mock("Wrapped Bitcoin", "WBTC", vm.addr(PRIVATE_KEY), INITIAL_SUPPLY);
        MockV3Aggregator wethUsdPriceFeed = new MockV3Aggregator(18, WETH_INITAL_PRICE);
        MockV3Aggregator wbtcUsdPriceFeed = new MockV3Aggregator(18, WBTC_INITAL_PRICE);
        vm.stopBroadcast();
        activeNetworkConfig = NetworkConfig({
            wethUsdPriceFeed: address(wethUsdPriceFeed),
            wbtcUsdPriceFeed: address(wbtcUsdPriceFeed),
            weth: address(weth),
            wbtc: address(wbtc),
            deployerKey: PRIVATE_KEY
        });
        return activeNetworkConfig;
    }
}
