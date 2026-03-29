variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "availability_zone" {
  description = "Availability zone for the primary public subnet"
  type        = string
  default     = "us-east-1a"
}

variable "availability_zone2" {
  description = "Availability zone for the secondary public subnet (required for ALB)"
  type        = string
  default     = "us-east-1b"
}

variable "public_subnet2_cidr" {
  description = "CIDR block for the secondary public subnet"
  type        = string
  default     = "10.0.2.0/24"
}

variable "instance_type" {
  description = "EC2 instance type (t3.medium minimum recommended for Nexus)"
  type        = string
  default     = "t3.medium"
}

variable "key_name" {
  description = "Name of the EC2 key pair for SSH access"
  type        = string
  default     = ""
}

variable "allowed_cidr" {
  description = "CIDR block allowed to access Nexus (restrict in production)"
  type        = string
  default     = "0.0.0.0/0"
}

variable "nexus_version" {
  description = "Sonatype Nexus OSS version to install"
  type        = string
  default     = "3.68.0-04"
}
