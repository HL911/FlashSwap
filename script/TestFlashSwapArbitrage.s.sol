// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Script.sol";
import "../src/FlashSwapArbitrage.sol";
import "../src/uniswap-v2-periphery/interfaces/IERC20.sol";
import "../src/uniswap-v2-core/interfaces/IUniswapV2Factory.sol";
import "../src/uniswap-v2-core/interfaces/IUniswapV2Pair.sol";
import "../src/interfaces/IUniswapV2Router.sol";

contract TestFlashSwapArbitrage is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // 已部署的合约地址
        address tokenA = 0xb6e00885FF51992eF0D05356828c3e29E1e95Ee7;
        address tokenB = 0x9C301a7832aA97989D7a19D31Bc71E9f7e31fc33;
        
        // 闪电贷套利合约地址
        address arbitrageAddress = 0x5151c11E6B9a8ACF60d3b80fcA1C38a370DE7FAb;
        
        if (arbitrageAddress == address(0)) {
            console.log("Please deploy FlashSwapArbitrage contract first and update address");
            vm.stopBroadcast();
            return;
        }
        
        FlashSwapArbitrage arbitrage = FlashSwapArbitrage(arbitrageAddress);

        console.log("=== Enhanced Flash Swap Arbitrage Test ===");
        console.log("TokenA:", tokenA);
        console.log("TokenB:", tokenB);
        console.log("Arbitrage Contract:", arbitrageAddress);

        // 检查价格
        (uint256 priceA, uint256 priceB) = arbitrage.getPrices(tokenA, tokenB);
        console.log("Price in Pool A (TokenB per TokenA):", priceA);
        console.log("Price in Pool B (TokenB per TokenA):", priceB);

        // 计算价格差异
        uint256 priceDiff = priceA > priceB ? priceA - priceB : priceB - priceA;
        uint256 higherPrice = priceA > priceB ? priceA : priceB;
        uint256 diffPercentage = (priceDiff * 10000) / higherPrice; // 基点
        console.log("Price difference (basis points):", diffPercentage);

        console.log("=== Testing Different Amounts ===");
        
        // 检查正向套利
        (bool foundProfitableAmount, uint256 bestAmount, uint256 bestProfit) = findBestArbitrageAmount(arbitrage, tokenA, tokenB);

        // 检查反向套利
        bool reverseArbitrageProfitable = false;
        if (!foundProfitableAmount) {
            console.log("=== Current direction not profitable, checking reverse arbitrage ===");
            reverseArbitrageProfitable = checkReverseArbitrage(tokenA, tokenB, arbitrage, 1e18);
        }

        // 执行套利
        if (foundProfitableAmount) {
            executeArbitrage(arbitrage, tokenA, tokenB, arbitrageAddress, bestAmount, bestProfit);
        } else if (reverseArbitrageProfitable) {
            console.log("=== Executing Reverse Arbitrage ===");
            executeArbitrage(arbitrage, tokenA, tokenB, arbitrageAddress, 1e18, 0);
        } else {
            console.log("No profitable arbitrage opportunity found in either direction");
        }

        vm.stopBroadcast();
    }

    function findBestArbitrageAmount(
        FlashSwapArbitrage arbitrage,
        address tokenA,
        address tokenB
    ) internal view returns (bool foundProfitable, uint256 bestAmount, uint256 bestProfit) {
        uint256[4] memory testAmounts;
        testAmounts[0] = 0.1e18;
        testAmounts[1] = 0.5e18;
        testAmounts[2] = 1e18;
        testAmounts[3] = 2e18;
        
        for (uint i = 0; i < 4; i++) {
            console.log("Amount:", testAmounts[i]);
            bool profitable = arbitrage.isProfitable(tokenA, tokenB, testAmounts[i]);
            console.log("Is profitable:", profitable);
            
            if (profitable) {
                uint256 expectedProfit = arbitrage.calculateProfit(tokenA, tokenB, testAmounts[i]);
                console.log("Expected profit:", expectedProfit);
                
                if (expectedProfit > bestProfit) {
                    bestProfit = expectedProfit;
                    bestAmount = testAmounts[i];
                    foundProfitable = true;
                }
            } else {
                console.log("Not profitable");
            }
            console.log("---");
        }
    }

    function executeArbitrage(
        FlashSwapArbitrage arbitrage,
        address tokenA,
        address tokenB,
        address arbitrageAddress,
        uint256 amount,
        uint256 expectedProfit
    ) internal {
        console.log("=== Executing Best Arbitrage Opportunity ===");
        console.log("Best amount:", amount);
        console.log("Expected profit:", expectedProfit);

        // 检查代币排序
        address factoryA = address(arbitrage.factoryA());
        address pairA = IUniswapV2Factory(factoryA).getPair(tokenA, tokenB);
        address token0 = IUniswapV2Pair(pairA).token0();
        bool isTokenAFirst = (token0 == tokenA);
        
        console.log("Token0 in pair:", token0);
        console.log("Is TokenA first:", isTokenAFirst);

        // 获取执行前的余额
        uint256 initialBalanceA = IERC20(tokenA).balanceOf(arbitrageAddress);
        uint256 initialBalanceB = IERC20(tokenB).balanceOf(arbitrageAddress);
        console.log("Initial contract TokenA balance:", initialBalanceA);
        console.log("Initial contract TokenB balance:", initialBalanceB);

        // 执行套利
        console.log("Executing arbitrage...");
        try arbitrage.executeArbitrage(tokenA, tokenB, amount, isTokenAFirst) {
            console.log("Arbitrage executed successfully!");
            
            // 检查执行后的余额
            uint256 finalBalanceA = IERC20(tokenA).balanceOf(arbitrageAddress);
            uint256 finalBalanceB = IERC20(tokenB).balanceOf(arbitrageAddress);
            console.log("Final contract TokenA balance:", finalBalanceA);
            console.log("Final contract TokenB balance:", finalBalanceB);
            
            // 计算实际利润
            if (finalBalanceA >= initialBalanceA) {
                console.log("Actual profit TokenA:", finalBalanceA - initialBalanceA);
            }
            if (finalBalanceB >= initialBalanceB) {
                console.log("Actual profit TokenB:", finalBalanceB - initialBalanceB);
            }
            
        } catch Error(string memory reason) {
            console.log("Arbitrage failed:", reason);
        } catch {
            console.log("Arbitrage failed with unknown error");
        }
    }

    function checkReverseArbitrage(
        address tokenA, 
        address tokenB, 
        FlashSwapArbitrage arbitrage,
        uint256 testAmount
    ) internal view returns (bool) {
        console.log("Analyzing reverse arbitrage (borrow from B, sell in A)");
        
        address routerA = arbitrage.routerA();
        address factoryB = address(arbitrage.factoryB());
        address pairB = IUniswapV2Factory(factoryB).getPair(tokenA, tokenB);
        
        if (pairB == address(0)) {
            console.log("Pair B does not exist!");
            return false;
        }
        
        address[] memory path = new address[](2);
        path[0] = tokenA;
        path[1] = tokenB;
        
        try IUniswapV2Router(routerA).getAmountsOut(testAmount, path) returns (uint256[] memory amountsOut) {
            uint256 amountTokenBFromA = amountsOut[1];
            console.log("TokenB would receive from Pool A:", amountTokenBFromA);
            
            (uint112 reserve0, uint112 reserve1,) = IUniswapV2Pair(pairB).getReserves();
            address token0 = IUniswapV2Pair(pairB).token0();
            
            (uint112 reserveTokenB, uint112 reserveTokenA) = tokenB == token0 
                ? (reserve0, reserve1) 
                : (reserve1, reserve0);
            
            uint256 numerator = uint256(reserveTokenB) * testAmount * 1000;
            uint256 denominator = (uint256(reserveTokenA) - testAmount) * 997;
            uint256 amountToRepayB = (numerator / denominator) + 1;
            
            console.log("Amount to repay to Pool B:", amountToRepayB);
            
            if (amountTokenBFromA > amountToRepayB) {
                console.log("Reverse arbitrage IS profitable!");
                console.log("Potential reverse profit:", amountTokenBFromA - amountToRepayB);
                return true;
            } else {
                console.log("Reverse arbitrage is also not profitable");
                return false;
            }
            
        } catch {
            console.log("Reverse analysis failed");
            return false;
        }
    }
}