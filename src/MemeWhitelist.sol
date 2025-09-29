// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";

abstract contract MemeWhitelist {
    mapping(uint256 => bool) public idUsed;

    function _checkWhitelistBuy(
        address signerAddress,
        address token,
        uint256 id,
        uint256 tokenAllocation,
        uint256 expiredBlockNumber,
        address recipient,
        bytes memory signature
    ) internal {

        require(!idUsed[id], "Id is already used");
        require(expiredBlockNumber > block.number, "Expired");

        bytes32 hashedPayload = keccak256(
            abi.encodePacked(
                id,
                token,
                recipient,
                tokenAllocation,
                expiredBlockNumber
            )
        );

        _validateSignature(signerAddress, hashedPayload, signature);

        idUsed[id] = true;
    }

    function _validateSignature(
        address signerAddress,
        bytes32 hashedPayload,
        bytes memory signature
    ) internal pure {
        require(ECDSA.recover(ECDSA.toEthSignedMessageHash(hashedPayload), signature) == signerAddress, "Invalid signature");
    }
}
