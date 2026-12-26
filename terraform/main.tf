# 以下資源都已在本機 Floci 上實際 apply、第二次 plan 無差異、destroy 成功。

data "aws_caller_identity" "current" {}

data "aws_bedrock_inference_profile" "source" {
  inference_profile_id = var.source_inference_profile_id
}

# 應用程式推論設定檔：程式用它的 ARN 當 modelId，跟正式環境的寫法一樣。
resource "aws_bedrock_inference_profile" "app" {
  name        = "${var.name_prefix}-app"
  description = "Local development profile for the demo app"

  model_source {
    copy_from = data.aws_bedrock_inference_profile.source.inference_profile_arn
  }

  tags = {
    env = "local"
  }
}

# 正式環境開 invocation logging 會用到的 log group。
# 注意：aws_bedrock_model_invocation_logging_configuration 目前 Floci 不支援，這裡只建 log group。
resource "aws_cloudwatch_log_group" "invocations" {
  name              = "/bedrock/${var.name_prefix}/invocations"
  retention_in_days = 7
}

# 應用程式角色與最小權限政策，結構與正式環境相同。
# Floci 會儲存這些 IAM 資源，但本機呼叫 Bedrock Runtime 時不會拿它們來檢查權限。
data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "app" {
  name               = "${var.name_prefix}-app"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

data "aws_iam_policy_document" "invoke" {
  statement {
    sid       = "InvokeThroughProfile"
    actions   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
    resources = [aws_bedrock_inference_profile.app.arn]
  }

  statement {
    sid       = "UnderlyingModelsOnlyViaProfile"
    actions   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
    resources = aws_bedrock_inference_profile.app.models[*].model_arn

    condition {
      test     = "StringEquals"
      variable = "bedrock:InferenceProfileArn"
      values   = [aws_bedrock_inference_profile.app.arn]
    }
  }
}

resource "aws_iam_policy" "invoke" {
  name   = "${var.name_prefix}-invoke"
  policy = data.aws_iam_policy_document.invoke.json
}

resource "aws_iam_role_policy_attachment" "invoke" {
  role       = aws_iam_role.app.name
  policy_arn = aws_iam_policy.invoke.arn
}

# Guardrail：Floci 在推論時套用的三種政策（自訂字詞、regex、格式可檢查的 PII）都放一個。
# denied_topics 預設是空的；加了主題後，Floci 要開語意檢查才會判斷（見 demo-runbook.md 第 5 節）。
resource "aws_bedrock_guardrail" "demo" {
  name                      = "${var.name_prefix}-guardrail"
  description               = "Local development guardrail for the demo app"
  blocked_input_messaging   = "Sorry, I can't help with that request."
  blocked_outputs_messaging = "Sorry, the answer was blocked by the guardrail."

  word_policy_config {
    # 輸入和輸出都擋。
    words_config {
      text = "Project Phoenix"
    }
    # 只擋模型的回答：輸入可以提到它，回答一出現就整段換成 blocked_outputs_messaging。
    words_config {
      text           = "falcon"
      input_enabled  = false
      input_action   = "NONE"
      output_enabled = true
      output_action  = "BLOCK"
    }
  }

  sensitive_information_policy_config {
    # 沒寫 input_action 的話，Floci 和 AWS 都不檢查 ANONYMIZE 實體的輸入。
    pii_entities_config {
      type          = "EMAIL"
      action        = "ANONYMIZE"
      input_action  = "ANONYMIZE"
      output_action = "ANONYMIZE"
    }
    regexes_config {
      name          = "employee_id"
      description   = "Employee ID such as EMP-123456"
      pattern       = "EMP-[0-9]{6}"
      action        = "ANONYMIZE"
      input_action  = "ANONYMIZE"
      output_action = "ANONYMIZE"
    }
  }

  dynamic "topic_policy_config" {
    for_each = length(var.denied_topics) > 0 ? [1] : []
    content {
      dynamic "topics_config" {
        for_each = var.denied_topics
        content {
          name       = topics_config.value.name
          definition = topics_config.value.definition
          examples   = topics_config.value.examples
          type       = "DENY"
        }
      }
    }
  }

  tags = {
    env = "local"
  }
}

# 發佈一個編號版本。guardrail 一改（例如加主題）就換成新版本；
# skip_destroy 讓舊版本留在 Floci 裡，所以改版後舊版本號還能用來比較。
resource "aws_bedrock_guardrail_version" "demo" {
  guardrail_arn = aws_bedrock_guardrail.demo.guardrail_arn
  description   = "Published by Terraform"
  skip_destroy  = true

  lifecycle {
    replace_triggered_by = [aws_bedrock_guardrail.demo]
  }
}
