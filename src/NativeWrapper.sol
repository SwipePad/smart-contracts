// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {IERC20} from "@openzeppelin/contracts/interfaces/IERC20.sol";
import "./interfaces/IWETH.sol";
import "./interfaces/IMemeFactory.sol";
import "./interfaces/IMeme.sol";
import {ISignatureTransfer} from "./interfaces/ISignatureTransfer.sol";

contract NativeWrapper is UUPSUpgradeable, OwnableUpgradeable {
    IWETH public weth;
    IMemeFactory public factory;
    IMeme public meme;

    ISignatureTransfer public constant PERMIT2 =
        ISignatureTransfer(0x000000000022D473030F116dDEE9F6B43aC78BA3);

    function initialize(
        address _weth,
        address _factory,
        address _meme
    ) external initializer {
        __Ownable_init();
        weth = IWETH(_weth);
        factory = IMemeFactory(_factory);
        meme = IMeme(_meme);
    }

    function _wrapAndApprove(address spender) internal {
        uint256 value = msg.value;
        weth.deposit{value: value}();
        weth.approve(spender, value);
    }

    function _unwrapAndReturn(uint256 amount, address recipient) internal {
        weth.withdraw(amount);
        (bool success, ) = recipient.call{value: amount}("");
        require(success, "Failed to return native");
    }

    function createMeme(
        IMemeFactory.MemeCreationParams calldata params
    ) external payable returns (address token) {
        uint256 wBalBefore = weth.balanceOf(address(this));
        _wrapAndApprove(address(factory));
        token = factory.createMeme(params);
        uint256 wBalAfter = weth.balanceOf(address(this));
        if (wBalAfter > wBalBefore) {
            _unwrapAndReturn(wBalAfter - wBalBefore, msg.sender);
        }
    }

    function whitelistBuyExactIn(
        address tokenAddress,
        uint256 minimumReceive,
        address recipient,
        uint256 id,
        uint256 tokenAllocation,
        uint256 expiredBlockNumber,
        bytes memory signature
    ) public payable returns (uint256 amountToken) {
        uint256 wBalBefore = weth.balanceOf(address(this));
        _wrapAndApprove(address(meme));
        amountToken = meme.whitelistBuyExactIn(
            false,
            tokenAddress,
            msg.value,
            minimumReceive,
            recipient,
            id,
            tokenAllocation,
            expiredBlockNumber,
            signature,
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
        uint256 wBalAfter = weth.balanceOf(address(this));
        if (wBalAfter > wBalBefore) {
            _unwrapAndReturn(wBalAfter - wBalBefore, msg.sender);
        }
    }

    function whitelistBuyExactOut(
        address tokenAddress,
        uint256 amountOut,
        address recipient,
        uint256 id,
        uint256 tokenAllocation,
        uint256 expiredBlockNumber,
        bytes memory signature
    ) public payable returns (uint256 amountIn) {
        uint256 wBalBefore = weth.balanceOf(address(this));
        _wrapAndApprove(address(meme));
        amountIn = meme.whitelistBuyExactOut(
            false,
            tokenAddress,
            amountOut,
            msg.value,
            recipient,
            id,
            tokenAllocation,
            expiredBlockNumber,
            signature,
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
        uint256 wBalAfter = weth.balanceOf(address(this));
        if (wBalAfter > wBalBefore) {
            _unwrapAndReturn(wBalAfter - wBalBefore, msg.sender);
        }
    }

    function swapExactIn(
        address tokenAddress,
        uint256 amountIn,
        uint256 minimumReceive,
        bool isBuyToken,
        address recipient,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) public payable returns (uint256 amountOut) {
        IERC20 token = IERC20(tokenAddress);
        if (isBuyToken) {
            require(amountIn == msg.value, "Amount in mismatch msg.value");
            uint256 wBalBefore = weth.balanceOf(address(this));
            _wrapAndApprove(address(meme));
            amountOut = meme.swapExactIn(
                false,
                tokenAddress,
                amountIn,
                minimumReceive,
                isBuyToken,
                recipient,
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
            uint256 wBalAfter = weth.balanceOf(address(this));
            if (wBalAfter > wBalBefore) {
                _unwrapAndReturn(wBalAfter - wBalBefore, msg.sender);
            }
        } else {
            uint256 tokenBalBefore = token.balanceOf(address(this));

            _pullMoney(tokenAddress, amountIn, permit2Signature, permit);
            token.approve(address(meme), amountIn);

            amountOut = meme.swapExactIn(
                false,
                tokenAddress,
                amountIn,
                minimumReceive,
                isBuyToken,
                address(this),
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

            _unwrapAndReturn(amountOut, recipient);

            uint256 tokenBalAfter = token.balanceOf(address(this));
            if (tokenBalAfter > tokenBalBefore) {
                token.transfer(msg.sender, tokenBalAfter - tokenBalBefore);
            }
        }
    }

    function swapExactOut(
        address tokenAddress,
        uint256 amountOut,
        uint256 maximumPay,
        bool isBuyToken,
        address recipient,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) public payable returns (uint256 amountIn) {
        IERC20 token = IERC20(tokenAddress);
        if (isBuyToken) {
            require(maximumPay == msg.value, "Amount in mismatch msg.value");
            uint256 wBalBefore = weth.balanceOf(address(this));
            _wrapAndApprove(address(meme));
            amountIn = meme.swapExactOut(
                false,
                tokenAddress,
                amountOut,
                maximumPay,
                isBuyToken,
                recipient,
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
            uint256 wBalAfter = weth.balanceOf(address(this));
            if (wBalAfter > wBalBefore) {
                _unwrapAndReturn(wBalAfter - wBalBefore, msg.sender);
            }
        } else {
            _pullMoney(tokenAddress, maximumPay, permit2Signature, permit);
            token.approve(address(meme), maximumPay);

            amountIn = meme.swapExactOut(
                false,
                tokenAddress,
                amountOut,
                maximumPay,
                isBuyToken,
                address(this),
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
            _unwrapAndReturn(amountOut, recipient);

            token.transfer(msg.sender, maximumPay - amountIn);
        }
    }

    function _pullMoney(
        address token,
        uint256 amount,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) internal {
        require(permit.permitted.token == token, "Wrong permit2 token");
        ISignatureTransfer.SignatureTransferDetails
            memory transferDetails = ISignatureTransfer
                .SignatureTransferDetails({
                    to: address(this),
                    requestedAmount: amount
                });
        PERMIT2.permitTransferFrom(
            permit,
            transferDetails,
            msg.sender,
            permit2Signature
        );
    }

    function _authorizeUpgrade(
        address newImplementation
    ) internal override onlyOwner {}

    receive() external payable {}
}
