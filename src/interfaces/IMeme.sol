// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;
import {ISignatureTransfer} from "./ISignatureTransfer.sol";

interface IMeme {
    struct MemeInitializationParams {
        address token;
        address native;
        address creator;
        uint256 initialDeposit;
        uint256 saleAmount;
        uint256 tokenOffset;
        uint256 nativeOffset;
        uint256 whitelistStartTs;
        uint256 whitelistEndTs;
        address uniswapPair;
    }

    function createMeme(MemeInitializationParams calldata params) external;
    function whitelistBuyExactIn(
        bool usePermit2,
        address tokenAddress,
        uint256 amountIn,
        uint256 minimumReceive,
        address recipient,
        uint256 id,
        uint256 tokenAllocation,
        uint256 expiredBlockNumber,
        bytes memory signature,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) external returns (uint256 amountToken);
    function whitelistBuyExactOut(
        bool usePermit2,
        address tokenAddress,
        uint256 amountOut,
        uint256 maximumPay,
        address recipient,
        uint256 id,
        uint256 tokenAllocation,
        uint256 expiredBlockNumber,
        bytes memory signature,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) external returns (uint256 amountIn);
    function swapExactIn(
        bool usePermit2,
        address tokenAddress,
        uint256 amountIn,
        uint256 minimumReceive,
        bool isBuyToken,
        address recipient,
        address onBehalfOf,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) external returns (uint256);
    function swapExactOut(
        bool usePermit2,
        address tokenAddress,
        uint256 amountOut,
        uint256 maximumPay,
        bool isBuyToken,
        address recipient,
        address onBehalfOf,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) external returns (uint256);
}
