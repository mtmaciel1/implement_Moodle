# Regra: Serviços bloqueados no AWS Learn Lab

Não utilize **Route 53**, **ACM** nem **CloudFront**. Nunca declare recursos `aws_route53_*`, `aws_acm_*` ou `aws_cloudfront_*` no Terraform — o `terraform apply` falha com erro de permissão.

Alternativas aceitas no desafio:

- **DNS**: usar o DNS público automático da EC2 (`ec2-X-X-X-X.compute-1.amazonaws.com`), exportado como output `ec2_public_dns`.
- **TLS/HTTPS**: HTTP simples na porta 80 é suficiente (ACM bloqueado no Lab).
- **CDN**: acesso direto pelo DNS público da EC2 (CloudFront indisponível).

Também não use `aws_iam_user` (ver regra de IAM).
