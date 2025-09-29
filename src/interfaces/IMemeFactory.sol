// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;
import {ISignatureTransfer} from "./ISignatureTransfer.sol";

interface IMemeFactory {
    struct BondingCurveConfig {
        uint256 creationFee;
        uint256 totalSupply;
        uint256 saleAmount;
        uint256 tokenOffset;
        uint256 nativeOffset;
    }

    struct MemeCreationParams {
        bool usePermit2;
        string name;
        string symbol;
        uint256 tokenId;
        uint256 initialDeposit;
        uint256 whitelistStartTs;
        uint256 whitelistEndTs;
        uint256 expiredBlockNumber;
        address native;
        address creator;
        bytes signature;
        bytes permit2Signature;
        ISignatureTransfer.PermitTransferFrom permit;
    }

    struct InitializationParams {
        address meme;
        address uniswapV2Factory;
        address migratorAddress;
        address signerAddress;
        address treasury;
        uint256 tradingFeeRate;
        uint256 listingFeeRate;
    }

    function createMeme(
        MemeCreationParams calldata params
    ) external returns (address token);

    function tradingFeeRate() external view returns (uint256);
    function listingFeeRate() external view returns (uint256);
    function migratorAddress() external view returns (address);
    function signerAddress() external view returns (address);
    function treasury() external view returns (address);
}
