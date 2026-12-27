# ==============================================================================
# FILE: variables.tf
# ==============================================================================

variable "location" {
  description = "Azure region."
  type        = string
  default     = "centralus"
}

variable "dns_zone" {
  description = "AD DNS domain."
  type        = string
  default     = "mcloud.mikecloud.com"
}

variable "realm" {
  description = "Kerberos realm: the DNS domain in upper case."
  type        = string
  default     = "MCLOUD.MIKECLOUD.COM"
}

variable "netbios" {
  description = "NetBIOS (short) domain name."
  type        = string
  default     = "MCLOUD"
}

variable "user_base_dn" {
  description = "Where the users live in the directory."
  type        = string
  default     = "CN=Users,DC=mcloud,DC=mikecloud,DC=com"
}

# apply.sh sets this to the address of the machine it runs on. The default
# admits nobody from outside. Sensitive, so plans don't print a home IP.
variable "admin_cidr" {
  description = "Source allowed to RDP and SSH to the client VMs."
  type        = string
  default     = "10.0.0.0/23"
  sensitive   = true
}
