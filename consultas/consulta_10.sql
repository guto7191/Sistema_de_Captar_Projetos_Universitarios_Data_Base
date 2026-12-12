-- Questão 10 — Ranking de docentes para prospecção de oportunidades
--
-- Elabore uma consulta que identifique os docentes com maior potencial de
-- participação em projetos de inovação industrial.
--
-- Um docente será considerado elegível quando atender simultaneamente aos
-- seguintes critérios:
-- - Possuir expertise em pelo menos duas áreas de conhecimento distintas.
-- - Ter participado de pelo menos dois projetos acadêmicos.
-- - Estar registrado como compatível com pelo menos uma oportunidade de
-- prioridade alta.
-- - Possuir grau de aderência superior à média geral de aderência dos docentes
-- associados às oportunidades do mesmo setor industrial.
--
-- A consulta deve apresentar o nome do docente, a quantidade de expertises, a
-- quantidade de projetos acadêmicos, a quantidade de oportunidades compatíveis
-- e o maior grau de aderência registrado.
--
-- Os resultados devem ser ordenados pelo maior grau de aderência e, em caso de
-- empate, pela maior quantidade de projetos acadêmicos.

WITH PARTICIPACAO AS (
    SELECT Matricula, Cod_projeto
      FROM DOCENTE_PROJETO_ACADEMICO
    UNION
    SELECT Matricula_coordenador AS Matricula, Cod_projeto
      FROM PROJETO_ACADEMICO
     WHERE Matricula_coordenador IS NOT NULL
),
PERFIL_EXPERTISE AS (
    SELECT DE.Matricula,
           COUNT(DISTINCT DE.Cod_expertise) AS Qtd_expertises
      FROM DOCENTE_EXPERTISE DE
      JOIN EXPERTISE E
        ON E.Cod_expertise = DE.Cod_expertise
     GROUP BY DE.Matricula
    HAVING COUNT(DISTINCT E.Cod_area) >= 2
),
PORTFOLIO AS (
    SELECT Matricula, COUNT(*) AS Qtd_projetos
      FROM PARTICIPACAO
     GROUP BY Matricula
    HAVING COUNT(*) >= 2
),
COMPATIBILIDADES_OPORTUNIDADES AS (
    SELECT C.Matricula,
           O.Cod_desafio_oportunidade AS Cod_oportunidade,
           O.Cod_setor,
           O.Prioridade,
           C.Grau_aderencia
      FROM DOCENTE_DESAFIO_OPORTUNIDADE C
      JOIN DESAFIO_OPORTUNIDADE O
        ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
     WHERE O.Tipo = 'OPORTUNIDADE'
),
MEDIA_SETOR AS (
    SELECT Cod_setor, AVG(Grau_aderencia) AS Media_aderencia
      FROM COMPATIBILIDADES_OPORTUNIDADES
     GROUP BY Cod_setor
),
RESUMO_COMPATIBILIDADE AS (
    SELECT Matricula,
           COUNT(DISTINCT Cod_oportunidade) AS Qtd_oportunidades_compativeis,
           MAX(Grau_aderencia) AS Maior_grau_aderencia
      FROM COMPATIBILIDADES_OPORTUNIDADES
     GROUP BY Matricula
)
SELECT D.Matricula AS Matricula,
       D.Nome AS Docente,
       E.Qtd_expertises,
       P.Qtd_projetos,
       R.Qtd_oportunidades_compativeis,
       R.Maior_grau_aderencia
  FROM DOCENTE D
  JOIN PERFIL_EXPERTISE E
    ON E.Matricula = D.Matricula
  JOIN PORTFOLIO P
    ON P.Matricula = D.Matricula
  JOIN RESUMO_COMPATIBILIDADE R
    ON R.Matricula = D.Matricula
 WHERE EXISTS (
       SELECT 1
         FROM COMPATIBILIDADES_OPORTUNIDADES C
         JOIN MEDIA_SETOR M
           ON M.Cod_setor = C.Cod_setor
        WHERE C.Matricula = D.Matricula
          AND C.Prioridade = 'ALTA'
          AND C.Grau_aderencia > M.Media_aderencia
 )
 ORDER BY R.Maior_grau_aderencia DESC,
          P.Qtd_projetos DESC,
          D.Nome,
          D.Matricula;
