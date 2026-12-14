variable "floci_endpoint" {
  type    = string
  default = "http://localhost:4566"
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "name_prefix" {
  type    = string
  default = "local-bedrock"
}

# Floci 的模型目錄還沒有 Sonnet 5.5（見 README「已知限制」），
# 所以應用程式推論設定檔先從 Sonnet 4.6 的系統設定檔複製。
# 搭配 Floci 的 CLI_ARGS=claude,--model,sonnet，實際回答一律由 Claude Code 的 sonnet 產生。
# CLI=codex 時也一樣從這裡複製：Floci 的模型目錄沒有 OpenAI 系統設定檔。
# 所以用設定檔 ARN 呼叫時仍送 Anthropic Messages body，只是回答改由 Codex 產生。
variable "source_inference_profile_id" {
  type    = string
  default = "us.anthropic.claude-sonnet-4-6"
}
