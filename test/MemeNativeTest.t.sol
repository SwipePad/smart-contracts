// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";
import "forge-std/console.sol";

import "../src/Meme.sol";
import "../src/MemeToken.sol";
import "../src/MemeFactory.sol";
import "../src/NativeWrapper.sol";
import "../src/interfaces/IMemeFactory.sol";
import "../src/interfaces/IPool.sol";
import "../src/interfaces/ISingletonFactory.sol";
import "../src/interfaces/IRouter.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {Signature} from "./utils/Signature.sol";

contract MemeNativeTest is Signature, Test {
    MemeFactory factory;
    MemeToken token;
    Meme meme;
    NativeWrapper wrapper;

    uint256 ownerPrivateKey = 0xcafe;
    uint256 traderPrivateKey = 0xbabe;
    address owner;
    address trader;

    uint256 ownerNonce = 0;
    uint256 traderNonce = 0;

    address migratorAddress = 0xc57B9e6f74d393504b7e43C09A6089aEc6f8D6d0;
    address uniV2Factory = 0x4EaA644d57dF68f48447054dEA29b7EFa7211356;
    address treasury = 0x2A69455B27Fe9C61f4b11A76ba9d710D4bcE5ADD;

    uint256 totalSupply = 1e9 ether;
    uint256 saleAmount = 8e8 ether;
    uint256 tokenOffset = 266666666.667 ether;
    uint256 nativeOffset = 333.33333333333 ether;

    uint256 initialBuy = 1 ether;
    uint256 initialTokenBought;
    IRouter router = IRouter(0xA76Bf60Aa1Ca16128ce82384946BE3a6a49BA74d);

    IERC20 native = IERC20(0x4200000000000000000000000000000000000006);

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
        vm.deal(trader, 100000 ether);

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

        IMemeFactory.BondingCurveConfig memory config = IMemeFactory
            .BondingCurveConfig({
                creationFee: 20 ether,
                tokenOffset: tokenOffset,
                nativeOffset: nativeOffset,
                totalSupply: totalSupply,
                saleAmount: saleAmount
            });

        factory.setCurveConfiguration(address(native), config);

        NativeWrapper wrapperImplementation = new NativeWrapper();
        ERC1967Proxy wrapperProxy = new ERC1967Proxy(
            address(wrapperImplementation),
            ""
        );
        wrapper = NativeWrapper(payable(address(wrapperProxy)));
        wrapper.initialize(address(native), address(factory), address(meme));
        console.log("wrapper address: %s", address(wrapper));

        assertEq(factory.owner(), owner);
        assertEq(meme.owner(), owner);
        assertEq(wrapper.owner(), owner);

        vm.stopBroadcast();
        vm.startBroadcast(trader);

        uint256 tokenId = 1;

        address tokenAddress = factory.getMemeAddress(tokenId);

        uint256 treasuryFeeBefore = native.balanceOf(treasury);

        IMemeFactory.MemeCreationParams memory memeParams = IMemeFactory
            .MemeCreationParams({
                usePermit2: false,
                name: "Random Meme",
                symbol: "RMEME",
                tokenId: 1,
                initialDeposit: initialBuy,
                whitelistStartTs: block.timestamp,
                whitelistEndTs: block.timestamp + 3600,
                native: address(native),
                creator: trader,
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

        wrapper.createMeme{value: initialBuy + 20 ether}(memeParams);

        vm.stopBroadcast();

        uint256 treasuryFeeAfter = native.balanceOf(treasury);

        assertEq(
            treasuryFeeAfter,
            treasuryFeeBefore + 20.01 ether,
            "Wrong treasury 1 fee received"
        );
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
        vm.prank(trader);
        return
            wrapper.swapExactIn{value: amountIn}(
                address(token),
                amountIn,
                0,
                true,
                trader,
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
        traderNonce = traderNonce + 1;

        bytes memory permit2Signature = getPermitTransferSignature(
            address(wrapper),
            permit,
            traderPrivateKey,
            domainSeparator
        );
        vm.prank(trader);
        return
            wrapper.swapExactIn(
                address(token),
                amountIn,
                0,
                false,
                trader,
                permit2Signature,
                permit
            );
    }

    function testBuySell() public {
        vm.expectRevert();
        _buyExactIn(1000 ether);

        vm.warp(block.timestamp + 3600);

        _buyExactIn(333 ether);

        _buyExactIn(666 ether);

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
        traderNonce = traderNonce + 1;

        bytes memory permit2Signature = getPermitTransferSignature(
            address(wrapper),
            permit,
            traderPrivateKey,
            domainSeparator
        );

        uint256 amountIn = wrapper.swapExactOut(
            address(token),
            980 ether,
            tokenBal1,
            false,
            trader,
            permit2Signature,
            permit
        );

        uint256 tokenBal2 = token.balanceOf(trader);

        console.log("%d", tokenBal2);

        assertEq(tokenBal1, tokenBal2 + amountIn, "False token amount 1-2");

        vm.stopBroadcast();
        _buyExactIn(100 ether);
    }

    function testPreventInjectingLiq() public {
        vm.warp(block.timestamp + 3600);
        _buyExactIn(10 ether);

        vm.prank(trader);
        token.transfer(address(0x3f), 100 ether);

        Meme.SaleInfo memory sale = meme.getSaleInfo(address(token));

        address pair = sale.uniswapPair;
        console.log("Transfering to %s", pair);

        vm.prank(trader);
        vm.expectRevert("The recipient is blacklisted");
        token.transfer(pair, 105);
    }

    function testList() public {
        vm.warp(block.timestamp + 3600);

        _buyExactIn(1011 ether);

        Meme.SaleInfo memory sale = meme.getSaleInfo(address(token));

        address pair = sale.uniswapPair;
        assert(pair != address(0));

        vm.expectRevert();
        meme.injectLiquidity(address(token));

        uint256 treasuryFeeBefore = native.balanceOf(treasury);

        vm.prank(migratorAddress);
        meme.injectLiquidity(address(token));

        IPool pool = IPool(pair);
        uint256 reserve0 = pool.reserve0();
        uint256 reserve1 = pool.reserve1();

        uint256 tokenBalance = token.balanceOf(address(pair));
        uint256 nativeBalance = native.balanceOf(address(pair));

        console.log("Pair token balance: %d", tokenBalance);
        console.log("Native token balance: %d", nativeBalance);
        console.log("Pool reserves: %d, %d", reserve0, reserve1);

        uint256 treasuryFeeAfter = native.balanceOf(treasury);

        assertGt(
            treasuryFeeAfter,
            treasuryFeeBefore + 49.8 ether,
            "Wrong treasury fee received"
        );
        assertLt(
            treasuryFeeAfter,
            treasuryFeeBefore + 50.2 ether,
            "Wrong treasury fee received"
        );

        address recipient = address(0xcafe);
        vm.startBroadcast(trader);

        IRouter.Route memory route = IRouter.Route({
            from: address(native),
            to: address(token),
            stable: false,
            factory: address(uniV2Factory)
        });

        // Create a dynamic array and add the route
        IRouter.Route[] memory routes = new IRouter.Route[](1);
        routes[0] = route;

        router.swapExactETHForTokens{value: 0.95 ether}(
            0,
            routes,
            recipient,
            block.timestamp + 10
        );

        uint256 recipientBal = token.balanceOf(recipient);
        console.log("Recipient bal: %d", recipientBal);

        vm.stopBroadcast();
    }

    function testSwapExactInBuyToken() public {
        vm.warp(block.timestamp + 3600);

        uint256 treasuryBalBefore = native.balanceOf(factory.treasury());
        uint256 amountIn = 800 ether;
        uint256 minimumReceive = 392000000 ether;
        address recipient = address(0x111);

        vm.prank(trader);
        uint256 amountOut = wrapper.swapExactIn{value: amountIn}(
            address(token),
            amountIn,
            minimumReceive,
            true,
            recipient,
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
            treasuryBalBefore + 8 ether,
            "Wrong fee received"
        );
    }

    function testSwapExactInSellToken() public {
        vm.warp(block.timestamp + 3600);
        _buyExactIn(100 ether);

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
        traderNonce = traderNonce + 1;

        bytes memory permit2Signature = getPermitTransferSignature(
            address(wrapper),
            permit,
            traderPrivateKey,
            domainSeparator
        );
        vm.prank(trader);
        uint256 amountOut = wrapper.swapExactIn(
            address(token),
            amountIn,
            minimumReceive,
            false,
            recipient,
            permit2Signature,
            permit
        );

        assertEq(
            address(recipient).balance,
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
        vm.prank(trader);
        wrapper.swapExactOut{value: maximumPay}(
            address(token),
            amountOut,
            maximumPay,
            true,
            recipient,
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
        console.log("Initial token balance: %d", initialTokenBalance);
        _buyExactIn(1 ether);

        uint256 tokenBalanceBefore = token.balanceOf(trader);

        console.log("Token balance before: %d", tokenBalanceBefore);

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
        traderNonce = traderNonce + 1;

        bytes memory permit2Signature = getPermitTransferSignature(
            address(wrapper),
            permit,
            traderPrivateKey,
            domainSeparator
        );
        vm.prank(trader);
        uint256 amountIn = wrapper.swapExactOut(
            address(token),
            amountOut,
            maximumPay,
            false,
            recipient,
            permit2Signature,
            permit
        );

        uint256 nativeBalanceAfter = address(recipient).balance;
        uint256 tokenBalanceAfter = token.balanceOf(trader);

        console.log("Amount in: %d", amountIn);
        console.log("Token balance after: %d", tokenBalanceAfter);

        assertEq(
            tokenBalanceBefore,
            amountIn + tokenBalanceAfter,
            "Wrong token balance change"
        );
        assertEq(nativeBalanceAfter, amountOut, "Wrong native balance change");
    }
}
