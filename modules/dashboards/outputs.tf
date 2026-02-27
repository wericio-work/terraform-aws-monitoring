output "overview_dashboard_name" {
  description = "Name of the overview (single pane of glass) dashboard"
  value       = aws_cloudwatch_dashboard.overview.dashboard_name
}

output "overview_dashboard_arn" {
  description = "ARN of the overview dashboard"
  value       = aws_cloudwatch_dashboard.overview.dashboard_arn
}

output "app_runner_dashboard_name" {
  description = "Name of the App Runner detail dashboard. Empty string if no services were provided."
  value       = length(aws_cloudwatch_dashboard.app_runner) > 0 ? aws_cloudwatch_dashboard.app_runner[0].dashboard_name : ""
}

output "rds_dashboard_name" {
  description = "Name of the RDS detail dashboard. Empty string if no instances were provided."
  value       = length(aws_cloudwatch_dashboard.rds) > 0 ? aws_cloudwatch_dashboard.rds[0].dashboard_name : ""
}

output "ec2_dashboard_name" {
  description = "Name of the EC2 detail dashboard. Empty string if no instances were provided."
  value       = length(aws_cloudwatch_dashboard.ec2) > 0 ? aws_cloudwatch_dashboard.ec2[0].dashboard_name : ""
}

output "all_dashboard_names" {
  description = "List of all CloudWatch dashboard names created by this module (excludes empty strings for optional dashboards not created)"
  value = compact([
    aws_cloudwatch_dashboard.overview.dashboard_name,
    length(aws_cloudwatch_dashboard.app_runner) > 0 ? aws_cloudwatch_dashboard.app_runner[0].dashboard_name : "",
    length(aws_cloudwatch_dashboard.rds) > 0 ? aws_cloudwatch_dashboard.rds[0].dashboard_name : "",
    length(aws_cloudwatch_dashboard.ec2) > 0 ? aws_cloudwatch_dashboard.ec2[0].dashboard_name : "",
  ])
}
