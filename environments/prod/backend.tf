terraform {
  backend "s3" {
    # Replace these values with your remote-state bucket details.
    # Run the bootstrap in your terraform-aws-webapp project first to create the bucket and DynamoDB table.
    bucket         = "my-terraform-state-bucket"
    key            = "monitoring/prod/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "my-terraform-state-lock"
    encrypt        = true
  }
}
