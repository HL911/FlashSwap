// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./uniswap-v2-core/interfaces/IUniswapV2Callee.sol";
import "./uniswap-v2-core/interfaces/IUniswapV2Pair.sol";
import "./uniswap-v2-core/interfaces/IUniswapV2Factory.sol";
import "./uniswap-v2-periphery/interfaces/IERC20.sol";
import "./interfaces/IUniswapV2Router.sol";

/**
 * @title FlashSwapArbitrage
 * @dev 使用Uniswap V2闪电贷进行套利的合约
 * 
 * 套利原理：
 * 1. 从价格较低的池子A闪电贷借出代币
 * 2. 在价格较高的池子B卖出代币获得更多收益
 * 3. 偿还闪电贷并保留利润
 */
contract FlashSwapArbitrage is IUniswapV2Callee {
    address private owner;
    
    // 两套Uniswap系统的路由器
    address public immutable routerA;
    address public immutable routerB;
    
    // 两套Uniswap系统的工厂
    IUniswapV2Factory public immutable factoryA;
    IUniswapV2Factory public immutable factoryB;
    
    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }
    
    constructor(
        address _routerA,
        address _routerB,
        address _factoryA,
        address _factoryB
    ) {
        owner = msg.sender;
        routerA = _routerA;
        routerB = _routerB;
        factoryA = IUniswapV2Factory(_factoryA);
        factoryB = IUniswapV2Factory(_factoryB);
    }
    
    /**
     * @dev 执行套利操作（智能双向套利）
     * @param tokenA 代币A地址
     * @param tokenB 代币B地址
     * @param amountTokenA 要借出的代币A数量
     * @param isTokenAFirst 是否代币A在交易对中排在前面
     */
    function executeArbitrage(
        address tokenA,
        address tokenB,
        uint256 amountTokenA,
        bool isTokenAFirst
    ) external onlyOwner {
        // 获取两个池子的地址
        address pairA = factoryA.getPair(tokenA, tokenB);
        address pairB = factoryB.getPair(tokenA, tokenB);
        
        require(pairA != address(0), "Pair A does not exist");
        require(pairB != address(0), "Pair B does not exist");
        
        // 检查价差是否存在
        require(isProfitable(tokenA, tokenB, amountTokenA), "No arbitrage opportunity");
        
        // 获取最佳套利方向
        (bool borrowFromA, ) = getBestArbitrageDirection(tokenA, tokenB, amountTokenA);
        
        // 准备闪电贷数据
        bytes memory data = abi.encode(tokenA, tokenB, borrowFromA ? pairB : pairA, amountTokenA, borrowFromA);
        
        if (borrowFromA) {
            // 正向套利：从池子A借出，在池子B卖出
            if (isTokenAFirst) {
                IUniswapV2Pair(pairA).swap(amountTokenA, 0, address(this), data);
            } else {
                IUniswapV2Pair(pairA).swap(0, amountTokenA, address(this), data);
            }
        } else {
            // 反向套利：从池子B借出，在池子A卖出
            if (isTokenAFirst) {
                IUniswapV2Pair(pairB).swap(amountTokenA, 0, address(this), data);
            } else {
                IUniswapV2Pair(pairB).swap(0, amountTokenA, address(this), data);
            }
        }
    }
    
    /**
     * @dev Uniswap V2闪电贷回调函数（支持双向套利）
     * @param sender 发起闪电贷的地址
     * @param amount0 代币0的数量
     * @param amount1 代币1的数量
     * @param data 回调数据
     */
    function uniswapV2Call(
        address sender,
        uint256 amount0,
        uint256 amount1,
        bytes calldata data
    ) external override {
        // 解码数据
        (address tokenA, address tokenB, address targetPair, uint256 borrowAmount, bool borrowFromA) = 
            abi.decode(data, (address, address, address, uint256, bool));
        
        // 验证调用者是合法的交易对
        address pairA = factoryA.getPair(tokenA, tokenB);
        address pairB = factoryB.getPair(tokenA, tokenB);
        
        if (borrowFromA) {
            require(msg.sender == pairA, "Invalid caller for forward arbitrage");
        } else {
            require(msg.sender == pairB, "Invalid caller for reverse arbitrage");
        }
        require(sender == address(this), "Invalid sender");
        
        // 确定借出的代币数量
        uint256 amountBorrowed = amount0 > 0 ? amount0 : amount1;
        require(amountBorrowed == borrowAmount, "Amount mismatch");
        
        // 在目标池子卖出借来的代币A，获得代币B
        address[] memory path = new address[](2);
        path[0] = tokenA;
        path[1] = tokenB;
        
        uint256 amountTokenBReceived;
        address repayPair;
        
        if (borrowFromA) {
            // 正向套利：从A借出，在B卖出，偿还给A
            IERC20(tokenA).approve(routerB, amountBorrowed);
            
            uint256[] memory amounts = IUniswapV2Router(routerB).swapExactTokensForTokens(
                amountBorrowed,
                0,
                path,
                address(this),
                block.timestamp + 300
            );
            
            amountTokenBReceived = amounts[1];
            repayPair = pairA;
        } else {
            // 反向套利：从B借出，在A卖出，偿还给B
            IERC20(tokenA).approve(routerA, amountBorrowed);
            
            uint256[] memory amounts = IUniswapV2Router(routerA).swapExactTokensForTokens(
                amountBorrowed,
                0,
                path,
                address(this),
                block.timestamp + 300
            );
            
            amountTokenBReceived = amounts[1];
            repayPair = pairB;
        }
        
        // 计算需要偿还的代币B数量（包含0.3%手续费）
        uint256 amountToRepay = getAmountIn(amountBorrowed, tokenB, tokenA, repayPair);
        
        // 确保有足够的代币B偿还闪电贷
        require(amountTokenBReceived >= amountToRepay, "Insufficient profit");
        
        // 偿还闪电贷
        IERC20(tokenB).transfer(repayPair, amountToRepay);
        
        // 剩余的代币B就是利润
        uint256 profit = amountTokenBReceived - amountToRepay;
        if (profit > 0) {
            IERC20(tokenB).transfer(owner, profit);
        }
    }
    
    /**
     * @dev 检查套利是否有利可图（智能双向检测）
     * @param tokenA 代币A地址
     * @param tokenB 代币B地址
     * @param amountTokenA 代币A数量
     * @return 是否有利可图
     */
    function isProfitable(
        address tokenA,
        address tokenB,
        uint256 amountTokenA
    ) public view returns (bool) {
        // 检查正向套利（从A借出，在B卖出）
        if (isProfitableDirection(tokenA, tokenB, amountTokenA, true)) {
            return true;
        }
        
        // 检查反向套利（从B借出，在A卖出）
        if (isProfitableDirection(tokenA, tokenB, amountTokenA, false)) {
            return true;
        }
        
        return false;
    }
    
    /**
     * @dev 检查特定方向的套利是否有利可图
     * @param tokenA 代币A地址
     * @param tokenB 代币B地址
     * @param amountTokenA 代币A数量
     * @param borrowFromA 是否从池子A借出（true=正向，false=反向）
     * @return 是否有利可图
     */
    function isProfitableDirection(
        address tokenA,
        address tokenB,
        uint256 amountTokenA,
        bool borrowFromA
    ) public view returns (bool) {
        address pairA = factoryA.getPair(tokenA, tokenB);
        address pairB = factoryB.getPair(tokenA, tokenB);
        
        if (pairA == address(0) || pairB == address(0)) {
            return false;
        }
        
        return _checkProfitability(pairA, pairB, tokenA, tokenB, amountTokenA, borrowFromA);
    }
    
    /**
     * @dev 内部函数：检查套利盈利性
     */
    function _checkProfitability(
        address pairA,
        address pairB,
        address tokenA,
        address tokenB,
        uint256 amountTokenA,
        bool borrowFromA
    ) internal view returns (bool) {
        if (borrowFromA) {
            // 正向：从A借出TokenA，在B卖出获得TokenB，用TokenB偿还A
            return _checkForwardProfitability(pairA, pairB, tokenA, tokenB, amountTokenA);
        } else {
            // 反向：从B借出TokenA，在A卖出获得TokenB，用TokenB偿还B
            return _checkReverseProfitability(pairA, pairB, tokenA, tokenB, amountTokenA);
        }
    }
    
    /**
     * @dev 检查正向套利盈利性
     */
    function _checkForwardProfitability(
        address pairA,
        address pairB,
        address tokenA,
        address tokenB,
        uint256 amountTokenA
    ) internal view returns (bool) {
        // 获取Pool B的储备量
        (uint112 reserve0B, uint112 reserve1B,) = IUniswapV2Pair(pairB).getReserves();
        bool isToken0B = tokenB == IUniswapV2Pair(pairB).token0();
        uint256 reserveTokenBInB = isToken0B ? uint256(reserve0B) : uint256(reserve1B);
        uint256 reserveTokenAInB = isToken0B ? uint256(reserve1B) : uint256(reserve0B);
        
        if (amountTokenA >= reserveTokenAInB) return false;
        
        // 在Pool B卖出TokenA得到的TokenB数量
        uint256 amountOut = (reserveTokenBInB * amountTokenA * 997) / 
            ((reserveTokenAInB * 1000) + (amountTokenA * 997));
        
        // 获取Pool A的储备量
        (uint112 reserve0A, uint112 reserve1A,) = IUniswapV2Pair(pairA).getReserves();
        bool isToken0A = tokenB == IUniswapV2Pair(pairA).token0();
        uint256 reserveTokenBInA = isToken0A ? uint256(reserve0A) : uint256(reserve1A);
        uint256 reserveTokenAInA = isToken0A ? uint256(reserve1A) : uint256(reserve0A);
        
        if (amountTokenA >= reserveTokenAInA) return false;
        
        // 计算需要偿还的TokenB数量
        uint256 amountToRepay = (reserveTokenBInA * amountTokenA * 1000) / 
            ((reserveTokenAInA - amountTokenA) * 997) + 1;
        
        return amountOut > amountToRepay;
    }
    
    /**
     * @dev 检查反向套利盈利性
     */
    function _checkReverseProfitability(
        address pairA,
        address pairB,
        address tokenA,
        address tokenB,
        uint256 amountTokenA
    ) internal view returns (bool) {
        // 获取Pool A的储备量
        (uint112 reserve0A, uint112 reserve1A,) = IUniswapV2Pair(pairA).getReserves();
        bool isToken0A = tokenB == IUniswapV2Pair(pairA).token0();
        uint256 reserveTokenBInA = isToken0A ? uint256(reserve0A) : uint256(reserve1A);
        uint256 reserveTokenAInA = isToken0A ? uint256(reserve1A) : uint256(reserve0A);
        
        // 检查Pool A是否有足够的TokenA储备量来进行交易
        if (amountTokenA >= reserveTokenAInA) return false;
        
        // 在Pool A卖出TokenA得到的TokenB数量
        uint256 amountOut = (reserveTokenBInA * amountTokenA * 997) / 
            ((reserveTokenAInA * 1000) + (amountTokenA * 997));
        
        // 获取Pool B的储备量
        (uint112 reserve0B, uint112 reserve1B,) = IUniswapV2Pair(pairB).getReserves();
        bool isToken0B = tokenB == IUniswapV2Pair(pairB).token0();
        uint256 reserveTokenBInB = isToken0B ? uint256(reserve0B) : uint256(reserve1B);
        uint256 reserveTokenAInB = isToken0B ? uint256(reserve1B) : uint256(reserve0B);
        
        // 检查Pool B是否有足够的TokenA储备量来借出
        if (amountTokenA >= reserveTokenAInB) return false;
        
        // 计算需要偿还的TokenB数量
        uint256 amountToRepay = (reserveTokenBInB * amountTokenA * 1000) / 
            ((reserveTokenAInB - amountTokenA) * 997) + 1;
        
        return amountOut > amountToRepay;
    }
    
    /**
     * @dev 简单调试函数：检查基本信息
     */
    function debugBasicInfo(
        address tokenA,
        address tokenB
    ) external view returns (
        address pairA,
        address pairB,
        bool pairAExists,
        bool pairBExists
    ) {
        pairA = factoryA.getPair(tokenA, tokenB);
        pairB = factoryB.getPair(tokenA, tokenB);
        pairAExists = pairA != address(0);
        pairBExists = pairB != address(0);
    }
    
    /**
     * @dev 调试函数：获取储备量信息
     */
    function debugReserves(
        address tokenA,
        address tokenB
    ) external view returns (
        uint256 reserveTokenAInA,
        uint256 reserveTokenBInA,
        uint256 reserveTokenAInB,
        uint256 reserveTokenBInB
    ) {
        address pairA = factoryA.getPair(tokenA, tokenB);
        address pairB = factoryB.getPair(tokenA, tokenB);
        
        // Pool A储备量
        (uint112 reserve0A, uint112 reserve1A,) = IUniswapV2Pair(pairA).getReserves();
        address token0A = IUniswapV2Pair(pairA).token0();
        reserveTokenBInA = tokenB == token0A ? uint256(reserve0A) : uint256(reserve1A);
        reserveTokenAInA = tokenB == token0A ? uint256(reserve1A) : uint256(reserve0A);
        
        // Pool B储备量
        (uint112 reserve0B, uint112 reserve1B,) = IUniswapV2Pair(pairB).getReserves();
        address token0B = IUniswapV2Pair(pairB).token0();
        reserveTokenBInB = tokenB == token0B ? uint256(reserve0B) : uint256(reserve1B);
        reserveTokenAInB = tokenB == token0B ? uint256(reserve1B) : uint256(reserve0B);
    }
    
    /**
     * @dev 获取最佳套利方向
     * @param tokenA 代币A地址
     * @param tokenB 代币B地址
     * @param amountTokenA 代币A数量
     * @return borrowFromA 是否从池子A借出
     * @return profit 预期利润
     */
    function getBestArbitrageDirection(
        address tokenA,
        address tokenB,
        uint256 amountTokenA
    ) public view returns (bool borrowFromA, uint256 profit) {
        uint256 profitA = calculateProfitDirection(tokenA, tokenB, amountTokenA, true);
        uint256 profitB = calculateProfitDirection(tokenA, tokenB, amountTokenA, false);
        
        if (profitA >= profitB) {
            return (true, profitA);
        } else {
            return (false, profitB);
        }
    }
    
    /**
     * @dev 计算为了获得指定输出数量需要的输入数量
     * @param amountOut 期望的输出数量
     * @param tokenIn 输入代币地址
     * @param tokenOut 输出代币地址
     * @param pair 交易对地址
     * @return 需要的输入数量
     */
    function getAmountIn(
        uint256 amountOut,
        address tokenIn,
        address tokenOut,
        address pair
    ) internal view returns (uint256) {
        (uint112 reserve0, uint112 reserve1,) = IUniswapV2Pair(pair).getReserves();
        
        address token0 = IUniswapV2Pair(pair).token0();
        (uint112 reserveIn, uint112 reserveOut) = tokenIn == token0 
            ? (reserve0, reserve1) 
            : (reserve1, reserve0);
        
        // 使用Uniswap V2公式计算
        uint256 numerator = uint256(reserveIn) * amountOut * 1000;
        uint256 denominator = (uint256(reserveOut) - amountOut) * 997;
        return (numerator / denominator) + 1;
    }
    
    /**
     * @dev 获取两个池子的价格信息
     * @param tokenA 代币A地址
     * @param tokenB 代币B地址
     * @return priceA 池子A中的价格 (tokenB per tokenA)
     * @return priceB 池子B中的价格 (tokenB per tokenA)
     */
    function getPrices(
        address tokenA,
        address tokenB
    ) external view returns (uint256 priceA, uint256 priceB) {
        address pairA = factoryA.getPair(tokenA, tokenB);
        address pairB = factoryB.getPair(tokenA, tokenB);
        
        if (pairA != address(0)) {
            address[] memory path = new address[](2);
            path[0] = tokenA;
            path[1] = tokenB;
            
            try IUniswapV2Router(routerA).getAmountsOut(1e18, path) returns (uint256[] memory amounts) {
                priceA = amounts[1];
            } catch {
                priceA = 0;
            }
        }
        
        if (pairB != address(0)) {
            address[] memory path = new address[](2);
            path[0] = tokenA;
            path[1] = tokenB;
            
            try IUniswapV2Router(routerB).getAmountsOut(1e18, path) returns (uint256[] memory amounts) {
                priceB = amounts[1];
            } catch {
                priceB = 0;
            }
        }
    }
    
    /**
     * @dev 计算潜在利润（自动选择最佳方向）
     * @param tokenA 代币A地址
     * @param tokenB 代币B地址
     * @param amountTokenA 代币A数量
     * @return profit 预期利润（代币B数量）
     */
    function calculateProfit(
        address tokenA,
        address tokenB,
        uint256 amountTokenA
    ) external view returns (uint256 profit) {
        (, profit) = getBestArbitrageDirection(tokenA, tokenB, amountTokenA);
    }
    
    /**
     * @dev 计算特定方向的潜在利润
     * @param tokenA 代币A地址
     * @param tokenB 代币B地址
     * @param amountTokenA 代币A数量
     * @param borrowFromA 是否从池子A借出
     * @return profit 预期利润（代币B数量）
     */
    function calculateProfitDirection(
        address tokenA,
        address tokenB,
        uint256 amountTokenA,
        bool borrowFromA
    ) public view returns (uint256 profit) {
        if (!isProfitableDirection(tokenA, tokenB, amountTokenA, borrowFromA)) {
            return 0;
        }
        
        address pairA = factoryA.getPair(tokenA, tokenB);
        address pairB = factoryB.getPair(tokenA, tokenB);
        
        if (borrowFromA) {
            // 正向：从A借出，在B卖出
            address[] memory path = new address[](2);
            path[0] = tokenA;
            path[1] = tokenB;
            
            try IUniswapV2Router(routerB).getAmountsOut(amountTokenA, path) returns (uint256[] memory amountsOut) {
                uint256 amountTokenBFromB = amountsOut[1];
                
                // 计算需要偿还给Pool A的TokenB数量
                (uint112 reserve0, uint112 reserve1,) = IUniswapV2Pair(pairA).getReserves();
                address token0 = IUniswapV2Pair(pairA).token0();
                (uint112 reserveTokenB, uint112 reserveTokenA) = tokenB == token0 
                    ? (reserve0, reserve1) 
                    : (reserve1, reserve0);
                
                // 检查是否有足够的流动性
                if (amountTokenA >= uint256(reserveTokenA)) {
                    return 0;
                }
                
                uint256 numerator = uint256(reserveTokenB) * amountTokenA * 1000;
                uint256 denominator = (uint256(reserveTokenA) - amountTokenA) * 997;
                uint256 amountToRepay = (numerator / denominator) + 1;
                
                if (amountTokenBFromB > amountToRepay) {
                    profit = amountTokenBFromB - amountToRepay;
                }
            } catch {
                profit = 0;
            }
        } else {
            // 反向：从B借出，在A卖出
            address[] memory path = new address[](2);
            path[0] = tokenA;
            path[1] = tokenB;
            
            try IUniswapV2Router(routerA).getAmountsOut(amountTokenA, path) returns (uint256[] memory amountsOut) {
                uint256 amountTokenBFromA = amountsOut[1];
                
                // 计算需要偿还给Pool B的TokenB数量
                (uint112 reserve0, uint112 reserve1,) = IUniswapV2Pair(pairB).getReserves();
                address token0 = IUniswapV2Pair(pairB).token0();
                (uint112 reserveTokenB, uint112 reserveTokenA) = tokenB == token0 
                    ? (reserve0, reserve1) 
                    : (reserve1, reserve0);
                
                // 检查是否有足够的流动性
                if (amountTokenA >= uint256(reserveTokenA)) {
                    return 0;
                }
                
                uint256 numerator = uint256(reserveTokenB) * amountTokenA * 1000;
                uint256 denominator = (uint256(reserveTokenA) - amountTokenA) * 997;
                uint256 amountToRepay = (numerator / denominator) + 1;
                
                if (amountTokenBFromA > amountToRepay) {
                    profit = amountTokenBFromA - amountToRepay;
                }
            } catch {
                profit = 0;
            }
        }
    }
    
    /**
     * @dev 紧急提取代币
     * @param token 代币地址
     */
    function emergencyWithdraw(address token) external onlyOwner {
        uint256 balance = IERC20(token).balanceOf(address(this));
        if (balance > 0) {
            IERC20(token).transfer(owner, balance);
        }
    }
    
    /**
     * @dev 更改所有者
     * @param newOwner 新所有者地址
     */
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Invalid address");
        owner = newOwner;
    }
}