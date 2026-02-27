################################################################################
# EC2 Alarms Module
#
# Creates per-instance CloudWatch alarms using for_each over the instances map.
# Each instance gets a full set of alarms; alarm names are prefixed with the
# logical key from the map so they are human-readable in the console.
#
# Standard metrics come from the AWS/EC2 namespace (no agent required).
# Memory and disk alarms use CWAgent namespace — only active after the
# CloudWatch agent is installed on the instance.
#
# Alarm logic:
#   WARNING  → notify warning SNS topic; investigate soon
#   CRITICAL → notify critical SNS topic; immediate action required
################################################################################

locals {
  prefix = "${var.project_name}-${var.environment}"

  common_tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "Terraform"
    AlarmType   = "EC2"
  }
}

################################################################################
# CPU Utilization
#
# WHY: Sustained high CPU degrades response times and may indicate a runaway
# process, a resource leak, or an under-provisioned instance type.
# - WARNING @ 75% for 3 × 5 min: gives time to investigate before impact
# - CRITICAL @ 90% for 2 × 5 min: response times are likely already degraded
################################################################################

resource "aws_cloudwatch_metric_alarm" "cpu_warning" {
  for_each = var.instances

  alarm_name = "${local.prefix}-ec2-${each.key}-cpu-warning"
  alarm_description = <<-DESC
    EC2 instance '${each.key}' (${each.value.instance_id}) CPU utilization > ${var.cpu_warning_threshold}%.
    Investigate for runaway processes or sustained high load.
    Action: check top/htop on instance, review application performance.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_warning_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    InstanceId = each.value.instance_id
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { Instance = each.key })
}

resource "aws_cloudwatch_metric_alarm" "cpu_critical" {
  for_each = var.instances

  alarm_name = "${local.prefix}-ec2-${each.key}-cpu-critical"
  alarm_description = <<-DESC
    EC2 instance '${each.key}' (${each.value.instance_id}) CPU utilization > ${var.cpu_critical_threshold}%.
    CRITICAL: instance is near-saturated; requests are likely timing out.
    Action: scale up instance type or terminate runaway process immediately.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_critical_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    InstanceId = each.value.instance_id
  }

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = merge(local.common_tags, { Instance = each.key })
}

################################################################################
# Status Checks
#
# WHY: EC2 status checks verify both the underlying host hardware (system check)
# and the instance OS (instance check). Any failure is a hard outage — the
# instance is either unreachable or the hypervisor has lost the host.
# - CRITICAL immediately on first failure; no grace period needed.
################################################################################

resource "aws_cloudwatch_metric_alarm" "status_check_failed" {
  for_each = var.instances

  alarm_name = "${local.prefix}-ec2-${each.key}-status-check-failed"
  alarm_description = <<-DESC
    EC2 instance '${each.key}' (${each.value.instance_id}) has failed a status check.
    CRITICAL: the instance may be unreachable or the underlying host has failed.
    Action: check EC2 console for system/instance status. May require stop+start
    (moves to a different host) or instance recovery.
  DESC

  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 2
  metric_name         = "StatusCheckFailed"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Maximum"
  threshold           = 1
  # Use "breaching" — a missing metric means we can't confirm health
  treat_missing_data  = "breaching"

  dimensions = {
    InstanceId = each.value.instance_id
  }

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = merge(local.common_tags, { Instance = each.key })
}

# Separate alarms for system vs instance checks for easier diagnosis
resource "aws_cloudwatch_metric_alarm" "status_check_system" {
  for_each = var.instances

  alarm_name = "${local.prefix}-ec2-${each.key}-status-check-system"
  alarm_description = <<-DESC
    EC2 instance '${each.key}' system status check failed — underlying host issue.
    Action: stop and restart the instance to move it to a new host, or open AWS support case.
  DESC

  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 2
  metric_name         = "StatusCheckFailed_System"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Maximum"
  threshold           = 1
  treat_missing_data  = "breaching"

  dimensions = {
    InstanceId = each.value.instance_id
  }

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = merge(local.common_tags, { Instance = each.key })
}

################################################################################
# Network I/O — Anomaly Detection
#
# WHY: Static thresholds for network traffic are difficult to set since they
# depend on workload. Anomaly detection learns the normal pattern and alerts
# on unexpected deviations (sudden drops = possible instance failure or
# network partition; sudden spikes = DDoS or data exfiltration).
################################################################################

resource "aws_cloudwatch_metric_alarm" "network_in_anomaly" {
  for_each = var.create_anomaly_alarms ? var.instances : {}

  alarm_name = "${local.prefix}-ec2-${each.key}-network-in-anomaly"
  alarm_description = <<-DESC
    EC2 instance '${each.key}' NetworkIn is outside its expected range (anomaly detection).
    Possible causes: traffic spike (DDoS/crawler), sudden drop (routing issue), or misconfiguration.
    Action: review VPC flow logs and security groups.
  DESC

  comparison_operator = "GreaterThanUpperThreshold"
  evaluation_periods  = 2
  threshold_metric_id = "ad1"
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "m1"
    return_data = true
    metric {
      metric_name = "NetworkIn"
      namespace   = "AWS/EC2"
      period      = 300
      stat        = "Average"
      dimensions = {
        InstanceId = each.value.instance_id
      }
    }
  }

  metric_query {
    id          = "ad1"
    expression  = "ANOMALY_DETECTION_BAND(m1, ${var.anomaly_detection_band_width})"
    label       = "NetworkIn (expected)"
    return_data = true
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { Instance = each.key })
}

################################################################################
# Memory Utilization (requires CloudWatch Agent)
#
# WHY: Memory pressure causes the OS to swap to disk, dramatically degrading
# performance. The base EC2 namespace doesn't include memory — requires the
# CloudWatch Unified Agent to publish mem_used_percent.
# These alarms are only created if create_cwagent_alarms = true.
################################################################################

resource "aws_cloudwatch_metric_alarm" "memory_warning" {
  for_each = var.create_cwagent_alarms ? var.instances : {}

  alarm_name = "${local.prefix}-ec2-${each.key}-memory-warning"
  alarm_description = <<-DESC
    EC2 instance '${each.key}' memory utilization > ${var.memory_warning_threshold}%.
    High memory usage can cause OOM kills and application crashes.
    Action: review memory-intensive processes; consider instance type upgrade.
    Note: requires CloudWatch Agent to be running on the instance.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "mem_used_percent"
  namespace           = "CWAgent"
  period              = 300
  statistic           = "Average"
  threshold           = var.memory_warning_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    InstanceId = each.value.instance_id
    ImageId    = lookup(each.value, "image_id", "")
    InstanceType = lookup(each.value, "instance_type", "")
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { Instance = each.key })
}

################################################################################
# Disk Utilization (requires CloudWatch Agent)
#
# WHY: A full disk causes application failures, log loss, and may prevent
# the OS from functioning correctly. This is always a CRITICAL condition
# because there is often no graceful degradation path.
################################################################################

resource "aws_cloudwatch_metric_alarm" "disk_warning" {
  for_each = var.create_cwagent_alarms ? var.instances : {}

  alarm_name = "${local.prefix}-ec2-${each.key}-disk-warning"
  alarm_description = <<-DESC
    EC2 instance '${each.key}' disk utilization on ${var.disk_mount_path} > ${var.disk_warning_threshold}%.
    A full disk causes application failures and log loss.
    Action: expand EBS volume, clear logs/temp files, or move data off-instance.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "disk_used_percent"
  namespace           = "CWAgent"
  period              = 300
  statistic           = "Average"
  threshold           = var.disk_warning_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    InstanceId = each.value.instance_id
    path       = var.disk_mount_path
    fstype     = "ext4"
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { Instance = each.key })
}

resource "aws_cloudwatch_metric_alarm" "disk_critical" {
  for_each = var.create_cwagent_alarms ? var.instances : {}

  alarm_name = "${local.prefix}-ec2-${each.key}-disk-critical"
  alarm_description = <<-DESC
    EC2 instance '${each.key}' disk utilization on ${var.disk_mount_path} > ${var.disk_critical_threshold}%.
    CRITICAL: disk nearly full — application may fail to write logs or data imminently.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "disk_used_percent"
  namespace           = "CWAgent"
  period              = 300
  statistic           = "Average"
  threshold           = var.disk_critical_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    InstanceId = each.value.instance_id
    path       = var.disk_mount_path
    fstype     = "ext4"
  }

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = merge(local.common_tags, { Instance = each.key })
}
