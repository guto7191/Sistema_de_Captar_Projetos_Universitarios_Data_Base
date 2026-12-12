-- Questão 4 — Empresas interessadas em oportunidades com alta aderência acadêmica

-- Elabore uma consulta que retorne as empresas que demonstraram interesse em oportunidades 
-- industriais para as quais existem pelo menos dois docentes com grau de aderência superior 
-- à média dos graus de aderência registrados para aquela oportunidade.
-- A consulta deve apresentar o nome da empresa, o setor industrial, a oportunidade, a 
-- quantidade de docentes compatíveis e a média dos graus de aderência desses docentes.

SELECT 
    e.Razao_social,
    si.Nome AS setor_industrial,
    d.Descricao AS oportunidade,
    COUNT(DISTINCT ddo.Matricula) AS qtd_docentes_compativeis,
    AVG(ddo.Grau_aderencia) AS media_aderencia_docentes_compativeis
FROM EMPRESA e
INNER JOIN EMPRESA_DESAFIO_OPORTUNIDADE edo ON edo.CNPJ = e.CNPJ
INNER JOIN DESAFIO_OPORTUNIDADE d ON d.Cod_desafio_oportunidade = edo.Cod_desafio_oportunidade
INNER JOIN SETOR_INDUSTRIAL si ON si.Cod_setor = d.Cod_setor
INNER JOIN DOCENTE_DESAFIO_OPORTUNIDADE ddo ON ddo.Cod_desafio_oportunidade = d.Cod_desafio_oportunidade
INNER JOIN (
    SELECT 
        Cod_desafio_oportunidade AS cod_do,
        AVG(Grau_aderencia) AS media_oportunidade
    FROM DOCENTE_DESAFIO_OPORTUNIDADE
    GROUP BY Cod_desafio_oportunidade
) AS mpo ON mpo.cod_do = d.Cod_desafio_oportunidade
WHERE d.Tipo = 'OPORTUNIDADE' AND ddo.Grau_aderencia > mpo.media_oportunidade
GROUP BY 
    e.CNPJ,
    e.Razao_social,
    si.Cod_setor,
    si.Nome,
    d.Cod_desafio_oportunidade, 
    d.Descricao
HAVING COUNT(DISTINCT ddo.Matricula) >= 2;