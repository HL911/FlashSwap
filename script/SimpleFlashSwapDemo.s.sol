// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Script.sol";
import "../src/FlashSwapArbitrage.sol";
import "../src/uniswap-v2-periphery/interfaces/IERC20.sol";

contract SimpleFlashSwapDemo is Script {
    function run() external {
        vm.startBroadcast();
        
        console.log("=== Flash Swap Arbitrage Demo ===");
        
        // 这些地址需要根据实际部署结果更新
        // 示例地址，请替换为实际部署的地址
        address tokenA = address(0); // 替换为实际的TokenA地址
        address tokenB = address(0); // 替换为实际的TokenB地址
        address flashArbitrage = address(0); // 替换为实际的FlashSwapArbitrage地址
        
        if (tokenA == address(0) || tokenB == address(0) || flashArbitrage == address(0)) {
            console.log("Please deploy contracts first and update addresses:");
            console.log("1. Run DeployArbitrageSetup.s.sol to deploy infrastructure");
            console.log("2. Run DeployFlashSwapArbitrage.s.sol to deploy arbitrage contract");
            console.log("3. Update contract addresses in this script");
            vm.stopBroadcast();
            return;
        }
        
        FlashSwapArbitrage arbitrage = FlashSwapArbitrage(flashArbitrage);
        
        console.log("TokenA Address:", tokenA);
        console.log("TokenB Address:", tokenB);
        console.log("Arbitrage Contract:", flashArbitrage);
        
        // Check prices
        console.log("\n--- Check Pool Prices ---");
        (uint256 priceA, uint256 priceB) = arbitrage.getPrices(tokenA, tokenB);
        console.log("Pool A Price (TokenB per TokenA):", priceA);
        console.log("Pool B Price (TokenB per TokenA):", priceB);
        
        if (priceA > priceB) {
            console.log("Arbitrage Opportunity: Buy from Pool B, sell to Pool A");
        } else if (priceB > priceA) {
            console.log("Arbitrage Opportunity: Buy from Pool A, sell to Pool B");
        } else {
            console.log("No arbitrage opportunity found");
        }
        
        // Test arbitrage
        uint256 testAmount = 100 * 10**18; // Test with 100 tokens
        console.log("\n--- Test Arbitrage Opportunity ---");
        console.log("Test Amount:", testAmount);
        
        bool profitable = arbitrage.isProfitable(tokenA, tokenB, testAmount);
        console.log("Is Profitable:", profitable);
        
        if (profitable) {
            uint256 expectedProfit = arbitrage.calculateProfit(tokenA, tokenB, testAmount);
            console.log("Expected Profit:", expectedProfit);
            
            if (expectedProfit > 0) {
                console.log("\n--- Execute Arbitrage ---");
                console.log("Note: Actual execution requires contract owner permission");
                console.log("Execution command example:");
                console.log("arbitrage.executeArbitrage(tokenA, tokenB, amount, isTokenAFirst)");
            }
        } else {
            console.log("Arbitrage not profitable under current conditions");
        }
        
        // Show contract balances
        console.log("\n--- Contract Current Balances ---");
        uint256 balanceA = IERC20(tokenA).balanceOf(flashArbitrage);
        uint256 balanceB = IERC20(tokenB).balanceOf(flashArbitrage);
        console.log("TokenA Balance:", balanceA);
        console.log("TokenB Balance:", balanceB);
        
        vm.stopBroadcast();
    }
}