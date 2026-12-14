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
