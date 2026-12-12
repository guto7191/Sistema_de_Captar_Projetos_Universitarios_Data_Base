-- =====================================================================
-- Questão 8 — Oportunidades atendidas por docentes com experiência
-- anterior semelhante
--
-- Oportunidades industriais para as quais existe pelo menos um docente
-- compatível que participou de projetos acadêmicos relacionados a TODAS
-- as áreas de conhecimento exigidas pela oportunidade. Uma linha por
-- oportunidade × docente que cobre todas as áreas.
--
-- Critérios:
--   * Compatibilidade: DOCENTE_DESAFIO_OPORTUNIDADE.
--   * Oportunidade: DESAFIO_OPORTUNIDADE.Tipo = 'OPORTUNIDADE'.
--   * Participação: o docente coordena (PROJETO_ACADEMICO.Matricula_coordenador)
--     ou orienta (DOCENTE_PROJETO_ACADEMICO) o projeto.
--   * Área do projeto: PROJETO_ACADEMICO não tem área própria; as áreas
--     do projeto são as exigidas (DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO)
--     pelas demandas que ele atendeu em IMPLEMENTA.
--   * Experiência comprovada: só projetos com Situacao = 'CONCLUIDO'.
--     A expertise cadastrada (DOCENTE_EXPERTISE) não é usada.
--   * "Todas as áreas": nº de áreas exigidas com experiência = nº de
--     áreas exigidas (HAVING).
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
),
EXIGIDAS AS (
    SELECT Cod_desafio_oportunidade, COUNT(*) AS Qtd_areas_exigidas
      FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO
     GROUP BY Cod_desafio_oportunidade
)
SELECT O.Cod_desafio_oportunidade  AS Cod_oportunidade,
       O.Descricao                 AS Oportunidade,
       D.Matricula,
       D.Nome                      AS Docente,
       E.Qtd_areas_exigidas,
       COUNT(DISTINCT X.Cod_area)  AS Qtd_areas_com_experiencia
  FROM DOCENTE_DESAFIO_OPORTUNIDADE C
  JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
   AND O.Tipo = 'OPORTUNIDADE'
  JOIN EXIGIDAS E
    ON E.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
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
 GROUP BY O.Cod_desafio_oportunidade, O.Descricao, D.Matricula, D.Nome,
          E.Qtd_areas_exigidas
HAVING COUNT(DISTINCT X.Cod_area) = E.Qtd_areas_exigidas
 ORDER BY O.Cod_desafio_oportunidade, D.Nome;
