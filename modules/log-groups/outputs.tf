output "application_log_group_names" {
  description = "Map of service name => CloudWatch log group name for custom application logs"
  value       = { for k, lg in aws_cloudwatch_log_group.application : k => lg.name }
}

output "application_log_group_arns" {
  description = "Map of service name => CloudWatch log group ARN"
  value       = { for k, lg in aws_cloudwatch_log_group.application : k => lg.arn }
}

output "app_runner_log_group_names" {
  description = "Map of service key => App Runner log group name"
  value       = { for k, lg in aws_cloudwatch_log_group.app_runner : k => lg.name }
}

output "rds_log_group_names" {
  description = "Map of instance key => RDS log group name"
  value       = { for k, lg in aws_cloudwatch_log_group.rds : k => lg.name }
}

output "metric_namespace" {
  description = "CloudWatch metric namespace used for log-derived metrics"
  value       = local.namespace
}

output "error_alarm_arns" {
  description = "Map of service name => error-rate alarm ARN"
  value       = { for k, a in aws_cloudwatch_metric_alarm.application_error_rate : k => a.arn }
}

output "fatal_alarm_arns" {
  description = "Map of service name => fatal alarm ARN"
  value       = { for k, a in aws_cloudwatch_metric_alarm.application_fatal : k => a.arn }
}

output "all_alarm_arns" {
  description = "Flat list of all alarm ARNs from this module (useful for dashboard alarm status widgets)"
  value = concat(
    values({ for k, a in aws_cloudwatch_metric_alarm.application_error_rate : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.application_fatal : k => a.arn })
  )
}

output "kms_key_arn" {
  description = "ARN of the KMS key used for log group encryption"
  value       = aws_kms_key.logs.arn
}
