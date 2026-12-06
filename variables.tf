variable "yc_cloud_id" {
  description = "var.yc_cloud_id"
  type        = string
  sensitive   = true
}

variable "yc_folder_id" {
  description = "var.yc_folder_id"
  type        = string
  sensitive   = true
}

variable "subnet_id" {
  description = "var.subnet_id"
  type        = string
  sensitive   = true
}

variable "zone" {
  description = "ru-central1-d"
  type        = string
  default     = "ru-central1-d"
}

variable "ssh_public_key" {
  description = "/home/matthew/.ssh/id_ed25519.pub"
  type        = string
  sensitive   = true
}
