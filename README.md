# invest-easy

本地投资分析应用，包含：

- `invest-easy-webapi/`：FastAPI 后端（Python 3.15 / uv）
- `invest-easy/`：Angular 前端（Node 24 / Angular 22）
- `dev/mocks/`：本地开发用 mock 外部服务（DeepSeek/OpenAI 兼容接口、NewsAPI、Futu stub，纯 Python 标准库实现）
- `start.sh` / `stop.sh`：一键启动/停止本地开发环境

## 一键启动

前置条件：`bash`、`curl`、`lsof`（或 `fuser`/`ss`）、`uv`、Node 24 与 `npm`。若 `~/.local/bin` 中存在 `uv`/`node`/`npm`，脚本会自动加入 `PATH`。

在仓库根目录执行：

```bash
./start.sh
```

脚本是幂等的，可重复执行。它会：

1. 准备后端环境：安装 Python 3.15，执行 `uv sync --python 3.15 --frozen`；若 `invest-easy-webapi/env/.env` 不存在则从 `.env.example` 生成，并补齐本地 mock 所需配置（mock API key、`DEEPSEEK_API_BASE`/`LLM_BASE_URL` 指向本地 mock、移除已废弃的 `ENABLE_AK_INITIALIZATION`、CORS 允许 `http://localhost:4200` 与 `http://127.0.0.1:4200` 以及可选 LAN 来源）。
2. 准备前端环境：执行 `npm ci`（lock 更新时自动重装）；若 `invest-easy/src/environments/environment.development.ts`（已 gitignore）缺失则生成。
3. 依次启动并健康检查：
   - mock 外部服务：`http://127.0.0.1:9100`（`/health`）
   - 后端：`http://localhost:8000`
   - 前端：`http://localhost:4200`

启动后访问 <http://localhost:4200>，首次使用可在登录页注册账号后体验（无内置固定账号）。

日志与 PID 文件保存在 `.dev/` 下（已 gitignore）：`.dev/logs/{mock,api,web}.log`、`.dev/run/*.pid`。

### 停止

```bash
./stop.sh
```

按 PID 文件停止全部进程，并对 `8000` / `4200` / `9100` 端口监听进程做兜底清理。

## 可选配置

- **PrimeUI License**：不要将真实 key 提交到仓库。通过环境变量注入即可，脚本会写入 gitignored 的 `environment.development.ts`：

  ```bash
  PRIMEUI_LICENSE=your-key ./start.sh
  ```

- **局域网访问**：脚本会尝试自动检测本机 LAN IP（也可通过 `LAN_IP=192.168.x.x ./start.sh` 指定），将前端 `config.json` 的 `API_BASE_URL` 指向 `http://<LAN_IP>:8000` 并加入后端 CORS，同时使用 `git update-index --skip-worktree` 保持 `git status` 干净。未检测到 LAN IP 时保持 `http://localhost:8000`。

## 本地 mock 服务

`dev/mocks/` 提供：

- `server.py`：单进程 HTTP mock（`/health`、`/v1/chat/completions`、`/v1/models`、`/v2/top-headlines`、`/v2/everything`、`/v2/sources`），支持流式/非流式响应、工具调用以及 `ReportSummary` 结构化 `tool_calls`。
- `sitecustomize.py`：通过 `PYTHONPATH` 注入，将 `newsapi` 的请求地址改写为本地 mock。
- `futu/`：`futu` stub 包，通过 `PYTHONPATH` 注入，提供本地可运行的行情/财报/新闻数据，无需 FutuOpenD。

## 测试

```bash
cd invest-easy-webapi
uv run --python 3.15 pytest -q
```
