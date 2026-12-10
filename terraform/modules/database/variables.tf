# Módulo Database — Variáveis de entrada
#
# TODO: fornecer db_username e db_password via terraform.tfvars local
# (não versionado); ambos são sensitive e não possuem default.

variable "project_name" {
  description = "Prefixo usado nos nomes/tags dos recursos do banco (ex.: moodle-challenge)."
  type        = string
  default     = "moodle-challenge"
}

variable "environment" {
  description = "Ambiente de implantação usado nas tags (ex.: dev, prod)."
  type        = string
  default     = "dev"
}

variable "private_subnet_ids" {
  description = "IDs das 2 subnets privadas (us-east-1a, us-east-1b) vindas do módulo networking."
  type        = list(string)

  validation {
    condition     = length(var.private_subnet_ids) == 2
    error_message = "private_subnet_ids deve conter exatamente 2 subnets em AZs distintas (us-east-1a e us-east-1b)."
  }
}

variable "db_security_group_id" {
  description = "ID do security group do banco (sg-db), que permite 5432 apenas a partir do sg-app."
  type        = string
}

variable "db_name" {
  description = "Nome do banco de dados inicial criado na instância RDS."
  type        = string
  default     = "moodle"
}

# TODO: preencher no terraform.tfvars local (ex.: "moodleadmin").
variable "db_username" {
  description = "Usuário master do RDS. Sensitive, sem default: vem do terraform.tfvars local."
  type        = string
  sensitive   = true
}

# TODO: preencher no terraform.tfvars local; usar valor gerado por gerenciador de senhas.
variable "db_password" {
  description = "Senha do usuário master do RDS. Sensitive, sem default: vem do terraform.tfvars local."
  type        = string
  sensitive   = true
}

variable "engine" {
  description = "Engine do RDS."
  type        = string
  default     = "postgres"
}

variable "engine_version" {
  description = "Versão do PostgreSQL."
  type        = string
  default     = "15"
}

variable "instance_class" {
  description = "Classe da instância RDS, compatível com o orçamento do Learn Lab."
  type        = string
  default     = "db.t3.micro"
}

variable "allocated_storage" {
  description = "Armazenamento alocado, em GB."
  type        = number
  default     = 20
}
