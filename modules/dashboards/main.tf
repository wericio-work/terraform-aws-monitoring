################################################################################
# Dashboards Module
#
# Creates four CloudWatch dashboards:
#
#   overview      — single pane of glass: top metrics for all services + alarm
#                   status widget so on-call can triage at a glance
#   app-runner    — deep-dive on request rate, error breakdown, latency
#                   percentiles, active instances, and recent error logs
#   rds           — query performance, storage, connections, latency, IOPS
#   ec2           — CPU, status checks, network, and CloudWatch Agent metrics
#
# Widget positions use the CloudWatch 24-column grid. Each section is separated
# by a text header widget for readability.
################################################################################

locals {
  prefix = "${var.project_name}-${var.environment}"

  common_tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "Terraform"
  }

  # Limit to first 3 of each service type to keep dashboard manageable.
  # Add more dashboards or use variables to change the cap if needed.
  app_runner_services_display = slice(var.app_runner_services, 0, min(length(var.app_runner_services), 3))
  rds_instances_display       = slice(var.rds_instances, 0, min(length(var.rds_instances), 3))
  ec2_instances_display       = slice(var.ec2_instances, 0, min(length(var.ec2_instances), 3))
}

################################################################################
# Overview Dashboard
# Covers the most important metric for each service type on a single screen.
################################################################################

resource "aws_cloudwatch_dashboard" "overview" {
  dashboard_name = "${local.prefix}-overview"

  dashboard_body = jsonencode({
    widgets = concat(
      # ── Header ────────────────────────────────────────────────────────────
      [{
        type   = "text"
        x = 0; y = 0; width = 24; height = 1
        properties = {
          markdown = "# ${var.project_name} ${var.environment} — Monitoring Overview  \n_Last updated: use the refresh button. Set auto-refresh to 1 min during incidents._"
        }
      }],

      # ── Alarm Status ──────────────────────────────────────────────────────
      length(var.all_alarm_arns) > 0 ? [{
        type   = "alarm"
        x = 0; y = 1; width = 24; height = 4
        properties = {
          title  = "Alarm Status"
          alarms = slice(var.all_alarm_arns, 0, min(length(var.all_alarm_arns), 100))
        }
      }] : [],

      # ── App Runner Section ─────────────────────────────────────────────────
      length(local.app_runner_services_display) > 0 ? [{
        type   = "text"
        x = 0; y = 5; width = 24; height = 1
        properties = { markdown = "## App Runner" }
      }] : [],

      length(local.app_runner_services_display) > 0 ? [{
        type   = "metric"
        x = 0; y = 6; width = 8; height = 6
        properties = {
          title   = "Request Rate (req/min)"
          view    = "timeSeries"
          stacked = false
          region  = var.aws_region
          period  = 60
          stat    = "Sum"
          metrics = [
            for svc in local.app_runner_services_display :
            ["AWS/AppRunner", "Requests", "ServiceName", svc.service_name, "ServiceID", svc.service_id,
              { label = svc.label, period = 60, stat = "Sum" }]
          ]
          yAxis = { left = { min = 0 } }
        }
      }] : [],

      length(local.app_runner_services_display) > 0 ? [{
        type   = "metric"
        x = 8; y = 6; width = 8; height = 6
        properties = {
          title   = "HTTP 5xx Errors"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60
          metrics = [
            for svc in local.app_runner_services_display :
            ["AWS/AppRunner", "Http5xxCount", "ServiceName", svc.service_name, "ServiceID", svc.service_id,
              { label = "${svc.label} 5xx", color = "#d62728", stat = "Sum" }]
          ]
          yAxis = { left = { min = 0 } }
        }
      }] : [],

      length(local.app_runner_services_display) > 0 ? [{
        type   = "metric"
        x = 16; y = 6; width = 8; height = 6
        properties = {
          title   = "Request Latency p99 (ms)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60
          metrics = [
            for svc in local.app_runner_services_display :
            ["AWS/AppRunner", "RequestLatency", "ServiceName", svc.service_name, "ServiceID", svc.service_id,
              { label = svc.label, stat = "p99" }]
          ]
        }
      }] : [],

      # ── RDS Section ───────────────────────────────────────────────────────
      length(local.rds_instances_display) > 0 ? [{
        type   = "text"
        x = 0; y = 12; width = 24; height = 1
        properties = { markdown = "## RDS PostgreSQL" }
      }] : [],

      length(local.rds_instances_display) > 0 ? [{
        type   = "metric"
        x = 0; y = 13; width = 8; height = 6
        properties = {
          title   = "CPU Utilization (%)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300
          stat    = "Average"
          metrics = [
            for inst in local.rds_instances_display :
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = inst.label }]
          ]
          yAxis = { left = { min = 0, max = 100 } }
        }
      }] : [],

      length(local.rds_instances_display) > 0 ? [{
        type   = "metric"
        x = 8; y = 13; width = 8; height = 6
        properties = {
          title   = "Free Storage Space (GB)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300
          metrics = [
            for inst in local.rds_instances_display :
            ["AWS/RDS", "FreeStorageSpace", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = inst.label, stat = "Average" }]
          ]
          yAxis = { left = { min = 0 } }
        }
      }] : [],

      length(local.rds_instances_display) > 0 ? [{
        type   = "metric"
        x = 16; y = 13; width = 8; height = 6
        properties = {
          title   = "Database Connections"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60
          stat    = "Average"
          metrics = [
            for inst in local.rds_instances_display :
            ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = inst.label }]
          ]
          yAxis = { left = { min = 0 } }
        }
      }] : [],

      # ── EC2 Section ────────────────────────────────────────────────────────
      length(local.ec2_instances_display) > 0 ? [{
        type   = "text"
        x = 0; y = 19; width = 24; height = 1
        properties = { markdown = "## EC2 Instances" }
      }] : [],

      length(local.ec2_instances_display) > 0 ? [{
        type   = "metric"
        x = 0; y = 20; width = 8; height = 6
        properties = {
          title   = "CPU Utilization (%)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300
          stat    = "Average"
          metrics = [
            for inst in local.ec2_instances_display :
            ["AWS/EC2", "CPUUtilization", "InstanceId", inst.instance_id, { label = inst.label }]
          ]
          yAxis = { left = { min = 0, max = 100 } }
        }
      }] : [],

      length(local.ec2_instances_display) > 0 ? [{
        type   = "metric"
        x = 8; y = 20; width = 8; height = 6
        properties = {
          title   = "Status Check Failed"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60
          stat    = "Maximum"
          metrics = [
            for inst in local.ec2_instances_display :
            ["AWS/EC2", "StatusCheckFailed", "InstanceId", inst.instance_id,
              { label = inst.label, color = "#d62728" }]
          ]
          yAxis = { left = { min = 0 } }
        }
      }] : [],

      length(local.ec2_instances_display) > 0 ? [{
        type   = "metric"
        x = 16; y = 20; width = 8; height = 6
        properties = {
          title   = "Network In + Out (bytes)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300
          metrics = flatten([
            for inst in local.ec2_instances_display : [
              ["AWS/EC2", "NetworkIn",  "InstanceId", inst.instance_id, { label = "${inst.label} In",  stat = "Average" }],
              ["AWS/EC2", "NetworkOut", "InstanceId", inst.instance_id, { label = "${inst.label} Out", stat = "Average" }]
            ]
          ])
        }
      }] : []
    )
  })
}

################################################################################
# App Runner Detailed Dashboard
################################################################################

resource "aws_cloudwatch_dashboard" "app_runner" {
  count          = length(var.app_runner_services) > 0 ? 1 : 0
  dashboard_name = "${local.prefix}-app-runner"

  dashboard_body = jsonencode({
    widgets = concat(
      [{
        type = "text"; x = 0; y = 0; width = 24; height = 1
        properties = { markdown = "## App Runner — ${var.project_name} ${var.environment}" }
      }],

      # Request volume + error rates side by side
      [{
        type = "metric"; x = 0; y = 1; width = 8; height = 6
        properties = {
          title   = "Request Rate"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60
          stat    = "Sum"
          metrics = [for svc in var.app_runner_services :
            ["AWS/AppRunner", "Requests", "ServiceName", svc.service_name, "ServiceID", svc.service_id,
              { label = svc.label }]]
        }
      }],
      [{
        type = "metric"; x = 8; y = 1; width = 8; height = 6
        properties = {
          title   = "Error Rate (5xx + 4xx)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60
          metrics = flatten([for svc in var.app_runner_services : [
            ["AWS/AppRunner", "Http5xxCount", "ServiceName", svc.service_name, "ServiceID", svc.service_id,
              { label = "${svc.label} 5xx", color = "#d62728", stat = "Sum" }],
            ["AWS/AppRunner", "Http4xxCount", "ServiceName", svc.service_name, "ServiceID", svc.service_id,
              { label = "${svc.label} 4xx", color = "#ff7f0e", stat = "Sum" }]
          ]])
        }
      }],
      [{
        type = "metric"; x = 16; y = 1; width = 8; height = 6
        properties = {
          title   = "Active Instances"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60
          stat    = "Average"
          metrics = [for svc in var.app_runner_services :
            ["AWS/AppRunner", "ActiveInstances", "ServiceName", svc.service_name, "ServiceID", svc.service_id,
              { label = svc.label }]]
          yAxis = { left = { min = 0 } }
        }
      }],

      # Latency percentiles
      [{
        type = "metric"; x = 0; y = 7; width = 12; height = 6
        properties = {
          title   = "Request Latency Percentiles (ms)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60
          metrics = flatten([for svc in slice(var.app_runner_services, 0, min(length(var.app_runner_services), 2)) : [
            ["AWS/AppRunner", "RequestLatency", "ServiceName", svc.service_name, "ServiceID", svc.service_id,
              { label = "${svc.label} p50",  stat = "p50" }],
            ["AWS/AppRunner", "RequestLatency", "ServiceName", svc.service_name, "ServiceID", svc.service_id,
              { label = "${svc.label} p95",  stat = "p95" }],
            ["AWS/AppRunner", "RequestLatency", "ServiceName", svc.service_name, "ServiceID", svc.service_id,
              { label = "${svc.label} p99",  stat = "p99" }]
          ]])
        }
      }],

      # Log insights — recent errors
      length(var.app_runner_log_group_names) > 0 ? [{
        type = "log"; x = 12; y = 7; width = 12; height = 6
        properties = {
          title  = "Recent Application Errors"
          region = var.aws_region
          view   = "table"
          query  = "SOURCE '${var.app_runner_log_group_names[0]}' | fields @timestamp, @message | filter @message like /(?i)(error|exception|fatal)/ | sort @timestamp desc | limit 20"
        }
      }] : []
    )
  })
}

################################################################################
# RDS Detailed Dashboard
################################################################################

resource "aws_cloudwatch_dashboard" "rds" {
  count          = length(var.rds_instances) > 0 ? 1 : 0
  dashboard_name = "${local.prefix}-rds"

  dashboard_body = jsonencode({
    widgets = concat(
      [{
        type = "text"; x = 0; y = 0; width = 24; height = 1
        properties = { markdown = "## RDS PostgreSQL — ${var.project_name} ${var.environment}" }
      }],

      # Row 1: CPU + Connections + Freeable Memory
      [{
        type = "metric"; x = 0; y = 1; width = 8; height = 6
        properties = {
          title   = "CPU Utilization (%)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300; stat = "Average"
          metrics = [for inst in var.rds_instances :
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = inst.label }]]
          yAxis = { left = { min = 0, max = 100 } }
          annotations = { horizontal = [{ value = 70, label = "Warning", color = "#ff7f0e" }, { value = 90, label = "Critical", color = "#d62728" }] }
        }
      }],
      [{
        type = "metric"; x = 8; y = 1; width = 8; height = 6
        properties = {
          title   = "Database Connections"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60; stat = "Average"
          metrics = [for inst in var.rds_instances :
            ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = inst.label }]]
          yAxis = { left = { min = 0 } }
        }
      }],
      [{
        type = "metric"; x = 16; y = 1; width = 8; height = 6
        properties = {
          title   = "Freeable Memory (GB)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300; stat = "Average"
          metrics = [for inst in var.rds_instances :
            ["AWS/RDS", "FreeableMemory", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = inst.label }]]
          yAxis = { left = { min = 0 } }
        }
      }],

      # Row 2: Storage + Read/Write Latency + Queue Depth
      [{
        type = "metric"; x = 0; y = 7; width = 8; height = 6
        properties = {
          title   = "Free Storage Space (GB)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300; stat = "Average"
          metrics = [for inst in var.rds_instances :
            ["AWS/RDS", "FreeStorageSpace", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = inst.label }]]
          annotations = { horizontal = [{ value = 21474836480, label = "Warning (20 GB)", color = "#ff7f0e" }] }
        }
      }],
      [{
        type = "metric"; x = 8; y = 7; width = 8; height = 6
        properties = {
          title   = "Read / Write Latency (ms)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300
          metrics = flatten([for inst in var.rds_instances : [
            ["AWS/RDS", "ReadLatency",  "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = "${inst.label} Read",  stat = "Average" }],
            ["AWS/RDS", "WriteLatency", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = "${inst.label} Write", stat = "Average" }]
          ]])
          annotations = { horizontal = [{ value = 0.02, label = "20 ms", color = "#ff7f0e" }] }
        }
      }],
      [{
        type = "metric"; x = 16; y = 7; width = 8; height = 6
        properties = {
          title   = "Disk Queue Depth"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300; stat = "Average"
          metrics = [for inst in var.rds_instances :
            ["AWS/RDS", "DiskQueueDepth", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = inst.label }]]
          yAxis = { left = { min = 0 } }
        }
      }],

      # Row 3: Read IOPS + Write IOPS + Log Insights slow queries
      [{
        type = "metric"; x = 0; y = 13; width = 8; height = 6
        properties = {
          title   = "Read IOPS"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60; stat = "Average"
          metrics = [for inst in var.rds_instances :
            ["AWS/RDS", "ReadIOPS", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = inst.label }]]
        }
      }],
      [{
        type = "metric"; x = 8; y = 13; width = 8; height = 6
        properties = {
          title   = "Write IOPS"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60; stat = "Average"
          metrics = [for inst in var.rds_instances :
            ["AWS/RDS", "WriteIOPS", "DBInstanceIdentifier", inst.db_instance_identifier,
              { label = inst.label }]]
        }
      }],

      # Log Insights: slow queries from RDS log group
      length(var.rds_log_group_names) > 0 ? [{
        type = "log"; x = 16; y = 13; width = 8; height = 6
        properties = {
          title  = "Recent Slow Queries"
          region = var.aws_region
          view   = "table"
          query  = "SOURCE '${var.rds_log_group_names[0]}' | fields @timestamp, @message | filter @message like /duration/ | sort @timestamp desc | limit 15"
        }
      }] : []
    )
  })
}

################################################################################
# EC2 Detailed Dashboard
################################################################################

resource "aws_cloudwatch_dashboard" "ec2" {
  count          = length(var.ec2_instances) > 0 ? 1 : 0
  dashboard_name = "${local.prefix}-ec2"

  dashboard_body = jsonencode({
    widgets = concat(
      [{
        type = "text"; x = 0; y = 0; width = 24; height = 1
        properties = { markdown = "## EC2 Instances — ${var.project_name} ${var.environment}" }
      }],

      # CPU + Status Checks + Network
      [{
        type = "metric"; x = 0; y = 1; width = 8; height = 6
        properties = {
          title   = "CPU Utilization (%)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300; stat = "Average"
          metrics = [for inst in var.ec2_instances :
            ["AWS/EC2", "CPUUtilization", "InstanceId", inst.instance_id, { label = inst.label }]]
          yAxis = { left = { min = 0, max = 100 } }
          annotations = { horizontal = [{ value = 75, label = "Warning", color = "#ff7f0e" }, { value = 90, label = "Critical", color = "#d62728" }] }
        }
      }],
      [{
        type = "metric"; x = 8; y = 1; width = 8; height = 6
        properties = {
          title   = "Status Check Failed (any)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 60; stat = "Maximum"
          metrics = flatten([for inst in var.ec2_instances : [
            ["AWS/EC2", "StatusCheckFailed_System",   "InstanceId", inst.instance_id,
              { label = "${inst.label} System",   color = "#d62728" }],
            ["AWS/EC2", "StatusCheckFailed_Instance", "InstanceId", inst.instance_id,
              { label = "${inst.label} Instance", color = "#ff7f0e" }]
          ]])
          yAxis = { left = { min = 0 } }
        }
      }],
      [{
        type = "metric"; x = 16; y = 1; width = 8; height = 6
        properties = {
          title   = "Network I/O (bytes/min)"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300
          metrics = flatten([for inst in var.ec2_instances : [
            ["AWS/EC2", "NetworkIn",  "InstanceId", inst.instance_id, { label = "${inst.label} In",  stat = "Average" }],
            ["AWS/EC2", "NetworkOut", "InstanceId", inst.instance_id, { label = "${inst.label} Out", stat = "Average" }]
          ]])
        }
      }],

      # Disk IOPS
      [{
        type = "metric"; x = 0; y = 7; width = 12; height = 6
        properties = {
          title   = "Disk Read / Write Ops"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300
          metrics = flatten([for inst in var.ec2_instances : [
            ["AWS/EC2", "DiskReadOps",  "InstanceId", inst.instance_id, { label = "${inst.label} Read",  stat = "Average" }],
            ["AWS/EC2", "DiskWriteOps", "InstanceId", inst.instance_id, { label = "${inst.label} Write", stat = "Average" }]
          ]])
        }
      }],
      [{
        type = "metric"; x = 12; y = 7; width = 12; height = 6
        properties = {
          title   = "Disk Read / Write Bytes"
          view    = "timeSeries"
          region  = var.aws_region
          period  = 300
          metrics = flatten([for inst in var.ec2_instances : [
            ["AWS/EC2", "DiskReadBytes",  "InstanceId", inst.instance_id, { label = "${inst.label} Read",  stat = "Average" }],
            ["AWS/EC2", "DiskWriteBytes", "InstanceId", inst.instance_id, { label = "${inst.label} Write", stat = "Average" }]
          ]])
        }
      }]
    )
  })
}
