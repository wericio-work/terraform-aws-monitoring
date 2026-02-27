################################################################################
# SNS Module — Notification Topics
#
# Creates two SNS topics with separate severity levels:
#   critical — immediate action required (pages on-call)
#   warning  — something needs attention soon
#
# Both topics are KMS-encrypted. CloudWatch is granted permission to publish
# via a resource policy. Email and HTTPS (webhook) subscriptions are supported.
################################################################################

locals {
  prefix = "${var.project_name}-${var.environment}"

  common_tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "Terraform"
  }
}

################################################################################
# KMS Key — encrypts all SNS messages at rest
################################################################################

resource "aws_kms_key" "sns" {
  description             = "SNS topic encryption — ${local.prefix}"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  # Must explicitly allow CloudWatch to use the key for publishing alarm notifications
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EnableRootAccess"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${var.aws_account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "AllowCloudWatchService"
        Effect = "Allow"
        Principal = {
          Service = [
            "cloudwatch.amazonaws.com",
            "events.amazonaws.com"
          ]
        }
        Action = [
          "kms:GenerateDataKey*",
          "kms:Decrypt"
        ]
        Resource = "*"
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "${local.prefix}-sns-kms"
  })
}

resource "aws_kms_alias" "sns" {
  name          = "alias/${local.prefix}/sns"
  target_key_id = aws_kms_key.sns.key_id
}

################################################################################
# SNS Topics
################################################################################

resource "aws_sns_topic" "critical" {
  name              = "${local.prefix}-critical-alerts"
  kms_master_key_id = aws_kms_key.sns.id

  tags = merge(local.common_tags, {
    Name     = "${local.prefix}-critical-alerts"
    Severity = "critical"
  })
}

resource "aws_sns_topic" "warning" {
  name              = "${local.prefix}-warning-alerts"
  kms_master_key_id = aws_kms_key.sns.id

  tags = merge(local.common_tags, {
    Name     = "${local.prefix}-warning-alerts"
    Severity = "warning"
  })
}

################################################################################
# SNS Topic Policies — allow CloudWatch alarms to publish
################################################################################

data "aws_iam_policy_document" "sns_publish_policy" {
  statement {
    sid    = "AllowOwnerAccountFullAccess"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.aws_account_id}:root"]
    }
    actions   = ["SNS:*"]
    resources = ["*"]
  }

  statement {
    sid    = "AllowCloudWatchToPublish"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }
    actions   = ["SNS:Publish"]
    resources = ["*"]
    # Restrict to alarms in this account only
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.aws_account_id]
    }
  }
}

resource "aws_sns_topic_policy" "critical" {
  arn    = aws_sns_topic.critical.arn
  policy = data.aws_iam_policy_document.sns_publish_policy.json
}

resource "aws_sns_topic_policy" "warning" {
  arn    = aws_sns_topic.warning.arn
  policy = data.aws_iam_policy_document.sns_publish_policy.json
}

################################################################################
# Email Subscriptions
################################################################################

resource "aws_sns_topic_subscription" "critical_email" {
  for_each  = toset(var.critical_email_endpoints)
  topic_arn = aws_sns_topic.critical.arn
  protocol  = "email"
  endpoint  = each.value
}

resource "aws_sns_topic_subscription" "warning_email" {
  for_each  = toset(var.warning_email_endpoints)
  topic_arn = aws_sns_topic.warning.arn
  protocol  = "email"
  endpoint  = each.value
}

################################################################################
# HTTPS / Webhook Subscriptions (PagerDuty, Opsgenie, Slack via AWS Chatbot)
################################################################################

resource "aws_sns_topic_subscription" "critical_https" {
  count     = var.critical_https_endpoint != "" ? 1 : 0
  topic_arn = aws_sns_topic.critical.arn
  protocol  = "https"
  endpoint  = var.critical_https_endpoint
}

resource "aws_sns_topic_subscription" "warning_https" {
  count     = var.warning_https_endpoint != "" ? 1 : 0
  topic_arn = aws_sns_topic.warning.arn
  protocol  = "https"
  endpoint  = var.warning_https_endpoint
}
