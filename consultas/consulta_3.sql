-- =====================================================================
-- Questão 3 — Docentes com experiência comprovada em oportunidades
-- industriais
--
-- Docentes com compatibilidade registrada com oportunidades industriais
-- que participaram de pelo menos um projeto acadêmico cuja área de
-- conhecimento está entre as áreas exigidas pela oportunidade.
-- Uma linha por docente × oportunidade, com os títulos dos projetos
-- relacionados agrupados.
--
-- Critérios:
--   * Compatibilidade: DOCENTE_DESAFIO_OPORTUNIDADE (Grau_aderencia).
--   * Oportunidade: DESAFIO_OPORTUNIDADE.Tipo = 'OPORTUNIDADE'.
--   * Participação: o docente coordena (PROJETO_ACADEMICO.Matricula_coordenador)
--     ou orienta (DOCENTE_PROJETO_ACADEMICO) o projeto.
--   * Área do projeto: PROJETO_ACADEMICO não tem área própria; as áreas
--     do projeto são as exigidas (DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO)
--     pelas demandas que ele atendeu em IMPLEMENTA.
--   * Experiência comprovada: só projetos com Situacao = 'CONCLUIDO'.
-- =====================================================================

WITH PARTICIPACAO AS (
    SELECT Matricula, Cod_projeto
      FROM DOCENTE_PROJETO_ACADEMICO
    UNION
    SELECT Matricula_coordenador, Cod_projeto
      FROM PROJETO_ACADEMICO
     WHERE Matricula_coordenador IS NOT NULL
),
PROJETO_AREA AS (
    SELECT DISTINCT I.Cod_projeto, X.Cod_area
      FROM IMPLEMENTA I
      JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO X
        ON X.Cod_desafio_oportunidade = I.Cod_desafio_oportunidade
)
SELECT D.Matricula,
       D.Nome                     AS Docente,
       O.Cod_desafio_oportunidade AS Cod_oportunidade,
       O.Descricao                AS Oportunidade,
       C.Grau_aderencia,
       GROUP_CONCAT(DISTINCT PR.Titulo ORDER BY PR.Titulo SEPARATOR '; ')
                                  AS Projetos_relacionados
  FROM DOCENTE_DESAFIO_OPORTUNIDADE C
  JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
   AND O.Tipo = 'OPORTUNIDADE'
  JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO X
    ON X.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
  JOIN PARTICIPACAO P
    ON P.Matricula = C.Matricula
  JOIN PROJETO_ACADEMICO PR
    ON PR.Cod_projeto = P.Cod_projeto
   AND PR.Situacao = 'CONCLUIDO'
  JOIN PROJETO_AREA A
    ON A.Cod_projeto = P.Cod_projeto
   AND A.Cod_area = X.Cod_area
  JOIN DOCENTE D
    ON D.Matricula = C.Matricula
 GROUP BY D.Matricula, D.Nome, O.Cod_desafio_oportunidade, O.Descricao,
          C.Grau_aderencia
 ORDER BY D.Nome, O.Cod_desafio_oportunidade;
