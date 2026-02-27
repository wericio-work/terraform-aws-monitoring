variable "project_name" {
  description = "Project name prefix for all resources"
  type        = string
}

variable "environment" {
  description = "Deployment environment (dev, staging, prod)"
  type        = string
}

variable "aws_account_id" {
  description = "AWS account ID (used in KMS and SNS policies)"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "critical_email_endpoints" {
  description = "Email addresses that receive CRITICAL alarm notifications"
  type        = list(string)
  default     = []
}

variable "warning_email_endpoints" {
  description = "Email addresses that receive WARNING alarm notifications"
  type        = list(string)
  default     = []
}

variable "critical_https_endpoint" {
  description = "HTTPS webhook URL for critical alerts (PagerDuty, Opsgenie, etc.). Leave empty to skip."
  type        = string
  default     = ""
  sensitive   = true
}

variable "warning_https_endpoint" {
  description = "HTTPS webhook URL for warning alerts. Leave empty to skip."
  type        = string
  default     = ""
  sensitive   = true
}
