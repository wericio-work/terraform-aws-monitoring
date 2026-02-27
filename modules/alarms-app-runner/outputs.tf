output "http_5xx_warning_alarm_arns" {
  value = { for k, a in aws_cloudwatch_metric_alarm.http_5xx_warning : k => a.arn }
}

output "http_5xx_critical_alarm_arns" {
  value = { for k, a in aws_cloudwatch_metric_alarm.http_5xx_critical : k => a.arn }
}

output "latency_p99_critical_alarm_arns" {
  value = { for k, a in aws_cloudwatch_metric_alarm.latency_p99_critical : k => a.arn }
}

output "no_active_instances_alarm_arns" {
  value = { for k, a in aws_cloudwatch_metric_alarm.no_active_instances : k => a.arn }
}

output "composite_alarm_arns" {
  description = "Map of service key => composite ServiceDegraded alarm ARN"
  value       = { for k, a in aws_cloudwatch_composite_alarm.service_degraded : k => a.arn }
}

output "all_alarm_arns" {
  description = "Flat list of all App Runner alarm ARNs (metric + composite)"
  value = concat(
    values({ for k, a in aws_cloudwatch_metric_alarm.http_5xx_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.http_5xx_critical : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.http_4xx_spike : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.latency_p99_warning : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.latency_p99_critical : k => a.arn }),
    values({ for k, a in aws_cloudwatch_metric_alarm.no_active_instances : k => a.arn }),
    values({ for k, a in aws_cloudwatch_composite_alarm.service_degraded : k => a.arn })
  )
}
