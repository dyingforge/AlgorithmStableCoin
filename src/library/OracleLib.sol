//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AggregatorV3Interface} from "../../lib/chainlink-brownie-contracts/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";



library OracleLib {
    error OracleLib__StalePrice();
    uint256 public constant TIMEOUT = 1 hours;

    function stableCheckLatestRoundData( AggregatorV3Interface priceFeed)public  view returns (uint80, int256 , uint256 , uint256 , uint80 ) {
        (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound) = priceFeed.latestRoundData();

        if (updatedAt + TIMEOUT < block.timestamp) {
            revert OracleLib__StalePrice();
        }

        return (roundId, answer, startedAt, updatedAt, answeredInRound);
    }
}