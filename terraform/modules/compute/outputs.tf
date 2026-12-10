# Módulo Compute — Outputs

# TODO: usar ec2_public_dns no README da entrega (DNS público automático da EC2;
# Route 53/CloudFront são bloqueados no Learn Lab).

output "ec2_public_ip" {
  description = "IP público (IPv4) da instância EC2 do Moodle."
  value       = aws_instance.moodle.public_ip
}

output "ec2_public_dns" {
  description = "DNS público automático da EC2 (ec2-X-X-X-X.compute-1.amazonaws.com)."
  value       = aws_instance.moodle.public_dns
}

output "ec2_instance_id" {
  description = "ID da instância EC2 do Moodle."
  value       = aws_instance.moodle.id
}

output "ec2_ssh_command" {
  description = "Comando sugerido de SSH usando o key pair vockey (alvo: usuário ec2-user)."
  value       = "ssh -i <vockey.pem> ec2-user@${aws_instance.moodle.public_dns}"
}
