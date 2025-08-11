# FlashSwap - DeFi套利环境

一个基于Foundry构建的完整DeFi套利测试环境，包含双Uniswap V2系统和自动化套利功能。

## 🎯 项目概述

本项目创建了一个完整的去中心化金融(DeFi)套利环境，通过部署两套独立的Uniswap V2系统并在其中创建有价差的流动性池，为学习和测试套利策略提供了理想的环境。

### 核心特性

- ✅ **完整的DeFi基础设施** - WETH、ERC20代币、双Uniswap V2系统
- ✅ **套利环境设置** - 具有价差的流动性池
- ✅ **闪电贷套利功能** - 已实现并在测试网成功执行
- ✅ **智能套利检测** - 自动识别最优套利方向和金额
- ✅ **兼容性优化** - 解决Solidity版本冲突，支持0.8.0+
- ✅ **一键部署** - 自动化部署脚本
- ✅ **合约验证** - 支持Etherscan验证
- ✅ **实战测试** - 在Sepolia测试网成功获利

## ✨ 核心功能

### 🏗️ 完整的 DeFi 基础设施
- **WETH 合约**: 标准的 Wrapped Ether 实现
- **ERC20 代币**: 两个测试代币 (TokenA, TokenB)
- **双 Uniswap V2 系统**: 两套独立的 Factory + Router + Pair
- **流动性池**: 预配置的 TokenA/TokenB 交易对

### ⚡ 闪电贷套利功能
- **FlashSwapArbitrage 合约**: 核心套利逻辑实现
- **无本金套利**: 利用闪电贷进行零成本套利
- **自动利润检测**: 智能判断套利机会是否存在
- **安全保护**: 重入保护、所有权控制、紧急提款

### 💰 套利环境设置
- **Pool A**: TokenA:TokenB = 1:2 (通过 FactoryA/RouterA)
- **Pool B**: TokenA:TokenB = 1:1.5 (通过 FactoryB/RouterB)
- **价差机会**: 两个池子间存在明显的套利空间
- **闪电贷支持**: 修改的 UniswapV2Pair 支持回调机制

## 📋 项目结构

```
FlashSwap/
├── src/
│   ├── MyErc20.sol                    # 自定义ERC20代币合约
│   ├── FlashSwapArbitrage.sol         # 闪电贷套利合约
│   ├── IUniswapV2Router.sol           # Uniswap V2 路由器接口
│   ├── uniswap-v2-core/               # Uniswap V2 核心合约
│   │   ├── UniswapV2PairV8.sol        # 修改版Pair合约(支持闪电贷)
│   │   └── IUniswapV2Callee.sol       # 闪电贷回调接口
│   └── uniswap-v2-periphery/          # Uniswap V2 外围合约
├── script/
│   ├── DeployArbitrageSetup.s.sol     # 基础设施部署脚本
│   ├── DeployFlashSwapArbitrage.s.sol # 闪电贷合约部署脚本
│   ├── TestFlashSwapArbitrage.s.sol   # 闪电贷功能测试脚本
│   └── verify_contracts.sh            # 合约验证脚本
├── test/                              # 测试文件目录
├── lib/                               # 外部依赖库
├── README.md                          # 项目说明文档
├── FLASHSWAP_GUIDE.md                 # 闪电贷使用指南
└── foundry.toml                       # Foundry配置文件
```

## 🚀 快速开始

### 环境要求
- Foundry 工具链
- Node.js (可选，用于前端交互)
- Git

### 安装和部署
```bash
# 克隆项目
git clone <repository-url>
cd FlashSwap

# 安装依赖
forge install

# 编译合约
forge build

# 运行测试
forge test

# 部署到本地网络
anvil  # 在新终端中启动本地节点

# 1. 部署基础设施（WETH、代币、Uniswap V2 系统）
forge script script/DeployArbitrageSetup.s.sol --rpc-url http://localhost:8545 --private-key <your-private-key> --broadcast

# 2. 部署闪电贷套利合约
forge script script/DeployFlashSwapArbitrage.s.sol --rpc-url http://localhost:8545 --private-key <your-private-key> --broadcast

# 3. 测试闪电贷套利功能
forge script script/TestFlashSwapArbitrage.s.sol --rpc-url http://localhost:8545 --private-key <your-private-key> --broadcast
```

### 部署到测试网

1. **配置环境变量**
```shell
export PRIVATE_KEY="your_private_key"
export SEPOLIA_RPC_URL="your_sepolia_rpc_url"
export ETHERSCAN_API_KEY="your_etherscan_api_key"  # 可选，用于验证
```

2. **部署套利环境**
```shell
forge script script/DeployArbitrageSetup.s.sol:DeployArbitrageSetup \
    --rpc-url $SEPOLIA_RPC_URL \
    --private-key $PRIVATE_KEY \
    --broadcast \
    --verify
```

3. **部署闪电贷套利合约**
```shell
forge script script/DeployFlashSwapArbitrage.s.sol \
    --rpc-url $SEPOLIA_RPC_URL \
    --private-key $PRIVATE_KEY \
    --broadcast \
    --verify
```

4. **测试套利功能**
```shell
forge script script/TestFlashSwapArbitrage.s.sol \
    --rpc-url $SEPOLIA_RPC_URL \
    --private-key $PRIVATE_KEY \
    --broadcast
```

5. **验证合约** (可选)
```shell
chmod +x verify_contracts.sh
./verify_contracts.sh
```

## 💰 套利原理

### 价差设置

项目自动创建两个具有价差的流动性池：

- **PoolA (高价池)**: 1 TokenA = 2 TokenB
- **PoolB (低价池)**: 1 TokenA = 1.5 TokenB
- **套利机会**: 每个TokenA可获利0.5个TokenB

### 套利流程

1. **发现价差**: 监控两个池子的价格差异
2. **执行套利**: 在低价池买入，在高价池卖出
3. **获取利润**: 利用价差获得无风险收益

### 示例计算

```
投入: 15 TokenB
在PoolB买入: 15 TokenB → 10 TokenA  
在PoolA卖出: 10 TokenA → 20 TokenB
净利润: 5 TokenB (33%收益率)
```

## 🔧 已部署合约 (Sepolia测试网)

### 基础设施合约
```
TokenA: 0xb6e00885FF51992eF0D05356828c3e29E1e95Ee7
TokenB: 0x9C301a7832aA97989D7a19D31Bc71E9f7e31fc33
FactoryA: 0x76774F35f77167476Def04691C1a5de33Bb380f8
RouterA: 0x2120E056df6b184a82364729E970F2824CdD8c8a
FactoryB: 0x59c6b90fAc3583Ef6d6EE5e184D575effdf34De1
RouterB: 0xc6932BB987d8c854689ee3dBCCAB86CCE1EE38F2
```

### 套利合约
```
FlashSwapArbitrage: 0x5151c11E6B9a8ACF60d3b80fcA1C38a370DE7FAb
```

### 流动性池
```
PairA (TokenA/TokenB): 0x8C6d1061BD453aC74f72700Ef6dF830944E000F5
PairB (TokenA/TokenB): 0xD5B75abC3504C3A1Bcc852Ac1282595c2DEDD6c4
```

查看合约: [Sepolia Etherscan](https://sepolia.etherscan.io/)

## 🎉 套利测试结果

### ✅ 成功案例
最新的套利测试已在 Sepolia 测试网成功执行：

- **交易哈希**: `0x09ce9d2087f67c56f6854713cf2237e9f9f9636e4c96551d4462165f2abb6a7a`
- **套利金额**: 2 ETH 等值的 TokenA
- **获得利润**: 0.537 ETH 等值的 TokenB
- **Gas 消耗**: 249,586 gas
- **执行策略**: 反向套利（从 Pool B 借出 TokenA，在 Pool A 卖出）

### 价格分析
- **Pool A 价格**: 1.974 TokenB per TokenA
- **Pool B 价格**: 1.480 TokenB per TokenA  
- **价差**: 24.99 基点 (约 25%)
- **套利方向**: Pool B → Pool A (反向套利)

## 🛠️ 开发指南

### 编译

```shell
forge build
```

### 测试

```shell
# 运行所有测试
forge test

# 运行特定测试并显示详细日志
forge test --match-test testIsProfitableDebug -vvv

# 使用Sepolia fork进行测试
forge test --match-test testContractBasics \
    --fork-url https://sepolia.infura.io/v3/YOUR_INFURA_KEY \
    -vvv
```

### 格式化代码

```shell
forge fmt
```

### Gas快照

```shell
forge snapshot
```

### 本地测试网

```shell
anvil
```

## 📚 技术特点

### Solidity版本兼容性

- 解决了原版Uniswap V2与Solidity 0.8.0+的兼容性问题
- 创建了`UniswapV2PairV8.sol`，完全兼容新版本编译器
- 统一了导入路径，避免接口冲突

### 安全性

- 使用OpenZeppelin标准库
- 完整的权限控制机制
- 详细的事件日志记录

### 可扩展性

- 模块化设计，易于添加新功能
- 支持多池套利策略
- 可集成闪电贷功能

## ⚠️ 注意事项

1. **仅用于学习和测试** - 请勿在主网上使用未经审计的代码
2. **Gas费用** - 套利需要考虑交易成本
3. **滑点影响** - 大额交易可能影响价格
4. **MEV竞争** - 实际环境中需要考虑MEV机器人竞争

## 🔮 下一步扩展

- [x] ~~实现自动化套利合约~~ ✅ 已完成
- [x] ~~添加闪电贷功能~~ ✅ 已完成并测试成功
- [ ] 开发价格监控系统
- [ ] 优化Gas使用效率
- [ ] 添加多DEX支持 (Uniswap V3, SushiSwap等)
- [ ] 实现风险管理机制
- [ ] 添加MEV保护机制
- [ ] 实现跨链套利功能

## 📖 相关文档

- **[完整使用指南](./USAGE.md)** - 详细的使用说明和示例
- **[闪电贷指南](./FLASHSWAP_GUIDE.md)** - 闪电贷功能专门指南
- [Foundry官方文档](https://book.getfoundry.sh/)
- [Uniswap V2文档](https://docs.uniswap.org/protocol/V2/introduction)
- [OpenZeppelin合约库](https://docs.openzeppelin.com/contracts/)

## 🤝 贡献

欢迎提交Issue和Pull Request来改进这个项目！

## 📄 许可证

MIT License
