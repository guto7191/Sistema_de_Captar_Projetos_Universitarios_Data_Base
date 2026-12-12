-- =====================================================================
-- Questão 6 — Empresas que atuam em setores com oportunidades
-- multidisciplinares
--
-- Empresas que atuam em pelo menos dois setores industriais e que têm
-- interesse em oportunidades de setores nos quais existe algum desafio
-- que exige três ou mais áreas de conhecimento distintas.
-- Uma linha por empresa, com a quantidade de setores em que atua e as
-- oportunidades de interesse agrupadas.
--
-- Critérios:
--   * Atuação: EMPRESA_SETOR_INDUSTRIAL (pelo menos 2 setores distintos).
--   * Interesse: EMPRESA_DESAFIO_OPORTUNIDADE.
--   * Setor multidisciplinar: setor com pelo menos um registro de
--     DESAFIO_OPORTUNIDADE que exige 3 ou mais áreas distintas
--     (DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO).
--   * São listadas todas as oportunidades de interesse da empresa nesses
--     setores, não só as que exigem 3+ áreas.
--   * Tipo: não há filtro por DESAFIO_OPORTUNIDADE.Tipo. A tabela é única
--     ("desafio ou oportunidade") e todos os registros que exigem 3+
--     áreas no povoamento são do tipo 'OPORTUNIDADE'; filtrar a
--     subconsulta do setor por 'DESAFIO' deixaria o resultado vazio.
-- =====================================================================

SELECT
    e.Razao_social AS empresa,
    (SELECT COUNT(DISTINCT es.Cod_setor)
       FROM EMPRESA_SETOR_INDUSTRIAL es
      WHERE es.CNPJ = e.CNPJ) AS qtd_setores,
    GROUP_CONCAT(DISTINCT CONCAT(d.Cod_desafio_oportunidade, ' - ', LEFT(d.Descricao, 60))
                 ORDER BY d.Cod_desafio_oportunidade SEPARATOR ' | ') AS oportunidades_de_interesse
FROM EMPRESA e
JOIN EMPRESA_DESAFIO_OPORTUNIDADE edo ON edo.CNPJ = e.CNPJ
JOIN DESAFIO_OPORTUNIDADE d           ON d.Cod_desafio_oportunidade = edo.Cod_desafio_oportunidade
WHERE
    -- empresa atua em pelo menos 2 setores diferentes
    e.CNPJ IN (SELECT CNPJ
                 FROM EMPRESA_SETOR_INDUSTRIAL
                GROUP BY CNPJ
               HAVING COUNT(DISTINCT Cod_setor) >= 2)
    -- a oportunidade pertence a um setor que tem algum desafio exigindo 3+ áreas distintas
    AND d.Cod_setor IN (SELECT d2.Cod_setor
                          FROM DESAFIO_OPORTUNIDADE d2
                          JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO dac
                            ON dac.Cod_desafio_oportunidade = d2.Cod_desafio_oportunidade
                         GROUP BY d2.Cod_desafio_oportunidade, d2.Cod_setor
                        HAVING COUNT(DISTINCT dac.Cod_area) >= 3)
GROUP BY e.CNPJ, e.Razao_social
ORDER BY e.Razao_social;
