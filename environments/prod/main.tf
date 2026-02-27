################################################################################
# Prod Environment — Monitoring Stack
#
# Settings tuned for production:
#   - Extended log retention (90 days application, 60 days service, 30 days VPC)
#   - Anomaly detection alarms enabled (request count + network anomalies)
#   - CloudWatch Agent alarms enabled (assumes CWAgent is installed on EC2)
#   - notify_on_ok = true (confirm recovery after an incident)
#   - Tighter thresholds on key metrics vs dev defaults
################################################################################

terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

locals {
  environment = "prod"

  # Convert map inputs to the list-of-objects format required by the dashboards module.
  # The logical key (map key) becomes the display label.
  app_runner_service_list = [
    for k, v in var.app_runner_services : {
      service_name = v.service_name
      service_id   = v.service_id
      label        = k
    }
  ]

  rds_instance_list = [
    for k, v in var.rds_instances : {
      db_instance_identifier = v.db_instance_identifier
      label                  = k
    }
  ]

  ec2_instance_list = [
    for k, v in var.ec2_instances : {
      instance_id = v.instance_id
      label       = k
    }
  ]
}

################################################################################
# SNS Topics
################################################################################

module "sns" {
  source = "../../modules/sns"

  project_name   = var.project_name
  environment    = local.environment
  aws_account_id = var.aws_account_id
  aws_region     = var.aws_region

  critical_email_endpoints = var.critical_email_endpoints
  warning_email_endpoints  = var.warning_email_endpoints
  critical_https_endpoint  = var.critical_https_endpoint
  warning_https_endpoint   = var.warning_https_endpoint
}

################################################################################
# Log Groups, Metric Filters & Filter Alarms
################################################################################

module "log_groups" {
  source = "../../modules/log-groups"

  project_name   = var.project_name
  environment    = local.environment
  aws_account_id = var.aws_account_id
  aws_region     = var.aws_region

  application_log_groups   = var.application_log_groups
  app_runner_service_names = var.app_runner_service_names
  rds_instance_identifiers = var.rds_instance_identifiers
  vpc_flow_log_group_name  = var.vpc_flow_log_group_name

  # Extended retention in prod for compliance and post-incident forensics
  application_log_retention_days = 90
  aws_service_log_retention_days = 60
  vpc_flow_log_retention_days    = 30

  # Tighter error threshold in prod — 5 errors per 5 min (vs 10 in dev)
  error_count_warning_threshold = 5

  warning_sns_topic_arns  = module.sns.warning_actions
  critical_sns_topic_arns = module.sns.critical_actions
  notify_on_ok            = true
}

################################################################################
# EC2 Alarms
################################################################################

module "alarms_ec2" {
  source = "../../modules/alarms-ec2"

  project_name = var.project_name
  environment  = local.environment

  instances = var.ec2_instances

  # Network anomaly alarms — enabled in prod to catch unexpected traffic patterns
  create_anomaly_alarms        = true
  anomaly_detection_band_width = 3 # wider band = less sensitive = fewer false positives

  # CloudWatch Agent alarms — requires CWAgent installed and configured on every instance
  create_cwagent_alarms = true

  # Slightly tighter CPU threshold for prod (75 warning, 90 critical are the defaults; keep defaults)

  warning_sns_topic_arns  = module.sns.warning_actions
  critical_sns_topic_arns = module.sns.critical_actions
  notify_on_ok            = true
}

################################################################################
# RDS Alarms
################################################################################

module "alarms_rds" {
  source = "../../modules/alarms-rds"

  project_name = var.project_name
  environment  = local.environment

  instances = var.rds_instances

  # Tighter connection threshold in prod (tune based on max_connections for your instance class)
  max_connections_warning = 200

  warning_sns_topic_arns  = module.sns.warning_actions
  critical_sns_topic_arns = module.sns.critical_actions
  notify_on_ok            = true
}

################################################################################
# App Runner Alarms
################################################################################

module "alarms_app_runner" {
  source = "../../modules/alarms-app-runner"

  project_name = var.project_name
  environment  = local.environment

  services = var.app_runner_services

  # Request count anomaly detection — catches traffic drops (deploys, DDoS, routing failures)
  create_anomaly_alarms        = true
  anomaly_detection_band_width = 3

  # Tighter 5xx thresholds for prod (lower noise tolerance)
  http_5xx_warning_threshold  = 3
  http_5xx_critical_threshold = 15

  # Tighter latency thresholds for prod
  latency_p99_warning_ms  = 800
  latency_p99_critical_ms = 2000

  warning_sns_topic_arns  = module.sns.warning_actions
  critical_sns_topic_arns = module.sns.critical_actions
  notify_on_ok            = true
}

################################################################################
# CloudWatch Dashboards
################################################################################

module "dashboards" {
  source = "../../modules/dashboards"

  project_name = var.project_name
  environment  = local.environment
  aws_region   = var.aws_region

  app_runner_services = local.app_runner_service_list
  rds_instances       = local.rds_instance_list
  ec2_instances       = local.ec2_instance_list

  # Pass log group names so Log Insights widgets have a source to query
  app_runner_log_group_names = values(module.log_groups.app_runner_log_group_names)
  rds_log_group_names        = values(module.log_groups.rds_log_group_names)

  # Combine all alarm ARNs for the alarm status widget on the overview dashboard
  all_alarm_arns = concat(
    module.log_groups.all_alarm_arns,
    module.alarms_ec2.all_alarm_arns,
    module.alarms_rds.all_alarm_arns,
    module.alarms_app_runner.all_alarm_arns,
  )
}
