# Modelo Lógico — Modelo Relacional

Notação: PK = chave primária; FK → TABELA(coluna) = chave estrangeira e a coluna que ela referencia; PK/FK = coluna que é chave primária e estrangeira ao mesmo tempo.

## ENTIDADES PRINCIPAIS

1. DEPARTAMENTO (Cod_departamento PK, Nome)

2. DOCENTE (Matricula PK, Cod_departamento FK → DEPARTAMENTO(Cod_departamento), Nome, Email, Curriculo_resumido)

3. PROJETO_ACADEMICO (Cod_projeto PK, Matricula_coordenador FK → DOCENTE(Matricula), Titulo, Descricao, Objetivos, Data_inicio, Data_fim, Resultados, Situacao)

4. AREA_CONHECIMENTO (Cod_area PK, Nome, Descricao)

5. EXPERTISE (Cod_expertise PK, Cod_area FK → AREA_CONHECIMENTO(Cod_area), Nome, Descricao)

6. SETOR_INDUSTRIAL (Cod_setor PK, Nome, Descricao)

7. EMPRESA (CNPJ PK, Razao_social, Area_atuacao, Email, Nome_contato, Rua, Bairro, Cidade, Estado)

8. DESAFIO_OPORTUNIDADE (Cod_desafio_oportunidade PK, Cod_setor FK → SETOR_INDUSTRIAL(Cod_setor), Descricao, Data_identificacao, Prioridade, Situacao, Tipo)

## RELACIONAMENTOS N:N E TERNÁRIO — TABELAS DE JUNÇÃO

9. DOCENTE_PROJETO_ACADEMICO — relacionamento ORIENTA (Matricula PK/FK → DOCENTE(Matricula), Cod_projeto PK/FK → PROJETO_ACADEMICO(Cod_projeto))

10. IMPLEMENTA — relacionamento ternário IMPLEMENTA, entidade associativa (CNPJ PK/FK → EMPRESA(CNPJ), Cod_projeto PK/FK → PROJETO_ACADEMICO(Cod_projeto), Cod_desafio_oportunidade PK/FK → DESAFIO_OPORTUNIDADE(Cod_desafio_oportunidade), Data_inicio PK, Situacao)

11. EMPRESA_DESAFIO_OPORTUNIDADE — relacionamento INTERESSE (CNPJ PK/FK → EMPRESA(CNPJ), Cod_desafio_oportunidade PK/FK → DESAFIO_OPORTUNIDADE(Cod_desafio_oportunidade), Data_interesse PK, Nivel_interesse)

12. EMPRESA_SETOR_INDUSTRIAL — relacionamento ATUA (CNPJ PK/FK → EMPRESA(CNPJ), Cod_setor PK/FK → SETOR_INDUSTRIAL(Cod_setor))

13. DOCENTE_EXPERTISE — relacionamento DOMINA (Matricula PK/FK → DOCENTE(Matricula), Cod_expertise PK/FK → EXPERTISE(Cod_expertise))

14. DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO — relacionamento EXIGE (Cod_desafio_oportunidade PK/FK → DESAFIO_OPORTUNIDADE(Cod_desafio_oportunidade), Cod_area PK/FK → AREA_CONHECIMENTO(Cod_area))

15. DOCENTE_DESAFIO_OPORTUNIDADE — relacionamento COMPATIBILIDADE (Matricula PK/FK → DOCENTE(Matricula), Cod_desafio_oportunidade PK/FK → DESAFIO_OPORTUNIDADE(Cod_desafio_oportunidade), Grau_aderencia, Justificativa)

## ATRIBUTOS MULTIVALORADOS

16. EMPRESA_TELEFONE (CNPJ PK/FK → EMPRESA(CNPJ), Telefone PK)

17. EXPERTISE_PALAVRA_CHAVE (Cod_expertise PK/FK → EXPERTISE(Cod_expertise), Palavra_chave PK)

18. SETOR_INDUSTRIAL_AREA_ATUACAO (Cod_setor PK/FK → SETOR_INDUSTRIAL(Cod_setor), Area_atuacao PK)

## TABELAS DE RELATÓRIO

19. RELATORIO_PROSPECCAO — relatório de potencial de parceria (CNPJ PK/FK → EMPRESA(CNPJ), Cod_setor PK/FK → SETOR_INDUSTRIAL(Cod_setor), Data_geracao PK, Qtd_oportunidades, Qtd_docentes, Qtd_projetos, Pontuacao, Classificacao)

Criada por `procedures/questao_2.sql` (não por `sql/ddl.sql`) e preenchida pela procedure `sp_relatorio_potencial_parcerias`.

## RESTRIÇÕES DE INTEGRIDADE

Nulabilidade das chaves estrangeiras dos relacionamentos 1:N:

- DOCENTE.Cod_departamento — NOT NULL (relacionamento VINCULA: todo docente pertence a exatamente 1 departamento).
- PROJETO_ACADEMICO.Matricula_coordenador — aceita NULL (relacionamento COORDENA: o projeto tem 0 ou 1 coordenador).
- EXPERTISE.Cod_area — NOT NULL (relacionamento PERTENCE: toda expertise pertence a exatamente 1 área de conhecimento).
- DESAFIO_OPORTUNIDADE.Cod_setor — NOT NULL (relacionamento APRESENTA: todo desafio/oportunidade pertence a exatamente 1 setor).

Tipo do desafio/oportunidade:

- DESAFIO_OPORTUNIDADE.Tipo — NOT NULL, domínio {DESAFIO, OPORTUNIDADE}: cada registro é exatamente um dos dois tipos.

Graus numéricos (permitem calcular médias):

- DOCENTE_DESAFIO_OPORTUNIDADE.Grau_aderencia — NOT NULL, DECIMAL(4,2), entre 0.00 e 10.00.
- EMPRESA_DESAFIO_OPORTUNIDADE.Nivel_interesse — NOT NULL, DECIMAL(4,2), entre 0.00 e 10.00.

Relatório de prospecção:

- RELATORIO_PROSPECCAO.Classificacao — NOT NULL, domínio {ALTO, MEDIO, BAIXO}.
- A PK (CNPJ, Cod_setor, Data_geracao) impede registros duplicados da mesma empresa e setor na mesma data de geração.

Participações mínimas que PK/FK não garantem (verificadas por trigger ou pela aplicação):

- Todo DEPARTAMENTO tem ao menos 1 DOCENTE (VINCULA).
- Toda EMPRESA atua em ao menos 1 SETOR_INDUSTRIAL (ATUA).
- Todo DESAFIO_OPORTUNIDADE exige ao menos 1 AREA_CONHECIMENTO (EXIGE).
- Toda EMPRESA tem ao menos 1 telefone em EMPRESA_TELEFONE.
- Toda EXPERTISE tem ao menos 1 palavra-chave em EXPERTISE_PALAVRA_CHAVE.
- Todo SETOR_INDUSTRIAL tem ao menos 1 área de atuação em SETOR_INDUSTRIAL_AREA_ATUACAO.

Situação da implementação (verificada por trigger ou pela aplicação):

- As linhas de IMPLEMENTA com o mesmo (CNPJ, Cod_projeto, Data_inicio) representam uma única implementação que atende a várias demandas; todas devem ter a mesma Situacao.

Coordenação e orientação (verificada por trigger ou pela aplicação):

- O coordenador de um projeto (PROJETO_ACADEMICO.Matricula_coordenador) não pode constar como orientador do mesmo projeto em DOCENTE_PROJETO_ACADEMICO.
