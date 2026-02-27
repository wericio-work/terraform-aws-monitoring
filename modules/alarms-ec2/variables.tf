variable "project_name" { type = string }
variable "environment"  { type = string }

variable "instances" {
  description = <<-DESC
    Map of logical name => instance attributes.
    The logical name is used in alarm names and must be unique and URL-safe.
    Example:
      instances = {
        "web-1" = { instance_id = "i-0abc123", instance_type = "t3.medium", image_id = "ami-0abc" }
        "web-2" = { instance_id = "i-0def456", instance_type = "t3.medium", image_id = "ami-0abc" }
      }
  DESC
  type = map(object({
    instance_id   = string
    instance_type = optional(string, "")
    image_id      = optional(string, "")
  }))
  default = {}
}

variable "cpu_warning_threshold" {
  description = "CPU utilization % for WARNING alarm"
  type        = number
  default     = 75
}

variable "cpu_critical_threshold" {
  description = "CPU utilization % for CRITICAL alarm"
  type        = number
  default     = 90
}

variable "memory_warning_threshold" {
  description = "Memory utilization % for WARNING alarm (requires CWAgent)"
  type        = number
  default     = 85
}

variable "disk_warning_threshold" {
  description = "Disk utilization % for WARNING alarm (requires CWAgent)"
  type        = number
  default     = 80
}

variable "disk_critical_threshold" {
  description = "Disk utilization % for CRITICAL alarm (requires CWAgent)"
  type        = number
  default     = 90
}

variable "disk_mount_path" {
  description = "Mount path to monitor for disk utilization (CWAgent dimension)"
  type        = string
  default     = "/"
}

variable "create_cwagent_alarms" {
  description = "Create memory and disk alarms (requires CloudWatch Agent installed on instances)"
  type        = bool
  default     = false
}

variable "create_anomaly_alarms" {
  description = "Create network anomaly detection alarms (incurs extra cost; recommended for prod)"
  type        = bool
  default     = false
}

variable "anomaly_detection_band_width" {
  description = "Standard deviations for the anomaly detection band (higher = less sensitive)"
  type        = number
  default     = 2
}

variable "warning_sns_topic_arns" {
  description = "SNS topic ARNs for WARNING alarms"
  type        = list(string)
  default     = []
}

variable "critical_sns_topic_arns" {
  description = "SNS topic ARNs for CRITICAL alarms"
  type        = list(string)
  default     = []
}

variable "notify_on_ok" {
  description = "Send a notification when alarms return to OK state"
  type        = bool
  default     = false
}
