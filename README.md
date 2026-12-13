# Sistema_de_Captar_Projetos_Universitarios_Data_Base

## Ambiente de desenvolvimento

O banco roda em um container Docker com MySQL 8.2. Na raiz do repositório:

```bash
./scripts/db.sh up      # sobe o MySQL
./scripts/db.sh ddl     # cria o banco e as tabelas (sql/ddl.sql)
./scripts/db.sh test    # popula e testa as restrições (sql/teste_ddl.sql)
./scripts/db.sh seed    # povoa com volume médio de dados (sql/povoamento.sql)
./scripts/db.sh test-consultas  # valida as consultas 2, 3 e 8 (sql/teste_consultas.sql)
./scripts/db.sh procedures      # carrega as functions/procedures das questões 1 e 2 (procedures/)
./scripts/db.sh test-procedures # valida as functions/procedures (sql/teste_procedures.sql)
```

O `./scripts/db.sh reset` faz `ddl` + `test` + `seed` + `procedures` de uma vez.

Tutorial completo (comandos, conexão pelo DBeaver e solução de problemas): [docs/TUTORIAL_DOCKER.md](docs/TUTORIAL_DOCKER.md).
