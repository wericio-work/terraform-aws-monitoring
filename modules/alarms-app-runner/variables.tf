variable "project_name" { type = string }
variable "environment"  { type = string }

variable "services" {
  description = <<-DESC
    Map of logical name => App Runner service attributes.
    service_name and service_id come from the App Runner console or Terraform outputs.
    Example:
      services = {
        "backend" = {
          service_name = "myapp-prod-backend"
          service_id   = "abc123def456"
        }
      }
  DESC
  type = map(object({
    service_name = string
    service_id   = string
  }))
  default = {}
}

variable "http_5xx_warning_threshold" {
  description = "5xx error count per minute for WARNING alarm"
  type        = number
  default     = 5
}

variable "http_5xx_critical_threshold" {
  description = "5xx error count per minute for CRITICAL alarm"
  type        = number
  default     = 25
}

variable "http_4xx_spike_threshold" {
  description = "4xx error count per minute for the spike WARNING alarm"
  type        = number
  default     = 100
}

variable "latency_p99_warning_ms" {
  description = "p99 request latency in milliseconds for WARNING alarm"
  type        = number
  default     = 1000
}

variable "latency_p99_critical_ms" {
  description = "p99 request latency in milliseconds for CRITICAL alarm"
  type        = number
  default     = 3000
}

variable "create_anomaly_alarms" {
  description = "Create request count anomaly detection alarms (recommended for prod)"
  type        = bool
  default     = false
}

variable "anomaly_detection_band_width" {
  description = "Standard deviations for the anomaly detection band"
  type        = number
  default     = 2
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
