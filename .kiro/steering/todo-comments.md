# Regra: Comentários "# TODO:" obrigatórios

Todo arquivo com extensão `.tf`, `.sh`, `.yml` ou `.yaml` (e `.env.example`) criado dentro de `docker/` ou `terraform/` deve conter **ao menos um comentário `# TODO:`** (com dois-pontos). Isso é exigido por `tests/test_todo_comments.py` (Property 2).

Exceção única: `terraform/versions.tf` está excluído da verificação.

Arquivos `.gitkeep` e arquivos sem extensão reconhecida também são ignorados.

Aplicação prática: ao criar ou editar qualquer `.tf`, `.sh` ou `.yml` nesses diretórios, inclua um `# TODO:` descrevendo o que deve ser configurado ou preenchido — e rode `pytest tests/test_todo_comments.py -v` para confirmar.
