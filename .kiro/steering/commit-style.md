# Regra: Commits semânticos

Mensagens de commit devem seguir Conventional Commits, com um dos prefixos:

- `feat:` — nova funcionalidade (ex.: módulo Terraform, user_data.sh, workflow implementado)
- `fix:` — correção de bug ou comportamento incorreto
- `docs:` — documentação (README, docs/, architecture-design.md)
- `chore:` — manutenção (dependências, .gitignore, limpeza)
- `ci:` — pipelines do GitHub Actions

Formato: `tipo: descrição curta em minúsculas, no imperativo` — ex.: `feat: adiciona módulo networking com VPC e subnets`. Escopo opcional após o tipo: `feat(compute): ...`.
