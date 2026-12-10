# Módulo Compute — Variáveis de entrada
#
# TODO: revisar repo_url/branch se o repositório for movido ou renomeado.

variable "project_name" {
  description = "Prefixo usado nos nomes/tags dos recursos de compute (ex.: moodle-challenge)."
  type        = string
  default     = "moodle-challenge"
}

variable "environment" {
  description = "Ambiente de implantação usado nas tags (ex.: dev, prod)."
  type        = string
  default     = "dev"
}

variable "public_subnet_id" {
  description = "ID da subnet pública (us-east-1a) do módulo networking onde a EC2 é criada."
  type        = string
}

variable "app_security_group_id" {
  description = "ID do security group da aplicação (sg-app, HTTP 80 + SSH 22) do módulo networking."
  type        = string
}

variable "ec2_instance_type" {
  description = "Tipo da instância EC2. Padrão t3.micro, compatível com o orçamento do Learn Lab."
  type        = string
  default     = "t3.micro"
}

variable "key_name" {
  description = "Nome do key pair da conta para acesso SSH (o Learn Lab provisiona 'vockey')."
  type        = string
  default     = "vockey"
}

variable "repo_url" {
  description = "URL HTTPS do repositório GitHub clonado pelo user_data para subir o Moodle."
  type        = string
  default     = "https://github.com/mtmaciel1/implement_Moodle.git"
}

variable "repo_branch" {
  description = "Branch do repositório clonada pelo user_data (precisa conter o docker/ corrigido)."
  type        = string
  default     = "main"
}

variable "db_endpoint" {
  description = "Endpoint do RDS (host:porta) produzido pelo módulo database."
  type        = string
}

variable "db_name" {
  description = "Nome do banco de dados no RDS (deve ser o mesmo usado pelo módulo database)."
  type        = string
  default     = "moodle"
}

# TODO: fornecer via terraform.tfvars local (sensitive, sem default).
variable "db_username" {
  description = "Usuário master do RDS, usado pelo Moodle na conexão. Sensitive, sem default."
  type        = string
  sensitive   = true
}

# TODO: fornecer via terraform.tfvars local; usar valor gerado por gerenciador de senhas.
variable "db_password" {
  description = "Senha do usuário master do RDS, usada pelo Moodle. Sensitive, sem default."
  type        = string
  sensitive   = true
}
