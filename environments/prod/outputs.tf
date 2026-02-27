output "critical_topic_arn" {
  description = "ARN of the CRITICAL alerts SNS topic"
  value       = module.sns.critical_topic_arn
}

output "warning_topic_arn" {
  description = "ARN of the WARNING alerts SNS topic"
  value       = module.sns.warning_topic_arn
}

output "dashboard_names" {
  description = "List of all CloudWatch dashboard names created"
  value       = module.dashboards.all_dashboard_names
}

output "overview_dashboard_name" {
  description = "Name of the overview dashboard"
  value       = module.dashboards.overview_dashboard_name
}

output "log_metric_namespace" {
  description = "CloudWatch metric namespace used for log-derived metrics"
  value       = module.log_groups.metric_namespace
}

output "kms_key_arns" {
  description = "KMS key ARNs created by this stack"
  value = {
    sns  = module.sns.kms_key_arn
    logs = module.log_groups.kms_key_arn
  }
}
