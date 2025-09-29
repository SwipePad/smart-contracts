// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "@openzeppelin/contracts-upgradeable/token/ERC20/extensions/draft-ERC20PermitUpgradeable.sol";

contract MemeToken is ERC20PermitUpgradeable {
    bool launching;
    address private _owner;
    mapping(address => bool) blackList;

    event OwnershipTransferred(
        address indexed previousOwner,
        address indexed newOwner
    );

    modifier onlyOwner() {
        require(msg.sender == _owner, "Ownable: caller is not the owner");
        _;
    }

    function initialize(
        string memory _name,
        string memory _symbol,
        address _meme,
        address _uniswapPair,
        uint256 _totalSupply
    ) public initializer {
        _owner = _meme;
        __ERC20_init(_name, _symbol);
        __ERC20Permit_init(_name);
        launching = true;
        blackList[_uniswapPair] = true;
        launching = true;
        _mint(_meme, _totalSupply);
    }

    function setEndLaunching() external onlyOwner {
        require(launching, "Only when launching");
        launching = false;
        address oldOwner = _owner;
        _owner = address(0);
        emit OwnershipTransferred(oldOwner, address(0));
    }
    function _beforeTokenTransfer(
        address,
        address to,
        uint256
    ) internal view override {
        if (!launching) return;
        if (blackList[to]) {
            revert("The recipient is blacklisted");
        }
    }
}
