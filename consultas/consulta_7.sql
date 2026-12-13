-- =====================================================================
-- Questão 7 — Docentes com portfólio superior à média departamental
--
-- Docentes cujo número de projetos acadêmicos coordenados ou orientados
-- é superior à média do seu departamento e que possuem expertise em
-- alguma área exigida por oportunidade de prioridade alta.
-- Uma linha por docente, com as oportunidades de alta prioridade
-- relacionadas às suas competências agrupadas.
--
-- Critérios:
--   * Portfólio: projetos coordenados (PROJETO_ACADEMICO.Matricula_coordenador)
--     ou orientados (DOCENTE_PROJETO_ACADEMICO); UNION evita contar o
--     mesmo projeto duas vezes.
--   * Média: por departamento (do docente), incluindo docentes sem
--     projeto, que contam como 0.
--   * Expertise → área: DOCENTE_EXPERTISE → EXPERTISE.Cod_area, ligada
--     às áreas exigidas em DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO.
--   * Oportunidade: DESAFIO_OPORTUNIDADE.Tipo = 'OPORTUNIDADE'.
--   * Prioridade alta: DESAFIO_OPORTUNIDADE.Prioridade = 'ALTA'.
-- =====================================================================

WITH portfolio AS (
    -- projetos coordenados + orientados (UNION elimina duplicatas)
    SELECT Matricula_coordenador AS Matricula, Cod_projeto
      FROM PROJETO_ACADEMICO
     WHERE Matricula_coordenador IS NOT NULL
    UNION
    SELECT Matricula, Cod_projeto
      FROM DOCENTE_PROJETO_ACADEMICO
),
projetos_docente AS (
    -- LEFT JOIN para docentes sem projeto entrarem na média com 0
    SELECT d.Matricula, d.Nome, d.Cod_departamento,
           COUNT(p.Cod_projeto) AS qtd_projetos
      FROM DOCENTE d
      LEFT JOIN portfolio p ON p.Matricula = d.Matricula
     GROUP BY d.Matricula, d.Nome, d.Cod_departamento
),
media_departamento AS (
    SELECT Cod_departamento, AVG(qtd_projetos) AS media_projetos
      FROM projetos_docente
     GROUP BY Cod_departamento
),
expertises AS (
    SELECT Matricula, COUNT(DISTINCT Cod_expertise) AS qtd_expertises
      FROM DOCENTE_EXPERTISE
     GROUP BY Matricula
)
SELECT
    pd.Nome AS docente,
    pd.qtd_projetos,
    ex.qtd_expertises,
    GROUP_CONCAT(DISTINCT CONCAT(o.Cod_desafio_oportunidade, ' - ', LEFT(o.Descricao, 60))
                 ORDER BY o.Cod_desafio_oportunidade SEPARATOR ' | ') AS oportunidades_alta_prioridade
FROM projetos_docente pd
JOIN media_departamento md ON md.Cod_departamento = pd.Cod_departamento
JOIN expertises ex         ON ex.Matricula = pd.Matricula
JOIN DOCENTE_EXPERTISE de  ON de.Matricula = pd.Matricula
JOIN EXPERTISE xp          ON xp.Cod_expertise = de.Cod_expertise
JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO dac ON dac.Cod_area = xp.Cod_area
JOIN DESAFIO_OPORTUNIDADE o ON o.Cod_desafio_oportunidade = dac.Cod_desafio_oportunidade
                           AND o.Tipo = 'OPORTUNIDADE'
                           AND o.Prioridade = 'ALTA'
WHERE pd.qtd_projetos > md.media_projetos
GROUP BY pd.Matricula, pd.Nome, pd.qtd_projetos, ex.qtd_expertises
ORDER BY pd.qtd_projetos DESC, pd.Nome;
