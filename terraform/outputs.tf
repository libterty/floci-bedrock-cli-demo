output "inference_profile_arn" {
  value = aws_bedrock_inference_profile.app.arn
}

output "inference_profile_models" {
  value = aws_bedrock_inference_profile.app.models[*].model_arn
}

output "app_role_arn" {
  value = aws_iam_role.app.arn
}

output "guardrail_id" {
  value = aws_bedrock_guardrail.demo.guardrail_id
}

output "guardrail_version" {
  value = aws_bedrock_guardrail_version.demo.version
}
