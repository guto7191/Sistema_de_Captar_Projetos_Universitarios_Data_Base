-- Questão 5 — Oportunidades sem docentes compatíveis

-- Elabore uma consulta que identifique todas as oportunidades industriais que ainda não
-- possuem nenhum docente registrado como compatível.
-- Entretanto, considere apenas as oportunidades que exigem pelo menos duas áreas de conhecimento
-- e para as quais existe pelo menos um docente no departamento com expertise em alguma das áreas exigidas.
-- A consulta deve apresentar a descrição da oportunidade, o setor industrial, sua prioridade e 
-- a quantidade de áreas de conhecimento requeridas.

SELECT
    d.Descricao AS oportunidade,
    si.Nome AS setor_industrial,
    d.Prioridade,
    COUNT(DISTINCT doac.Cod_area) AS qtd_areas_requeridas
FROM DESAFIO_OPORTUNIDADE d 
INNER JOIN SETOR_INDUSTRIAL si ON si.Cod_setor = d.Cod_setor
INNER JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO doac ON doac.Cod_desafio_oportunidade = d.Cod_desafio_oportunidade
WHERE d.Tipo = 'OPORTUNIDADE'
  AND d.Cod_desafio_oportunidade NOT IN (
        SELECT Cod_desafio_oportunidade
        FROM DOCENTE_DESAFIO_OPORTUNIDADE
  )
  AND d.Cod_desafio_oportunidade IN (
        SELECT req.Cod_desafio_oportunidade
        FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO req
        INNER JOIN EXPERTISE ex ON ex.Cod_area = req.Cod_area
        INNER JOIN DOCENTE_EXPERTISE de ON de.Cod_expertise = ex.Cod_expertise
  )
GROUP BY d.Cod_desafio_oportunidade, d.Descricao, si.Cod_setor, si.Nome, d.Prioridade
HAVING COUNT(DISTINCT doac.Cod_area) >= 2;