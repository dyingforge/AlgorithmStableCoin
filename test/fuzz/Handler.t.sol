//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "../../lib/forge-std/src/Test.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {StableCoin} from "../../src/StableCoin.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {Deploy} from "../../script/Deploy.s.sol";

contract Handler is Test {
    DSCEngine public engine;
    StableCoin public stablecoin;
     
    constructor(DSCEngine _engine, StableCoin _stablecoin, HelperConfig _helperConfig) {
        engine = _engine;
        stablecoin = _stablecoin;
    }

    function depositCollateral(uint256 seed,uint256 amount) public {
        address asset = _getCollateralTokensFromSeed(seed);
        engine.depositCollateral(asset, amount);
    }


function _getCollateralTokensFromSeed(uint256 seed) public view returns (address) {
    address[] memory collateralTokens = engine.getCollateralTokens();
    address randomToken = collateralTokens[seed % collateralTokens.length];
    return randomToken;
}
}