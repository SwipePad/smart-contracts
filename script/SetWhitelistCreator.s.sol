// // SPDX-License-Identifier: UNLICENSED
// pragma solidity ^0.8.0;

// import "forge-std/Script.sol";
// import "../src/MemeFactory.sol";
// import "../src/Meme.sol";

// contract SetWhitelistCreator is Script {
//     function run() external {
//         vm.startBroadcast();
        
//         MemeFactory factory = MemeFactory(
//             0xe7CAa1DA42B14376F016f31Fb54f09EAc86F5177
//         );

//         address creator = 0x752fFCed7D3E586f52B9207cF9FE8660B0aA74aB;
//         factory.setWhitelistedCreator(creator, true);
//         vm.stopBroadcast();
//     }
// }
