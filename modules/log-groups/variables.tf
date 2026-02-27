variable "project_name" { type = string }
variable "environment"  { type = string }
variable "aws_account_id" { type = string }
variable "aws_region" { type = string }

variable "application_log_groups" {
  description = "Map of service name => object. Each entry creates a managed log group and metric filters."
  type        = map(object({}))
  default     = {}
  # Example: { "api" = {}, "worker" = {} }
}

variable "app_runner_service_names" {
  description = "Map of logical name => App Runner service name (used in the log group path /aws/apprunner/{name}/application)"
  type        = map(string)
  default     = {}
}

variable "rds_instance_identifiers" {
  description = "Map of logical name => RDS instance identifier (used in /aws/rds/instance/{id}/postgresql)"
  type        = map(string)
  default     = {}
}

variable "vpc_flow_log_group_name" {
  description = "Existing VPC flow log group name to manage retention on. Leave empty to skip."
  type        = string
  default     = ""
}

variable "application_log_retention_days" {
  description = "Retention in days for custom application log groups"
  type        = number
  default     = 30
}

variable "aws_service_log_retention_days" {
  description = "Retention in days for AWS-managed log groups (App Runner, RDS)"
  type        = number
  default     = 30
}

variable "vpc_flow_log_retention_days" {
  description = "Retention in days for VPC flow logs"
  type        = number
  default     = 30
}

variable "error_log_filter_pattern" {
  description = "CloudWatch Logs filter pattern matching ERROR lines"
  type        = string
  default     = "?ERROR ?Error ?error"
}

variable "fatal_log_filter_pattern" {
  description = "CloudWatch Logs filter pattern matching FATAL/CRITICAL lines"
  type        = string
  default     = "?FATAL ?CRITICAL ?fatal ?critical ?PANIC"
}

variable "slow_request_log_filter_pattern" {
  description = "CloudWatch Logs filter pattern matching slow request lines"
  type        = string
  default     = "?\"slow query\" ?\"slow request\" ?\"took too long\""
}

variable "error_count_warning_threshold" {
  description = "Number of ERROR log lines per 5-minute period before the warning alarm fires"
  type        = number
  default     = 10
}

variable "warning_sns_topic_arns" {
  description = "SNS topic ARNs for warning-level alarm notifications"
  type        = list(string)
  default     = []
}

variable "critical_sns_topic_arns" {
  description = "SNS topic ARNs for critical-level alarm notifications"
  type        = list(string)
  default     = []
}

variable "notify_on_ok" {
  description = "Send a notification when alarms return to OK state"
  type        = bool
  default     = false
}
