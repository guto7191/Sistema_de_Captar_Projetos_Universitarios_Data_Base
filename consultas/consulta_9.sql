-- Questão 9 — Empresas com interesse em oportunidades de diferentes setores
--
-- Elabore uma consulta que retorne as empresas que demonstraram interesse em
-- todas as oportunidades de prioridade alta de pelo menos um setor industrial
-- no qual atuam.
--
-- A consulta deve apresentar o nome da empresa, o setor industrial e a
-- quantidade de oportunidades de alta prioridade existentes nesse setor nas
-- quais a empresa demonstrou interesse.
--
-- Não devem ser consideradas empresas que não tenham demonstrado interesse em
-- nenhuma oportunidade de alta prioridade dos setores em que atuam.

SELECT E.CNPJ,
       E.Razao_social AS Empresa,
       S.Cod_setor,
       S.Nome AS Setor_industrial,
       COUNT(DISTINCT O.Cod_desafio_oportunidade) AS Qtd_oportunidades_alta
  FROM EMPRESA E
  JOIN EMPRESA_SETOR_INDUSTRIAL ES ON ES.CNPJ = E.CNPJ
  JOIN SETOR_INDUSTRIAL S ON S.Cod_setor = ES.Cod_setor
  JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_setor = S.Cod_setor
   AND O.Tipo = 'OPORTUNIDADE'
   AND O.Prioridade = 'ALTA'
  JOIN EMPRESA_DESAFIO_OPORTUNIDADE I
    ON I.CNPJ = E.CNPJ
   AND I.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
 GROUP BY E.CNPJ, E.Razao_social, S.Cod_setor, S.Nome
HAVING COUNT(DISTINCT O.Cod_desafio_oportunidade) = (
    SELECT COUNT(*)
      FROM DESAFIO_OPORTUNIDADE T
     WHERE T.Cod_setor = S.Cod_setor
       AND T.Tipo = 'OPORTUNIDADE'
       AND T.Prioridade = 'ALTA'
)
 ORDER BY E.Razao_social, S.Nome, E.CNPJ, S.Cod_setor;
