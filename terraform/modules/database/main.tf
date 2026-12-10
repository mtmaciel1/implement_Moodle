# Módulo Database — RDS PostgreSQL 15 (db.t3.micro, 20 GB, não público).
#
# TODO: ajustar db_name/db_username no terraform.tfvars local antes do apply;
# db_password NUNCA entra em arquivo versionado.

# Grupo de subnets cobrindo as 2 AZs privadas criadas pelo módulo networking
# (us-east-1a e us-east-1b), obrigatório para RDS Multi-AZ/subnet group.
resource "aws_db_subnet_group" "this" {
  name        = "${var.project_name}-db-subnets"
  description = "Subnets privadas (us-east-1a/us-east-1b) para a instância RDS do Moodle."
  subnet_ids  = var.private_subnet_ids

  tags = {
    Name        = "${var.project_name}-db-subnet-group"
    Environment = var.environment
    ManagedBy    = "terraform"
  }
}

# TODO: considerar backup_window e maintenance_window em horários de baixo uso.
resource "aws_db_instance" "moodle" {
  identifier = "${var.project_name}-db"

  engine         = var.engine
  engine_version = var.engine_version
  instance_class = var.instance_class

  allocated_storage = var.allocated_storage
  storage_type      = "gp2"
  storage_encrypted = true

  db_name  = var.db_name
  username = var.db_username
  password = var.db_password
  port     = 5432

  # Sem acesso público: o banco só é alcançável de dentro da VPC (sg-app → sg-db:5432).
  publicly_accessible = false

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [var.db_security_group_id]

  multi_az               = false
  skip_final_snapshot    = true
  deletion_protection    = false
  copy_tags_to_snapshot  = true
  apply_immediately      = true

  # TODO: habilitar performance_insights e backups se o orçamento permitir.
  backup_retention_period = 0

  tags = {
    Name        = "${var.project_name}-rds"
    Environment = var.environment
    ManagedBy    = "terraform"
  }
}
