# Root module — instancia os módulos filhos do projeto Moodle.
# O provider (regiao us-east-1) fica definido em versions.tf; nenhum
# provider e declarado aqui ou dentro dos modulos.

# TODO: preencher terraform.tfvars com ssh_allowed_cidr = "<seu-ip>/32"
# (arquivo local, ignorado pelo Git — copie de terraform.tfvars.example).

module "networking" {
  source = "./modules/networking"

  project_name = "moodle-challenge"

  # CIDR de origem liberado para SSH (porta 22) no security group da EC2.
  # Obrigatorio: sem default no modulo; vem de terraform.tfvars local.
  ssh_allowed_cidr = var.ssh_allowed_cidr
}

module "database" {
  source = "./modules/database"

  project_name = "moodle-challenge"

  # Subnets privadas e SG do banco produzidos pelo módulo networking.
  private_subnet_ids   = module.networking.private_subnet_ids
  db_security_group_id = module.networking.db_security_group_id

  # Credenciais sensitive, sem default: vêm do terraform.tfvars local.
  db_username = var.db_username
  db_password = var.db_password
}

variable "ssh_allowed_cidr" {
  description = "CIDR de origem permitido para SSH (ex.: <seu-ip>/32). Fornecido via terraform.tfvars, nunca versionado."
  type        = string
}

variable "db_username" {
  description = "Usuário master do RDS PostgreSQL. Sensitive, sem default: via terraform.tfvars local."
  type        = string
  sensitive   = true
}

variable "db_password" {
  description = "Senha master do RDS PostgreSQL. Sensitive, sem default: via terraform.tfvars local."
  type        = string
  sensitive   = true
}

output "db_endpoint" {
  description = "Endpoint (host:porta) do RDS PostgreSQL do Moodle."
  value       = module.database.db_endpoint
}
