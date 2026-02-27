variable "project_name" {
  description = "Project name prefix for all resources"
  type        = string
}

variable "aws_region" {
  description = "AWS region where resources will be created"
  type        = string
  default     = "us-east-1"
}

variable "aws_account_id" {
  description = "AWS account ID (used in KMS and SNS policies)"
  type        = string
}

# ── Notification Endpoints ────────────────────────────────────────────────────

variable "critical_email_endpoints" {
  description = "Email addresses to notify for CRITICAL alarms (each address receives a subscription confirmation)"
  type        = list(string)
  default     = []
}

variable "warning_email_endpoints" {
  description = "Email addresses to notify for WARNING alarms"
  type        = list(string)
  default     = []
}

variable "critical_https_endpoint" {
  description = "HTTPS webhook URL for CRITICAL alarm notifications (PagerDuty, Opsgenie, etc.). Leave empty to skip."
  type        = string
  default     = ""
  sensitive   = true
}

variable "warning_https_endpoint" {
  description = "HTTPS webhook URL for WARNING alarm notifications. Leave empty to skip."
  type        = string
  default     = ""
  sensitive   = true
}

# ── App Runner ────────────────────────────────────────────────────────────────

variable "app_runner_services" {
  description = "Map of logical name => App Runner service attributes. Get service_name and service_id from the App Runner console or your infrastructure Terraform outputs."
  type = map(object({
    service_name = string
    service_id   = string
  }))
  default = {}
}

# ── RDS ───────────────────────────────────────────────────────────────────────

variable "rds_instances" {
  description = "Map of logical name => RDS instance attributes. Set check_replica_lag = true for read replicas, check_burst_balance = true for gp2 volumes."
  type = map(object({
    db_instance_identifier = string
    check_replica_lag      = optional(bool, false)
    check_burst_balance    = optional(bool, false)
  }))
  default = {}
}

# ── EC2 ───────────────────────────────────────────────────────────────────────

variable "ec2_instances" {
  description = "Map of logical name => EC2 instance attributes. Leave empty if monitoring App Runner only."
  type = map(object({
    instance_id   = string
    instance_type = optional(string, "")
    image_id      = optional(string, "")
  }))
  default = {}
}

# ── Log Groups ────────────────────────────────────────────────────────────────

variable "application_log_groups" {
  description = "Map of service name => object. Each entry creates a managed CloudWatch log group with metric filters for error detection."
  type        = map(object({}))
  default     = {}
}

variable "app_runner_service_names" {
  description = "Map of logical name => App Runner service name (used to derive /aws/apprunner/{name}/application log group paths)"
  type        = map(string)
  default     = {}
}

variable "rds_instance_identifiers" {
  description = "Map of logical name => RDS instance identifier (used to derive /aws/rds/instance/{id}/postgresql log group paths)"
  type        = map(string)
  default     = {}
}

variable "vpc_flow_log_group_name" {
  description = "Existing VPC flow log group name to manage retention on. Leave empty to skip."
  type        = string
  default     = ""
}
