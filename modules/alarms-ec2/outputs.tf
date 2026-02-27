output "cpu_warning_alarm_arns" {
  description = "Map of instance key => CPU warning alarm ARN"
  value       = { for k, a in aws_cloudwatch_metric_alarm.cpu_warning : k => a.arn }
}

output "cpu_critical_alarm_arns" {
  description = "Map of instance key => CPU critical alarm ARN"
  value       = { for k, a in aws_cloudwatch_metric_alarm.cpu_critical : k => a.arn }
}

output "status_check_alarm_arns" {
  description = "Map of instance key => combined status check alarm ARN"
  value       = { for k, a in aws_cloudwatch_metric_alarm.status_check_failed : k => a.arn }
}

output "all_alarm_arns" {
  description = "Flat list of all EC2 alarm ARNs from this module"
  value = concat(
    values({ for k, a in aws_cloudwatch_metric_alarm.cpu_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.cpu_critical : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.status_check_failed : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.status_check_system : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.memory_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.disk_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.disk_critical : k => a.arn })
  )
}
