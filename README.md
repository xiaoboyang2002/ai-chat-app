# AI Chat · 项目二（Vue3 + FastAPI 本地大模型聊天应用）

一个可本地运行的 ChatGPT 式聊天应用：Vue3 前端 + FastAPI 后端 + Ollama 本地模型，
支持 SSE 流式输出、停止生成、重新生成、多会话持久化，以及可选的**知识库模式**（直接调项目一 `rag-agent-kb` 的 `/chat`，回答带引用来源）。

> 项目一讲“检索怎么做准”，项目二讲“流式怎么打通、前后端怎么协作”。默认本机直跑，也提供 Docker Compose 部署；无付费 API。

![普通模式与代码块](docs/screenshots/02-chat-code.png)

## 1. 当前进度

| 阶段 | 内容 | 状态 |
|---|---|---|
| P1 | 后端骨架：SQLite 会话/消息、CRUD、SSE 代理 Ollama、知识库转发 | ✅ |
| P2 | 前端骨架：Vite + Vue3 + Pinia + 会话列表 + 消息区 | ✅ |
| P3 | 流式联调：打字机、停止生成、重新生成、知识库来源 | ✅ |
| P4 | 体验细节：代码块复制、编辑重发、模型参数面板、移动端适配 | ✅ |
| P5 | 工程化：前端组件测试、一键脚本、截图与演示稿 | ✅ |
| P6 | 部署：Dockerfile + docker-compose（本机未装 Docker，配置写好不实跑） | ✅ 配置完成，未实跑 |

## 2. 架构

```mermaid
flowchart LR
    subgraph Browser
        V[Vue3 + Pinia]
    end
    subgraph FE[Vite dev server :5173]
        PX[/api 代理/]
    end
    subgraph BE[FastAPI :8100]
        API[routers: conversations / chat / health]
        SVC[ChatService 编排]
        DB[(SQLite 会话与消息)]
    end
    OL[Ollama qwen3.5:9b]
    KB[项目一 rag-agent-kb :8000]

    V --> PX --> API --> SVC
    SVC --> DB
    SVC -->|普通模式 /api/chat| OL
    SVC -->|知识库模式 /chat SSE| KB
```

请求链路：浏览器 `POST /api/chat` → FastAPI 先落库用户消息和助手占位 → 转发 Ollama（或项目一）→ 逐 token 以 SSE 推给前端 → 结束后回写完整答案、耗时、引用。

## 3. 目录

```
ai-chat-app/
├── backend/
│   ├── Dockerfile                  # 后端镜像：python:3.12-slim + uvicorn
│   ├── app/
│   │   ├── main.py                 # FastAPI 入口（CORS / lifespan / 路由）
│   │   ├── config.py               # pydantic-settings 读 .env
│   │   ├── db.py                   # SQLAlchemy 2.0 + SQLite
│   │   ├── logging_conf.py
│   │   ├── models/
│   │   │   ├── orm.py              # Conversation / Message
│   │   │   └── schemas.py          # 请求响应模型
│   │   ├── repositories/
│   │   │   └── conversation_repo.py
│   │   ├── routers/                # health / conversations / chat
│   │   └── services/
│   │       ├── ollama_client.py    # 异步流式 /api/chat
│   │       ├── kb_client.py        # 转发项目一 SSE
│   │       └── chat_service.py     # 落库 → 组上下文 → 流式 → 回写
│   ├── tests/                      # pytest：CRUD / SSE / 停止 / 失败
│   ├── scripts/                    # smoke_backend / test_stop / check_kb_conv
│   └── requirements.txt
├── frontend/
│   ├── Dockerfile                  # 前端镜像：Node 构建 + nginx 托管
│   ├── nginx.conf                  # SPA 回退 + /api 反代 + SSE 关闭缓冲
│   ├── src/
│   │   ├── api.ts                  # fetch + 手写 SSE 解析
│   │   ├── stores/chat.ts          # Pinia：会话、消息、流式状态
│   │   ├── components/             # ConversationList / MessageItem
│   │   │   └── __tests__/          # Vitest 组件测试
│   │   └── App.vue
│   ├── scripts/                    # e2e.mjs / capture_demo.mjs
│   ├── vitest.config.ts
│   └── package.json
├── scripts/                        # run_dev.ps1 / stop_all.ps1
├── docker-compose.yml              # backend + frontend 两个服务
├── docs/
│   ├── DEMO.md                     # 三分钟演示脚本 + 追问 Q&A
│   └── screenshots/                # 演示截图
└── README.md
```

## 4. 启动

```powershell
# ① 后端（8100）
cd backend
python -m pip install -r requirements.txt
copy .env.example .env
uvicorn app.main:app --port 8100

# ② 前端（5173）
cd ..\frontend
npm install
npm run dev
# 打开 http://127.0.0.1:5173
```

需要 Ollama 已启动且装有 `qwen3.5:9b`。**知识库模式**还要另开一个终端启动项目一：

```powershell
cd ..\..\rag-agent-kb
uvicorn app.main:app --port 8000
```

或直接 `powershell -File scripts\run_dev.ps1` 一次起三个服务（幂等，已在运行的端口会跳过），`scripts\stop_all.ps1` 全部停止；脚本结束会打印 8000/8100/5173 的健康检查结果。

### 4.1 Docker Compose（可选）

本机没装 Docker 时按上面的方式直跑即可。装了 Docker 后可以用两个容器启动：

```powershell
docker compose up -d --build
# 前端：http://localhost:8080
# 后端 Swagger：http://localhost:8100/docs
docker compose ps
docker compose logs -f backend
```

停止：

```powershell
docker compose down          # 保留会话数据卷 chat-data
docker compose down -v       # 连数据一起删
```

容器里的后端通过 `host.docker.internal` 访问宿主机服务，所以：

1. Ollama 需要监听所有网卡，否则容器连不上：

```powershell
setx OLLAMA_HOST "0.0.0.0:11434"
# 重启 Ollama 后生效
```

2. 知识库模式同理，项目一用 `--host 0.0.0.0` 启动：

```powershell
cd ..\..\rag-agent-kb
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

不启动项目一也能用普通聊天，只是 `/api/health` 的 `kb` 为 `false`。

`docker-compose.yml` 已把 `OLLAMA_BASE_URL` 和 `KB_BASE_URL` 指向宿主机；端口或模型不同时改 `environment` 里的值。会话 SQLite 存在命名卷 `chat-data`，`docker compose down` 不会丢。

> 说明：本机未安装 Docker，以上配置只做了语法和文件结构校验，未实际构建镜像；首次 `docker compose up` 如遇网络或端口问题，按 `docker compose logs` 排查。

## 5. 接口

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/health` | 服务 / Ollama / 知识库连通性、会话消息数 |
| GET | `/api/meta` | 默认模型、可用模型列表、知识库地址 |
| GET/POST | `/api/conversations` | 会话列表（含消息数）/ 新建 |
| PATCH/DELETE | `/api/conversations/{id}` | 重命名 / 删除（级联删消息） |
| GET | `/api/conversations/{id}/messages` | 消息列表（含引用、耗时） |
| POST | `/api/chat` | SSE 流式问答；`regenerate=true` 重答最后一条；`edit_message_id` 编辑用户消息并截断重发；`temperature` / `max_tokens` 按次覆盖 |

### SSE 事件

```
event: meta     data: {"conversation_id","message_id","model","mode","title"}
event: token    data: {"t":"..."}
event: sources  data: {"sources":[{"idx":1,"source":"tutorial/body.md","score":0.83}]}   # 仅知识库模式
event: done     data: {"message_id","latency_ms","first_token_ms","chars","stopped"}
event: error    data: {"message"}
```

## 6. 关键设计

- **关闭思考模式**：qwen3.x 默认 thinking 会吃满 `num_predict`，正文一个字不出（实测空等 125 s）。请求里显式 `think: false`，旧模型不认这个字段时自动去掉重试。
- **停止生成**：前端 `AbortController` 断开，后端 `CancelledError` 里把已生成内容落库并标 `stopped=true`；一个字没出就删掉空气泡。已用 8 个 token 主动断开的脚本验证。
- **先落库再流式**：用户消息和助手占位在建流前 commit，刷新页面不丢；流式期间不持有写锁。
- **上下文预算**：最近 20 条、总字符 6000，超出从最旧截断。
- **标题**：新会话自动取首条消息前 24 字；前端收到 `meta.title` 即时更新侧栏。
- **知识库模式解耦**：只走 HTTP 转发项目一的 `/chat`，不复制检索代码；项目一挂了也不影响普通聊天。
- **SSE 响应头**：`X-Accel-Buffering: no`，避免反向代理把流攒成一次性返回。
- **编辑重发**：只允许编辑用户消息；服务端在同一事务里删掉该消息之后的所有消息，再按新内容重新生成，避免上下文里同时存在新旧两版问题。前端先本地截断再发 `edit_message_id`，流结束后以服务端为准重载。
- **模型参数面板**：模型 / 温度 / 最大输出 token 存在 `localStorage`，随每条请求发送，后端有边界校验（温度 0–2、`max_tokens` 128–4096）；知识库模式仍由项目一决定生成参数。
- **代码块复制**：`marked` 渲染后遍历 `pre` 注入语言标签和复制按钮，复制 `code.innerText`（不含按钮文字）；`navigator.clipboard` 失败时退回 `execCommand`。
- **移动端**：≤760px 侧栏改为 off-canvas + 遮罩，顶栏保留参数、知识库开关（隐藏次要按钮），消息气泡放宽到 88%。

## 7. 测试

```powershell
cd backend
python -m pytest                     # 10 passed（CRUD 2 / SSE 与边界 6 / 编辑重发 2）
python scripts/smoke_backend.py      # 真实模型冒烟（需 uvicorn + Ollama）
python scripts/test_stop.py          # 停止生成验证
python scripts/test_api_full.py      # 接口级全量回归 26 项（需前后端 + 知识库都启动）

cd ..\frontend
npm test                             # 前端组件测试 11 passed（Vitest + Vue Test Utils）
npm run build                        # vue-tsc 类型检查 + 生产构建
npm run test:e2e                     # 浏览器端到端 25 项（真实 Edge + 真实模型）
npm run capture                      # 重新生成 docs/screenshots 演示截图（可选）
```

### 测试覆盖与结果

| 层 | 覆盖内容 | 结果 |
|---|---|---|
| 单元/接口测试 | 会话 CRUD、404、SSE 事件顺序、落库、重生成、空输入、模型报错、编辑截断重发 | 10 passed |
| 接口级全量 | 健康检查、元信息、自动标题、知识库来源、停止、长输入、编辑重发、`max_tokens`、删除级联、并发两会话 | 26 passed |
| 浏览器 E2E | 新建会话、流式渲染、Markdown、刷新持久化、停止标记、参数面板、编辑重发、代码复制、会话搜索、移动端侧栏、知识库引用、无 JS 报错/4xx | 25 passed |
| 前端组件 | MessageItem（Markdown、代码块复制、编辑事件、禁用态、引用/停止标记）、ConversationList（渲染、搜索过滤、选择/新建、重命名） | 11 passed |

实测（本机 6GB 显存，qwen3.5:9b）：

- 普通模式：首 token **1.0 s**，111 字回答 **6.4 s**（模型已加载时）
- 知识库模式：首 token 27.7 s（项目一要跑混合检索 + 生成），总 43.1 s
- 停止生成：读到 6–8 个 token 断开，落库 16–19 字并标记 `stopped=true`
- 并发两个会话同时生成均成功（Ollama 单并发排队，未触发超时）

测试里发现并修掉的真实 bug：**手动新建的会话（标题“新会话”）发首条消息后标题不更新**——原逻辑只在“后端自动建会话”时生成标题；已改为首条消息时补标题，并补了回归测试（`test_first_message_renames_default_conversation`）。另一个是**知识库健康检查误报不可用**：项目一 `/health` 要顺带统计向量库，实测约 2.2 s，而 `KBClient.ping()` 超时只给了 2 s；已放宽到 6 s，`/api/health` 的 `kb` 恢复为 `true`。

## 8. 演示材料

- 三分钟演示脚本、逐句话术、常见追问 Q&A、项目亮点：[`docs/DEMO.md`](docs/DEMO.md)
- 演示截图（首页 / 代码块 / 编辑 / 参数 / 知识库引用 / 移动端）：[`docs/screenshots/`](docs/screenshots/)

## 9. 已知限制

- 单用户本地应用，没有登录鉴权；SQLite 单写者，不适合并发写。
- 前端 Markdown 用 `marked` + `DOMPurify` 渲染，代码块只有语言标签和复制，没有语法高亮。
- 移动端做了布局与交互适配，但只在 Edge 的 390×844 视口模拟验证，未上真机。
- 首次请求要等模型加载，首 token 会到 20–60 s，与检索无关。
- Docker Compose 配置已写好，但本机未装 Docker，未实际构建/启动验证；首次部署需确认 Ollama 监听 `0.0.0.0:11434`。
