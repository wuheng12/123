-- =============================================================
-- 辰光 Agent Platform · 关系型数据库建库脚本（MySQL 8.0+）
-- 文件：docs/design/db/script.sql
-- 生成日期：2026-12-18
-- 依据：docs/prd/PROJECT_SPEC_V3.md、docs/design/plans/**/*.md
-- 目标库：MySQL 8.0+（InnoDB / utf8mb4 / utf8mb4_unicode_ci）
-- 本地开发：请使用同目录 script_sqlite.sql（SQLite 3）
-- 执行方式：mysql -uroot -p --default-character-set=utf8mb4 < script.sql
--           然后执行 init_data.sql 写入初始化数据
-- 说明：
--   第一部分：一期核心库（15 张表，与现有 ORM 模型/迁移基线一致）
--   第二部分：后续迭代规划表（16 张表，PRD V3 O-4/O-5 及 plans 草案；
--             一期上线可只执行第一部分，规划表随对应模块立项启用）
--   说明：alembic_version 由 Alembic 管理，不包含在本脚本中。
-- =============================================================

SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS `chenguang`
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
USE `chenguang`;

-- ============================================================
-- 第一部分：一期核心库（15 张表）
-- ============================================================

-- users · 用户
CREATE TABLE IF NOT EXISTS `users` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `username` VARCHAR(50) NOT NULL COMMENT '用户名（唯一索引）',
  `email` VARCHAR(100) NOT NULL COMMENT '邮箱（唯一索引）',
  `hashed_password` VARCHAR(255) NOT NULL COMMENT 'bcrypt 密码哈希',
  `is_active` TINYINT(1) NOT NULL DEFAULT 1 COMMENT '是否启用',
  `is_superuser` TINYINT(1) NOT NULL DEFAULT 0 COMMENT '是否为超级管理员',
  `last_login` DATETIME NULL COMMENT '最后登录时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `ix_users_username` (`username`),
  UNIQUE KEY `ix_users_email` (`email`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='用户表';

-- roles · 角色
CREATE TABLE IF NOT EXISTS `roles` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `code` VARCHAR(100) NOT NULL COMMENT '角色编码',
  `name` VARCHAR(100) NOT NULL COMMENT '角色名称',
  `description` VARCHAR(200) NULL COMMENT '角色描述',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_roles_code` (`code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='角色表';

-- permissions · 权限
CREATE TABLE IF NOT EXISTS `permissions` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `code` VARCHAR(100) NOT NULL COMMENT '权限编码（模块:动作 / 模块:*）',
  `name` VARCHAR(100) NOT NULL COMMENT '权限名称',
  `description` VARCHAR(200) NULL COMMENT '权限描述',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_permissions_code` (`code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='权限表';

-- user_roles · 用户角色关联
CREATE TABLE IF NOT EXISTS `user_roles` (
  `user_id` BIGINT NOT NULL COMMENT '用户ID → users.id',
  `role_id` BIGINT NOT NULL COMMENT '角色ID → roles.id',
  PRIMARY KEY (`user_id`, `role_id`),
  KEY `ix_user_roles_role_id` (`role_id`),
  CONSTRAINT `fk_user_roles_user_id` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_user_roles_role_id` FOREIGN KEY (`role_id`) REFERENCES `roles` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='用户-角色关联表（M:N）';

-- role_permissions · 角色权限关联
CREATE TABLE IF NOT EXISTS `role_permissions` (
  `role_id` BIGINT NOT NULL COMMENT '角色ID → roles.id',
  `permission_id` BIGINT NOT NULL COMMENT '权限ID → permissions.id',
  PRIMARY KEY (`role_id`, `permission_id`),
  KEY `ix_role_permissions_permission_id` (`permission_id`),
  CONSTRAINT `fk_role_permissions_role_id` FOREIGN KEY (`role_id`) REFERENCES `roles` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_role_permissions_permission_id` FOREIGN KEY (`permission_id`) REFERENCES `permissions` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='角色-权限关联表（M:N）';

-- model_providers · 模型供应商
CREATE TABLE IF NOT EXISTS `model_providers` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `name` VARCHAR(100) NOT NULL COMMENT '供应商名称',
  `type` VARCHAR(50) NOT NULL COMMENT '供应商类型: openai/anthropic/aliyun/azure/local/custom',
  `status` VARCHAR(50) NOT NULL DEFAULT 'disconnected' COMMENT '连接状态: connected/disconnected/error',
  `endpoint` VARCHAR(500) NOT NULL COMMENT 'API 端点地址',
  `api_key` TEXT NULL COMMENT 'API 密钥（建议应用层加密存储）',
  `description` VARCHAR(500) NULL COMMENT '供应商描述',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='模型供应商表';

-- models · 模型
CREATE TABLE IF NOT EXISTS `models` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `name` VARCHAR(100) NOT NULL COMMENT '模型显示名称',
  `model_id` VARCHAR(100) NOT NULL COMMENT '模型标识符，如 gpt-4o',
  `provider_id` BIGINT NOT NULL COMMENT '所属供应商ID → model_providers.id',
  `capabilities` VARCHAR(500) NULL COMMENT '能力标签，逗号分隔: function_call,vision,streaming',
  `context_length` INT NOT NULL DEFAULT 4096 COMMENT '上下文窗口大小',
  `status` VARCHAR(50) NOT NULL DEFAULT 'available' COMMENT '状态: available/unavailable/rate_limited',
  `input_price` DECIMAL(10,6) NOT NULL DEFAULT 0 COMMENT '输入价格（每 1K tokens）',
  `output_price` DECIMAL(10,6) NOT NULL DEFAULT 0 COMMENT '输出价格（每 1K tokens）',
  `currency` VARCHAR(10) NOT NULL DEFAULT 'USD' COMMENT '货币单位',
  `is_default` TINYINT(1) NOT NULL DEFAULT 0 COMMENT '是否为默认模型',
  `description` TEXT NULL COMMENT '模型描述',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_models_model_id` (`model_id`),
  KEY `ix_models_provider_id` (`provider_id`),
  CONSTRAINT `fk_models_provider_id` FOREIGN KEY (`provider_id`) REFERENCES `model_providers` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='大语言模型表';

-- prompts · Prompt
CREATE TABLE IF NOT EXISTS `prompts` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `name` VARCHAR(200) NOT NULL COMMENT 'Prompt 名称',
  `description` VARCHAR(500) NULL COMMENT '描述',
  `category` VARCHAR(50) NOT NULL DEFAULT 'general' COMMENT '分类',
  `tags` JSON NULL COMMENT '标签列表，JSON 数组',
  `content` TEXT NOT NULL COMMENT 'Prompt 正文内容',
  `variables` JSON NULL COMMENT '变量定义，JSON 数组',
  `version` VARCHAR(50) NOT NULL DEFAULT 'v0.1' COMMENT '当前版本号',
  `status` VARCHAR(50) NOT NULL DEFAULT 'draft' COMMENT '状态: draft/published',
  `created_by` VARCHAR(100) NULL COMMENT '创建者',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_prompts_category` (`category`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Prompt 模板表';

-- prompt_versions · Prompt 版本
CREATE TABLE IF NOT EXISTS `prompt_versions` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `prompt_id` BIGINT NOT NULL COMMENT '所属 Prompt ID → prompts.id',
  `version` VARCHAR(50) NOT NULL COMMENT '版本号',
  `content` TEXT NOT NULL COMMENT '该版本的内容快照',
  `changelog` VARCHAR(500) NULL COMMENT '变更说明',
  `is_current` TINYINT(1) NOT NULL DEFAULT 0 COMMENT '是否为当前版本',
  `published_by` VARCHAR(100) NULL COMMENT '发布者',
  `published_at` DATETIME NULL COMMENT '发布时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_prompt_versions_prompt_id` (`prompt_id`),
  CONSTRAINT `fk_prompt_versions_prompt_id` FOREIGN KEY (`prompt_id`) REFERENCES `prompts` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Prompt 版本快照表';

-- knowledge_bases · 知识库
CREATE TABLE IF NOT EXISTS `knowledge_bases` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `name` VARCHAR(200) NOT NULL COMMENT '知识库名称',
  `description` VARCHAR(500) NULL COMMENT '描述',
  `status` VARCHAR(50) NOT NULL DEFAULT 'empty' COMMENT '状态: ready/indexing/error/empty',
  `document_count` INT NOT NULL DEFAULT 0 COMMENT '文档数量',
  `segment_count` INT NOT NULL DEFAULT 0 COMMENT '分段数量',
  `embedding_model` VARCHAR(100) NOT NULL DEFAULT 'text-embedding-ada-002' COMMENT '向量化模型',
  `chunk_method` VARCHAR(20) NOT NULL DEFAULT 'fixed' COMMENT '分段方式: fixed/sentence/paragraph',
  `chunk_size` INT NOT NULL DEFAULT 500 COMMENT '分段大小（tokens）',
  `chunk_overlap` INT NOT NULL DEFAULT 50 COMMENT '重叠大小（tokens）',
  `retrieval_strategy` VARCHAR(20) NOT NULL DEFAULT 'hybrid' COMMENT '检索策略: vector/fulltext/hybrid',
  `top_k` INT NOT NULL DEFAULT 5 COMMENT '返回结果数',
  `similarity_threshold` FLOAT NOT NULL DEFAULT 0.7 COMMENT '相似度阈值',
  `created_by` VARCHAR(100) NULL COMMENT '创建者',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='知识库表';

-- documents · 文档
CREATE TABLE IF NOT EXISTS `documents` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `knowledge_base_id` BIGINT NOT NULL COMMENT '所属知识库ID → knowledge_bases.id',
  `file_name` VARCHAR(500) NOT NULL COMMENT '文件名',
  `file_type` VARCHAR(50) NOT NULL COMMENT '文件类型: pdf/docx/md/txt/html/csv',
  `file_size` VARCHAR(50) NULL COMMENT '文件大小',
  `minio_path` VARCHAR(1000) NULL COMMENT 'MinIO 存储路径',
  `status` VARCHAR(50) NOT NULL DEFAULT 'pending' COMMENT '处理状态: pending/processing/completed/failed',
  `segment_count` INT NOT NULL DEFAULT 0 COMMENT '分段数量',
  `word_count` INT NOT NULL DEFAULT 0 COMMENT '字数',
  `error_message` TEXT NULL COMMENT '错误信息',
  `uploaded_by` VARCHAR(100) NULL COMMENT '上传者',
  `processed_at` DATETIME NULL COMMENT '处理完成时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_documents_knowledge_base_id` (`knowledge_base_id`),
  KEY `ix_documents_status` (`status`),
  CONSTRAINT `fk_documents_knowledge_base_id` FOREIGN KEY (`knowledge_base_id`) REFERENCES `knowledge_bases` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='知识库文档表';

-- segments · 文档分段
CREATE TABLE IF NOT EXISTS `segments` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `knowledge_base_id` BIGINT NOT NULL COMMENT '所属知识库ID → knowledge_bases.id',
  `document_id` BIGINT NOT NULL COMMENT '所属文档ID → documents.id',
  `position` INT NOT NULL COMMENT '在文档中的位置序号',
  `content` TEXT NOT NULL COMMENT '分段内容',
  `word_count` INT NOT NULL DEFAULT 0 COMMENT '字数',
  `token_count` INT NOT NULL DEFAULT 0 COMMENT 'Token 数',
  `hit_count` INT NOT NULL DEFAULT 0 COMMENT '检索命中次数',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_segments_knowledge_base_id` (`knowledge_base_id`),
  KEY `ix_segments_document_id` (`document_id`),
  CONSTRAINT `fk_segments_knowledge_base_id` FOREIGN KEY (`knowledge_base_id`) REFERENCES `knowledge_bases` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_segments_document_id` FOREIGN KEY (`document_id`) REFERENCES `documents` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='文档分段表';

-- tools · 工具
CREATE TABLE IF NOT EXISTS `tools` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `name` VARCHAR(200) NOT NULL COMMENT '工具名称',
  `description` TEXT NULL COMMENT '工具描述',
  `type` VARCHAR(50) NOT NULL COMMENT '工具类型: builtin/http_api/custom_function',
  `status` VARCHAR(50) NOT NULL DEFAULT 'disabled' COMMENT '状态: enabled/disabled/error',
  `config` JSON NULL COMMENT '工具配置（因类型而异）',
  `function_definition` JSON NULL COMMENT 'Function Calling 定义（OpenAI 格式）',
  `call_count_7d` INT NOT NULL DEFAULT 0 COMMENT '近 7 天调用次数',
  `success_rate` DECIMAL(5,2) NOT NULL DEFAULT 0 COMMENT '成功率 %',
  `avg_latency` INT NOT NULL DEFAULT 0 COMMENT '平均延迟 ms',
  `created_by` VARCHAR(100) NULL COMMENT '创建者',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_tools_name` (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='工具表';

-- agents · Agent
CREATE TABLE IF NOT EXISTS `agents` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `name` VARCHAR(200) NOT NULL COMMENT 'Agent 名称',
  `description` TEXT NULL COMMENT '描述',
  `type` VARCHAR(50) NOT NULL COMMENT '类型: conversation/tool/analysis/creative/workflow',
  `status` VARCHAR(50) NOT NULL DEFAULT 'draft' COMMENT '状态: active/inactive/error/draft',
  `model_id` BIGINT NULL COMMENT '关联模型ID → models.id',
  `config` JSON NULL COMMENT 'Agent 完整配置（system_prompt/temperature/knowledge_base/tools 等）',
  `success_rate` DECIMAL(5,2) NOT NULL DEFAULT 0 COMMENT '成功率 %',
  `call_count_7d` INT NOT NULL DEFAULT 0 COMMENT '近 7 天调用次数',
  `version` VARCHAR(50) NOT NULL DEFAULT 'v0.1' COMMENT '当前版本号',
  `created_by` VARCHAR(100) NULL COMMENT '创建者',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_agents_model_id` (`model_id`),
  CONSTRAINT `fk_agents_model_id` FOREIGN KEY (`model_id`) REFERENCES `models` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Agent 表';

-- agent_versions · Agent 版本
CREATE TABLE IF NOT EXISTS `agent_versions` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `agent_id` BIGINT NOT NULL COMMENT '所属 Agent ID → agents.id',
  `version` VARCHAR(50) NOT NULL COMMENT '版本号',
  `config` JSON NULL COMMENT '该版本的配置快照',
  `changelog` VARCHAR(500) NULL COMMENT '变更说明',
  `is_current` TINYINT(1) NOT NULL DEFAULT 0 COMMENT '是否为当前版本',
  `published_by` VARCHAR(100) NULL COMMENT '发布者',
  `published_at` DATETIME NULL COMMENT '发布时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_agent_versions_agent_id` (`agent_id`),
  CONSTRAINT `fk_agent_versions_agent_id` FOREIGN KEY (`agent_id`) REFERENCES `agents` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Agent 版本快照表';

-- ============================================================
-- 第二部分：后续迭代规划表（16 张表，PRD O-4/O-5 草案）
-- ============================================================

-- conversations · 对话会话
CREATE TABLE IF NOT EXISTS `conversations` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `agent_id` BIGINT NULL COMMENT 'Agent ID → agents.id（删除 Agent 时置空，保留日志）',
  `user_id` BIGINT NULL COMMENT '用户ID → users.id（删除用户时置空，保留日志）',
  `status` VARCHAR(20) NOT NULL DEFAULT 'active' COMMENT '状态：active/completed/error',
  `turn_count` INT NOT NULL DEFAULT 0 COMMENT '轮次数',
  `total_tokens` BIGINT NOT NULL DEFAULT 0 COMMENT '总 Token',
  `total_cost` DECIMAL(12,4) NOT NULL DEFAULT 0 COMMENT '总费用',
  `total_duration` INT NOT NULL DEFAULT 0 COMMENT '总耗时（ms）',
  `satisfaction` VARCHAR(20) NULL COMMENT '满意度：positive/negative/空',
  `started_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '开始时间',
  `ended_at` DATETIME NULL COMMENT '结束时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_conversations_agent_id` (`agent_id`),
  KEY `ix_conversations_user_id` (`user_id`),
  KEY `ix_conversations_started_at` (`started_at`),
  CONSTRAINT `fk_conversations_agent_id` FOREIGN KEY (`agent_id`) REFERENCES `agents` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_conversations_user_id` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='对话会话表（PRD O-5 规划）';

-- conversation_turns · 对话轮次
CREATE TABLE IF NOT EXISTS `conversation_turns` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `conversation_id` BIGINT NOT NULL COMMENT '所属会话ID → conversations.id',
  `role` VARCHAR(20) NOT NULL COMMENT '角色：user/assistant',
  `content` TEXT NOT NULL COMMENT '消息内容',
  `timestamp` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '消息时间',
  `position` INT NOT NULL DEFAULT 0 COMMENT '轮次序号',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_conversation_turns_conversation_id` (`conversation_id`),
  CONSTRAINT `fk_conversation_turns_conversation_id` FOREIGN KEY (`conversation_id`) REFERENCES `conversations` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='对话轮次表（PRD O-5 规划）';

-- turn_traces · 轮次链路
CREATE TABLE IF NOT EXISTS `turn_traces` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `turn_id` BIGINT NOT NULL COMMENT '所属轮次ID → conversation_turns.id',
  `input_tokens` INT NOT NULL DEFAULT 0 COMMENT '输入 Token',
  `output_tokens` INT NOT NULL DEFAULT 0 COMMENT '输出 Token',
  `total_duration` INT NOT NULL DEFAULT 0 COMMENT '总耗时（ms）',
  `model` VARCHAR(100) NULL COMMENT '模型标识',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_turn_traces_turn_id` (`turn_id`),
  CONSTRAINT `fk_turn_traces_turn_id` FOREIGN KEY (`turn_id`) REFERENCES `conversation_turns` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='助手轮次链路追踪表（PRD O-5 规划）';

-- turn_trace_steps · 链路步骤
CREATE TABLE IF NOT EXISTS `turn_trace_steps` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `trace_id` BIGINT NOT NULL COMMENT '所属链路ID → turn_traces.id',
  `type` VARCHAR(50) NOT NULL COMMENT '步骤类型：receive/retrieval/tool_call/prompt_build/llm_call/response',
  `name` VARCHAR(100) NULL COMMENT '步骤名称',
  `duration` INT NOT NULL DEFAULT 0 COMMENT '耗时（ms）',
  `detail` JSON NULL COMMENT '步骤明细',
  `position` INT NOT NULL DEFAULT 0 COMMENT '步骤顺序',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_turn_trace_steps_trace_id` (`trace_id`),
  CONSTRAINT `fk_turn_trace_steps_trace_id` FOREIGN KEY (`trace_id`) REFERENCES `turn_traces` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='链路追踪步骤表（PRD O-5 规划）';

-- conversation_annotations · 会话标注
CREATE TABLE IF NOT EXISTS `conversation_annotations` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `conversation_id` BIGINT NOT NULL COMMENT '所属会话ID → conversations.id',
  `rating` INT NULL COMMENT '评分',
  `tags` JSON NULL COMMENT '标签列表',
  `notes` TEXT NULL COMMENT '备注',
  `annotated_by` VARCHAR(100) NULL COMMENT '标注人',
  `annotated_at` DATETIME NULL COMMENT '标注时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_conversation_annotations_conversation_id` (`conversation_id`),
  CONSTRAINT `fk_conversation_annotations_conversation_id` FOREIGN KEY (`conversation_id`) REFERENCES `conversations` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='会话标注表（PRD O-5 规划）';

-- analytics_daily_stats · 每日总览统计
CREATE TABLE IF NOT EXISTS `analytics_daily_stats` (
  `stat_date` DATE NOT NULL COMMENT '统计日期（主键）',
  `calls` INT NOT NULL DEFAULT 0 COMMENT '调用次数',
  `input_tokens` BIGINT NOT NULL DEFAULT 0 COMMENT '输入 Token',
  `output_tokens` BIGINT NOT NULL DEFAULT 0 COMMENT '输出 Token',
  `cost` DECIMAL(12,4) NOT NULL DEFAULT 0 COMMENT '费用',
  `avg_latency_ms` INT NOT NULL DEFAULT 0 COMMENT '平均延迟（ms）',
  `success_rate` DECIMAL(5,2) NOT NULL DEFAULT 0 COMMENT '成功率 %',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`stat_date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='每日总览统计表（合并 dashboard.metric_daily_stats 与 analytics.analytics_daily_stats）';

-- analytics_agent_daily_stats · Agent 每日统计
CREATE TABLE IF NOT EXISTS `analytics_agent_daily_stats` (
  `stat_date` DATE NOT NULL COMMENT '统计日期',
  `agent_id` BIGINT NOT NULL COMMENT 'Agent ID → agents.id',
  `calls` INT NOT NULL DEFAULT 0 COMMENT '调用次数',
  `tokens` BIGINT NOT NULL DEFAULT 0 COMMENT 'Token',
  `cost` DECIMAL(12,4) NOT NULL DEFAULT 0 COMMENT '费用',
  `success_rate` DECIMAL(5,2) NOT NULL DEFAULT 0 COMMENT '成功率 %',
  `avg_latency_ms` INT NOT NULL DEFAULT 0 COMMENT '平均延迟（ms）',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`stat_date`, `agent_id`),
  KEY `ix_analytics_agent_daily_stats_agent_id` (`agent_id`),
  CONSTRAINT `fk_analytics_agent_daily_stats_agent_id` FOREIGN KEY (`agent_id`) REFERENCES `agents` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='Agent 维度每日统计表（PRD O-5 规划）';

-- analytics_model_daily_stats · 模型每日统计
CREATE TABLE IF NOT EXISTS `analytics_model_daily_stats` (
  `stat_date` DATE NOT NULL COMMENT '统计日期',
  `model_id` BIGINT NOT NULL COMMENT '模型 ID → models.id',
  `calls` INT NOT NULL DEFAULT 0 COMMENT '调用次数',
  `input_tokens` BIGINT NOT NULL DEFAULT 0 COMMENT '输入 Token',
  `output_tokens` BIGINT NOT NULL DEFAULT 0 COMMENT '输出 Token',
  `cost` DECIMAL(12,4) NOT NULL DEFAULT 0 COMMENT '费用',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`stat_date`, `model_id`),
  KEY `ix_analytics_model_daily_stats_model_id` (`model_id`),
  CONSTRAINT `fk_analytics_model_daily_stats_model_id` FOREIGN KEY (`model_id`) REFERENCES `models` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='模型维度每日统计表（PRD O-5 规划）';

-- analytics_evaluation_summaries · 评估每日汇总
CREATE TABLE IF NOT EXISTS `analytics_evaluation_summaries` (
  `stat_date` DATE NOT NULL COMMENT '统计日期（主键）',
  `avg_satisfaction` DECIMAL(5,2) NOT NULL DEFAULT 0 COMMENT '平均满意度',
  `annotation_coverage` DECIMAL(5,2) NOT NULL DEFAULT 0 COMMENT '标注覆盖率 %',
  `needs_optimization` INT NOT NULL DEFAULT 0 COMMENT '待优化数量',
  `avg_rating` DECIMAL(5,2) NOT NULL DEFAULT 0 COMMENT '平均评分',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`stat_date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='效果评估每日汇总表（PRD O-5 规划）';

-- api_keys · API 密钥
CREATE TABLE IF NOT EXISTS `api_keys` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `name` VARCHAR(100) NOT NULL COMMENT '密钥名称',
  `key_prefix` VARCHAR(32) NOT NULL COMMENT '密钥前缀/标识（明文仅创建时返回一次）',
  `key_hash` VARCHAR(255) NOT NULL COMMENT '密钥哈希',
  `permissions` VARCHAR(50) NOT NULL DEFAULT 'readonly' COMMENT '权限范围：all/readonly/agent_only',
  `status` VARCHAR(20) NOT NULL DEFAULT 'active' COMMENT '状态：active/disabled/expired',
  `rate_limit` INT NOT NULL DEFAULT 60 COMMENT '速率限制（次/分钟）',
  `call_count` BIGINT NOT NULL DEFAULT 0 COMMENT '调用次数',
  `last_used_at` DATETIME NULL COMMENT '最后使用时间',
  `created_by` BIGINT NULL COMMENT '创建人 → users.id',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_api_keys_key_prefix` (`key_prefix`),
  UNIQUE KEY `uk_api_keys_key_hash` (`key_hash`),
  KEY `ix_api_keys_created_by` (`created_by`),
  CONSTRAINT `fk_api_keys_created_by` FOREIGN KEY (`created_by`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='API 密钥表（PRD O-5 规划）';

-- audit_logs · 审计日志
CREATE TABLE IF NOT EXISTS `audit_logs` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `user_id` BIGINT NULL COMMENT '操作人 → users.id',
  `username` VARCHAR(100) NULL COMMENT '操作人用户名',
  `action` VARCHAR(50) NOT NULL COMMENT '动作：create/update/delete/publish/login/logout/config/upload',
  `module` VARCHAR(50) NOT NULL COMMENT '模块：agent/model/prompt/knowledge/tool/system/user',
  `target_id` VARCHAR(100) NULL COMMENT '目标ID',
  `target_name` VARCHAR(255) NULL COMMENT '目标名称',
  `detail` TEXT NULL COMMENT '详情',
  `ip_address` VARCHAR(64) NULL COMMENT 'IP 地址',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '操作时间',
  PRIMARY KEY (`id`),
  KEY `ix_audit_logs_user_id` (`user_id`),
  KEY `ix_audit_logs_created_at` (`created_at`),
  CONSTRAINT `fk_audit_logs_user_id` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='审计日志表（PRD O-5 规划，只追加）';

-- alert_rules · 告警规则
CREATE TABLE IF NOT EXISTS `alert_rules` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `name` VARCHAR(100) NOT NULL COMMENT '规则名称',
  `description` VARCHAR(500) NULL COMMENT '规则描述',
  `metric` VARCHAR(100) NOT NULL COMMENT '指标',
  `operator` VARCHAR(10) NOT NULL COMMENT '比较符：gt/lt/eq/gte/lte',
  `threshold` DECIMAL(12,4) NOT NULL COMMENT '阈值',
  `duration` INT NOT NULL DEFAULT 0 COMMENT '持续时长（秒）',
  `status` VARCHAR(20) NOT NULL DEFAULT 'enabled' COMMENT '状态：enabled/disabled',
  `created_by` VARCHAR(100) NULL COMMENT '创建人',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='告警规则表（PRD O-5 规划）';

-- system_alerts · 系统告警
CREATE TABLE IF NOT EXISTS `system_alerts` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `rule_id` BIGINT NULL COMMENT '规则ID → alert_rules.id',
  `rule_name` VARCHAR(100) NULL COMMENT '规则名称',
  `title` VARCHAR(200) NULL COMMENT '告警标题',
  `level` VARCHAR(20) NOT NULL DEFAULT 'warning' COMMENT '级别：info/warning/error/critical',
  `message` TEXT NOT NULL COMMENT '告警内容',
  `triggered_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '触发时间',
  `status` VARCHAR(20) NOT NULL DEFAULT 'active' COMMENT '状态：active/acknowledged/resolved',
  `acknowledged_by` VARCHAR(100) NULL COMMENT '确认人',
  `acknowledged_at` DATETIME NULL COMMENT '确认时间',
  `resolved_at` DATETIME NULL COMMENT '解决时间',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_system_alerts_rule_id` (`rule_id`),
  KEY `ix_system_alerts_status` (`status`),
  CONSTRAINT `fk_system_alerts_rule_id` FOREIGN KEY (`rule_id`) REFERENCES `alert_rules` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='系统告警事件表（合并 dashboard.alert_events 与 system.system_alerts）';

-- system_settings · 系统配置
CREATE TABLE IF NOT EXISTS `system_settings` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `system_name` VARCHAR(100) NOT NULL COMMENT '系统名称',
  `system_description` VARCHAR(500) NULL COMMENT '系统描述',
  `default_language` VARCHAR(20) NOT NULL DEFAULT 'zh-CN' COMMENT '默认语言',
  `default_model_id` BIGINT NULL COMMENT '默认模型ID → models.id',
  `default_temperature` DECIMAL(3,2) NOT NULL DEFAULT 0.70 COMMENT '默认温度',
  `default_max_tokens` INT NOT NULL DEFAULT 2048 COMMENT '默认最大 Tokens',
  `smtp_server` VARCHAR(255) NULL COMMENT 'SMTP 服务器',
  `smtp_port` INT NULL COMMENT 'SMTP 端口',
  `sender_email` VARCHAR(255) NULL COMMENT '发件邮箱',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_system_settings_default_model_id` (`default_model_id`),
  CONSTRAINT `fk_system_settings_default_model_id` FOREIGN KEY (`default_model_id`) REFERENCES `models` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='系统配置表（单行记录，约定 id=1）';

-- assistant_sessions · 助手会话
CREATE TABLE IF NOT EXISTS `assistant_sessions` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `user_id` BIGINT NOT NULL COMMENT '所属用户ID → users.id',
  `title` VARCHAR(200) NULL COMMENT '会话标题',
  `model_id` BIGINT NULL COMMENT '使用模型ID → models.id',
  `knowledge_base_id` BIGINT NULL COMMENT '绑定知识库ID → knowledge_bases.id',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_assistant_sessions_user_id` (`user_id`),
  KEY `ix_assistant_sessions_model_id` (`model_id`),
  KEY `ix_assistant_sessions_knowledge_base_id` (`knowledge_base_id`),
  CONSTRAINT `fk_assistant_sessions_user_id` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_assistant_sessions_model_id` FOREIGN KEY (`model_id`) REFERENCES `models` (`id`) ON DELETE SET NULL,
  CONSTRAINT `fk_assistant_sessions_knowledge_base_id` FOREIGN KEY (`knowledge_base_id`) REFERENCES `knowledge_bases` (`id`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='智能助手会话表（PRD O-4 规划）';

-- assistant_messages · 助手消息
CREATE TABLE IF NOT EXISTS `assistant_messages` (
  `id` BIGINT NOT NULL AUTO_INCREMENT COMMENT '主键（自增）',
  `session_id` BIGINT NOT NULL COMMENT '所属会话ID → assistant_sessions.id',
  `role` VARCHAR(20) NOT NULL COMMENT '角色：user/assistant/system',
  `content` TEXT NOT NULL COMMENT '消息内容',
  `input_tokens` INT NULL COMMENT '输入 Token',
  `output_tokens` INT NULL COMMENT '输出 Token',
  `duration_ms` INT NULL COMMENT '耗时（ms）',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `ix_assistant_messages_session_id` (`session_id`),
  CONSTRAINT `fk_assistant_messages_session_id` FOREIGN KEY (`session_id`) REFERENCES `assistant_sessions` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='智能助手消息表（PRD O-4 规划）';

-- ============================================================
-- 脚本结束
-- ============================================================
