################################################################################
# Log Groups Module
#
# Responsibilities:
#   1. Manage CloudWatch Log Group retention for AWS-created groups (App Runner,
#      RDS, VPC flow logs) — AWS creates these automatically but leaves retention
#      at "Never expire" by default, which causes unbounded storage costs.
#   2. Create custom log groups for application-level structured logging.
#   3. Attach CloudWatch Logs Metric Filters that convert log patterns (ERROR,
#      CRITICAL, slow-query) into CloudWatch metrics.
#   4. Create alarms on those custom metrics so log-level problems page on-call.
################################################################################

locals {
  prefix      = "${var.project_name}-${var.environment}"
  namespace   = "${var.project_name}/Application"

  common_tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "Terraform"
  }
}

################################################################################
# KMS Key for log group encryption
################################################################################

resource "aws_kms_key" "logs" {
  description             = "CloudWatch Logs encryption — ${local.prefix}"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EnableRootAccess"
        Effect = "Allow"
        Principal = { AWS = "arn:aws:iam::${var.aws_account_id}:root" }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "AllowCloudWatchLogs"
        Effect = "Allow"
        Principal = {
          Service = "logs.${var.aws_region}.amazonaws.com"
        }
        Action = [
          "kms:Encrypt*",
          "kms:Decrypt*",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:Describe*"
        ]
        Resource = "*"
        Condition = {
          ArnLike = {
            "kms:EncryptionContext:aws:logs:arn" = "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:*"
          }
        }
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "${local.prefix}-logs-kms"
  })
}

resource "aws_kms_alias" "logs" {
  name          = "alias/${local.prefix}/logs"
  target_key_id = aws_kms_key.logs.key_id
}

################################################################################
# Custom Application Log Groups
# One group per service — structured JSON logs from the app container
################################################################################

resource "aws_cloudwatch_log_group" "application" {
  for_each = var.application_log_groups

  name              = "/app/${var.project_name}/${var.environment}/${each.key}"
  retention_in_days = var.application_log_retention_days
  kms_key_id        = aws_kms_key.logs.arn

  tags = merge(local.common_tags, {
    Name    = "/app/${var.project_name}/${var.environment}/${each.key}"
    Service = each.key
  })
}

################################################################################
# Manage Retention on AWS-Managed Log Groups
# These groups are auto-created by AWS services; we cannot KMS-encrypt them
# but we can set retention to avoid paying for logs stored forever.
################################################################################

resource "aws_cloudwatch_log_group" "app_runner" {
  for_each = var.app_runner_service_names

  # App Runner log group name format used by AWS
  name              = "/aws/apprunner/${each.value}/application"
  retention_in_days = var.aws_service_log_retention_days

  tags = merge(local.common_tags, {
    Name    = "/aws/apprunner/${each.value}/application"
    Service = each.key
  })
}

resource "aws_cloudwatch_log_group" "rds" {
  for_each = var.rds_instance_identifiers

  # RDS PostgreSQL log group name format
  name              = "/aws/rds/instance/${each.value}/postgresql"
  retention_in_days = var.aws_service_log_retention_days

  tags = merge(local.common_tags, {
    Name    = "/aws/rds/instance/${each.value}/postgresql"
    Service = each.key
  })
}

resource "aws_cloudwatch_log_group" "vpc_flow_logs" {
  count = var.vpc_flow_log_group_name != "" ? 1 : 0

  name              = var.vpc_flow_log_group_name
  retention_in_days = var.vpc_flow_log_retention_days

  tags = merge(local.common_tags, {
    Name = var.vpc_flow_log_group_name
  })
}

################################################################################
# Metric Filters — Application Log Groups
# Converts log message patterns into CloudWatch metrics so alarms can fire
# on log-level events without polling the logs directly.
################################################################################

resource "aws_cloudwatch_log_metric_filter" "error_count" {
  for_each = var.application_log_groups

  name           = "${local.prefix}-${each.key}-error-count"
  log_group_name = aws_cloudwatch_log_group.application[each.key].name
  pattern        = var.error_log_filter_pattern

  metric_transformation {
    name          = "${each.key}-ErrorCount"
    namespace     = local.namespace
    value         = "1"
    default_value = "0"
    unit          = "Count"
  }
}

resource "aws_cloudwatch_log_metric_filter" "fatal_count" {
  for_each = var.application_log_groups

  name           = "${local.prefix}-${each.key}-fatal-count"
  log_group_name = aws_cloudwatch_log_group.application[each.key].name
  pattern        = var.fatal_log_filter_pattern

  metric_transformation {
    name          = "${each.key}-FatalCount"
    namespace     = local.namespace
    value         = "1"
    default_value = "0"
    unit          = "Count"
  }
}

resource "aws_cloudwatch_log_metric_filter" "slow_request_count" {
  for_each = var.application_log_groups

  name           = "${local.prefix}-${each.key}-slow-request-count"
  log_group_name = aws_cloudwatch_log_group.application[each.key].name
  pattern        = var.slow_request_log_filter_pattern

  metric_transformation {
    name          = "${each.key}-SlowRequestCount"
    namespace     = local.namespace
    value         = "1"
    default_value = "0"
    unit          = "Count"
  }
}

################################################################################
# Metric Filters — App Runner Log Groups (applied to AWS-managed groups)
################################################################################

resource "aws_cloudwatch_log_metric_filter" "app_runner_error" {
  for_each = var.app_runner_service_names

  name           = "${local.prefix}-apprunner-${each.key}-error"
  log_group_name = aws_cloudwatch_log_group.app_runner[each.key].name
  pattern        = var.error_log_filter_pattern

  metric_transformation {
    name          = "AppRunner-${each.key}-ErrorCount"
    namespace     = local.namespace
    value         = "1"
    default_value = "0"
    unit          = "Count"
  }
}

################################################################################
# Alarms on Log-Derived Metrics
################################################################################

# Error rate alarm — fires when applications log sustained ERROR messages
resource "aws_cloudwatch_metric_alarm" "application_error_rate" {
  for_each = var.application_log_groups

  alarm_name        = "${local.prefix}-${each.key}-log-error-rate"
  alarm_description = <<-DESC
    Service '${each.key}' is logging ERROR messages at a sustained rate.
    Check application logs: /app/${var.project_name}/${var.environment}/${each.key}
    Possible causes: unhandled exceptions, downstream dependency failures, bad input.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "${each.key}-ErrorCount"
  namespace           = local.namespace
  period              = 300
  statistic           = "Sum"
  threshold           = var.error_count_warning_threshold
  treat_missing_data  = "notBreaching"

  alarm_actions = var.warning_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.warning_sns_topic_arns : []

  tags = local.common_tags
}

# Fatal/critical alarm — fires immediately on any FATAL/CRITICAL log line
resource "aws_cloudwatch_metric_alarm" "application_fatal" {
  for_each = var.application_log_groups

  alarm_name        = "${local.prefix}-${each.key}-log-fatal"
  alarm_description = <<-DESC
    Service '${each.key}' has logged a FATAL or CRITICAL error.
    Check application logs immediately: /app/${var.project_name}/${var.environment}/${each.key}
    This alarm fires on the first occurrence — no sustained rate required.
  DESC

  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "${each.key}-FatalCount"
  namespace           = local.namespace
  period              = 60
  statistic           = "Sum"
  threshold           = 0
  treat_missing_data  = "notBreaching"

  alarm_actions = var.critical_sns_topic_arns
  ok_actions    = var.notify_on_ok ? var.critical_sns_topic_arns : []

  tags = local.common_tags
}
