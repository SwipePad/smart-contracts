// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";
import "forge-std/console.sol";
import "../src/MemeFactory.sol";
import "../src/Meme.sol";
import "../src/MemeToken.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {IMemeFactory} from "../src/interfaces/IMemeFactory.sol";
import "../src/mocks/MockNative.sol";
import {Signature} from "./utils/Signature.sol";

contract MemeFactoryTest is Signature, Test {
    MemeFactory factory;
    MemeFactory factoryImplementation;
    Meme meme;
    Meme memeImplementation;
    bytes32 domainSeparator;

    uint256 ownerPrivateKey = 0x1235534;
    uint256 signerPrivateKey = 0xcafe;
    uint256 ownerNonce = 0;
    address owner;
    address signer;

    address uniV2Factory = 0x4EaA644d57dF68f48447054dEA29b7EFa7211356;
    address treasury = 0x2A69455B27Fe9C61f4b11A76ba9d710D4bcE5ADD;

    uint256 totalSupply = 1e9 ether;
    uint256 saleAmount = 8e8 ether;
    uint256 reservedSupply = 1e7 ether;
    uint256 tokenOffset = 266666666.667 ether;
    uint256 nativeOffset = 1333.33333333333 ether;

    ISignatureTransfer public constant PERMIT2 =
        ISignatureTransfer(0x000000000022D473030F116dDEE9F6B43aC78BA3);

    MockNative native;

    function setUp() public {
        uint256 fork = vm.createFork(
            "https://worldchain-mainnet.g.alchemy.com/public",
            15572817
        );
        vm.selectFork(fork);
        owner = vm.addr(ownerPrivateKey);
        signer = vm.addr(signerPrivateKey);

        domainSeparator = PERMIT2.DOMAIN_SEPARATOR();

        vm.startBroadcast(owner);
        native = new MockNative();

        memeImplementation = new Meme();
        factoryImplementation = new MemeFactory();

        ERC1967Proxy memeProxy = new ERC1967Proxy(
            address(memeImplementation),
            ""
        );

        meme = Meme(address(memeProxy));
        // Deploy the proxy contract and point it to the implementation
        ERC1967Proxy proxy = new ERC1967Proxy(
            address(factoryImplementation),
            ""
        );

        factory = MemeFactory(address(proxy));

        IMemeFactory.InitializationParams memory params = IMemeFactory
            .InitializationParams({
                meme: address(meme),
                uniswapV2Factory: uniV2Factory,
                migratorAddress: 0xa76dDf8e5411264cB28173E2dc45d35B6e380Cc2,
                signerAddress: 0xAa46ddbBe52204eDeE64453BaB0855002Cb05236,
                treasury: treasury,
                tradingFeeRate: 100,
                listingFeeRate: 500
            });
        factory.initialize(params);
        meme.initialize(address(factory));

        IMemeFactory.BondingCurveConfig memory config = IMemeFactory
            .BondingCurveConfig({
                creationFee: 20 ether,
                tokenOffset: tokenOffset,
                nativeOffset: nativeOffset,
                totalSupply: totalSupply,
                saleAmount: saleAmount
            });

        factory.setCurveConfiguration(address(native), config);

        native.approve(address(PERMIT2), type(uint256).max);

        vm.stopBroadcast();
    }

    function testCreateMeme() public {
        uint256 balBefore = native.balanceOf(owner);
        vm.deal(owner, 1000 ether);
        vm.startBroadcast(owner);
        _createMeme("First Meme", "FMEME", 1, 0, new bytes(0));
        vm.stopBroadcast();
        uint256 balAfter = native.balanceOf(owner);
        assertEq(
            balBefore,
            balAfter + 20.01 ether,
            "Wrong owner balance change"
        );
        // Add assertions to verify the creation of Meme
        // For example, you can check the emitted event or the state of the created Meme contract
    }

    function testCreateMemeFeeFree() public {
        uint256 balBefore = native.balanceOf(owner);
        uint256 tokenId = 3814;
        uint256 expiredBlockNumber = block.number + 100;
        bytes memory signature = getFeeFreeSignature(
            tokenId,
            expiredBlockNumber,
            owner,
            signerPrivateKey
        );
        vm.startBroadcast(owner);
        console.logAddress(signer);
        factory.setWhitelistedCreator(signer, true);
        _createMeme("AA", "AA", tokenId, expiredBlockNumber, signature);
        vm.stopBroadcast();
        uint256 balAfter = native.balanceOf(owner);
        assertEq(
            balBefore,
            balAfter + 0.01 ether,
            "Wrong owner balance change"
        );
    }

    function _createMeme(
        string memory name,
        string memory symbol,
        uint256 tokenId,
        uint256 expiredBlockNumber,
        bytes memory signature
    ) internal {
        address tokenAddress = factory.getMemeAddress(tokenId);
        uint256 initialDeposit = 0.01 ether;
        uint256 requestedAmount = initialDeposit + 20 ether;

        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: ownerNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(native),
                    amount: requestedAmount
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(factory),
            permit,
            ownerPrivateKey,
            domainSeparator
        );

        IMemeFactory.MemeCreationParams memory params = IMemeFactory
            .MemeCreationParams({
                usePermit2: true,
                name: name,
                symbol: symbol,
                tokenId: tokenId,
                initialDeposit: initialDeposit,
                whitelistStartTs: block.timestamp,
                whitelistEndTs: block.timestamp + 3600,
                native: address(native),
                creator: address(this),
                expiredBlockNumber: expiredBlockNumber,
                signature: signature,
                permit2Signature: permit2Signature,
                permit: permit
            });

        address actualMeme = factory.createMeme(params);

        assertEq(tokenAddress, actualMeme, "False meme address");
        ownerNonce = ownerNonce + 1;
    }

    function testCannotDeploy2MemesWithASameTokenId() public {
        vm.deal(owner, 1000 ether);

        uint256 initialDeposit = 0.01 ether;
        uint256 requestedAmount = initialDeposit + 20 ether;
        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: ownerNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(native),
                    amount: requestedAmount
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(factory),
            permit,
            ownerPrivateKey,
            domainSeparator
        );

        ownerNonce = ownerNonce + 1;

        vm.startBroadcast(owner);
        uint256 tokenId = 1;
        IMemeFactory.MemeCreationParams memory firstParams = IMemeFactory
            .MemeCreationParams({
                usePermit2: true,
                name: "First Meme",
                symbol: "FMEME",
                tokenId: tokenId,
                initialDeposit: 0.01 ether,
                whitelistStartTs: block.timestamp,
                whitelistEndTs: block.timestamp + 3600,
                native: address(native),
                creator: owner,
                expiredBlockNumber: 0,
                signature: new bytes(0),
                permit2Signature: permit2Signature,
                permit: permit
            });
        factory.createMeme(firstParams);

        ISignatureTransfer.PermitTransferFrom
            memory permit_1 = ISignatureTransfer.PermitTransferFrom({
                nonce: ownerNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(native),
                    amount: requestedAmount
                })
            });

        bytes memory permit2Signature_1 = getPermitTransferSignature(
            address(factory),
            permit,
            ownerPrivateKey,
            domainSeparator
        );

        vm.expectRevert();

        IMemeFactory.MemeCreationParams memory secondParams = IMemeFactory
            .MemeCreationParams({
                usePermit2: true,
                name: "Second Meme",
                symbol: "SMEME",
                tokenId: tokenId,
                initialDeposit: 0.01 ether,
                whitelistStartTs: block.timestamp,
                whitelistEndTs: block.timestamp + 3600,
                native: address(native),
                creator: owner,
                expiredBlockNumber: 0,
                signature: new bytes(0),
                permit2Signature: permit2Signature_1,
                permit: permit_1
            });

        factory.createMeme(secondParams);
        vm.stopBroadcast();
    }

    function testCanDeploy2MemesWithDifferentTokenIds() public {
        vm.deal(owner, 1000 ether);
        vm.startBroadcast(owner);
        _createMeme("First Meme", "FMEME", 1, 0, new bytes(0));
        _createMeme("Second Meme", "SMEME", 2, 0, new bytes(0));
        vm.stopBroadcast();
    }

    function testCannotDeployWithFakeTokenPermit() public {
        vm.startBroadcast(owner);

        MockNative fakeNative = new MockNative();
        uint256 initialDeposit = 0.01 ether;
        uint256 requestedAmount = initialDeposit + 20 ether;

        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: ownerNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(fakeNative),
                    amount: requestedAmount
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(factory),
            permit,
            ownerPrivateKey,
            domainSeparator
        );

        IMemeFactory.MemeCreationParams memory params = IMemeFactory
            .MemeCreationParams({
                usePermit2: true,
                name: "Fake",
                symbol: "F",
                tokenId: 341987,
                initialDeposit: initialDeposit,
                whitelistStartTs: block.timestamp,
                whitelistEndTs: block.timestamp + 3600,
                native: address(native),
                creator: address(this),
                expiredBlockNumber: 0,
                signature: new bytes(0),
                permit2Signature: permit2Signature,
                permit: permit
            });

        vm.expectRevert("Wrong permit2 token");
        factory.createMeme(params);
        vm.stopBroadcast();
    }
}
