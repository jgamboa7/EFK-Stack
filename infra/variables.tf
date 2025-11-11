variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-central-1"
}

variable "eksAdmin" {
  description = "ARN value of the Cluster Admin"
  type        = string
  sensitive   = true
}

variable "cluster_name" {
  type = string
}

variable "vpc_name" {
  type = string
}