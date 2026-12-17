variable "environment" {
  description = "Dev"
  default     = "dev"
}

variable "instance_count" {
  default = 1
}
variable "region" {
  description = "The Aws region"
  default     = "us-west-2"
}

variable "ami_id" {
  description = "The Aws instance"
  type        = string
}

variable "instance_type" {
  type = string
}


variable "key_name" {
  description = "SSH key pair name"
  type        = string
}

variable "private_key_path" {
  description = "Path to SSH public key"
  type        = string

}

variable "cost_center" {
  description = "Billing cost center tag"
  type        = string
  default     = "engineering"
}

variable "owner" {
  description = "Resource owner tag"
  type        = string
  default     = "platform"
}

variable "monthly_budget" {
  description = "Monthly AWS budget for this environment"
  type        = number
  default     = 100
}

variable "budget_notification_emails" {
  description = "Email addresses to notify on AWS budget thresholds"
  type        = list(string)
  default     = []
}

