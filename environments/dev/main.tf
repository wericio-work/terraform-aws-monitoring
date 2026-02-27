################################################################################
# Dev Environment — Monitoring Stack
#
# Settings tuned for development:
#   - Shorter log retention (14 days application, 7 days VPC flow)
#   - Anomaly detection alarms disabled (not enough history in dev)
#   - CloudWatch Agent alarms disabled (EC2 agents may not be installed)
#   - notify_on_ok = false (reduce noise)
#   - Default thresholds from each module (permissive for dev)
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
  environment = "dev"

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

  # Shorter retention in dev to keep costs low
  application_log_retention_days = 14
  aws_service_log_retention_days = 14
  vpc_flow_log_retention_days    = 7

  warning_sns_topic_arns  = module.sns.warning_actions
  critical_sns_topic_arns = module.sns.critical_actions
  notify_on_ok            = false
}

################################################################################
# EC2 Alarms
################################################################################

module "alarms_ec2" {
  source = "../../modules/alarms-ec2"

  project_name = var.project_name
  environment  = local.environment

  instances = var.ec2_instances

  # Anomaly and CWAgent alarms disabled in dev — enable when agents are confirmed installed
  create_anomaly_alarms = false
  create_cwagent_alarms = false

  warning_sns_topic_arns  = module.sns.warning_actions
  critical_sns_topic_arns = module.sns.critical_actions
  notify_on_ok            = false
}

################################################################################
# RDS Alarms
################################################################################

module "alarms_rds" {
  source = "../../modules/alarms-rds"

  project_name = var.project_name
  environment  = local.environment

  instances = var.rds_instances

  # Use module defaults for thresholds in dev
  warning_sns_topic_arns  = module.sns.warning_actions
  critical_sns_topic_arns = module.sns.critical_actions
  notify_on_ok            = false
}

################################################################################
# App Runner Alarms
################################################################################

module "alarms_app_runner" {
  source = "../../modules/alarms-app-runner"

  project_name = var.project_name
  environment  = local.environment

  services = var.app_runner_services

  # Anomaly detection requires sufficient historical data — disable in dev
  create_anomaly_alarms = false

  warning_sns_topic_arns  = module.sns.warning_actions
  critical_sns_topic_arns = module.sns.critical_actions
  notify_on_ok            = false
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
