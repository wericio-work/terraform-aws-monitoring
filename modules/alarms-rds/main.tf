################################################################################
# RDS Alarms Module
#
# Alarm coverage per instance:
#   CPU         — high utilization degrades query performance
#   Storage     — full disk puts the DB in read-only mode
#   Memory      — buffer pool eviction causes disk-backed queries
#   Connections — pool exhaustion blocks new application connections
#   Latency     — elevated read/write latency indicates I/O saturation
#   Queue depth — deep disk queue is a leading indicator before latency spikes
#   Replica lag — read replicas serving stale data (if replica_lag_check=true)
#   Burst balance — gp2 volumes deplete burst credits under sustained load
################################################################################

locals {
  prefix = "${var.project_name}-${var.environment}"

  common_tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "Terraform"
    AlarmType   = "RDS"
  }
}

################################################################################
# CPU Utilization
#
# WHY: RDS CPU saturation stalls query execution and autovacuum.
# RDS uses a lower warning threshold (70%) than EC2 because the query planner
# and autovacuum need CPU headroom to function correctly.
################################################################################

resource "aws_cloudwatch_metric_alarm" "cpu_warning" {
  for_each = var.instances

  alarm_name = "${local.prefix}-rds-${each.key}-cpu-warning"
  alarm_description = <<-DESC
    RDS '${each.key}' (${each.value.db_instance_identifier}) CPU > ${var.cpu_warning_threshold}%.
    Sustained high CPU may slow queries and starve autovacuum.
    Action: check pg_stat_activity for long-running queries; consider read replicas or instance upgrade.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_warning_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

resource "aws_cloudwatch_metric_alarm" "cpu_critical" {
  for_each = var.instances

  alarm_name = "${local.prefix}-rds-${each.key}-cpu-critical"
  alarm_description = <<-DESC
    RDS '${each.key}' CPU > ${var.cpu_critical_threshold}%. CRITICAL: queries are likely failing.
    Action: identify and kill long-running queries; scale up instance class immediately.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.cpu_critical_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

################################################################################
# Free Storage Space
#
# WHY: When RDS runs out of storage, it switches the instance to read-only
# mode — writes and DDL statements will fail completely until space is freed.
# This is catastrophic for the application.
# - WARNING at 20 GB: time to plan a response
# - CRITICAL at 10 GB: act now (expand storage or clean up data)
################################################################################

resource "aws_cloudwatch_metric_alarm" "storage_warning" {
  for_each = var.instances

  alarm_name = "${local.prefix}-rds-${each.key}-storage-warning"
  alarm_description = <<-DESC
    RDS '${each.key}' free storage space < ${var.free_storage_warning_gb} GB.
    Plan to expand storage or clean up data before it becomes critical.
    Action: check table sizes, review data retention, or modify instance storage allocation.
  DESC

  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  # Convert GB to bytes (CloudWatch reports in bytes)
  threshold           = var.free_storage_warning_gb * 1024 * 1024 * 1024
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

resource "aws_cloudwatch_metric_alarm" "storage_critical" {
  for_each = var.instances

  alarm_name = "${local.prefix}-rds-${each.key}-storage-critical"
  alarm_description = <<-DESC
    RDS '${each.key}' free storage < ${var.free_storage_critical_gb} GB. CRITICAL.
    DB will go read-only when storage is exhausted — ALL WRITES WILL FAIL.
    Action: immediately expand storage via AWS console (ModifyDBInstance) or clean up data.
  DESC

  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "FreeStorageSpace"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.free_storage_critical_gb * 1024 * 1024 * 1024
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

################################################################################
# Freeable Memory
#
# WHY: RDS uses available memory as a buffer pool (shared_buffers + OS cache).
# When freeable memory is low, PostgreSQL must fetch pages from disk instead
# of serving them from memory, causing latency to spike dramatically.
################################################################################

resource "aws_cloudwatch_metric_alarm" "memory_warning" {
  for_each = var.instances

  alarm_name = "${local.prefix}-rds-${each.key}-memory-warning"
  alarm_description = <<-DESC
    RDS '${each.key}' freeable memory < ${var.freeable_memory_warning_mb} MB.
    Low memory causes buffer pool eviction — queries will slow significantly.
    Action: review connection count (each connection uses ~5-10 MB), check for memory leaks,
    or upgrade to a larger instance class with more RAM.
  DESC

  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "FreeableMemory"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.freeable_memory_warning_mb * 1024 * 1024
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

################################################################################
# Database Connections
#
# WHY: Each idle PostgreSQL connection consumes ~5–10 MB of memory and a
# backend process. When connections approach max_connections, new connections
# are refused — the application cannot reach the database at all.
################################################################################

resource "aws_cloudwatch_metric_alarm" "connections_warning" {
  for_each = var.instances

  alarm_name = "${local.prefix}-rds-${each.key}-connections-warning"
  alarm_description = <<-DESC
    RDS '${each.key}' connection count > ${var.max_connections_warning}.
    High connection count can exhaust max_connections and cause OOM issues.
    Action: implement connection pooling (PgBouncer/RDS Proxy), review idle connections,
    or increase max_connections parameter (requires instance restart).
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.max_connections_warning
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

################################################################################
# Read and Write Latency
#
# WHY: Query latency directly impacts application response time.
# Latency above 20 ms average indicates I/O contention, missing indexes,
# or storage performance issues. Above 100 ms is unacceptable for OLTP.
################################################################################

resource "aws_cloudwatch_metric_alarm" "read_latency_warning" {
  for_each = var.instances

  alarm_name = "${local.prefix}-rds-${each.key}-read-latency-warning"
  alarm_description = <<-DESC
    RDS '${each.key}' average read latency > ${var.read_latency_warning_ms} ms.
    Elevated read latency indicates I/O pressure, missing indexes, or large sequential scans.
    Action: check pg_stat_user_tables for seq_scan counts; review slow query logs; check IOPS.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "ReadLatency"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  # CloudWatch reports ReadLatency in seconds
  threshold           = var.read_latency_warning_ms / 1000.0
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

resource "aws_cloudwatch_metric_alarm" "write_latency_warning" {
  for_each = var.instances

  alarm_name = "${local.prefix}-rds-${each.key}-write-latency-warning"
  alarm_description = <<-DESC
    RDS '${each.key}' average write latency > ${var.write_latency_warning_ms} ms.
    High write latency can back up connection queues, causing application timeouts.
    Action: check for lock contention (pg_locks); review WAL pressure; check IOPS provisioning.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "WriteLatency"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.write_latency_warning_ms / 1000.0
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

################################################################################
# Disk Queue Depth
#
# WHY: DiskQueueDepth measures how many I/O operations are waiting for the
# disk. A growing queue means the storage subsystem cannot keep up with demand
# and is a leading indicator of latency spikes before they become visible to
# the application.
################################################################################

resource "aws_cloudwatch_metric_alarm" "disk_queue_depth" {
  for_each = var.instances

  alarm_name = "${local.prefix}-rds-${each.key}-disk-queue-depth"
  alarm_description = <<-DESC
    RDS '${each.key}' disk queue depth > ${var.disk_queue_depth_threshold}.
    Deep I/O queue is a leading indicator of latency spikes. Storage is becoming a bottleneck.
    Action: consider provisioning more IOPS (gp3 or io1/io2); review query patterns for full scans.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "DiskQueueDepth"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.disk_queue_depth_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

################################################################################
# Replica Lag (Read Replicas)
#
# WHY: Application reads routed to a lagging replica return stale data.
# Severe lag means the replica may never catch up if writes are outpacing
# replication bandwidth. Only created when replica_lag_check = true.
################################################################################

resource "aws_cloudwatch_metric_alarm" "replica_lag_warning" {
  for_each = {
    for k, v in var.instances : k => v if lookup(v, "check_replica_lag", false)
  }

  alarm_name = "${local.prefix}-rds-${each.key}-replica-lag-warning"
  alarm_description = <<-DESC
    RDS '${each.key}' replica lag > ${var.replica_lag_warning_seconds} seconds.
    Reads from this replica are returning data that is ${var.replica_lag_warning_seconds}+ seconds stale.
    Action: reduce write load on primary, increase replica instance size, or route reads to primary temporarily.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 3
  metric_name         = "ReplicaLag"
  namespace           = "AWS/RDS"
  period              = 60
  statistic           = "Average"
  threshold           = var.replica_lag_warning_seconds
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

resource "aws_cloudwatch_metric_alarm" "replica_lag_critical" {
  for_each = {
    for k, v in var.instances : k => v if lookup(v, "check_replica_lag", false)
  }

  alarm_name = "${local.prefix}-rds-${each.key}-replica-lag-critical"
  alarm_description = <<-DESC
    RDS '${each.key}' replica lag > ${var.replica_lag_critical_seconds} seconds. CRITICAL.
    Replica is severely lagged — stale reads are a significant risk.
    Action: stop routing reads to this replica immediately; investigate replication health.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "ReplicaLag"
  namespace           = "AWS/RDS"
  period              = 60
  statistic           = "Average"
  threshold           = var.replica_lag_critical_seconds
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}

################################################################################
# Burst Balance (gp2 volumes only)
#
# WHY: gp2 EBS volumes earn I/O credits over time and spend them during bursts.
# When credits are exhausted the volume is throttled to its baseline rate
# (3 IOPS/GB). A db.t3.small with a 20 GB volume has only 60 IOPS baseline —
# barely enough for a lightly loaded application. Migrating to gp3 avoids this
# entirely (gp3 has no burst concept).
################################################################################

resource "aws_cloudwatch_metric_alarm" "burst_balance_warning" {
  for_each = {
    for k, v in var.instances : k => v if lookup(v, "check_burst_balance", false)
  }

  alarm_name = "${local.prefix}-rds-${each.key}-burst-balance-warning"
  alarm_description = <<-DESC
    RDS '${each.key}' EBS burst balance < ${var.burst_balance_warning_threshold}%.
    gp2 volume is depleting I/O credits. When exhausted, IOPS throttles to 3 IOPS/GB baseline.
    Action: migrate volume type to gp3 (no burst concept, more predictable), or reduce I/O load.
  DESC

  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "BurstBalance"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = var.burst_balance_warning_threshold
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = each.value.db_instance_identifier
  }

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = merge(local.common_tags, { DBInstance = each.key })
}
