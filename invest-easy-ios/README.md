# Invest Easy iOS（SwiftUI MVP）

原生 iOS 客户端，使用 Swift 6 + SwiftUI + Observation（最低 iOS 17），复用现有 `invest-easy-webapi` FastAPI 后端。可测试的纯逻辑（模型、APIClient、SSE/报告流解析、Token 存储抽象、ViewModel）放在本地 Swift Package `InvestEasyCore` 中，App target 由 XcodeGen 的 `project.yml` 生成 `InvestEasy.xcodeproj`。

## 目录结构

```
invest-easy-ios/
├── project.yml                     # XcodeGen 工程配置（InvestEasy App target + 本地 Core 包）
├── InvestEasy.xcodeproj/           # 由 `xcodegen generate` 生成并提交
├── InvestEasyApp/                  # SwiftUI App target
│   ├── InvestEasyApp.swift         # @main 入口，创建 AppSession
│   ├── Info.plist                  # 含 ATS 允许 HTTP（本地沙箱）配置
│   ├── Services/
│   │   └── KeychainTokenStore.swift
│   ├── Components/
│   │   ├── BaseURLEditorView.swift
│   │   ├── Formatting.swift
│   │   └── PriceLineChart.swift
│   └── Views/
│       ├── RootView.swift          # 会话状态路由 + TabView
│       ├── LoginView.swift         # 登录 / 注册 / 配置服务器
│       ├── HomeView.swift          # 账户总览、账户余额、持仓
│       ├── MarketView.swift        # 指数、自选列表
│       ├── SearchView.swift        # 标的搜索、最近标的、加/删自选
│       ├── InstrumentDetailView.swift # 快照、资料、分时、加自选、交易/报告入口
│       ├── NewsView.swift          # 新闻分页
│       ├── TradeView.swift         # 买入 / 卖出
│       ├── ReportView.swift        # SSE 流式报告 + 结构化结论
│       ├── OrdersView.swift        # 订单记录（P1）
│       └── SettingsView.swift      # API 地址、账号信息、退出登录
└── InvestEasyCore/                 # 本地 Swift Package（可在无 Xcode 的机器上 swift test）
    ├── Package.swift
    ├── Sources/InvestEasyCore/
    │   ├── Models/                 # 与后端 snake_case 契约一致的 Codable 模型
    │   ├── APIClient/              # APIClient、APIError、TokenStore、SSE 解析、HTTPTransport
    │   ├── Streaming/              # ReportStreamParser（报告标记与 JSON 汇总解析）
    │   └── ViewModels/             # AppSession 及各功能 ViewModel（@MainActor @Observable）
    └── Tests/InvestEasyCoreTests/  # Swift Testing 单测
```

## 在 Xcode 中打开 / 构建 / 运行

> 本机当前只有 Command Line Tools（没有 Xcode），因此 App target 的编译与模拟器运行**尚未验证**；`InvestEasyCore` 已通过 `swift test` 验证。

1. 需要 Xcode 16 或更新版本（支持 iOS 17 SDK；若使用 Swift 6 语言模式建议 Xcode 16+）。
2. 打开工程：
   ```bash
   open invest-easy-ios/InvestEasy.xcodeproj
   ```
   或从 `invest-easy-ios/` 重新生成工程（本机已通过 `brew install xcodegen` 安装 XcodeGen 2.49.1）：
   ```bash
   cd invest-easy-ios
   xcodegen generate
   ```
3. 选择 scheme `InvestEasy`，选择任意 iOS 17+ 模拟器，点击 Run。
4. 真机运行时需要在 target 的 Signing & Capabilities 中设置自己的 Development Team。

## 配置 API 地址

- 默认 API Base URL 为 `http://localhost:8000`（模拟器访问宿主机后端）。
- 应用内有两处可修改：
  - 登录页底部「配置 API 地址」；
  - 登录后「设置」Tab →「修改 API 地址」。
- 地址格式：填写服务器 origin，例如 `http://192.168.1.10:8000` 或 `https://invest.example.com`。客户端会自动拼接 `/api/...`；如果误填了结尾的 `/api/` 或 `/` 也会自动规范化，缺少 `http://` 时会自动补上。
- 配置持久化在 `UserDefaults`（key：`investeasy.apiBaseURL`）。修改服务器会清除当前 token 并要求重新登录。
- 真机调试请把 `localhost` 换成开发机局域网 IP；`Info.plist` 中已设置 `NSAppTransportSecurity.NSAllowsArbitraryLoads = true` 以允许本地 HTTP 沙箱地址。
- 登录：`POST /api/auth/jwt/login`（`application/x-www-form-urlencoded` 的 `username`/`password`，返回 `access_token`），token 通过 `KeychainTokenStore` 存入 Keychain；启动时用 `GET /api/users/me` 自动恢复会话；任意请求收到 401 会清除 token 并跳回登录页。

## 后端接口契约对齐

API 路径、方法、表单/JSON body 与字段均按 `invest-easy-webapi/app/endpoints/*.py`、`app/services/*.py` 及现有前端调用实现：

- 认证：`POST /api/auth/jwt/login`（表单）、`POST /api/auth/register`（JSON）、`GET /api/users/me`
- 账户/余额：`GET /api/accounts/`、`GET /api/accounts/balances?is_overview=true|false`、`GET /api/balance/detail`、`POST /api/balance/transfer/in|out`、`GET /api/balance/transfer/records?pageSize=&pageIndex=`
- 持仓：`GET /api/positions/`
- 行情：`POST /api/market/snapshot`（JSON 字符串数组）、`GET /api/market/rt-data?code=`、`GET /api/market/search?query=`、`GET /api/market/instruments-by-user`、`GET /api/market/instrument/{code}`
- 自选：`GET /api/watchlist/list`、`POST /api/watchlist/add`、`DELETE /api/watchlist/remove/{code}`、`GET /api/watchlist/is-watched/{code}`
- 新闻：`GET /api/news/?page=&page_size=`
- 交易/订单：`POST /api/trade/in|out`、`GET /api/orders/?page=&page_size=`、`GET /api/orders/detail/{id}`
- 兑换/设置：`POST /api/exchange/`、`GET /api/settings/defined-items/{group}`、`PUT /api/settings/{group}`
- 报告：`GET /api/reports/generate/{report_code}`（`Accept: text/event-stream`，Bearer 认证）

报告 SSE 解析兼容 `sse-starlette` 的 `data:` 行（含多行 `data:` 拼接、注释行、CRLF），并按后端标记处理：`[[Final Answer Start]]` / `[[Final Answer End]]` 包裹最终回答，`[工具调用]` 行归入过程日志，`[[final output start]]` / `[[final output end]]` 之间的 JSON 解析为 `ReportSummary`（`watch`、`advantage`、`risk`、`current_price`、`price_range`、`max_price`，兼容 `null` 数值）。

模型解码对后端可能出现的类型差异做了兼容：例如交易返回的 `order.status` 可能是整数枚举（`3` → `FILLED`）或字符串，快照数值可能为 `null`，日期字段可能是 ISO 字符串或数字。

## Core 包测试

```bash
cd invest-easy-ios/InvestEasyCore
swift test
```

当前测试使用 Swift Testing（`import Testing`），共 **79 个测试 / 8 个 suite**，覆盖：

- 模型 JSON 解码（登录、用户、账户/余额、持仓、快照、分时、搜索、标的、自选、新闻、交易订单、兑换/设置、报告结构化结果）
- API 请求构造（路径、方法、Bearer 头、表单 body、JSON body、查询参数、Base URL 规范化）
- SSE 解析与报告流状态机（标记、拆分 JSON、错误处理、工具调用）
- 错误处理（401、400 业务 detail、422 校验数组、500 非 JSON、解码失败、网络错误、SSE 流 401/400）
- Token 存储抽象（`InMemoryTokenStore`）与 `AppSession` 登录/恢复/401/登出/改服务器
- ViewModel 行为（首页、行情、搜索、标的详情、新闻分页、交易、报告流、订单分页）

### 仅安装 Command Line Tools 的机器注意事项

本机没有 Xcode，SwiftPM 的默认 Testing 搜索路径不完整：`Package.swift` 已自动检测「仅 CLT 且无 `/Applications/Xcode.app`」的环境，为测试 target 添加 `-F` 框架搜索路径、`-framework Testing` 与 `Testing.framework`/`lib_TestingInterop.dylib` 的 rpath。另外 SwiftPM 生成的测试 runner 只带 `-I .../Library/Developer/Frameworks`，不会进入 `Testing.framework`，若出现 `swift test` 编译成功但 **0 tests** 的情况，可执行一次：

```bash
sudo ln -sfn \
  /Library/Developer/CommandLineTools/Library/Developer/Frameworks/Testing.framework/Versions/A/Modules/Testing.swiftmodule \
  /Library/Developer/CommandLineTools/Library/Developer/Frameworks/Testing.swiftmodule
```

然后重新运行 `swift test` 即可（在安装 Xcode 的机器上无需此步骤，`Package.swift` 不会添加 CLT 专用 flags）。

## 未验证部分

- 本机无 Xcode，未编译 `InvestEasy` App target，也未在模拟器/真机运行 SwiftUI 界面与 Keychain 读写。
- 未连接真实后端进行端到端联调；API 契约由源码与现有前端调用对照 + Core 包单测保证。
- P1 范围中，Core 的 `APIClient` 已实现转账/兑换/订单详情/设置接口；UI 目前包含订单列表与设置页，转账、兑换、自定义设置项表单未做界面（可按需补充）。
