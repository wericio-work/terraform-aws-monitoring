output "cpu_warning_alarm_arns" {
  value = { for k, a in aws_cloudwatch_metric_alarm.cpu_warning : k => a.arn }
}

output "cpu_critical_alarm_arns" {
  value = { for k, a in aws_cloudwatch_metric_alarm.cpu_critical : k => a.arn }
}

output "storage_warning_alarm_arns" {
  value = { for k, a in aws_cloudwatch_metric_alarm.storage_warning : k => a.arn }
}

output "storage_critical_alarm_arns" {
  value = { for k, a in aws_cloudwatch_metric_alarm.storage_critical : k => a.arn }
}

output "connections_alarm_arns" {
  value = { for k, a in aws_cloudwatch_metric_alarm.connections_warning : k => a.arn }
}

output "all_alarm_arns" {
  description = "Flat list of all RDS alarm ARNs from this module"
  value = concat(
    values({ for k, a in aws_cloudwatch_metric_alarm.cpu_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.cpu_critical : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.storage_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.storage_critical : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.memory_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.connections_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.read_latency_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.write_latency_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.disk_queue_depth : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.replica_lag_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.replica_lag_critical : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.burst_balance_warning : k => a.arn })
  )
}
