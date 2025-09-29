// // SPDX-License-Identifier: UNLICENSED
// pragma solidity ^0.8.0;

// import "forge-std/Script.sol";
// import "../src/MemeFactory.sol";
// import "../src/Meme.sol";
// import "../src/MemeToken.sol";

// contract SellMeme is Script {
//     function run() external {
//         vm.startBroadcast();
//         Meme meme = Meme(0x41209594269C08024029c4Bc95E737b619427e76);
//         MemeToken token = MemeToken(0xf436626A53e81b95dDced49E1C7d9D66D7aa49Cd);
//         token.approve(address(meme), 1e9 ether);
//         uint256 amountOut = 100 ether;
//         meme.swapExactOut(
//             address(token),
//             amountOut,
//             1e9 ether,
//             false,
//             0x5987aAf6B3828a7E54530059c320aE8b0ef8eDd2,
//             address(0)
//         );
//         vm.stopBroadcast();
//     }
// }
