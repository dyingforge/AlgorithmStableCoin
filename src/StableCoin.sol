//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {ERC20} from "../lib/openzepplin-contracts/contracts/token/ERC20/ERC20.sol";
import {ERC20Burnable} from "../lib/openzepplin-contracts/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {Ownable} from "../lib/openzepplin-contracts/contracts/access/Ownable.sol";

/**
 * @title StableCoin
 * @author @dyingforge
 * @notice This contract is a stablecoin that is pegged to the US dollar.
 * @dev This contract is only mintable and burnable by the owner.
 */
contract StableCoin is ERC20Burnable, Ownable {
    error StableCoin__AmountMustBeGreaterThanZero();
    error StableCoin__InsufficientBalance();
    error StableCoin__InvalidAddress();

    constructor() ERC20("StableCoin", "STC") {}

    /**
     * @notice Burns a specified amount of the stablecoin.
     * @dev Only the owner can burn the stablecoin.
     * @param amount The amount of stablecoin to burn.
     */
    function burn(uint256 amount) public override onlyOwner {
        require(amount > 0, StableCoin__AmountMustBeGreaterThanZero());
        require(balanceOf(msg.sender) >= amount, StableCoin__InsufficientBalance());
        super.burn(amount);
    }

    /**
     * @notice Mints a specified amount of the stablecoin to a specified address.
     * @dev Only the owner can mint the stablecoin.
     * @param to The address to mint the stablecoin to.
     * @param amount The amount of stablecoin to mint.
     */
    function mint(address to, uint256 amount) external onlyOwner returns (bool) {
        require(to != address(0), StableCoin__InvalidAddress());
        require(amount > 0, StableCoin__AmountMustBeGreaterThanZero());
        _mint(to, amount);
        return true;
    }
}
