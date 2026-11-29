variable "region" {
  type    = string
  default = "ap-southeast-2"
}
variable "availability_zone" {
  type    = string
  default = "ap-southeast-2a"
}
variable "project" {
  type    = string
  default = "nt548-tf"
}
variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}
variable "public_subnet_cidr" {
  type    = string
  default = "10.0.1.0/24"
}
variable "private_subnet_cidr" {
  type    = string
  default = "10.0.2.0/24"
}
variable "instance_type" {
  type    = string
  default = "t3.micro"
}
variable "public_key_path" {
  type        = string
  description = "Path to your SSH PUBLIC key"
}
variable "my_ip_cidr" {
  type        = string
  description = "Your public IP with /32"
}
