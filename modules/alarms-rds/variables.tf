variable "project_name" { type = string }
variable "environment"  { type = string }

variable "instances" {
  description = <<-DESC
    Map of logical name => RDS instance attributes.
    Set check_replica_lag = true for read replicas.
    Set check_burst_balance = true for gp2 storage volumes.
    Example:
      instances = {
        "primary" = {
          db_instance_identifier = "myapp-prod-postgres"
          check_replica_lag      = false
          check_burst_balance    = false
        }
        "replica" = {
          db_instance_identifier = "myapp-prod-postgres-replica"
          check_replica_lag      = true
          check_burst_balance    = false
        }
      }
  DESC
  type = map(object({
    db_instance_identifier = string
    check_replica_lag      = optional(bool, false)
    check_burst_balance    = optional(bool, false)
  }))
  default = {}
}

variable "cpu_warning_threshold" {
  description = "CPU utilization % threshold for WARNING alarm"
  type        = number
  default     = 70
}

variable "cpu_critical_threshold" {
  description = "CPU utilization % threshold for CRITICAL alarm"
  type        = number
  default     = 90
}

variable "free_storage_warning_gb" {
  description = "Free storage GB threshold for WARNING alarm"
  type        = number
  default     = 20
}

variable "free_storage_critical_gb" {
  description = "Free storage GB threshold for CRITICAL alarm"
  type        = number
  default     = 10
}

variable "freeable_memory_warning_mb" {
  description = "Freeable memory MB threshold for WARNING alarm"
  type        = number
  default     = 256
}

variable "max_connections_warning" {
  description = "Database connection count for WARNING alarm"
  type        = number
  default     = 100
}

variable "read_latency_warning_ms" {
  description = "Average read latency in milliseconds for WARNING alarm"
  type        = number
  default     = 20
}

variable "write_latency_warning_ms" {
  description = "Average write latency in milliseconds for WARNING alarm"
  type        = number
  default     = 20
}

variable "disk_queue_depth_threshold" {
  description = "Average disk queue depth for WARNING alarm"
  type        = number
  default     = 10
}

variable "replica_lag_warning_seconds" {
  description = "Replica lag in seconds for WARNING alarm"
  type        = number
  default     = 30
}

variable "replica_lag_critical_seconds" {
  description = "Replica lag in seconds for CRITICAL alarm"
  type        = number
  default     = 120
}

variable "burst_balance_warning_threshold" {
  description = "EBS burst balance % below which WARNING alarm fires (gp2 only)"
  type        = number
  default     = 20
}

variable "warning_sns_topic_arns" {
  type    = list(string)
  default = []
}

variable "critical_sns_topic_arns" {
  type    = list(string)
  default = []
}

variable "notify_on_ok" {
  type    = bool
  default = false
}
