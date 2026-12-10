# Regra: IAM proibido — usar LabInstanceProfile via data source

O AWS Learn Lab **não permite criar recursos IAM**. Nunca declare blocos `resource` de:

- `aws_iam_role`
- `aws_iam_role_policy` / `aws_iam_role_policy_attachment`
- `aws_iam_instance_profile`
- `aws_iam_user`

Tentativas causam `AccessDenied` no `terraform apply`.

Alternativa obrigatória: a instância EC2 referencia o instance profile pré-existente **`LabInstanceProfile`** via **data source**:

```hcl
data "aws_iam_instance_profile" "lab" {
  name = "LabInstanceProfile"
}

resource "aws_instance" "moodle" {
  # ...
  iam_instance_profile = data.aws_iam_instance_profile.lab.name
}
```
