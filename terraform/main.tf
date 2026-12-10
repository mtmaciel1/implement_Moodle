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

variable "ssh_allowed_cidr" {
  description = "CIDR de origem permitido para SSH (ex.: <seu-ip>/32). Fornecido via terraform.tfvars, nunca versionado."
  type        = string
}
