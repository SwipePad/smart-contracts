// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "forge-std/Script.sol";
import "../src/MemeFactory.sol";
import "../src/Meme.sol";
import "../src/NativeWrapper.sol";
import {ISignatureTransfer} from "../src/interfaces/ISignatureTransfer.sol";
import {IERC20} from "@openzeppelin/contracts/interfaces/IERC20.sol";

contract CreateMeme is Script {
    function run() external {
        vm.startBroadcast();
        uint256 initialBuy = 10 ether;

        IERC20 native = IERC20(0x8603a12c549007a3AFE026EFAD797640Bda30760);

        MemeFactory memeFactory = MemeFactory(
            0xe7CAa1DA42B14376F016f31Fb54f09EAc86F5177
        );

        console.log("Factory owner: %s", memeFactory.owner());

        native.approve(address(memeFactory), 1e9 ether);

        uint256 tokenId = 1998;

        address memeAddress = memeFactory.getMemeAddress(tokenId);

        IMemeFactory.MemeCreationParams memory params = IMemeFactory
            .MemeCreationParams({
                usePermit2: false,
                name: "Hello World",
                symbol: "HW",
                tokenId: tokenId,
                initialDeposit: initialBuy,
                whitelistStartTs: 0,
                whitelistEndTs: 0,
                native: address(native),
                creator: 0xc04750A906bf931e458c042A85A3D828b8A519B0,
                expiredBlockNumber: 0,
                signature: new bytes(0),
                permit2Signature: new bytes(0),
                permit: ISignatureTransfer.PermitTransferFrom({
                    nonce: 0,
                    deadline: 0,
                    permitted: ISignatureTransfer.TokenPermissions({
                        token: address(0),
                        amount: 0
                    })
                })
            });

        memeFactory.createMeme(params);

        console.log("Meme token deployed at:", memeAddress);
        vm.stopBroadcast();
    }
}
