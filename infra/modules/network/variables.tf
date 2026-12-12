variable "name" {
  type = string
}

variable "cluster_name" {
  type        = string
  description = "Used for the Kubernetes subnet discovery tags."
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "az_count" {
  type    = number
  default = 2
}
