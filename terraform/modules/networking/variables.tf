# Módulo Networking — Variáveis de entrada
#
# TODO: preencher ssh_allowed_cidr no terraform.tfvars com o IP público do
# operador em notação /32 (ex.: "203.0.113.10/32") antes do terraform plan.

variable "project_name" {
  description = "Nome do projeto usado como prefixo nas tags dos recursos (ex.: moodle-challenge)."
  type        = string
  default     = "moodle-challenge"
}

variable "vpc_cidr" {
  description = "Bloco CIDR IPv4 da VPC em notação /16 (ex.: 10.0.0.0/16)."
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "Lista de blocos CIDR das subnets públicas, na ordem das AZs (ex.: [\"10.0.1.0/24\", \"10.0.2.0/24\"])."
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "Lista de blocos CIDR das subnets privadas, na ordem das AZs (ex.: [\"10.0.11.0/24\", \"10.0.12.0/24\"])."
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]
}

variable "azs" {
  description = "Lista de zonas de disponibilidade em us-east-1 (ex.: [\"us-east-1a\", \"us-east-1b\"])."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "ssh_allowed_cidr" {
  description = "CIDR IPv4 autorizado para acesso SSH na porta 22, restrito ao IP do operador (ex.: \"203.0.113.10/32\")."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.ssh_allowed_cidr))
    error_message = "ssh_allowed_cidr deve ser um bloco CIDR IPv4 válido (ex.: \"203.0.113.10/32\")."
  }

  validation {
    condition     = var.ssh_allowed_cidr != "0.0.0.0/0"
    error_message = "ssh_allowed_cidr não pode ser 0.0.0.0/0: informe um CIDR restrito ao IP do operador, de preferência um /32."
  }
}
