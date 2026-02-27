variable "project_name" {
  description = "Project name prefix for resource naming"
  type        = string
}

variable "environment" {
  description = "Deployment environment (dev, prod, etc.)"
  type        = string
}

variable "aws_region" {
  description = "AWS region where the monitored resources live"
  type        = string
}

variable "all_alarm_arns" {
  description = "Combined list of all alarm ARNs to show in the alarm status widget on the overview dashboard. CloudWatch accepts up to 100 ARNs; the module automatically slices to 100 if you pass more."
  type        = list(string)
  default     = []
}

variable "app_runner_services" {
  description = <<-DESC
    List of App Runner services to display on dashboards.
      service_name — App Runner service name (matches the ServiceName CloudWatch dimension)
      service_id   — App Runner service ID   (matches the ServiceID   CloudWatch dimension)
      label        — Human-readable display label shown in widget legends

    The overview dashboard caps at the first 3 entries. The detail dashboard shows all.
    Pass an empty list to omit App Runner sections entirely.
  DESC
  type = list(object({
    service_name = string
    service_id   = string
    label        = string
  }))
  default = []
}

variable "rds_instances" {
  description = <<-DESC
    List of RDS instances to display on dashboards.
      db_instance_identifier — matches the DBInstanceIdentifier CloudWatch dimension
      label                  — human-readable display label

    Pass an empty list to omit RDS sections entirely.
  DESC
  type = list(object({
    db_instance_identifier = string
    label                  = string
  }))
  default = []
}

variable "ec2_instances" {
  description = <<-DESC
    List of EC2 instances to display on dashboards.
      instance_id — matches the InstanceId CloudWatch dimension
      label       — human-readable display label

    Pass an empty list to omit EC2 sections entirely.
  DESC
  type = list(object({
    instance_id = string
    label       = string
  }))
  default = []
}

variable "app_runner_log_group_names" {
  description = "List of App Runner application log group names. The first entry drives the 'Recent Application Errors' Log Insights widget. Obtain from the log-groups module output app_runner_log_group_names using values()."
  type        = list(string)
  default     = []
}

variable "rds_log_group_names" {
  description = "List of RDS PostgreSQL log group names. The first entry drives the 'Recent Slow Queries' Log Insights widget. Obtain from the log-groups module output rds_log_group_names using values()."
  type        = list(string)
  default     = []
}
