output "critical_topic_arn" {
  description = "ARN of the CRITICAL alerts SNS topic"
  value       = aws_sns_topic.critical.arn
}

output "warning_topic_arn" {
  description = "ARN of the WARNING alerts SNS topic"
  value       = aws_sns_topic.warning.arn
}

output "critical_topic_name" {
  description = "Name of the CRITICAL alerts SNS topic"
  value       = aws_sns_topic.critical.name
}

output "warning_topic_name" {
  description = "Name of the WARNING alerts SNS topic"
  value       = aws_sns_topic.warning.name
}

output "kms_key_arn" {
  description = "ARN of the KMS key used to encrypt SNS topics"
  value       = aws_kms_key.sns.arn
}

# Convenience: pass these lists directly into alarm module alarm_actions parameters
output "critical_actions" {
  description = "List containing the critical SNS topic ARN — pass directly to alarm_actions"
  value       = [aws_sns_topic.critical.arn]
}

output "warning_actions" {
  description = "List containing the warning SNS topic ARN — pass directly to alarm_actions"
  value       = [aws_sns_topic.warning.arn]
}
