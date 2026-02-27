# terraform-aws-monitoring

Production-ready Terraform modules for AWS monitoring and alerting. Covers CloudWatch dashboards, metric alarms with SNS notifications, and log group lifecycle management for **App Runner**, **RDS PostgreSQL**, and **EC2** workloads.

---

## Table of Contents

1. [Architecture](#architecture)
2. [Repository Structure](#repository-structure)
3. [Alarms Reference](#alarms-reference)
   - [App Runner](#app-runner-alarms)
   - [RDS PostgreSQL](#rds-postgresql-alarms)
   - [EC2](#ec2-alarms)
   - [Log-Derived Alarms](#log-derived-alarms)
4. [Dashboards](#dashboards)
5. [Getting Started](#getting-started)
6. [Environment Configuration](#environment-configuration)
7. [Dev vs Prod Differences](#dev-vs-prod-differences)
8. [Prerequisites](#prerequisites)

---

## Architecture

```
environments/
  dev/  ──► module "sns"            (KMS-encrypted critical + warning topics)
             module "log_groups"    (log groups, metric filters, filter alarms)
             module "alarms_ec2"    (CPU, status checks, network, disk)
             module "alarms_rds"    (CPU, storage, memory, connections, latency)
             module "alarms_app_runner" (5xx, 4xx, latency p99, active instances)
             module "dashboards"    (overview + per-service detail dashboards)
  prod/ ──► same modules, tighter thresholds, anomaly detection, longer retention
```

All alarms publish to two SNS topics (critical / warning). Topics support email subscriptions and HTTPS webhook integrations (PagerDuty, Opsgenie, Slack, etc.). All topics and log groups are encrypted with dedicated KMS CMKs with automatic key rotation.

---

## Repository Structure

```
terraform-aws-monitoring/
├── modules/
│   ├── sns/                   # SNS topics, subscriptions, KMS key
│   ├── log-groups/            # Log groups, retention, metric filters, filter alarms
│   ├── alarms-ec2/            # EC2 metric alarms
│   ├── alarms-rds/            # RDS metric alarms
│   ├── alarms-app-runner/     # App Runner metric alarms + composite alarm
│   └── dashboards/            # CloudWatch dashboards (overview + per-service)
├── environments/
│   ├── dev/                   # Dev environment (permissive thresholds, short retention)
│   │   ├── backend.tf
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   └── terraform.tfvars
│   └── prod/                  # Prod environment (tight thresholds, anomaly alarms)
│       ├── backend.tf
│       ├── main.tf
│       ├── variables.tf
│       ├── outputs.tf
│       └── terraform.tfvars
└── .gitignore
```

---

## Alarms Reference

### App Runner Alarms

Module: `modules/alarms-app-runner`

| Alarm | Metric | Default Threshold | Severity | Why It Matters |
|-------|--------|-------------------|----------|----------------|
| HTTP 5xx Warning | `Http5xxCount` | > 5 / min | Warning | A handful of server errors may be transient; worth watching but not waking anyone up yet. |
| HTTP 5xx Critical | `Http5xxCount` | > 25 / min | Critical | Sustained server errors indicate a broken deployment, unhandled exception, or downstream dependency failure. Page immediately. |
| HTTP 4xx Spike | `Http4xxCount` | > 100 / min | Warning | A sudden spike in client errors often signals a broken API contract after a deploy or a scanning/crawling attack. |
| Latency p99 Warning | `RequestLatency` (p99) | > 1000 ms | Warning | Users at the 99th percentile are experiencing slow responses. Investigate before it spreads. |
| Latency p99 Critical | `RequestLatency` (p99) | > 3000 ms | Critical | 3-second p99 latency means roughly 1 in 100 requests is nearly timing out. This will cause cascading failures if left unaddressed. |
| No Active Instances | `ActiveInstances` (min) | < 1 | Critical | Zero active instances means the service is completely down — no requests can be served. `treat_missing_data = breaching` ensures this fires even if CloudWatch stops receiving data. |
| Request Count Anomaly | `Requests` | ANOMALY_DETECTION_BAND | Warning | Catches unexpected drops in traffic (failed deployments, DNS issues, routing failures) and unexpected spikes (DDoS, viral events). Enabled in prod only. |
| **Composite: ServiceDegraded** | 5xx Critical OR Latency Critical OR No Instances | — | Critical | A composite alarm that combines the three most severe conditions into a single high-signal alert. Reduces duplicate pages when multiple leaf alarms fire simultaneously. |

**Prod overrides:** `http_5xx_warning_threshold = 3`, `http_5xx_critical_threshold = 15`, `latency_p99_warning_ms = 800`, `latency_p99_critical_ms = 2000`, `create_anomaly_alarms = true`.

---

### RDS PostgreSQL Alarms

Module: `modules/alarms-rds`

| Alarm | Metric | Default Threshold | Severity | Why It Matters |
|-------|--------|-------------------|----------|----------------|
| CPU Warning | `CPUUtilization` | > 70% | Warning | Sustained high CPU degrades query performance and leaves no headroom for spikes. |
| CPU Critical | `CPUUtilization` | > 90% | Critical | At 90%+ CPU the database becomes unresponsive. Usually caused by a missing index, N+1 queries, or a runaway background job. |
| Free Storage Warning | `FreeStorageSpace` | < 20 GB | Warning | Gives time to expand storage before it runs out. RDS stops accepting writes when storage is full. |
| Free Storage Critical | `FreeStorageSpace` | < 10 GB | Critical | Immediate action required — the database will stop accepting writes within hours. |
| Freeable Memory | `FreeableMemory` | < 256 MB | Warning | Low memory forces the buffer pool to evict pages, dramatically increasing disk I/O and query latency. |
| Database Connections | `DatabaseConnections` | > 100 | Warning | Connection exhaustion prevents the application from acquiring new connections. Tune `max_connections` and consider PgBouncer if this triggers regularly. |
| Read Latency | `ReadLatency` | > 20 ms avg | Warning | High read latency indicates disk pressure, missing indexes, or an overloaded instance. CloudWatch reports this in seconds; the threshold is converted internally. |
| Write Latency | `WriteLatency` | > 20 ms avg | Warning | High write latency slows commits and can cause application timeouts or deadlocks. |
| Disk Queue Depth | `DiskQueueDepth` | > 10 avg | Warning | A deep I/O queue means the disk cannot keep up with demand. Consider upgrading to gp3/io1 or right-sizing the instance. |
| Replica Lag Warning | `ReplicaLag` | > 30 s | Warning | Read replicas falling behind means stale reads for users hitting the replica. *(Only created when `check_replica_lag = true`.)* |
| Replica Lag Critical | `ReplicaLag` | > 120 s | Critical | A lag of 2+ minutes means replicas are dangerously far behind primary and may not promote safely during failover. |
| Burst Balance | `BurstBalance` | < 20% | Warning | gp2 volumes borrow I/O credits; once depleted, throughput throttles to the baseline. *(Only created when `check_burst_balance = true`.)* |

**Note on units:** `FreeStorageSpace` is reported in bytes; thresholds are specified in GB and converted automatically. `ReadLatency` / `WriteLatency` are reported in seconds; thresholds are specified in milliseconds and converted automatically.

---

### EC2 Alarms

Module: `modules/alarms-ec2`

| Alarm | Metric | Default Threshold | Severity | Why It Matters |
|-------|--------|-------------------|----------|----------------|
| CPU Warning | `CPUUtilization` | > 75% | Warning | Sustained high CPU degrades application response time. Often caused by inefficient code, insufficient instances, or a traffic spike. |
| CPU Critical | `CPUUtilization` | > 90% | Critical | At 90%+ the instance is saturated. The OS may start dropping requests or become unresponsive to SSH. |
| Status Check Failed (Combined) | `StatusCheckFailed` | ≥ 1 | Critical | Fires when either the system or instance status check fails. `treat_missing_data = breaching` ensures it fires if CloudWatch loses contact with the instance. |
| Status Check Failed (System) | `StatusCheckFailed_System` | ≥ 1 | Critical | System checks cover the underlying AWS hardware. A system failure usually requires AWS intervention (instance stop/start to migrate to healthy hardware). |
| Memory Warning | `mem_used_percent` (CWAgent) | > 85% | Warning | High memory pressure causes the OS to swap, dramatically slowing the application. Requires CloudWatch Agent. |
| Disk Warning | `disk_used_percent` (CWAgent) | > 80% | Warning | A full disk causes application crashes, failed writes, and inability to create temp files. Requires CloudWatch Agent. |
| Disk Critical | `disk_used_percent` (CWAgent) | > 90% | Critical | Immediate action required — the instance will start failing writes within hours. |
| Network Anomaly | `NetworkIn` | ANOMALY_DETECTION_BAND | Warning | Catches unexpected drops (instance down, routing issues) and spikes (DDoS, data exfiltration). Enabled in prod only. |

**CWAgent alarms** (memory, disk) require the [CloudWatch Agent](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Install-CloudWatch-Agent.html) to be installed and configured on each instance. Enable with `create_cwagent_alarms = true`.

---

### Log-Derived Alarms

Module: `modules/log-groups`

These alarms are based on CloudWatch Logs metric filters rather than AWS service metrics. They catch application-level problems that infrastructure metrics cannot see.

| Alarm | Filter Pattern | Default Threshold | Severity | Why It Matters |
|-------|----------------|-------------------|----------|----------------|
| Application Error Rate | `?ERROR ?Error ?error` | > 10 per 5 min | Warning | A surge in ERROR log lines often precedes service degradation. Catches bugs that don't surface as HTTP 5xx errors (e.g., background workers, internal queues). |
| Application Fatal | `?FATAL ?CRITICAL ?fatal ?critical ?PANIC` | > 0 per 1 min | Critical | Any FATAL log entry indicates an unrecoverable error. A single occurrence warrants investigation; multiple occurrences indicate a crash loop. |

**Patterns are configurable** via `error_log_filter_pattern` and `fatal_log_filter_pattern` variables. Adjust them to match your application's logging conventions.

---

## Dashboards

Four CloudWatch dashboards are created automatically:

| Dashboard | Purpose |
|-----------|---------|
| `{project}-{env}-overview` | Single pane of glass: alarm status widget + top metrics for all service types. Use this as your incident triage starting point. |
| `{project}-{env}-app-runner` | Deep dive: request rate, error breakdown (4xx + 5xx), active instances, latency percentiles (p50/p95/p99), Log Insights recent errors. |
| `{project}-{env}-rds` | Query performance: CPU with alarm annotations, connections, freeable memory, free storage, read/write latency, disk queue depth, IOPS, Log Insights slow queries. |
| `{project}-{env}-ec2` | Infrastructure health: CPU with alarm annotations, system vs instance status check breakdown, network I/O, disk read/write ops and bytes. |

The per-service dashboards (App Runner, RDS, EC2) are only created if at least one service/instance of that type is provided. The overview dashboard always includes sections only for service types that are configured.

---

## Getting Started

### 1. Prerequisites

- Terraform >= 1.6
- AWS credentials configured (IAM user, role, or SSO profile with permissions listed below)
- An S3 bucket and DynamoDB table for remote state (see [terraform-aws-webapp](../terraform-aws-webapp) bootstrap)
- The App Runner service name and service ID for each service you want to monitor (from App Runner console or Terraform outputs)

### 2. Update the backend

Edit `environments/dev/backend.tf` and `environments/prod/backend.tf` and replace:
- `my-terraform-state-bucket` with your actual S3 bucket name
- `my-terraform-state-lock` with your actual DynamoDB table name
- `us-east-1` with your region if different

### 3. Configure your environment

Edit `environments/dev/terraform.tfvars`:

```hcl
project_name   = "myapp"
aws_region     = "us-east-1"
aws_account_id = "123456789012"

critical_email_endpoints = ["oncall@example.com"]
warning_email_endpoints  = ["team@example.com"]

app_runner_services = {
  "backend" = {
    service_name = "myapp-dev-backend"  # from App Runner console
    service_id   = "abc123def456"       # from App Runner console
  }
}

rds_instances = {
  "primary" = {
    db_instance_identifier = "myapp-dev-postgres"
  }
}
```

### 4. Deploy

```bash
cd environments/dev

terraform init
terraform plan -out dev.tfplan
terraform apply dev.tfplan
```

**After apply:** Each email address in `critical_email_endpoints` and `warning_email_endpoints` will receive an SNS subscription confirmation email. You must click **"Confirm subscription"** in each email before alarms will be delivered.

### 5. Deploy prod

```bash
cd environments/prod

# Edit terraform.tfvars with prod values first
terraform init
terraform plan -out prod.tfplan
terraform apply prod.tfplan
```

---

## Environment Configuration

### Key variables

| Variable | Description |
|----------|-------------|
| `project_name` | Prefix for all resource names |
| `aws_region` | AWS region (must match where your services live) |
| `aws_account_id` | Account ID used in KMS and SNS topic policies |
| `critical_email_endpoints` | List of emails for CRITICAL alarm notifications |
| `warning_email_endpoints` | List of emails for WARNING alarm notifications |
| `critical_https_endpoint` | PagerDuty / Opsgenie / Slack HTTPS webhook for CRITICAL |
| `warning_https_endpoint` | HTTPS webhook for WARNING |
| `app_runner_services` | Map of logical name ⇒ `{service_name, service_id}` |
| `rds_instances` | Map of logical name ⇒ `{db_instance_identifier, check_replica_lag, check_burst_balance}` |
| `ec2_instances` | Map of logical name ⇒ `{instance_id}` (leave empty if not applicable) |
| `application_log_groups` | Map of service name ⇒ `{}` for managed log groups with metric filters |
| `app_runner_service_names` | Map of logical name ⇒ App Runner service name (for log group retention) |
| `rds_instance_identifiers` | Map of logical name ⇒ RDS DB identifier (for log group retention) |
| `vpc_flow_log_group_name` | Existing VPC flow log group name (for retention management only) |

### Finding App Runner service_id

```bash
aws apprunner list-services --query 'ServiceSummaryList[*].{Name:ServiceName,ID:ServiceId}' --output table
```

### Finding RDS DB identifier

```bash
aws rds describe-db-instances --query 'DBInstances[*].DBInstanceIdentifier' --output table
```

---

## Dev vs Prod Differences

| Setting | Dev | Prod |
|---------|-----|------|
| Application log retention | 14 days | 90 days |
| AWS service log retention | 14 days | 60 days |
| VPC flow log retention | 7 days | 30 days |
| Error count warning threshold | 10 per 5 min | 5 per 5 min |
| 5xx warning threshold | 5 / min | 3 / min |
| 5xx critical threshold | 25 / min | 15 / min |
| Latency p99 warning | 1000 ms | 800 ms |
| Latency p99 critical | 3000 ms | 2000 ms |
| Max connections warning | 100 | 200 |
| Anomaly detection alarms | Disabled | Enabled |
| CloudWatch Agent alarms | Disabled | Enabled |
| notify_on_ok | false | true |

---

## Prerequisites

### Required IAM permissions

The Terraform deployment role needs these permissions:

```
cloudwatch:PutDashboard, cloudwatch:PutMetricAlarm, cloudwatch:PutCompositeAlarm,
cloudwatch:DeleteAlarms, cloudwatch:DeleteDashboards
logs:CreateLogGroup, logs:PutRetentionPolicy, logs:PutMetricFilter, logs:DeleteMetricFilter
sns:CreateTopic, sns:Subscribe, sns:SetTopicAttributes, sns:GetTopicAttributes
kms:CreateKey, kms:DescribeKey, kms:PutKeyPolicy, kms:EnableKeyRotation,
kms:CreateAlias, kms:ScheduleKeyDeletion
```

### CloudWatch Agent (EC2 only)

Memory and disk alarms require the CloudWatch Agent to be installed and configured on each EC2 instance. Follow the [AWS documentation](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Install-CloudWatch-Agent.html) or use AWS Systems Manager to deploy it at scale.

The instance profile must include the `CloudWatchAgentServerPolicy` managed policy.
