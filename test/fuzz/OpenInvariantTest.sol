//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "../../lib/forge-std/src/Test.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {StableCoin} from "../../src/StableCoin.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {StdInvariant} from "../../lib/forge-std/src/StdInvariant.sol";
import {IERC20} from "../../lib/openzepplin-contracts/contracts/token/ERC20/IERC20.sol";
import {Deploy} from "../../script/Deploy.s.sol";
import {Handler} from "./Handler.t.sol";

contract OpenInvariantTest is  StdInvariant,Test {
    DSCEngine public engine;
    StableCoin public stablecoin;
    HelperConfig public helperConfig;
    address public weth;
    address public wbtc;
    Handler public handler;

    function setUp() external {
        Deploy deployer = new Deploy();
        (engine, stablecoin, helperConfig) = deployer.run();
        (, , weth, wbtc, ) =
            helperConfig.activeNetworkConfig();
        // handler = new Handler(engine, stablecoin, helperConfig);
        targetContract(address(engine));    
    }  
    
    function invariant_TotalStableCoinAlwaysGreaterThanTotalCollateral() public {
        uint256 totalWeth = IERC20(weth).balanceOf(address(this));
        uint256 totalWbtc = IERC20(wbtc).balanceOf(address(this));
        uint256 totalWethUsd = engine.getUSDValueOfToken(weth, totalWeth);
        uint256 totalWbtcUsd = engine.getUSDValueOfToken(wbtc, totalWbtc);
        uint256 totalCollateral = totalWethUsd + totalWbtcUsd;
        uint256 totalStablecoin = IERC20(address(stablecoin)).totalSupply();
        assert(totalStablecoin >= totalCollateral);
}
}