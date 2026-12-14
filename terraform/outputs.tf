output "inference_profile_arn" {
  value = aws_bedrock_inference_profile.app.arn
}

output "inference_profile_models" {
  value = aws_bedrock_inference_profile.app.models[*].model_arn
}

output "app_role_arn" {
  value = aws_iam_role.app.arn
}
