-- =====================================================================
-- Questão 2 — Oportunidades com docentes compatíveis em todas as áreas
-- exigidas
--
-- Oportunidades industriais em que cada área de conhecimento exigida
-- tem pelo menos um docente com expertise nela. Não entram oportunidades
-- com alguma área exigida sem nenhum docente correspondente.
-- Uma linha por oportunidade, com o setor industrial, a quantidade de
-- áreas requeridas e os docentes compatíveis agrupados.
--
-- Critérios:
--   * Oportunidade: DESAFIO_OPORTUNIDADE.Tipo = 'OPORTUNIDADE'.
--   * Áreas exigidas: DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO.
--   * Docente → área: DOCENTE_EXPERTISE → EXPERTISE.Cod_area.
--   * Cobertura coletiva: basta que cada área exigida tenha algum
--     docente (não precisa ser o mesmo docente em todas). O HAVING
--     compara o nº de áreas exigidas com o nº de áreas cobertas.
--   * Docentes compatíveis: quem tem expertise em pelo menos uma das
--     áreas exigidas.
-- =====================================================================

WITH exige AS (
    SELECT d.Cod_desafio_oportunidade, d.Descricao, d.Cod_setor, doac.Cod_area
      FROM DESAFIO_OPORTUNIDADE d
      JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO doac
        ON doac.Cod_desafio_oportunidade = d.Cod_desafio_oportunidade
     WHERE d.Tipo = 'OPORTUNIDADE'
),
docente_area AS (
    SELECT DISTINCT de.Matricula, e.Cod_area
      FROM DOCENTE_EXPERTISE de
      JOIN EXPERTISE e ON e.Cod_expertise = de.Cod_expertise
)
SELECT ex.Cod_desafio_oportunidade AS Cod_oportunidade,
       ex.Descricao                AS Oportunidade,
       si.Nome                     AS Setor_industrial,
       COUNT(DISTINCT ex.Cod_area) AS Qtd_areas_requeridas,
       GROUP_CONCAT(DISTINCT doc.Nome ORDER BY doc.Nome SEPARATOR ', ')
                                   AS Docentes_compativeis
  FROM exige ex
  JOIN SETOR_INDUSTRIAL si  ON si.Cod_setor = ex.Cod_setor
  LEFT JOIN docente_area da ON da.Cod_area = ex.Cod_area
  LEFT JOIN DOCENTE doc     ON doc.Matricula = da.Matricula
 GROUP BY ex.Cod_desafio_oportunidade, ex.Descricao, si.Nome
HAVING COUNT(DISTINCT ex.Cod_area)
     = COUNT(DISTINCT CASE WHEN da.Matricula IS NOT NULL THEN ex.Cod_area END)
 ORDER BY ex.Descricao, ex.Cod_desafio_oportunidade;
