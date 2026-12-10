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

module "compute" {
  source = "./modules/compute"

  project_name = "moodle-challenge"

  # Subnet pública (us-east-1a) e SG da aplicação produzidos pelo networking.
  public_subnet_id      = module.networking.public_subnet_ids[0]
  app_security_group_id = module.networking.app_security_group_id

  # Dados do RDS: o Moodle na EC2 usa o banco remoto, não o postgres do compose.
  db_endpoint = module.database.db_endpoint
  db_name     = module.database.db_name
  db_username = var.db_username
  db_password = var.db_password

  # TODO: ajustar ec2_instance_type no terraform.tfvars se precisar de mais memória.
  ec2_instance_type = var.ec2_instance_type
  repo_branch       = var.repo_branch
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

variable "repo_branch" {
  description = "Branch do GitHub que a EC2 clona para subir o Moodle (padrão main, após o merge do PR)."
  type        = string
  default     = "main"
}

# TODO: preencher no terraform.tfvars local apenas se mudar de t3.micro.
variable "ec2_instance_type" {
  description = "Tipo da instância EC2 do Moodle (padrão t3.micro, orçamento Learn Lab)."
  type        = string
  default     = "t3.micro"
}

output "ec2_public_ip" {
  description = "IP público (IPv4) da instância EC2 do Moodle."
  value       = module.compute.ec2_public_ip
}

output "ec2_public_dns" {
  description = "DNS público automático da EC2 (acesso ao Moodle pela porta 80)."
  value       = module.compute.ec2_public_dns
}
