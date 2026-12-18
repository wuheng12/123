-- =============================================================
-- 辰光 Agent Platform · 关系型数据库建库脚本（SQLite 3 · 本地开发）
-- 文件：docs/design/db/script_sqlite.sql
-- 生成日期：2026-12-18
-- 依据：docs/design/db/script.sql（MySQL 生产脚本的 SQLite 开发等价版本）
-- 用法：
--   sqlite3 chenguang.db < script_sqlite.sql
--   sqlite3 chenguang.db < init_data.sql
-- 说明：
--   1. SQLite 无 AUTO_INCREMENT，统一使用 INTEGER PRIMARY KEY AUTOINCREMENT；
--   2. SQLite 不支持列/表 COMMENT 与 ON UPDATE CURRENT_TIMESTAMP，注释写在列尾，
--      updated_at 由触发器维护（与 MySQL 行为对齐）；
--   3. 已执行 PRAGMA foreign_keys = ON，外键级联/置空在本地脚本连接中生效；
--      （应用连接需在连接时启用 PRAGMA foreign_keys=ON 才与 MySQL 语义一致）
--   4. 表顺序与 script.sql 一致：一期 15 张 + 规划 16 张。
-- =============================================================

PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;

-- ============================================================
-- 第一部分：一期核心库（15 张表）
-- ============================================================

-- users · 用户
CREATE TABLE IF NOT EXISTS "users" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "username" VARCHAR(50) NOT NULL, -- 用户名（唯一索引）
  "email" VARCHAR(100) NOT NULL, -- 邮箱（唯一索引）
  "hashed_password" VARCHAR(255) NOT NULL, -- bcrypt 密码哈希
  "is_active" INTEGER NOT NULL DEFAULT 1, -- 是否启用
  "is_superuser" INTEGER NOT NULL DEFAULT 0, -- 是否为超级管理员
  "last_login" DATETIME, -- 最后登录时间
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP -- 更新时间
);
CREATE UNIQUE INDEX IF NOT EXISTS "ix_users_username" ON "users" ("username");
CREATE UNIQUE INDEX IF NOT EXISTS "ix_users_email" ON "users" ("email");

-- roles · 角色
CREATE TABLE IF NOT EXISTS "roles" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "code" VARCHAR(100) NOT NULL, -- 角色编码
  "name" VARCHAR(100) NOT NULL, -- 角色名称
  "description" VARCHAR(200), -- 角色描述
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP -- 更新时间
);
CREATE UNIQUE INDEX IF NOT EXISTS "uk_roles_code" ON "roles" ("code");

-- permissions · 权限
CREATE TABLE IF NOT EXISTS "permissions" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "code" VARCHAR(100) NOT NULL, -- 权限编码（模块:动作 / 模块:*）
  "name" VARCHAR(100) NOT NULL, -- 权限名称
  "description" VARCHAR(200), -- 权限描述
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP -- 更新时间
);
CREATE UNIQUE INDEX IF NOT EXISTS "uk_permissions_code" ON "permissions" ("code");

-- user_roles · 用户角色关联
CREATE TABLE IF NOT EXISTS "user_roles" (
  "user_id" INTEGER NOT NULL, -- 用户ID → users.id
  "role_id" INTEGER NOT NULL, -- 角色ID → roles.id
  PRIMARY KEY ("user_id", "role_id"),
  CONSTRAINT "fk_user_roles_user_id" FOREIGN KEY ("user_id") REFERENCES "users" ("id") ON DELETE CASCADE,
  CONSTRAINT "fk_user_roles_role_id" FOREIGN KEY ("role_id") REFERENCES "roles" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_user_roles_role_id" ON "user_roles" ("role_id");

-- role_permissions · 角色权限关联
CREATE TABLE IF NOT EXISTS "role_permissions" (
  "role_id" INTEGER NOT NULL, -- 角色ID → roles.id
  "permission_id" INTEGER NOT NULL, -- 权限ID → permissions.id
  PRIMARY KEY ("role_id", "permission_id"),
  CONSTRAINT "fk_role_permissions_role_id" FOREIGN KEY ("role_id") REFERENCES "roles" ("id") ON DELETE CASCADE,
  CONSTRAINT "fk_role_permissions_permission_id" FOREIGN KEY ("permission_id") REFERENCES "permissions" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_role_permissions_permission_id" ON "role_permissions" ("permission_id");

-- model_providers · 模型供应商
CREATE TABLE IF NOT EXISTS "model_providers" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "name" VARCHAR(100) NOT NULL, -- 供应商名称
  "type" VARCHAR(50) NOT NULL, -- 供应商类型: openai/anthropic/aliyun/azure/local/custom
  "status" VARCHAR(50) NOT NULL DEFAULT 'disconnected', -- 连接状态: connected/disconnected/error
  "endpoint" VARCHAR(500) NOT NULL, -- API 端点地址
  "api_key" TEXT, -- API 密钥（建议应用层加密存储）
  "description" VARCHAR(500), -- 供应商描述
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP -- 更新时间
);

-- models · 模型
CREATE TABLE IF NOT EXISTS "models" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "name" VARCHAR(100) NOT NULL, -- 模型显示名称
  "model_id" VARCHAR(100) NOT NULL, -- 模型标识符，如 gpt-4o
  "provider_id" INTEGER NOT NULL, -- 所属供应商ID → model_providers.id
  "capabilities" VARCHAR(500), -- 能力标签，逗号分隔: function_call,vision,streaming
  "context_length" INTEGER NOT NULL DEFAULT 4096, -- 上下文窗口大小
  "status" VARCHAR(50) NOT NULL DEFAULT 'available', -- 状态: available/unavailable/rate_limited
  "input_price" DECIMAL(10,6) NOT NULL DEFAULT 0, -- 输入价格（每 1K tokens）
  "output_price" DECIMAL(10,6) NOT NULL DEFAULT 0, -- 输出价格（每 1K tokens）
  "currency" VARCHAR(10) NOT NULL DEFAULT 'USD', -- 货币单位
  "is_default" INTEGER NOT NULL DEFAULT 0, -- 是否为默认模型
  "description" TEXT, -- 模型描述
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_models_provider_id" FOREIGN KEY ("provider_id") REFERENCES "model_providers" ("id") ON DELETE CASCADE
);
CREATE UNIQUE INDEX IF NOT EXISTS "uk_models_model_id" ON "models" ("model_id");
CREATE INDEX IF NOT EXISTS "ix_models_provider_id" ON "models" ("provider_id");

-- prompts · Prompt
CREATE TABLE IF NOT EXISTS "prompts" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "name" VARCHAR(200) NOT NULL, -- Prompt 名称
  "description" VARCHAR(500), -- 描述
  "category" VARCHAR(50) NOT NULL DEFAULT 'general', -- 分类
  "tags" JSON, -- 标签列表，JSON 数组
  "content" TEXT NOT NULL, -- Prompt 正文内容
  "variables" JSON, -- 变量定义，JSON 数组
  "version" VARCHAR(50) NOT NULL DEFAULT 'v0.1', -- 当前版本号
  "status" VARCHAR(50) NOT NULL DEFAULT 'draft', -- 状态: draft/published
  "created_by" VARCHAR(100), -- 创建者
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP -- 更新时间
);
CREATE INDEX IF NOT EXISTS "ix_prompts_category" ON "prompts" ("category");

-- prompt_versions · Prompt 版本
CREATE TABLE IF NOT EXISTS "prompt_versions" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "prompt_id" INTEGER NOT NULL, -- 所属 Prompt ID → prompts.id
  "version" VARCHAR(50) NOT NULL, -- 版本号
  "content" TEXT NOT NULL, -- 该版本的内容快照
  "changelog" VARCHAR(500), -- 变更说明
  "is_current" INTEGER NOT NULL DEFAULT 0, -- 是否为当前版本
  "published_by" VARCHAR(100), -- 发布者
  "published_at" DATETIME, -- 发布时间
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_prompt_versions_prompt_id" FOREIGN KEY ("prompt_id") REFERENCES "prompts" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_prompt_versions_prompt_id" ON "prompt_versions" ("prompt_id");

-- knowledge_bases · 知识库
CREATE TABLE IF NOT EXISTS "knowledge_bases" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "name" VARCHAR(200) NOT NULL, -- 知识库名称
  "description" VARCHAR(500), -- 描述
  "status" VARCHAR(50) NOT NULL DEFAULT 'empty', -- 状态: ready/indexing/error/empty
  "document_count" INTEGER NOT NULL DEFAULT 0, -- 文档数量
  "segment_count" INTEGER NOT NULL DEFAULT 0, -- 分段数量
  "embedding_model" VARCHAR(100) NOT NULL DEFAULT 'text-embedding-ada-002', -- 向量化模型
  "chunk_method" VARCHAR(20) NOT NULL DEFAULT 'fixed', -- 分段方式: fixed/sentence/paragraph
  "chunk_size" INTEGER NOT NULL DEFAULT 500, -- 分段大小（tokens）
  "chunk_overlap" INTEGER NOT NULL DEFAULT 50, -- 重叠大小（tokens）
  "retrieval_strategy" VARCHAR(20) NOT NULL DEFAULT 'hybrid', -- 检索策略: vector/fulltext/hybrid
  "top_k" INTEGER NOT NULL DEFAULT 5, -- 返回结果数
  "similarity_threshold" FLOAT NOT NULL DEFAULT 0.7, -- 相似度阈值
  "created_by" VARCHAR(100), -- 创建者
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP -- 更新时间
);

-- documents · 文档
CREATE TABLE IF NOT EXISTS "documents" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "knowledge_base_id" INTEGER NOT NULL, -- 所属知识库ID → knowledge_bases.id
  "file_name" VARCHAR(500) NOT NULL, -- 文件名
  "file_type" VARCHAR(50) NOT NULL, -- 文件类型: pdf/docx/md/txt/html/csv
  "file_size" VARCHAR(50), -- 文件大小
  "minio_path" VARCHAR(1000), -- MinIO 存储路径
  "status" VARCHAR(50) NOT NULL DEFAULT 'pending', -- 处理状态: pending/processing/completed/failed
  "segment_count" INTEGER NOT NULL DEFAULT 0, -- 分段数量
  "word_count" INTEGER NOT NULL DEFAULT 0, -- 字数
  "error_message" TEXT, -- 错误信息
  "uploaded_by" VARCHAR(100), -- 上传者
  "processed_at" DATETIME, -- 处理完成时间
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_documents_knowledge_base_id" FOREIGN KEY ("knowledge_base_id") REFERENCES "knowledge_bases" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_documents_knowledge_base_id" ON "documents" ("knowledge_base_id");
CREATE INDEX IF NOT EXISTS "ix_documents_status" ON "documents" ("status");

-- segments · 文档分段
CREATE TABLE IF NOT EXISTS "segments" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "knowledge_base_id" INTEGER NOT NULL, -- 所属知识库ID → knowledge_bases.id
  "document_id" INTEGER NOT NULL, -- 所属文档ID → documents.id
  "position" INTEGER NOT NULL, -- 在文档中的位置序号
  "content" TEXT NOT NULL, -- 分段内容
  "word_count" INTEGER NOT NULL DEFAULT 0, -- 字数
  "token_count" INTEGER NOT NULL DEFAULT 0, -- Token 数
  "hit_count" INTEGER NOT NULL DEFAULT 0, -- 检索命中次数
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_segments_knowledge_base_id" FOREIGN KEY ("knowledge_base_id") REFERENCES "knowledge_bases" ("id") ON DELETE CASCADE,
  CONSTRAINT "fk_segments_document_id" FOREIGN KEY ("document_id") REFERENCES "documents" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_segments_knowledge_base_id" ON "segments" ("knowledge_base_id");
CREATE INDEX IF NOT EXISTS "ix_segments_document_id" ON "segments" ("document_id");

-- tools · 工具
CREATE TABLE IF NOT EXISTS "tools" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "name" VARCHAR(200) NOT NULL, -- 工具名称
  "description" TEXT, -- 工具描述
  "type" VARCHAR(50) NOT NULL, -- 工具类型: builtin/http_api/custom_function
  "status" VARCHAR(50) NOT NULL DEFAULT 'disabled', -- 状态: enabled/disabled/error
  "config" JSON, -- 工具配置（因类型而异）
  "function_definition" JSON, -- Function Calling 定义（OpenAI 格式）
  "call_count_7d" INTEGER NOT NULL DEFAULT 0, -- 近 7 天调用次数
  "success_rate" DECIMAL(5,2) NOT NULL DEFAULT 0, -- 成功率 %
  "avg_latency" INTEGER NOT NULL DEFAULT 0, -- 平均延迟 ms
  "created_by" VARCHAR(100), -- 创建者
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP -- 更新时间
);
CREATE UNIQUE INDEX IF NOT EXISTS "uk_tools_name" ON "tools" ("name");

-- agents · Agent
CREATE TABLE IF NOT EXISTS "agents" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "name" VARCHAR(200) NOT NULL, -- Agent 名称
  "description" TEXT, -- 描述
  "type" VARCHAR(50) NOT NULL, -- 类型: conversation/tool/analysis/creative/workflow
  "status" VARCHAR(50) NOT NULL DEFAULT 'draft', -- 状态: active/inactive/error/draft
  "model_id" INTEGER, -- 关联模型ID → models.id
  "config" JSON, -- Agent 完整配置（system_prompt/temperature/knowledge_base/tools 等）
  "success_rate" DECIMAL(5,2) NOT NULL DEFAULT 0, -- 成功率 %
  "call_count_7d" INTEGER NOT NULL DEFAULT 0, -- 近 7 天调用次数
  "version" VARCHAR(50) NOT NULL DEFAULT 'v0.1', -- 当前版本号
  "created_by" VARCHAR(100), -- 创建者
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_agents_model_id" FOREIGN KEY ("model_id") REFERENCES "models" ("id") ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS "ix_agents_model_id" ON "agents" ("model_id");

-- agent_versions · Agent 版本
CREATE TABLE IF NOT EXISTS "agent_versions" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "agent_id" INTEGER NOT NULL, -- 所属 Agent ID → agents.id
  "version" VARCHAR(50) NOT NULL, -- 版本号
  "config" JSON, -- 该版本的配置快照
  "changelog" VARCHAR(500), -- 变更说明
  "is_current" INTEGER NOT NULL DEFAULT 0, -- 是否为当前版本
  "published_by" VARCHAR(100), -- 发布者
  "published_at" DATETIME, -- 发布时间
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_agent_versions_agent_id" FOREIGN KEY ("agent_id") REFERENCES "agents" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_agent_versions_agent_id" ON "agent_versions" ("agent_id");

-- ============================================================
-- 第二部分：后续迭代规划表（16 张表，PRD O-4/O-5 草案）
-- ============================================================

-- conversations · 对话会话
CREATE TABLE IF NOT EXISTS "conversations" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "agent_id" INTEGER, -- Agent ID → agents.id（删除 Agent 时置空，保留日志）
  "user_id" INTEGER, -- 用户ID → users.id（删除用户时置空，保留日志）
  "status" VARCHAR(20) NOT NULL DEFAULT 'active', -- 状态：active/completed/error
  "turn_count" INTEGER NOT NULL DEFAULT 0, -- 轮次数
  "total_tokens" INTEGER NOT NULL DEFAULT 0, -- 总 Token
  "total_cost" DECIMAL(12,4) NOT NULL DEFAULT 0, -- 总费用
  "total_duration" INTEGER NOT NULL DEFAULT 0, -- 总耗时（ms）
  "satisfaction" VARCHAR(20), -- 满意度：positive/negative/空
  "started_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 开始时间
  "ended_at" DATETIME, -- 结束时间
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_conversations_agent_id" FOREIGN KEY ("agent_id") REFERENCES "agents" ("id") ON DELETE SET NULL,
  CONSTRAINT "fk_conversations_user_id" FOREIGN KEY ("user_id") REFERENCES "users" ("id") ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS "ix_conversations_agent_id" ON "conversations" ("agent_id");
CREATE INDEX IF NOT EXISTS "ix_conversations_user_id" ON "conversations" ("user_id");
CREATE INDEX IF NOT EXISTS "ix_conversations_started_at" ON "conversations" ("started_at");

-- conversation_turns · 对话轮次
CREATE TABLE IF NOT EXISTS "conversation_turns" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "conversation_id" INTEGER NOT NULL, -- 所属会话ID → conversations.id
  "role" VARCHAR(20) NOT NULL, -- 角色：user/assistant
  "content" TEXT NOT NULL, -- 消息内容
  "timestamp" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 消息时间
  "position" INTEGER NOT NULL DEFAULT 0, -- 轮次序号
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_conversation_turns_conversation_id" FOREIGN KEY ("conversation_id") REFERENCES "conversations" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_conversation_turns_conversation_id" ON "conversation_turns" ("conversation_id");

-- turn_traces · 轮次链路
CREATE TABLE IF NOT EXISTS "turn_traces" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "turn_id" INTEGER NOT NULL, -- 所属轮次ID → conversation_turns.id
  "input_tokens" INTEGER NOT NULL DEFAULT 0, -- 输入 Token
  "output_tokens" INTEGER NOT NULL DEFAULT 0, -- 输出 Token
  "total_duration" INTEGER NOT NULL DEFAULT 0, -- 总耗时（ms）
  "model" VARCHAR(100), -- 模型标识
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_turn_traces_turn_id" FOREIGN KEY ("turn_id") REFERENCES "conversation_turns" ("id") ON DELETE CASCADE
);
CREATE UNIQUE INDEX IF NOT EXISTS "uk_turn_traces_turn_id" ON "turn_traces" ("turn_id");

-- turn_trace_steps · 链路步骤
CREATE TABLE IF NOT EXISTS "turn_trace_steps" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "trace_id" INTEGER NOT NULL, -- 所属链路ID → turn_traces.id
  "type" VARCHAR(50) NOT NULL, -- 步骤类型：receive/retrieval/tool_call/prompt_build/llm_call/response
  "name" VARCHAR(100), -- 步骤名称
  "duration" INTEGER NOT NULL DEFAULT 0, -- 耗时（ms）
  "detail" JSON, -- 步骤明细
  "position" INTEGER NOT NULL DEFAULT 0, -- 步骤顺序
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_turn_trace_steps_trace_id" FOREIGN KEY ("trace_id") REFERENCES "turn_traces" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_turn_trace_steps_trace_id" ON "turn_trace_steps" ("trace_id");

-- conversation_annotations · 会话标注
CREATE TABLE IF NOT EXISTS "conversation_annotations" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "conversation_id" INTEGER NOT NULL, -- 所属会话ID → conversations.id
  "rating" INTEGER, -- 评分
  "tags" JSON, -- 标签列表
  "notes" TEXT, -- 备注
  "annotated_by" VARCHAR(100), -- 标注人
  "annotated_at" DATETIME, -- 标注时间
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_conversation_annotations_conversation_id" FOREIGN KEY ("conversation_id") REFERENCES "conversations" ("id") ON DELETE CASCADE
);
CREATE UNIQUE INDEX IF NOT EXISTS "uk_conversation_annotations_conversation_id" ON "conversation_annotations" ("conversation_id");

-- analytics_daily_stats · 每日总览统计
CREATE TABLE IF NOT EXISTS "analytics_daily_stats" (
  "stat_date" DATE NOT NULL, -- 统计日期（主键）
  "calls" INTEGER NOT NULL DEFAULT 0, -- 调用次数
  "input_tokens" INTEGER NOT NULL DEFAULT 0, -- 输入 Token
  "output_tokens" INTEGER NOT NULL DEFAULT 0, -- 输出 Token
  "cost" DECIMAL(12,4) NOT NULL DEFAULT 0, -- 费用
  "avg_latency_ms" INTEGER NOT NULL DEFAULT 0, -- 平均延迟（ms）
  "success_rate" DECIMAL(5,2) NOT NULL DEFAULT 0, -- 成功率 %
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  PRIMARY KEY ("stat_date")
);

-- analytics_agent_daily_stats · Agent 每日统计
CREATE TABLE IF NOT EXISTS "analytics_agent_daily_stats" (
  "stat_date" DATE NOT NULL, -- 统计日期
  "agent_id" INTEGER NOT NULL, -- Agent ID → agents.id
  "calls" INTEGER NOT NULL DEFAULT 0, -- 调用次数
  "tokens" INTEGER NOT NULL DEFAULT 0, -- Token
  "cost" DECIMAL(12,4) NOT NULL DEFAULT 0, -- 费用
  "success_rate" DECIMAL(5,2) NOT NULL DEFAULT 0, -- 成功率 %
  "avg_latency_ms" INTEGER NOT NULL DEFAULT 0, -- 平均延迟（ms）
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  PRIMARY KEY ("stat_date", "agent_id"),
  CONSTRAINT "fk_analytics_agent_daily_stats_agent_id" FOREIGN KEY ("agent_id") REFERENCES "agents" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_analytics_agent_daily_stats_agent_id" ON "analytics_agent_daily_stats" ("agent_id");

-- analytics_model_daily_stats · 模型每日统计
CREATE TABLE IF NOT EXISTS "analytics_model_daily_stats" (
  "stat_date" DATE NOT NULL, -- 统计日期
  "model_id" INTEGER NOT NULL, -- 模型 ID → models.id
  "calls" INTEGER NOT NULL DEFAULT 0, -- 调用次数
  "input_tokens" INTEGER NOT NULL DEFAULT 0, -- 输入 Token
  "output_tokens" INTEGER NOT NULL DEFAULT 0, -- 输出 Token
  "cost" DECIMAL(12,4) NOT NULL DEFAULT 0, -- 费用
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  PRIMARY KEY ("stat_date", "model_id"),
  CONSTRAINT "fk_analytics_model_daily_stats_model_id" FOREIGN KEY ("model_id") REFERENCES "models" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_analytics_model_daily_stats_model_id" ON "analytics_model_daily_stats" ("model_id");

-- analytics_evaluation_summaries · 评估每日汇总
CREATE TABLE IF NOT EXISTS "analytics_evaluation_summaries" (
  "stat_date" DATE NOT NULL, -- 统计日期（主键）
  "avg_satisfaction" DECIMAL(5,2) NOT NULL DEFAULT 0, -- 平均满意度
  "annotation_coverage" DECIMAL(5,2) NOT NULL DEFAULT 0, -- 标注覆盖率 %
  "needs_optimization" INTEGER NOT NULL DEFAULT 0, -- 待优化数量
  "avg_rating" DECIMAL(5,2) NOT NULL DEFAULT 0, -- 平均评分
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  PRIMARY KEY ("stat_date")
);

-- api_keys · API 密钥
CREATE TABLE IF NOT EXISTS "api_keys" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "name" VARCHAR(100) NOT NULL, -- 密钥名称
  "key_prefix" VARCHAR(32) NOT NULL, -- 密钥前缀/标识（明文仅创建时返回一次）
  "key_hash" VARCHAR(255) NOT NULL, -- 密钥哈希
  "permissions" VARCHAR(50) NOT NULL DEFAULT 'readonly', -- 权限范围：all/readonly/agent_only
  "status" VARCHAR(20) NOT NULL DEFAULT 'active', -- 状态：active/disabled/expired
  "rate_limit" INTEGER NOT NULL DEFAULT 60, -- 速率限制（次/分钟）
  "call_count" INTEGER NOT NULL DEFAULT 0, -- 调用次数
  "last_used_at" DATETIME, -- 最后使用时间
  "created_by" INTEGER, -- 创建人 → users.id
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_api_keys_created_by" FOREIGN KEY ("created_by") REFERENCES "users" ("id") ON DELETE SET NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS "uk_api_keys_key_prefix" ON "api_keys" ("key_prefix");
CREATE UNIQUE INDEX IF NOT EXISTS "uk_api_keys_key_hash" ON "api_keys" ("key_hash");
CREATE INDEX IF NOT EXISTS "ix_api_keys_created_by" ON "api_keys" ("created_by");

-- audit_logs · 审计日志
CREATE TABLE IF NOT EXISTS "audit_logs" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "user_id" INTEGER, -- 操作人 → users.id
  "username" VARCHAR(100), -- 操作人用户名
  "action" VARCHAR(50) NOT NULL, -- 动作：create/update/delete/publish/login/logout/config/upload
  "module" VARCHAR(50) NOT NULL, -- 模块：agent/model/prompt/knowledge/tool/system/user
  "target_id" VARCHAR(100), -- 目标ID
  "target_name" VARCHAR(255), -- 目标名称
  "detail" TEXT, -- 详情
  "ip_address" VARCHAR(64), -- IP 地址
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 操作时间
  CONSTRAINT "fk_audit_logs_user_id" FOREIGN KEY ("user_id") REFERENCES "users" ("id") ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS "ix_audit_logs_user_id" ON "audit_logs" ("user_id");
CREATE INDEX IF NOT EXISTS "ix_audit_logs_created_at" ON "audit_logs" ("created_at");

-- alert_rules · 告警规则
CREATE TABLE IF NOT EXISTS "alert_rules" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "name" VARCHAR(100) NOT NULL, -- 规则名称
  "description" VARCHAR(500), -- 规则描述
  "metric" VARCHAR(100) NOT NULL, -- 指标
  "operator" VARCHAR(10) NOT NULL, -- 比较符：gt/lt/eq/gte/lte
  "threshold" DECIMAL(12,4) NOT NULL, -- 阈值
  "duration" INTEGER NOT NULL DEFAULT 0, -- 持续时长（秒）
  "status" VARCHAR(20) NOT NULL DEFAULT 'enabled', -- 状态：enabled/disabled
  "created_by" VARCHAR(100), -- 创建人
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP -- 更新时间
);

-- system_alerts · 系统告警
CREATE TABLE IF NOT EXISTS "system_alerts" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "rule_id" INTEGER, -- 规则ID → alert_rules.id
  "rule_name" VARCHAR(100), -- 规则名称
  "title" VARCHAR(200), -- 告警标题
  "level" VARCHAR(20) NOT NULL DEFAULT 'warning', -- 级别：info/warning/error/critical
  "message" TEXT NOT NULL, -- 告警内容
  "triggered_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 触发时间
  "status" VARCHAR(20) NOT NULL DEFAULT 'active', -- 状态：active/acknowledged/resolved
  "acknowledged_by" VARCHAR(100), -- 确认人
  "acknowledged_at" DATETIME, -- 确认时间
  "resolved_at" DATETIME, -- 解决时间
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_system_alerts_rule_id" FOREIGN KEY ("rule_id") REFERENCES "alert_rules" ("id") ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS "ix_system_alerts_rule_id" ON "system_alerts" ("rule_id");
CREATE INDEX IF NOT EXISTS "ix_system_alerts_status" ON "system_alerts" ("status");

-- system_settings · 系统配置
CREATE TABLE IF NOT EXISTS "system_settings" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "system_name" VARCHAR(100) NOT NULL, -- 系统名称
  "system_description" VARCHAR(500), -- 系统描述
  "default_language" VARCHAR(20) NOT NULL DEFAULT 'zh-CN', -- 默认语言
  "default_model_id" INTEGER, -- 默认模型ID → models.id
  "default_temperature" DECIMAL(3,2) NOT NULL DEFAULT 0.70, -- 默认温度
  "default_max_tokens" INTEGER NOT NULL DEFAULT 2048, -- 默认最大 Tokens
  "smtp_server" VARCHAR(255), -- SMTP 服务器
  "smtp_port" INTEGER, -- SMTP 端口
  "sender_email" VARCHAR(255), -- 发件邮箱
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_system_settings_default_model_id" FOREIGN KEY ("default_model_id") REFERENCES "models" ("id") ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS "ix_system_settings_default_model_id" ON "system_settings" ("default_model_id");

-- assistant_sessions · 助手会话
CREATE TABLE IF NOT EXISTS "assistant_sessions" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "user_id" INTEGER NOT NULL, -- 所属用户ID → users.id
  "title" VARCHAR(200), -- 会话标题
  "model_id" INTEGER, -- 使用模型ID → models.id
  "knowledge_base_id" INTEGER, -- 绑定知识库ID → knowledge_bases.id
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_assistant_sessions_user_id" FOREIGN KEY ("user_id") REFERENCES "users" ("id") ON DELETE CASCADE,
  CONSTRAINT "fk_assistant_sessions_model_id" FOREIGN KEY ("model_id") REFERENCES "models" ("id") ON DELETE SET NULL,
  CONSTRAINT "fk_assistant_sessions_knowledge_base_id" FOREIGN KEY ("knowledge_base_id") REFERENCES "knowledge_bases" ("id") ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS "ix_assistant_sessions_user_id" ON "assistant_sessions" ("user_id");
CREATE INDEX IF NOT EXISTS "ix_assistant_sessions_model_id" ON "assistant_sessions" ("model_id");
CREATE INDEX IF NOT EXISTS "ix_assistant_sessions_knowledge_base_id" ON "assistant_sessions" ("knowledge_base_id");

-- assistant_messages · 助手消息
CREATE TABLE IF NOT EXISTS "assistant_messages" (
    "id" INTEGER PRIMARY KEY AUTOINCREMENT,
  "session_id" INTEGER NOT NULL, -- 所属会话ID → assistant_sessions.id
  "role" VARCHAR(20) NOT NULL, -- 角色：user/assistant/system
  "content" TEXT NOT NULL, -- 消息内容
  "input_tokens" INTEGER, -- 输入 Token
  "output_tokens" INTEGER, -- 输出 Token
  "duration_ms" INTEGER, -- 耗时（ms）
  "created_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 创建时间
  "updated_at" DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, -- 更新时间
  CONSTRAINT "fk_assistant_messages_session_id" FOREIGN KEY ("session_id") REFERENCES "assistant_sessions" ("id") ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS "ix_assistant_messages_session_id" ON "assistant_messages" ("session_id");

-- ============================================================
-- updated_at 触发器（SQLite 无 ON UPDATE CURRENT_TIMESTAMP）
-- ============================================================

CREATE TRIGGER IF NOT EXISTS "trg_users_updated_at"
AFTER UPDATE ON "users"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "users" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_roles_updated_at"
AFTER UPDATE ON "roles"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "roles" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_permissions_updated_at"
AFTER UPDATE ON "permissions"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "permissions" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_model_providers_updated_at"
AFTER UPDATE ON "model_providers"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "model_providers" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_models_updated_at"
AFTER UPDATE ON "models"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "models" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_prompts_updated_at"
AFTER UPDATE ON "prompts"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "prompts" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_prompt_versions_updated_at"
AFTER UPDATE ON "prompt_versions"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "prompt_versions" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_knowledge_bases_updated_at"
AFTER UPDATE ON "knowledge_bases"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "knowledge_bases" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_documents_updated_at"
AFTER UPDATE ON "documents"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "documents" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_segments_updated_at"
AFTER UPDATE ON "segments"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "segments" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_tools_updated_at"
AFTER UPDATE ON "tools"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "tools" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_agents_updated_at"
AFTER UPDATE ON "agents"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "agents" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_agent_versions_updated_at"
AFTER UPDATE ON "agent_versions"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "agent_versions" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_conversations_updated_at"
AFTER UPDATE ON "conversations"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "conversations" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_conversation_turns_updated_at"
AFTER UPDATE ON "conversation_turns"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "conversation_turns" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_turn_traces_updated_at"
AFTER UPDATE ON "turn_traces"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "turn_traces" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_turn_trace_steps_updated_at"
AFTER UPDATE ON "turn_trace_steps"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "turn_trace_steps" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_conversation_annotations_updated_at"
AFTER UPDATE ON "conversation_annotations"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "conversation_annotations" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_analytics_daily_stats_updated_at"
AFTER UPDATE ON "analytics_daily_stats"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "analytics_daily_stats" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_analytics_agent_daily_stats_updated_at"
AFTER UPDATE ON "analytics_agent_daily_stats"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "analytics_agent_daily_stats" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_analytics_model_daily_stats_updated_at"
AFTER UPDATE ON "analytics_model_daily_stats"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "analytics_model_daily_stats" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_analytics_evaluation_summaries_updated_at"
AFTER UPDATE ON "analytics_evaluation_summaries"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "analytics_evaluation_summaries" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_api_keys_updated_at"
AFTER UPDATE ON "api_keys"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "api_keys" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_alert_rules_updated_at"
AFTER UPDATE ON "alert_rules"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "alert_rules" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_system_alerts_updated_at"
AFTER UPDATE ON "system_alerts"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "system_alerts" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_system_settings_updated_at"
AFTER UPDATE ON "system_settings"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "system_settings" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_assistant_sessions_updated_at"
AFTER UPDATE ON "assistant_sessions"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "assistant_sessions" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;

CREATE TRIGGER IF NOT EXISTS "trg_assistant_messages_updated_at"
AFTER UPDATE ON "assistant_messages"
FOR EACH ROW
WHEN NEW."updated_at" = OLD."updated_at"
BEGIN
  UPDATE "assistant_messages" SET "updated_at" = CURRENT_TIMESTAMP WHERE rowid = OLD.rowid;
END;
