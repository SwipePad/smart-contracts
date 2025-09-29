// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

interface IPool {
    function reserve0() external view returns (uint256);

    function reserve1() external view returns (uint256);

    function mint(address to) external returns (uint256 liquidity);
}