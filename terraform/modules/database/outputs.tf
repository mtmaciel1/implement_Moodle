# Módulo Database — Outputs

# TODO: usar db_endpoint no módulo compute/docker (MOODLE_DB_HOST no .env local).
output "db_endpoint" {
  description = "Endereço (host:porta) da instância RDS PostgreSQL."
  value       = aws_db_instance.moodle.endpoint
}

output "db_address" {
  description = "Host (endereço) da instância RDS, sem a porta."
  value       = aws_db_instance.moodle.address
}

output "db_port" {
  description = "Porta de escuta do RDS (5432)."
  value       = aws_db_instance.moodle.port
}

output "db_name" {
  description = "Nome do banco de dados inicial criado no RDS (usado pelo Moodle)."
  value       = var.db_name
}

output "db_instance_identifier" {
  description = "Identificador da instância RDS (moodle-challenge-db)."
  value       = aws_db_instance.moodle.identifier
}

output "db_subnet_group_name" {
  description = "Nome do aws_db_subnet_group criado (2 AZs privadas)."
  value       = aws_db_subnet_group.this.name
}
