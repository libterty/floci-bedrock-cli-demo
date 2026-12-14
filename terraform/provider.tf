# 指向本機 Floci。金鑰是假的，Floci 不檢查。
provider "aws" {
  region     = var.region
  access_key = "test"
  secret_key = "test"

  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true

  endpoints {
    bedrock = var.floci_endpoint
    iam     = var.floci_endpoint
    sts     = var.floci_endpoint
    logs    = var.floci_endpoint
  }
}
