################################################################################
# App Runner Alarms Module
#
# Alarm coverage per service:
#   Http5xxCount     — server-side errors (WARNING + CRITICAL)
#   Http4xxCount     — client errors at high rate (spike alarm)
#   RequestLatency   — p99 latency thresholds (WARNING + CRITICAL)
#   ActiveInstances  — service has no running instances (CRITICAL)
#   RequestCount     — anomaly detection for sudden traffic drops
#   Composite        — "ServiceDegraded" combining 5xx + latency alarms
#
# The composite alarm reduces notification noise: instead of separate pages
# for both 5xx and latency during an incident, a single "ServiceDegraded"
# alarm fires. Individual alarms still exist for diagnosis.
################################################################################

locals {
  prefix = "${var.project_name}-${var.environment}"

  common_tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "Terraform"
    AlarmType   = "AppRunner"
  }
}

################################################################################
# HTTP 5xx — Server-Side Errors
#
# WHY: 5xx responses mean the application is failing to handle requests. Even
# a handful of 5xx errors per minute is abnormal and warrants investigation.
# A sustained rate above the critical threshold means a significant portion
# of traffic is broken.
################################################################################

resource "aws_cloudwatch_metric_alarm" "http_5xx_warning" {
  for_each = var.services

  alarm_name = "${local.prefix}-apprunner-${each.key}-5xx-warning"
  alarm_description = <<-DESC
    App Runner '${each.key}' is returning 5xx errors at > ${var.http_5xx_warning_threshold}/min.
    Server-side failures are occurring. Check application logs for exceptions.
    Log group: /aws/apprunner/${each.value.service_name}/application
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "Http5xxCount"
  namespace           = "AWS/AppRunner"
  period              = 60
  statistic           = "Sum"
  threshold           = var.http_5xx_warning_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    ServiceName = each.value.service_name
    ServiceID   = each.value.service_id
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { Service = each.key })
}

resource "aws_cloudwatch_metric_alarm" "http_5xx_critical" {
  for_each = var.services

  alarm_name = "${local.prefix}-apprunner-${each.key}-5xx-critical"
  alarm_description = <<-DESC
    App Runner '${each.key}' has > ${var.http_5xx_critical_threshold} 5xx errors/min. CRITICAL.
    A significant fraction of requests are failing. Service may be partially or fully broken.
    Action: check application logs, review recent deployments; consider rollback.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "Http5xxCount"
  namespace           = "AWS/AppRunner"
  period              = 60
  statistic           = "Sum"
  threshold           = var.http_5xx_critical_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    ServiceName = each.value.service_name
    ServiceID   = each.value.service_id
  }

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = merge(local.common_tags, { Service = each.key })
}

################################################################################
# HTTP 4xx — Client Errors (Rate)
#
# WHY: Individual 4xx errors are expected (bad requests, auth failures). But a
# sustained spike in 4xx rate often indicates a bad deployment (returning 404
# for endpoints that previously existed), aggressive bot/scraper activity, or
# a misconfigured client pushing bad data. This is a WARNING, not CRITICAL.
################################################################################

resource "aws_cloudwatch_metric_alarm" "http_4xx_spike" {
  for_each = var.services

  alarm_name = "${local.prefix}-apprunner-${each.key}-4xx-spike"
  alarm_description = <<-DESC
    App Runner '${each.key}' 4xx error count > ${var.http_4xx_spike_threshold}/min.
    High 4xx rate may indicate: bad deployment (missing routes), bot/scraper activity,
    or misconfigured upstream service sending bad requests.
    Action: check access logs to identify the offending paths and client IPs.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "Http4xxCount"
  namespace           = "AWS/AppRunner"
  period              = 60
  statistic           = "Sum"
  threshold           = var.http_4xx_spike_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    ServiceName = each.value.service_name
    ServiceID   = each.value.service_id
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { Service = each.key })
}

################################################################################
# Request Latency — p99
#
# WHY: p99 captures tail latency — the slowest 1% of requests. High tail
# latency often goes unnoticed in average metrics but directly impacts 1 in
# 100 users. It's also the first signal of a database slowdown or memory
# pressure before it affects the median.
################################################################################

resource "aws_cloudwatch_metric_alarm" "latency_p99_warning" {
  for_each = var.services

  alarm_name = "${local.prefix}-apprunner-${each.key}-latency-p99-warning"
  alarm_description = <<-DESC
    App Runner '${each.key}' p99 request latency > ${var.latency_p99_warning_ms} ms.
    The slowest 1% of requests are taking over ${var.latency_p99_warning_ms} ms.
    Possible causes: slow database queries, external API calls, N+1 query patterns.
    Action: profile the slowest endpoints; check RDS latency alarms; review query plans.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "RequestLatency"
  namespace           = "AWS/AppRunner"
  period              = 60
  extended_statistic  = "p99"
  threshold           = var.latency_p99_warning_ms
  treat_missing_data  = "notBreaching"

  dimensions = {
    ServiceName = each.value.service_name
    ServiceID   = each.value.service_id
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { Service = each.key })
}

resource "aws_cloudwatch_metric_alarm" "latency_p99_critical" {
  for_each = var.services

  alarm_name = "${local.prefix}-apprunner-${each.key}-latency-p99-critical"
  alarm_description = <<-DESC
    App Runner '${each.key}' p99 latency > ${var.latency_p99_critical_ms} ms. CRITICAL.
    Users are experiencing severe timeouts. Service is functionally degraded.
    Action: check downstream dependencies (RDS, external APIs); consider rollback.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "RequestLatency"
  namespace           = "AWS/AppRunner"
  period              = 60
  extended_statistic  = "p99"
  threshold           = var.latency_p99_critical_ms
  treat_missing_data  = "notBreaching"

  dimensions = {
    ServiceName = each.value.service_name
    ServiceID   = each.value.service_id
  }

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = merge(local.common_tags, { Service = each.key })
}

################################################################################
# Active Instances
#
# WHY: If App Runner has zero active instances the service is completely
# unavailable — all requests will return 503. This should never happen in a
# healthy service. App Runner guarantees at least one instance when the service
# status is RUNNING; zero means the service itself may have failed.
################################################################################

resource "aws_cloudwatch_metric_alarm" "no_active_instances" {
  for_each = var.services

  alarm_name = "${local.prefix}-apprunner-${each.key}-no-active-instances"
  alarm_description = <<-DESC
    App Runner '${each.key}' has ZERO active instances. Service is completely unavailable.
    All requests are failing with 503. The App Runner service may have crashed or stalled.
    Action: check App Runner service status in AWS console; check deployment logs; restart service.
  DESC

  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "ActiveInstances"
  namespace           = "AWS/AppRunner"
  period              = 60
  statistic           = "Minimum"
  threshold           = 1
  # breaching when data is missing — if we can't measure it, assume it's down
  treat_missing_data  = "breaching"

  dimensions = {
    ServiceName = each.value.service_name
    ServiceID   = each.value.service_id
  }

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = merge(local.common_tags, { Service = each.key })
}

################################################################################
# Request Count — Anomaly Detection (Traffic Drop)
#
# WHY: A sudden, unexpected drop in request volume can mean the service is
# unreachable (DNS failure, load balancer misconfiguration) even when the
# App Runner service itself appears healthy. Static thresholds don't work
# here because traffic varies by time of day.
################################################################################

resource "aws_cloudwatch_metric_alarm" "request_count_anomaly" {
  for_each = var.create_anomaly_alarms ? var.services : {}

  alarm_name = "${local.prefix}-apprunner-${each.key}-request-count-anomaly"
  alarm_description = <<-DESC
    App Runner '${each.key}' request volume is outside its expected range (anomaly detection).
    A sudden drop may mean the service is unreachable despite appearing healthy.
    A sudden spike may indicate a traffic event (viral content, DDoS, runaway client).
    Action: check Route53 health checks; verify CloudFront is routing correctly.
  DESC

  comparison_operator = "LessThanLowerOrGreaterThanUpperThreshold"
  evaluation_periods  = 3
  threshold_metric_id = "ad1"
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "m1"
    return_data = true
    metric {
      metric_name = "Requests"
      namespace   = "AWS/AppRunner"
      period      = 300
      stat        = "Sum"
      dimensions = {
        ServiceName = each.value.service_name
        ServiceID   = each.value.service_id
      }
    }
  }

  metric_query {
    id          = "ad1"
    expression  = "ANOMALY_DETECTION_BAND(m1, ${var.anomaly_detection_band_width})"
    label       = "Requests (expected)"
    return_data = true
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { Service = each.key })
}

################################################################################
# Composite Alarm — Service Degraded
#
# WHY: During an incident, both the 5xx alarm AND the latency alarm will fire,
# generating duplicate pages. A composite alarm fires once when any of its
# component alarms are in ALARM state, providing a single "service is broken"
# notification. Component alarms still exist for diagnosis.
#
# Uses ALARM() expression: fires if 5xx-critical OR latency-critical are ALARM.
################################################################################

resource "aws_cloudwatch_composite_alarm" "service_degraded" {
  for_each = var.services

  alarm_name        = "${local.prefix}-apprunner-${each.key}-service-degraded"
  alarm_description = <<-DESC
    Composite: App Runner '${each.key}' service is degraded.
    Fires when Http5xxCritical OR LatencyP99Critical are in ALARM state.
    Check the component alarms for specific details.
  DESC

  alarm_rule = "ALARM(\"${local.prefix}-apprunner-${each.key}-5xx-critical\") OR ALARM(\"${local.prefix}-apprunner-${each.key}-latency-p99-critical\") OR ALARM(\"${local.prefix}-apprunner-${each.key}-no-active-instances\")"

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  depends_on = [
    aws_cloudwatch_metric_alarm.http_5xx_critical,
    aws_cloudwatch_metric_alarm.latency_p99_critical,
    aws_cloudwatch_metric_alarm.no_active_instances,
  ]

  tags = merge(local.common_tags, { Service = each.key })
}
