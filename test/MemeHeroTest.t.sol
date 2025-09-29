// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";
import "forge-std/console.sol";

import "../src/Meme.sol";
import "../src/MemeToken.sol";
import "../src/MemeFactory.sol";
import "../src/interfaces/IMemeFactory.sol";
import "../src/interfaces/IPool.sol";
import "../src/interfaces/ISingletonFactory.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {Signature} from "./utils/Signature.sol";

contract MemeTest is Signature, Test {
    MemeFactory factory;
    Meme meme;
    MemeToken token;

    uint256 ownerPrivateKey = 0xcafe;
    uint256 traderPrivateKey = 0xbabe;
    address owner;
    address trader;

    uint256 ownerNonce = 0;
    uint256 traderNonce = 0;

    address wldSource = address(0xF977814e90dA44bFA03b6295A0616a897441aceC);
    address migratorAddress = 0xc57B9e6f74d393504b7e43C09A6089aEc6f8D6d0;
    address uniV2Factory = 0x4EaA644d57dF68f48447054dEA29b7EFa7211356;
    address treasury = 0x2A69455B27Fe9C61f4b11A76ba9d710D4bcE5ADD;

    uint256 totalSupply = 1e9 ether;
    uint256 saleAmount = 8e8 ether;
    uint256 tokenOffset = 266666666.667 ether;
    uint256 nativeOffset = 350 ether;

    uint256 initialBuy = 1 ether;
    uint256 initialTokenBought;

    IERC20 native = IERC20(0x2cFc85d8E48F8EAB294be644d9E25C3030863003);

    ISignatureTransfer public constant PERMIT2 =
        ISignatureTransfer(0x000000000022D473030F116dDEE9F6B43aC78BA3);

    bytes32 domainSeparator;

    function setUp() public {
        uint256 fork = vm.createFork(
            "https://worldchain-mainnet.g.alchemy.com/public",
            15572817
        );
        vm.selectFork(fork);

        domainSeparator = PERMIT2.DOMAIN_SEPARATOR();

        owner = vm.addr(ownerPrivateKey);
        trader = vm.addr(traderPrivateKey);
        vm.deal(owner, 10 ether);
        vm.deal(trader, 1000 ether);

        vm.startBroadcast(wldSource);
        native.transfer(owner, 10000 ether);
        native.transfer(trader, 10000 ether);
        vm.stopBroadcast();

        vm.prank(owner);
        native.approve(address(PERMIT2), type(uint256).max);

        vm.prank(trader);
        native.approve(address(PERMIT2), type(uint256).max);

        // Deploy the factory contract
        vm.startBroadcast(owner);

        Meme memeImplementation = new Meme();
        MemeFactory factoryImplementation = new MemeFactory();

        ERC1967Proxy memeProxy = new ERC1967Proxy(
            address(memeImplementation),
            ""
        );

        meme = Meme(address(memeProxy));
        ERC1967Proxy proxy = new ERC1967Proxy(
            address(factoryImplementation),
            ""
        );

        factory = MemeFactory(address(proxy));

        IMemeFactory.InitializationParams memory params = IMemeFactory
            .InitializationParams({
                meme: address(meme),
                uniswapV2Factory: uniV2Factory,
                migratorAddress: migratorAddress,
                signerAddress: 0xAa46ddbBe52204eDeE64453BaB0855002Cb05236,
                treasury: treasury,
                tradingFeeRate: 100,
                listingFeeRate: 500
            });
        factory.initialize(params);

        meme.initialize(address(factory));

        console.log("factory address: %s", address(factory));

        assertEq(factory.owner(), owner);
        assertEq(meme.owner(), owner);

        IMemeFactory.BondingCurveConfig memory config = IMemeFactory
            .BondingCurveConfig({
                creationFee: 20 ether,
                tokenOffset: tokenOffset,
                nativeOffset: nativeOffset,
                totalSupply: totalSupply,
                saleAmount: saleAmount
            });

        factory.setCurveConfiguration(address(native), config);

        vm.stopBroadcast();
        vm.startBroadcast(trader);

        uint256 tokenId = 1;

        address tokenAddress = factory.getMemeAddress(tokenId);
        uint256 requestedAmount = initialBuy + 20 ether;

        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(native),
                    amount: requestedAmount
                })
            });
        traderNonce = traderNonce + 1;

        bytes memory permit2Signature = getPermitTransferSignature(
            address(factory),
            permit,
            traderPrivateKey,
            domainSeparator
        );

        IMemeFactory.MemeCreationParams memory memeParams = IMemeFactory
            .MemeCreationParams({
                usePermit2: true,
                name: "Random Meme",
                symbol: "RMEME",
                tokenId: 1,
                initialDeposit: initialBuy,
                whitelistStartTs: block.timestamp,
                whitelistEndTs: block.timestamp + 3600,
                native: address(native),
                creator: owner,
                expiredBlockNumber: 0,
                signature: new bytes(0),
                permit2Signature: permit2Signature,
                permit: permit
            });

        factory.createMeme(memeParams);

        vm.stopBroadcast();

        // Retrieve the address of the created Meme contract
        token = MemeToken(tokenAddress);

        Meme.SaleInfo memory sale = meme.getSaleInfo(address(token));

        uint256 reserveToken = sale.reserveToken;
        initialTokenBought = saleAmount + tokenOffset - reserveToken;

        vm.prank(trader);
        token.approve(address(PERMIT2), type(uint256).max);
    }

    function testInitialize() public view {
        assertEq(factory.owner(), owner, "False factory owner");
        assertEq(token.totalSupply(), totalSupply, "False total supply");

        Meme.SaleInfo memory saleInfo = meme.getSaleInfo(address(token));
        assertEq(saleInfo.saleAmount, saleAmount, "False sale amount");
        assertEq(saleInfo.tokenOffset, tokenOffset, "False token offset");
        assertEq(saleInfo.nativeOffset, nativeOffset);
        assertEq(factory.tradingFeeRate(), 100);

        assertEq(token.name(), "Random Meme");
        assertEq(token.symbol(), "RMEME");

        uint256 reserveToken = saleInfo.reserveToken;
        uint256 reserveNative = saleInfo.reserveNative;
        console.log("%d, %d", reserveToken, reserveNative);
        (, uint256 amountOut, uint256 nativeFee, ) = meme.quoteAmountOut(
            address(token),
            1 ether,
            true
        );
        console.log("%d, %d", amountOut, nativeFee);
    }

    function _buyExactIn(uint256 amountIn) internal returns (uint256) {
        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(native),
                    amount: amountIn
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(meme),
            permit,
            traderPrivateKey,
            domainSeparator
        );

        traderNonce = traderNonce + 1;
        vm.prank(trader);
        return
            meme.swapExactIn(
                true,
                address(token),
                amountIn,
                0,
                true,
                trader,
                address(0),
                permit2Signature,
                permit
            );
    }

    function _buyExactInNoPermit2(uint256 amountIn) internal returns (uint256) {
        vm.prank(trader);
        native.approve(address(meme), amountIn);
        vm.prank(trader);
        return
            meme.swapExactIn(
                false,
                address(token),
                amountIn,
                0,
                true,
                trader,
                address(0),
                new bytes(0),
                ISignatureTransfer.PermitTransferFrom({
                    nonce: 0,
                    deadline: 0,
                    permitted: ISignatureTransfer.TokenPermissions({
                        token: address(0),
                        amount: 0
                    })
                })
            );
    }

    function _sellExactIn(uint256 amountIn) internal returns (uint256) {
        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(token),
                    amount: amountIn
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(meme),
            permit,
            traderPrivateKey,
            domainSeparator
        );

        traderNonce = traderNonce + 1;
        vm.prank(trader);
        return
            meme.swapExactIn(
                true,
                address(token),
                amountIn,
                0,
                false,
                trader,
                address(0),
                permit2Signature,
                permit
            );
    }

    function _sellExactInNoPermit2(
        uint256 amountIn
    ) internal returns (uint256) {
        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: 0,
                deadline: 0,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(0),
                    amount: 0
                })
            });

        bytes memory permit2Signature = new bytes(0);

        vm.prank(trader);
        token.approve(address(meme), amountIn);
        vm.prank(trader);
        return
            meme.swapExactIn(
                false,
                address(token),
                amountIn,
                0,
                false,
                trader,
                address(0),
                permit2Signature,
                permit
            );
    }

    function testBuySell() public {
        vm.expectRevert();
        _buyExactIn(300 ether);

        vm.warp(block.timestamp + 3600);

        _buyExactInNoPermit2(300 ether);

        _buyExactIn(500 ether);

        vm.startBroadcast(trader);

        uint256 tokenBal1 = token.balanceOf(trader);

        console.log("%d", tokenBal1);

        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(token),
                    amount: tokenBal1
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(meme),
            permit,
            traderPrivateKey,
            domainSeparator
        );

        traderNonce = traderNonce + 1;

        uint256 amountIn = meme.swapExactOut(
            true,
            address(token),
            500 ether,
            tokenBal1,
            false,
            trader,
            address(0),
            permit2Signature,
            permit
        );

        uint256 tokenBal2 = token.balanceOf(trader);

        console.log("%d", tokenBal2);

        assertEq(tokenBal1, tokenBal2 + amountIn, "False token amount 1-2");

        vm.stopBroadcast();

        _sellExactInNoPermit2(1000 ether);

        uint256 tokenBal3 = token.balanceOf(trader);
        assertEq(tokenBal2, tokenBal3 + 1000 ether, "False token amount 2-3");
    }

    function testPreventInjectingLiq() public {
        vm.warp(block.timestamp + 3600);

        _buyExactIn(10 ether);
        vm.startBroadcast(trader);

        token.transfer(address(0x3f), 100);
        Meme.SaleInfo memory sale = meme.getSaleInfo(address(token));
        address pair = sale.uniswapPair;
        console.log("Transfering to %s", pair);

        vm.expectRevert("The recipient is blacklisted");
        token.transfer(pair, 105);

        vm.stopBroadcast();
    }

    function testList() public {
        vm.warp(block.timestamp + 3600);

        _buyExactIn(1061 ether);

        Meme.SaleInfo memory sale = meme.getSaleInfo(address(token));
        address pair = sale.uniswapPair;
        assert(pair != address(0));

        vm.expectRevert();
        meme.injectLiquidity(address(token));

        vm.expectRevert();
        _sellExactIn(100 ether);

        vm.prank(migratorAddress);
        meme.injectLiquidity(address(token));

        IPool pool = IPool(pair);
        uint256 reserve0 = pool.reserve0();
        uint256 reserve1 = pool.reserve1();

        uint256 tokenBalance = token.balanceOf(pair);
        uint256 nativeBalance = native.balanceOf(pair);

        console.log("Pair token balance: %d", tokenBalance);
        console.log("Native token balance: %d", nativeBalance);
        console.log("Pool reserves: %d, %d", reserve0, reserve1);
    }

    function testSwapExactInBuyToken() public {
        vm.warp(block.timestamp + 3600);

        uint256 treasuryBalBefore = native.balanceOf(factory.treasury());
        uint256 amountIn = 210 ether;
        uint256 minimumReceive = 392000000 ether;
        address recipient = address(0x111);

        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(native),
                    amount: amountIn
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(meme),
            permit,
            traderPrivateKey,
            domainSeparator
        );

        traderNonce = traderNonce + 1;
        vm.prank(trader);
        uint256 amountOut = meme.swapExactIn(
            true,
            address(token),
            amountIn,
            minimumReceive,
            true,
            recipient,
            address(0),
            permit2Signature,
            permit
        );

        console.log("%d", amountOut);

        assertEq(token.balanceOf(recipient), amountOut);
        Meme.SaleInfo memory sale = meme.getSaleInfo(address(token));
        uint256 reserveToken = sale.reserveToken;
        assertEq(
            reserveToken,
            saleAmount + tokenOffset - initialTokenBought - amountOut
        );

        uint256 treasuryBalAfter = native.balanceOf(factory.treasury());

        assertEq(
            treasuryBalAfter,
            treasuryBalBefore + 2.1 ether,
            "Wrong fee received"
        );
    }

    function testSwapExactInSellToken() public {
        vm.warp(block.timestamp + 3600);
        uint256 oldBal = native.balanceOf(trader);
        _buyExactInNoPermit2(100 ether);
        uint256 newBal = native.balanceOf(trader);
        assertEq(
            newBal + 100 ether,
            oldBal,
            "Wrong native deduction on no permit trades"
        );
        uint256 amountIn = token.balanceOf(trader);
        uint256 minimumReceive = 98 ether;
        address recipient = address(0x111);

        uint256 treasuryBalBefore = native.balanceOf(factory.treasury());

        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(token),
                    amount: amountIn
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(meme),
            permit,
            traderPrivateKey,
            domainSeparator
        );

        traderNonce = traderNonce + 1;
        vm.prank(trader);
        uint256 amountOut = meme.swapExactIn(
            true,
            address(token),
            amountIn,
            minimumReceive,
            false,
            recipient,
            address(0),
            permit2Signature,
            permit
        );

        assertEq(
            native.balanceOf(recipient),
            amountOut,
            "Wrong amount out received"
        );
        uint256 treasuryBalAfter = native.balanceOf(factory.treasury());
        assertGt(
            treasuryBalAfter,
            treasuryBalBefore + 0.98 ether,
            "Wrong fee received"
        );
        assertLt(
            treasuryBalAfter,
            treasuryBalBefore + 1 ether,
            "Wrong fee received"
        );
    }

    function testSwapExactOutBuyToken() public {
        vm.warp(block.timestamp + 3600);
        uint256 amountOut = 1 ether;
        uint256 maximumPay = 10 ether;
        address recipient = address(0x111);

        vm.deal(trader, maximumPay);

        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(native),
                    amount: maximumPay
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(meme),
            permit,
            traderPrivateKey,
            domainSeparator
        );

        traderNonce = traderNonce + 1;

        vm.prank(trader);
        meme.swapExactOut(
            true,
            address(token),
            amountOut,
            maximumPay,
            true,
            recipient,
            address(0),
            permit2Signature,
            permit
        );
        Meme.SaleInfo memory sale = meme.getSaleInfo(address(token));
        uint256 reserveToken = sale.reserveToken;

        assertEq(token.balanceOf(recipient), amountOut);
        assertEq(
            reserveToken,
            saleAmount + tokenOffset - initialTokenBought - amountOut
        );
    }

    function testSwapExactOutSellToken() public {
        vm.warp(block.timestamp + 3600);
        uint256 initialTokenBalance = token.balanceOf(trader);
        console.log("%d", initialTokenBalance);
        _buyExactIn(1 ether);

        uint256 tokenBalanceBefore = token.balanceOf(trader);

        console.log("%d", tokenBalanceBefore);

        uint256 amountOut = ((1 ether) * 99 * 99) / 10000 - 1;
        uint256 maximumPay = tokenBalanceBefore;

        address recipient = address(0x111);

        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(token),
                    amount: maximumPay
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(meme),
            permit,
            traderPrivateKey,
            domainSeparator
        );

        traderNonce = traderNonce + 1;
        vm.prank(trader);
        uint256 amountIn = meme.swapExactOut(
            true,
            address(token),
            amountOut,
            maximumPay,
            false,
            recipient,
            address(0),
            permit2Signature,
            permit
        );

        uint256 nativeBalanceAfter = native.balanceOf(recipient);
        uint256 tokenBalanceAfter = token.balanceOf(trader);

        console.log("%d", tokenBalanceAfter);

        assertEq(tokenBalanceBefore, amountIn + tokenBalanceAfter);
        assertEq(nativeBalanceAfter, amountOut);
    }

    function testQuoteAmountInWithNativeIn() public view {
        uint256 amountOut = 5 ether;
        (, uint256 amountIn, uint256 nativeFee) = meme.quoteAmountIn(
            address(token),
            amountOut,
            true
        );

        // Add assertions to verify the calculated amountIn and nativeFee
        assert(amountIn > 0);
        assert(nativeFee > 0);
    }

    function testQuoteAmountOutWithNativeIn() public view {
        uint256 amountIn = 5 ether;
        (, uint256 amountOut, uint256 nativeFee, ) = meme.quoteAmountOut(
            address(token),
            amountIn,
            true
        );

        // Add assertions to verify the calculated amountOut and nativeFee
        assert(amountOut > 0);
        assert(nativeFee > 0);
    }

    function testQuoteAmountInWithNativeOut() public view {
        uint256 amountOut = 5 ether;
        (, uint256 amountIn, uint256 nativeFee) = meme.quoteAmountIn(
            address(token),
            amountOut,
            false
        );

        // Add assertions to verify the calculated amountIn and nativeFee
        assert(amountIn > 0);
        assert(nativeFee > 0);
    }

    function testQuoteAmountOutWithNativeOut() public view {
        uint256 amountIn = 5 ether;
        (, uint256 amountOut, uint256 nativeFee, ) = meme.quoteAmountOut(
            address(token),
            amountIn,
            false
        );

        // Add assertions to verify the calculated amountOut and nativeFee
        assert(amountOut > 0);
        assert(nativeFee > 0);
    }

    function testMultiNativeSupport() public {
        IERC20 honey = IERC20(0x24e2f756AF6558818083E78B1205D156542bCe80);
        address honeySource = 0xe52Ba5DE5F096623Fd5874D9e4F6F0A3AA39BbEd;
        vm.prank(honeySource);
        honey.transfer(trader, 5000 ether);

        ISignatureTransfer.PermitTransferFrom memory permit = ISignatureTransfer
            .PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(honey),
                    amount: 1e9 ether
                })
            });

        bytes memory permit2Signature = getPermitTransferSignature(
            address(factory),
            permit,
            traderPrivateKey,
            domainSeparator
        );

        traderNonce = traderNonce + 1;
        vm.startBroadcast(trader);

        honey.approve(address(PERMIT2), type(uint256).max);

        IMemeFactory.MemeCreationParams memory memeParams = IMemeFactory
            .MemeCreationParams({
                usePermit2: true,
                name: "Honey Meme",
                symbol: "Honey",
                tokenId: 5,
                native: address(honey),
                initialDeposit: initialBuy,
                whitelistStartTs: block.timestamp,
                whitelistEndTs: block.timestamp + 3600,
                creator: trader,
                expiredBlockNumber: 0,
                signature: new bytes(0),
                permit2Signature: permit2Signature,
                permit: permit
            });

        vm.expectRevert("Native is not supported");

        factory.createMeme(memeParams);
        vm.stopBroadcast();

        vm.prank(owner);
        IMemeFactory.BondingCurveConfig memory config = IMemeFactory
            .BondingCurveConfig({
                creationFee: 20 ether,
                tokenOffset: tokenOffset,
                nativeOffset: nativeOffset,
                totalSupply: totalSupply,
                saleAmount: saleAmount
            });

        factory.setCurveConfiguration(address(honey), config);

        vm.startBroadcast(trader);

        address newTokenAddress = factory.createMeme(memeParams);

        vm.warp(block.timestamp + 3600);

        ISignatureTransfer.PermitTransferFrom
            memory permit_1 = ISignatureTransfer.PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(honey),
                    amount: 1e9 ether
                })
            });

        bytes memory permit2Signature_1 = getPermitTransferSignature(
            address(meme),
            permit_1,
            traderPrivateKey,
            domainSeparator
        );
        traderNonce = traderNonce + 1;
        meme.swapExactIn(
            true,
            newTokenAddress,
            100 ether,
            0,
            true,
            trader,
            address(0),
            permit2Signature_1,
            permit_1
        );

        ISignatureTransfer.PermitTransferFrom
            memory permit_2 = ISignatureTransfer.PermitTransferFrom({
                nonce: traderNonce,
                deadline: block.timestamp + 1000,
                permitted: ISignatureTransfer.TokenPermissions({
                    token: address(native),
                    amount: 1e9 ether
                })
            });

        bytes memory permit2Signature_2 = getPermitTransferSignature(
            address(meme),
            permit_2,
            traderPrivateKey,
            domainSeparator
        );
        vm.expectRevert("Wrong permit2 token");
        meme.swapExactIn(
            true,
            newTokenAddress,
            100 ether,
            0,
            true,
            trader,
            address(0),
            permit2Signature_2,
            permit_2
        );
        vm.stopBroadcast();
    }
}
