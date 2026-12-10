# Módulo Networking — Outputs
#
# TODO: confirmar os nomes destes outputs com os módulos compute e database
# (ex.: compute usará vpc_id e public_subnet_ids; database usará
# private_subnet_ids e db_security_group_id) antes de finalizar o root module.

output "vpc_id" {
  description = "ID da VPC principal criada pelo módulo networking (aws_vpc.main)."
  value       = aws_vpc.main.id
}

# values() preserva a ordem lexicográfica das chaves (AZs), garantindo
# determinismo na ordem dos IDs retornados.
output "public_subnet_ids" {
  description = "IDs das subnets públicas, em ordem determinística por AZ (us-east-1a, us-east-1b)."
  value       = values(aws_subnet.public)[*].id
}

output "private_subnet_ids" {
  description = "IDs das subnets privadas (RDS), em ordem determinística por AZ (us-east-1a, us-east-1b)."
  value       = values(aws_subnet.private)[*].id
}

output "app_security_group_id" {
  description = "ID do security group da aplicação (sg-app) anexado à EC2 Moodle (HTTP 80 + SSH 22)."
  value       = aws_security_group.app.id
}

output "db_security_group_id" {
  description = "ID do security group do banco (sg-db), que permite PostgreSQL 5432 apenas a partir do sg-app."
  value       = aws_security_group.db.id
}
