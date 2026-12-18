-- =============================================================
-- 辰光 Agent Platform · 初始化数据脚本（MySQL / SQLite 通用）
-- 文件：docs/design/db/init_data.sql
-- 生成日期：2026-12-18
-- 依据：docs/prd/PROJECT_SPEC_V3.md（4.4 权限清单、4.5 默认角色权限）
--       + 现有 init_data.py 演示数据基线
-- 说明：
--   1. 在已执行 script.sql（MySQL）或 script_sqlite.sql（SQLite）的空库上执行一次；
--   2. MySQL 执行：mysql -uroot -p --default-character-set=utf8mb4 chenguang < init_data.sql
--      SQLite 执行：sqlite3 chenguang.db < init_data.sql
--   3. 演示账号 admin / 123456（bcrypt 哈希见 users 表，超级管理员）；
--   4. 第一部分为 RBAC 基础数据（必需）；第二部分为演示业务数据（可按需删除）；
--   5. 本脚本为一次性初始化 SQL；应用侧幂等补齐逻辑由 init_data.py / seed 脚本负责。
-- =============================================================

BEGIN;

-- ============================================================
-- 一、RBAC 基础数据
-- ============================================================

-- 角色（id 1=管理员 admin，id 2=运营人员 operator）
INSERT INTO `roles` (`id`, `code`, `name`, `description`) VALUES
  (1, 'admin', '管理员', '系统管理员,拥有全部权限'),
  (2, 'operator', '运营人员', '日常业务操作人员');

-- 权限清单（48 条 = 42 动作级 + 6 模块通配，对应 PRD V3 4.4）
INSERT INTO `permissions` (`id`, `code`, `name`, `description`) VALUES
  (1, 'user:list', '查看用户', '用户列表、详情、用户角色查询'),
  (2, 'user:create', '创建用户', NULL),
  (3, 'user:update', '修改用户', '预留，当前无对应接口'),
  (4, 'user:delete', '删除用户', NULL),
  (5, 'user:assign', '分配用户角色', '给用户分配/调整角色'),
  (6, 'role:list', '查看角色', NULL),
  (7, 'role:create', '创建角色', NULL),
  (8, 'role:update', '修改角色', NULL),
  (9, 'role:delete', '删除角色', NULL),
  (10, 'role:assign', '分配角色权限', '给角色分配/调整权限'),
  (11, 'permission:list', '查看权限', NULL),
  (12, 'permission:create', '创建权限', NULL),
  (13, 'permission:update', '修改权限', NULL),
  (14, 'permission:delete', '删除权限', NULL),
  (15, 'provider:list', '查看供应商', NULL),
  (16, 'provider:create', '创建供应商', NULL),
  (17, 'provider:update', '修改供应商', NULL),
  (18, 'provider:delete', '删除供应商', NULL),
  (19, 'provider:test', '测试供应商连接', NULL),
  (20, 'model:list', '查看模型', NULL),
  (21, 'model:create', '添加模型', NULL),
  (22, 'model:update', '修改模型', NULL),
  (23, 'model:delete', '删除模型', NULL),
  (24, 'prompt:list', '查看 Prompt', '含版本列表'),
  (25, 'prompt:create', '创建 Prompt', NULL),
  (26, 'prompt:update', '修改 Prompt', NULL),
  (27, 'prompt:delete', '删除 Prompt', NULL),
  (28, 'prompt:publish', '发布 Prompt', '含发布新版本与回滚'),
  (29, 'knowledge:list', '查看知识库', '含文档、分段列表与检索测试'),
  (30, 'knowledge:create', '创建知识库', NULL),
  (31, 'knowledge:update', '编辑知识库', '含配置修改、上传/重试文档、编辑分段'),
  (32, 'knowledge:delete', '删除知识库', '含删除文档、分段'),
  (33, 'tool:list', '查看工具', NULL),
  (34, 'tool:create', '注册工具', NULL),
  (35, 'tool:update', '修改工具', '含启用/禁用'),
  (36, 'tool:delete', '删除工具', NULL),
  (37, 'tool:test', '测试工具', NULL),
  (38, 'agent:list', '查看 Agent', '含详情、版本列表'),
  (39, 'agent:create', '创建 Agent', NULL),
  (40, 'agent:update', '修改 Agent', '含启动/停止'),
  (41, 'agent:delete', '删除 Agent', NULL),
  (42, 'agent:publish', '发布 Agent', '含发布版本与回滚'),
  (43, 'agent:*', 'Agent 模块全部权限', '等价于该模块全部动作编码'),
  (44, 'model:*', '模型模块全部权限', '等价于该模块全部动作编码'),
  (45, 'prompt:*', 'Prompt 模块全部权限', '等价于该模块全部动作编码'),
  (46, 'knowledge:*', '知识库模块全部权限', '等价于该模块全部动作编码'),
  (47, 'tool:*', '工具模块全部权限', '等价于该模块全部动作编码'),
  (48, 'provider:*', '供应商模块全部权限', '等价于该模块全部动作编码');

-- 默认角色权限：admin 全部 48 条；operator 业务模块全部动作 + 系统管理只读（31 条）
INSERT INTO `role_permissions` (`role_id`, `permission_id`) VALUES
  (1, 1),
  (1, 2),
  (1, 3),
  (1, 4),
  (1, 5),
  (1, 6),
  (1, 7),
  (1, 8),
  (1, 9),
  (1, 10),
  (1, 11),
  (1, 12),
  (1, 13),
  (1, 14),
  (1, 15),
  (1, 16),
  (1, 17),
  (1, 18),
  (1, 19),
  (1, 20),
  (1, 21),
  (1, 22),
  (1, 23),
  (1, 24),
  (1, 25),
  (1, 26),
  (1, 27),
  (1, 28),
  (1, 29),
  (1, 30),
  (1, 31),
  (1, 32),
  (1, 33),
  (1, 34),
  (1, 35),
  (1, 36),
  (1, 37),
  (1, 38),
  (1, 39),
  (1, 40),
  (1, 41),
  (1, 42),
  (1, 43),
  (1, 44),
  (1, 45),
  (1, 46),
  (1, 47),
  (1, 48),
  (2, 1),
  (2, 6),
  (2, 11),
  (2, 15),
  (2, 16),
  (2, 17),
  (2, 18),
  (2, 19),
  (2, 20),
  (2, 21),
  (2, 22),
  (2, 23),
  (2, 24),
  (2, 25),
  (2, 26),
  (2, 27),
  (2, 28),
  (2, 29),
  (2, 30),
  (2, 31),
  (2, 32),
  (2, 33),
  (2, 34),
  (2, 35),
  (2, 36),
  (2, 37),
  (2, 38),
  (2, 39),
  (2, 40),
  (2, 41),
  (2, 42);

-- 初始超级管理员账号：admin / 123456（bcrypt）
INSERT INTO `users` (`id`, `username`, `email`, `hashed_password`, `is_active`, `is_superuser`, `last_login`) VALUES
  (1, 'admin', 'admin@example.com', '$2b$12$LURigUBRojN7IiNOsDhWSOSn2rcNiYfgz3CW1eJA9O7H9SJmBn26G', 1, 1, NULL);
INSERT INTO `user_roles` (`user_id`, `role_id`) VALUES
  (1, 1);

-- ============================================================
-- 二、演示业务数据（可按需删除）
-- ============================================================

-- 模型供应商（5 家）
INSERT INTO `model_providers` (`id`, `name`, `type`, `status`, `endpoint`, `api_key`, `description`) VALUES
  (1, 'OpenAI', 'openai', 'connected', 'https://api.openai.com/v1', 'sk-demo-openai-key', 'OpenAI 官方 API，支持 GPT-4o 等模型'),
  (2, 'Anthropic', 'anthropic', 'connected', 'https://api.anthropic.com', 'sk-ant-demo-key', 'Anthropic Claude 系列模型'),
  (3, '阿里云通义千问', 'aliyun', 'connected', 'https://dashscope.aliyuncs.com/compatible-mode/v1', 'sk-demo-aliyun-key', '阿里云通义千问大模型服务'),
  (4, '智谱AI', 'custom', 'connected', 'https://open.bigmodel.cn/api/paas/v4', 'sk-demo-zhipu-key', '智谱 AI GLM 系列模型'),
  (5, 'DeepSeek', 'custom', 'connected', 'https://api.deepseek.com', 'sk-demo-deepseek-key', '深度求索 DeepSeek 大模型');

-- 模型（10 个）
INSERT INTO `models` (`id`, `name`, `model_id`, `provider_id`, `capabilities`, `context_length`, `status`, `input_price`, `output_price`, `currency`, `is_default`, `description`) VALUES
  (1, 'GPT-4o', 'gpt-4o', 1, 'function_call,vision,streaming', 128000, 'available', 5.0, 15.0, 'USD', 1, 'OpenAI 旗舰多模态模型，支持视觉与工具调用'),
  (2, 'GPT-4o Mini', 'gpt-4o-mini', 1, 'function_call,streaming', 128000, 'available', 0.15, 0.6, 'USD', 0, '轻量高效，适合日常对话与简单任务'),
  (3, 'Claude 3.5 Sonnet', 'claude-3-5-sonnet-20241022', 2, 'function_call,streaming', 200000, 'available', 3.0, 15.0, 'USD', 0, 'Anthropic 新一代主力模型，长上下文表现优秀'),
  (4, 'Claude 3.5 Haiku', 'claude-3-5-haiku-20241022', 2, 'streaming', 200000, 'available', 0.8, 4.0, 'USD', 0, 'Anthropic 轻量快速模型'),
  (5, '通义千问 Qwen-Max', 'qwen-max', 3, 'function_call,streaming', 32000, 'available', 0.8, 2.0, 'USD', 0, '阿里云旗舰推理模型'),
  (6, '通义千问 Qwen-Plus', 'qwen-plus', 3, 'function_call,streaming', 128000, 'available', 0.28, 0.92, 'USD', 0, '通义千问高性价比模型'),
  (7, '智谱 GLM-4', 'glm-4', 4, 'function_call,streaming', 128000, 'available', 1.0, 1.0, 'USD', 0, '智谱 AI 通用大模型'),
  (8, '智谱 GLM-4-Flash', 'glm-4-flash', 4, 'streaming', 128000, 'available', 0.05, 0.05, 'USD', 0, '智谱免费轻量模型'),
  (9, 'DeepSeek Chat', 'deepseek-chat', 5, 'function_call,streaming', 64000, 'available', 0.05, 0.28, 'USD', 0, 'DeepSeek 通用对话模型'),
  (10, 'DeepSeek Coder', 'deepseek-coder', 5, 'function_call,streaming', 128000, 'available', 0.14, 0.28, 'USD', 0, 'DeepSeek 代码生成专用模型');

-- Prompt（4 个）与版本（4 个）
INSERT INTO `prompts` (`id`, `name`, `description`, `category`, `tags`, `content`, `variables`, `version`, `status`, `created_by`) VALUES
  (1, '智能客服助手', '通用智能客服系统提示词', 'customer_service', '["客服", "问答", "通用"]', '你是一位专业、耐心的智能客服助手。
请遵循以下原则：
1. 始终使用礼貌、友好的语气回复用户。
2. 当不确定答案时，诚实告知并建议联系人工客服。
3. 优先使用知识库中的信息回答，不要编造事实。
4. 回复简洁明了，避免长篇大论。

用户问题：{{question}}', '[{"name": "question", "description": "用户提出的问题", "type": "string"}]', 'v1.0', 'published', 'admin'),
  (2, '代码审查专家', '对代码进行专业审查并给出改进建议', 'development', '["代码", "审查", "开发"]', '你是一位资深代码审查专家。请对以下代码进行审查：

代码：
```{{language}}
{{code}}
```

请从以下维度分析：
1. 正确性：是否存在逻辑错误或边界问题
2. 性能：是否有可优化的空间
3. 安全性：是否存在潜在安全隐患
4. 可读性：命名、结构是否清晰
5. 给出具体改进建议', '[{"name": "language", "description": "编程语言", "type": "string"}, {"name": "code", "description": "待审查的代码", "type": "text"}]', 'v1.0', 'published', 'admin'),
  (3, '文案润色助手', '润色和优化中文文案', 'writing', '["文案", "润色", "中文"]', '你是一位资深中文文案编辑。请对以下文案进行润色优化：

原文：
{{text}}

要求：
- 保持原意不变
- 语言更流畅、专业
- 突出核心卖点
- 控制在 {{max_length}} 字以内', '[{"name": "text", "description": "原始文案", "type": "text"}, {"name": "max_length", "description": "最大字数", "type": "number"}]', 'v1.0', 'published', 'admin'),
  (4, '多语言翻译', '将文本翻译为指定语言', 'translation', '["翻译", "多语言"]', '你是一位专业翻译。请将以下文本翻译为 {{target_language}}。
要求：
- 准确传达原意
- 符合目标语言表达习惯
- 保留专业术语

原文：
{{text}}', '[{"name": "target_language", "description": "目标语言", "type": "string"}, {"name": "text", "description": "待翻译文本", "type": "text"}]', 'v1.0', 'draft', 'admin');
INSERT INTO `prompt_versions` (`id`, `prompt_id`, `version`, `content`, `changelog`, `is_current`, `published_by`, `published_at`) VALUES
  (1, 1, 'v1.0', '你是一位专业、耐心的智能客服助手。
请遵循以下原则：
1. 始终使用礼貌、友好的语气回复用户。
2. 当不确定答案时，诚实告知并建议联系人工客服。
3. 优先使用知识库中的信息回答，不要编造事实。
4. 回复简洁明了，避免长篇大论。

用户问题：{{question}}', '初始版本', 1, 'admin', CURRENT_TIMESTAMP),
  (2, 2, 'v1.0', '你是一位资深代码审查专家。请对以下代码进行审查：

代码：
```{{language}}
{{code}}
```

请从以下维度分析：
1. 正确性：是否存在逻辑错误或边界问题
2. 性能：是否有可优化的空间
3. 安全性：是否存在潜在安全隐患
4. 可读性：命名、结构是否清晰
5. 给出具体改进建议', '初始版本', 1, 'admin', CURRENT_TIMESTAMP),
  (3, 3, 'v1.0', '你是一位资深中文文案编辑。请对以下文案进行润色优化：

原文：
{{text}}

要求：
- 保持原意不变
- 语言更流畅、专业
- 突出核心卖点
- 控制在 {{max_length}} 字以内', '初始版本', 1, 'admin', CURRENT_TIMESTAMP),
  (4, 4, 'v1.0', '你是一位专业翻译。请将以下文本翻译为 {{target_language}}。
要求：
- 准确传达原意
- 符合目标语言表达习惯
- 保留专业术语

原文：
{{text}}', '初始版本', 1, 'admin', CURRENT_TIMESTAMP);

-- 知识库（3 个）、文档（4 个）、分段（8 个）
INSERT INTO `knowledge_bases` (`id`, `name`, `description`, `status`, `document_count`, `segment_count`, `embedding_model`, `chunk_method`, `chunk_size`, `chunk_overlap`, `retrieval_strategy`, `top_k`, `similarity_threshold`, `created_by`) VALUES
  (1, '产品帮助中心', '产品使用文档、常见问题与操作指南', 'ready', 2, 4, 'text-embedding-ada-002', 'paragraph', 500, 50, 'hybrid', 5, 0.7, 'admin'),
  (2, '公司规章制度', '公司内部制度、考勤、报销等规范文档', 'ready', 1, 2, 'text-embedding-ada-002', 'fixed', 500, 50, 'vector', 3, 0.75, 'admin'),
  (3, '技术知识库', '研发团队技术文档、架构设计与最佳实践', 'indexing', 1, 2, 'text-embedding-ada-002', 'sentence', 300, 30, 'hybrid', 5, 0.7, 'admin');
INSERT INTO `documents` (`id`, `knowledge_base_id`, `file_name`, `file_type`, `file_size`, `minio_path`, `status`, `segment_count`, `word_count`, `error_message`, `uploaded_by`, `processed_at`) VALUES
  (1, 1, '快速入门指南.md', 'md', '4.2 KB', '1/快速入门指南.md', 'completed', 2, 320, NULL, 'admin', CURRENT_TIMESTAMP),
  (2, 1, '常见问题FAQ.md', 'md', '2.8 KB', '1/常见问题FAQ.md', 'completed', 2, 280, NULL, 'admin', CURRENT_TIMESTAMP),
  (3, 2, '员工考勤制度.pdf', 'pdf', '156 KB', '2/员工考勤制度.pdf', 'completed', 2, 410, NULL, 'admin', CURRENT_TIMESTAMP),
  (4, 3, '后端架构设计.md', 'md', '6.5 KB', '3/后端架构设计.md', 'completed', 2, 580, NULL, 'admin', CURRENT_TIMESTAMP);
INSERT INTO `segments` (`id`, `knowledge_base_id`, `document_id`, `position`, `content`, `word_count`, `token_count`, `hit_count`) VALUES
  (1, 1, 1, 1, '辰光Agent平台是一个一站式 AI Agent 管理平台，支持模型管理、Prompt 编排、知识库 RAG、工具调用和 Agent 版本发布。登录后，管理员可在左侧导航栏进入各模块。', 92, 46, 7),
  (2, 1, 1, 2, '快速创建第一个 Agent：进入「Agent 管理」点击「新建」，填写名称、选择绑定模型和知识库，配置系统提示词后保存即可。发布版本后可在对话测试中体验效果。', 79, 39, 4),
  (3, 1, 2, 1, '如何重置密码？管理员可在「用户管理」中对指定用户执行重置密码操作，重置后密码为 123456，建议用户首次登录后修改。', 59, 29, 7),
  (4, 1, 2, 2, '知识库支持哪些文件格式？目前支持 TXT、Markdown、PDF、DOCX、HTML、CSV 六种格式，单个文件建议不超过 10MB。', 68, 34, 4),
  (5, 2, 3, 1, '公司实行标准工时制，工作日为周一至周五，上午 9:00 至下午 18:00，午休 12:00-13:30。迟到 30 分钟以内扣半天年假，超过 30 分钟计旷工半天。', 83, 41, 7),
  (6, 2, 3, 2, '报销流程：员工在 OA 系统提交报销单，附发票原件照片，经部门主管审批后转交财务复核，一般 5 个工作日内到账。单次报销超过 5000 元需总监加签。', 75, 37, 4),
  (7, 3, 4, 1, '后端采用 FastAPI + SQLAlchemy 2.0 异步架构，按模块划分 model/schema/repository/service/api 五层结构。数据库支持 MySQL 8.4，缓存使用 Redis，对象存储使用 MinIO。', 122, 61, 7),
  (8, 3, 4, 2, '认证采用 JWT Bearer Token，登录态与验证码存储于 Redis。接口统一返回 ResponseSchema 结构 {code, message, data}，业务异常通过 BizException 抛出。', 109, 54, 4);

-- 工具（4 个）
INSERT INTO `tools` (`id`, `name`, `description`, `type`, `status`, `config`, `function_definition`, `call_count_7d`, `success_rate`, `avg_latency`, `created_by`) VALUES
  (1, '天气查询', '查询指定城市的实时天气信息', 'http_api', 'enabled', '{"method": "GET", "url": "https://api.weather.example.com/current", "headers": {"X-API-Key": "demo-key"}}', '{"name": "get_weather", "description": "查询指定城市的天气", "parameters": {"type": "object", "properties": {"city": {"type": "string", "description": "城市名称，如 北京"}}, "required": ["city"]}}', 128, 98.5, 230, 'admin'),
  (2, '网络搜索', '调用搜索引擎获取最新信息', 'http_api', 'enabled', '{"method": "POST", "url": "https://api.search.example.com/v1/search"}', '{"name": "web_search", "description": "搜索互联网信息", "parameters": {"type": "object", "properties": {"query": {"type": "string", "description": "搜索关键词"}, "num": {"type": "integer", "description": "返回结果数", "default": 5}}, "required": ["query"]}}', 356, 95.2, 480, 'admin'),
  (3, '计算器', '执行数学表达式计算', 'builtin', 'enabled', '{"precision": 10}', '{"name": "calculator", "description": "计算数学表达式", "parameters": {"type": "object", "properties": {"expression": {"type": "string", "description": "数学表达式，如 2+3*4"}}, "required": ["expression"]}}', 89, 99.8, 12, 'admin'),
  (4, '代码执行器', '在沙箱环境中执行 Python 代码并返回结果', 'builtin', 'disabled', '{"timeout": 30, "memory_limit": "512M"}', '{"name": "run_code", "description": "执行 Python 代码", "parameters": {"type": "object", "properties": {"code": {"type": "string", "description": "Python 代码"}}, "required": ["code"]}}', 0, 0.0, 0, 'admin');

-- Agent（4 个）与版本（4 个）
INSERT INTO `agents` (`id`, `name`, `description`, `type`, `status`, `model_id`, `config`, `success_rate`, `call_count_7d`, `version`, `created_by`) VALUES
  (1, '智能客服助手', '基于知识库的智能客服，回答产品使用问题', 'conversation', 'active', 1, '{"system_prompt": "你是辰光Agent平台的智能客服助手，请基于知识库回答用户问题。", "temperature": 0.7, "max_tokens": 2048, "knowledge_base": "产品帮助中心"}', 96.8, 1240, 'v1.2', 'admin'),
  (2, '代码审查助手', '自动审查代码质量并给出改进建议', 'analysis', 'active', 9, '{"system_prompt": "你是资深代码审查专家，从正确性、性能、安全、可读性维度审查代码。", "temperature": 0.3, "max_tokens": 4096}', 92.3, 568, 'v1.0', 'admin'),
  (3, '营销文案生成器', '根据产品信息生成营销推广文案', 'creative', 'active', 6, '{"system_prompt": "你是资深营销文案编辑，擅长撰写吸引人的产品推广文案。", "temperature": 0.9, "max_tokens": 1500}', 88.5, 320, 'v1.1', 'admin'),
  (4, '数据分析助手', '帮助分析数据并生成可视化报告建议', 'analysis', 'draft', 3, '{"system_prompt": "你是数据分析专家，能够解读数据并给出业务洞察。", "temperature": 0.5, "max_tokens": 3000}', 0.0, 0, 'v0.1', 'admin');
INSERT INTO `agent_versions` (`id`, `agent_id`, `version`, `config`, `changelog`, `is_current`, `published_by`, `published_at`) VALUES
  (1, 1, 'v1.2', '{"system_prompt": "你是辰光Agent平台的智能客服助手，请基于知识库回答用户问题。", "temperature": 0.7, "max_tokens": 2048, "knowledge_base": "产品帮助中心"}', '初始发布版本', 1, 'admin', CURRENT_TIMESTAMP),
  (2, 2, 'v1.0', '{"system_prompt": "你是资深代码审查专家，从正确性、性能、安全、可读性维度审查代码。", "temperature": 0.3, "max_tokens": 4096}', '初始发布版本', 1, 'admin', CURRENT_TIMESTAMP),
  (3, 3, 'v1.1', '{"system_prompt": "你是资深营销文案编辑，擅长撰写吸引人的产品推广文案。", "temperature": 0.9, "max_tokens": 1500}', '初始发布版本', 1, 'admin', CURRENT_TIMESTAMP),
  (4, 4, 'v0.1', '{"system_prompt": "你是数据分析专家，能够解读数据并给出业务洞察。", "temperature": 0.5, "max_tokens": 3000}', '初始发布版本', 1, 'admin', CURRENT_TIMESTAMP);

COMMIT;
