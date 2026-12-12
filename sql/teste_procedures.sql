-- =====================================================================
-- Teste das functions e procedures das questões 1 e 2 — Sistema de
-- Captação e Prospecção de Projetos Universitários
--
-- Executar com o banco povoado e as rotinas carregadas:
--   ./scripts/db.sh reset            (ddl + test + seed + procedures)
--   ./scripts/db.sh test-procedures
--
-- Tudo roda numa única sessão. Observações do MySQL que moldam o teste:
--   * As procedures não abrem transação: cada parte que as chama fica
--     entre START TRANSACTION e ROLLBACK, e o banco volta ao povoamento.
--   * RESULTADO e MEDICAO são ENGINE=MEMORY (não transacionais): o que é
--     gravado nelas sobrevive ao ROLLBACK. As tabelas temporárias das
--     procedures (tmp_q1_*, tmp_q2_*) são InnoDB, por isso tudo o que se
--     confere nelas é gravado em RESULTADO antes do ROLLBACK.
--   * Uma tabela temporária só pode aparecer uma vez por comando
--     (erro 1137), por isso cada sentido de comparação é um teste.
--   * CREATE PROCEDURE faz commit implícito: os procedimentos auxiliares
--     são criados na Parte 0, fora de transação, e apagados na Parte 8.
--   * As procedures mostram result sets a cada CALL; eles aparecem na
--     saída antes da conferência.
--
-- Partes:
--   0 Pré-condições, linha de base e procedimentos auxiliares
--   1 fn_calcular_aderencia
--   2 sp_classificar_oportunidades (com ROLLBACK)
--   3 fn_calcular_potencial_empresa
--   4 sp_relatorio_potencial_parcerias (com ROLLBACK)
--   5 Cenário controlado da Q1 (dados fictícios TST, com ROLLBACK)
--   6 Cenário controlado da Q2 (dados fictícios TST, com ROLLBACK)
--   7 Banco de volta à linha de base
--   8 Conferência (Encontrado deve ser igual a Esperado) e FALHAS=n
--
-- As partes 1 a 4 comparam as rotinas com consultas de referência sobre o
-- povoamento. As partes 5 e 6 inserem dados fictícios (prefixo TST; CNPJ
-- 990000000000NN) que exercitam os casos-limite ausentes do povoamento e
-- comparam o resultado com valores escritos à mão.
-- =====================================================================

-- Conexão em UTF-8 (sem isso, clientes em latin1 gravam os acentos com dupla codificação).
SET NAMES utf8mb4;

USE sistema_captacao_projetos;

SET SESSION group_concat_max_len = DEFAULT;

CREATE TEMPORARY TABLE RESULTADO (
    Id         INT          NOT NULL AUTO_INCREMENT PRIMARY KEY,
    Parte      VARCHAR(4)   NOT NULL,
    Teste      VARCHAR(200) NOT NULL,
    Esperado   VARCHAR(255) NULL,
    Encontrado VARCHAR(255) NULL
) ENGINE = MEMORY;

CREATE TEMPORARY TABLE MEDICAO (
    Id    INT          NOT NULL AUTO_INCREMENT PRIMARY KEY,
    Item  VARCHAR(200) NOT NULL,
    Valor VARCHAR(255) NULL
) ENGINE = MEMORY;


-- =====================================================================
-- PARTE 0 — PRÉ-CONDIÇÕES, LINHA DE BASE E PROCEDIMENTOS AUXILIARES
-- =====================================================================

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '0', 'Povoamento: docentes', '80', COUNT(*) FROM DOCENTE;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '0', 'Povoamento: oportunidades', '76', COUNT(*)
  FROM DESAFIO_OPORTUNIDADE WHERE Tipo = 'OPORTUNIDADE';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '0', 'Rotinas carregadas (2 functions + 2 procedures)', '4', COUNT(*)
  FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = DATABASE()
   AND ROUTINE_NAME IN ('fn_calcular_aderencia', 'sp_classificar_oportunidades',
                        'fn_calcular_potencial_empresa', 'sp_relatorio_potencial_parcerias');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '0', 'Tabela RELATORIO_PROSPECCAO existe', '1', COUNT(*)
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'RELATORIO_PROSPECCAO';

-- Contagens das tabelas que as partes 2, 4, 5 e 6 alteram (conferidas na
-- Parte 7). A primeira (DOCENTE_DESAFIO_OPORTUNIDADE) também é usada na Parte 5.
SET @contagens_base = (
    SELECT CONCAT_WS(',',
        (SELECT COUNT(*) FROM DOCENTE_DESAFIO_OPORTUNIDADE),
        (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE),
        (SELECT COUNT(*) FROM RELATORIO_PROSPECCAO),
        (SELECT COUNT(*) FROM DEPARTAMENTO),
        (SELECT COUNT(*) FROM AREA_CONHECIMENTO),
        (SELECT COUNT(*) FROM EXPERTISE),
        (SELECT COUNT(*) FROM DOCENTE),
        (SELECT COUNT(*) FROM DOCENTE_EXPERTISE),
        (SELECT COUNT(*) FROM SETOR_INDUSTRIAL),
        (SELECT COUNT(*) FROM EMPRESA),
        (SELECT COUNT(*) FROM EMPRESA_SETOR_INDUSTRIAL),
        (SELECT COUNT(*) FROM EMPRESA_DESAFIO_OPORTUNIDADE),
        (SELECT COUNT(*) FROM PROJETO_ACADEMICO),
        (SELECT COUNT(*) FROM DOCENTE_PROJETO_ACADEMICO)));

DROP PROCEDURE IF EXISTS teste_q2_setor_invalido;
DROP PROCEDURE IF EXISTS teste_q2_todos_setores;

DELIMITER $$

-- Chama a procedure com um setor inexistente e registra se houve SIGNAL.
CREATE PROCEDURE teste_q2_setor_invalido()
BEGIN
    DECLARE v_erro INT DEFAULT 0;
    DECLARE CONTINUE HANDLER FOR SQLSTATE '45000' SET v_erro = 1;
    CALL sp_relatorio_potencial_parcerias('SXX');
    INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
    VALUES ('4', 'Q2: setor inexistente gera SIGNAL 45000', '1', v_erro);
END$$

-- Gera o relatório de todos os setores.
CREATE PROCEDURE teste_q2_todos_setores()
BEGIN
    DECLARE v_fim   INT DEFAULT 0;
    DECLARE v_setor VARCHAR(20);
    DECLARE cur_setores CURSOR FOR
        SELECT Cod_setor FROM SETOR_INDUSTRIAL ORDER BY Cod_setor;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fim = 1;
    OPEN cur_setores;
    laco: LOOP
        FETCH cur_setores INTO v_setor;
        IF v_fim = 1 THEN
            LEAVE laco;
        END IF;
        CALL sp_relatorio_potencial_parcerias(v_setor);
    END LOOP laco;
    CLOSE cur_setores;
END$$

DELIMITER ;


-- =====================================================================
-- PARTE 1 — fn_calcular_aderencia
-- =====================================================================

-- Oráculo: para todo docente × oportunidade aberta, n = áreas exigidas e
-- k = áreas exigidas em que o docente tem expertise.
CREATE TEMPORARY TABLE ORA1 AS
SELECT D.Matricula,
       O.Cod_desafio_oportunidade AS Cod_oportunidade,
       N.n,
       COALESCE(K.k, 0) AS k
  FROM DOCENTE D
 CROSS JOIN DESAFIO_OPORTUNIDADE O
  JOIN (SELECT Cod_desafio_oportunidade, COUNT(*) AS n
          FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO
         GROUP BY Cod_desafio_oportunidade) N
    ON N.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
  LEFT JOIN (SELECT DE.Matricula, X.Cod_desafio_oportunidade,
                    COUNT(DISTINCT X.Cod_area) AS k
               FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO X
               JOIN EXPERTISE E ON E.Cod_area = X.Cod_area
               JOIN DOCENTE_EXPERTISE DE ON DE.Cod_expertise = E.Cod_expertise
              GROUP BY DE.Matricula, X.Cod_desafio_oportunidade) K
    ON K.Matricula = D.Matricula
   AND K.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
 WHERE O.Situacao = 'ABERTO'
   AND O.Tipo = 'OPORTUNIDADE';

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'fn_aderencia: pares docente × oportunidade aberta no oráculo',
       (SELECT COUNT(*) FROM DOCENTE)
       * (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE
           WHERE Situacao = 'ABERTO' AND Tipo = 'OPORTUNIDADE'),
       COUNT(*)
  FROM ORA1;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'fn_aderencia: pares com fn <> ROUND(k*100/n, 2)', '0', COUNT(*)
  FROM ORA1
 WHERE NOT (fn_calcular_aderencia(Matricula, Cod_oportunidade) <=> ROUND(k * 100 / n, 2));

-- Casos conferidos à mão (DO01 exige A01, A02, A03).
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('1', 'fn_aderencia: D001 em DO01 (A01 e A02 de 3 áreas)', '66.67',
        fn_calcular_aderencia('D001', 'DO01'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('1', 'fn_aderencia: D002 em DO01 (2 expertises em A02 contam 1 área)', '33.33',
        fn_calcular_aderencia('D002', 'DO01'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('1', 'fn_aderencia: D004 em DO99 (exige só A01)', '100.00',
        fn_calcular_aderencia('D004', 'DO99'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('1', 'fn_aderencia: D018 (sem expertise) em DO01', '0.00',
        fn_calcular_aderencia('D018', 'DO01'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'fn_aderencia: DO41 (só A18, sem expertise) — docentes com fn <> 0', '0',
       COUNT(*)
  FROM DOCENTE
 WHERE NOT (fn_calcular_aderencia(Matricula, 'DO41') <=> 0.00);

-- Oportunidade sem área exigida: NULL.
START TRANSACTION;
INSERT INTO DESAFIO_OPORTUNIDADE
    (Cod_desafio_oportunidade, Cod_setor, Descricao, Data_identificacao,
     Prioridade, Situacao, Tipo)
VALUES ('DOT1', 'S01', 'Oportunidade de teste sem área', '2026-01-01',
        'BAIXA', 'ABERTO', 'OPORTUNIDADE');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('1', 'fn_aderencia: oportunidade sem área exigida retorna NULL', '1',
        fn_calcular_aderencia('D001', 'DOT1') IS NULL);
ROLLBACK;


-- =====================================================================
-- PARTE 2 — sp_classificar_oportunidades (START TRANSACTION ... ROLLBACK)
-- =====================================================================

-- Pares esperados (k > 0): grau, percentual, classificação e justificativa.
CREATE TEMPORARY TABLE ESP1 AS
SELECT T.Matricula,
       T.Cod_oportunidade,
       N.n                                                  AS n,
       COUNT(*)                                             AS k,
       ROUND(COUNT(*) * 100 / N.n, 2)                       AS Percentual,
       ROUND(ROUND(COUNT(*) * 100 / N.n, 2) / 10, 2)        AS Grau,
       CASE WHEN ROUND(COUNT(*) * 100 / N.n, 2) >= 80 THEN 'ALTA'
            WHEN ROUND(COUNT(*) * 100 / N.n, 2) >= 50 THEN 'MEDIA'
            ELSE 'BAIXA' END                                AS Classificacao,
       CONCAT('Áreas correspondentes: ',
              GROUP_CONCAT(CONCAT(AC.Cod_area, ' - ', AC.Nome)
                           ORDER BY AC.Cod_area SEPARATOR '; ')) AS Justificativa
  FROM (SELECT DISTINCT DE.Matricula,
                        X.Cod_desafio_oportunidade AS Cod_oportunidade,
                        X.Cod_area
          FROM DESAFIO_OPORTUNIDADE O
          JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO X
            ON X.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
          JOIN EXPERTISE E ON E.Cod_area = X.Cod_area
          JOIN DOCENTE_EXPERTISE DE ON DE.Cod_expertise = E.Cod_expertise
         WHERE O.Situacao = 'ABERTO'
           AND O.Tipo = 'OPORTUNIDADE') T
  JOIN AREA_CONHECIMENTO AC ON AC.Cod_area = T.Cod_area
  JOIN (SELECT Cod_desafio_oportunidade, COUNT(*) AS n
          FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO
         GROUP BY Cod_desafio_oportunidade) N
    ON N.Cod_desafio_oportunidade = T.Cod_oportunidade
 GROUP BY T.Matricula, T.Cod_oportunidade, N.n;

START TRANSACTION;

CREATE TEMPORARY TABLE BASE_DDO AS
SELECT * FROM DOCENTE_DESAFIO_OPORTUNIDADE;

-- Ação esperada de cada par: ATUALIZADO se o par já existia.
CREATE TEMPORARY TABLE ESP1_ACAO AS
SELECT E.Matricula, E.Cod_oportunidade,
       IF(B.Matricula IS NULL, 'INSERIDO', 'ATUALIZADO') AS Acao
  FROM ESP1 E
  LEFT JOIN BASE_DDO B
    ON B.Matricula = E.Matricula
   AND B.Cod_desafio_oportunidade = E.Cod_oportunidade;

CALL sp_classificar_oportunidades();

-- Tabela gravada.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1: pares esperados ausentes ou com grau/justificativa diferente', '0', COUNT(*)
  FROM ESP1 E
  LEFT JOIN DOCENTE_DESAFIO_OPORTUNIDADE C
    ON C.Matricula = E.Matricula
   AND C.Cod_desafio_oportunidade = E.Cod_oportunidade
   AND C.Grau_aderencia = E.Grau
   AND C.Justificativa = E.Justificativa
 WHERE C.Matricula IS NULL;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1: pares fora do esperado (0% ou fora do filtro) alterados', '0', COUNT(*)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE C
  LEFT JOIN ESP1 E
    ON E.Matricula = C.Matricula
   AND E.Cod_oportunidade = C.Cod_desafio_oportunidade
 WHERE E.Matricula IS NULL
   AND NOT EXISTS (SELECT 1 FROM BASE_DDO B
                    WHERE B.Matricula = C.Matricula
                      AND B.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
                      AND B.Grau_aderencia = C.Grau_aderencia
                      AND B.Justificativa = C.Justificativa);

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1: registros anteriores apagados', '0', COUNT(*)
  FROM BASE_DDO B
 WHERE NOT EXISTS (SELECT 1 FROM DOCENTE_DESAFIO_OPORTUNIDADE C
                    WHERE C.Matricula = B.Matricula
                      AND C.Cod_desafio_oportunidade = B.Cod_desafio_oportunidade);

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1: total de compatibilidades = base + inseridas',
       (SELECT COUNT(*) FROM BASE_DDO)
       + (SELECT COUNT(*) FROM ESP1_ACAO WHERE Acao = 'INSERIDO'),
       COUNT(*)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE;

-- Totais (desafio adicional).
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 resumo: oportunidades analisadas',
       (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE
         WHERE Situacao = 'ABERTO' AND Tipo = 'OPORTUNIDADE'),
       Oportunidades_analisadas
  FROM tmp_q1_resumo;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 resumo: docentes avaliados (distintos)',
       (SELECT COUNT(*) FROM DOCENTE), Docentes_avaliados
  FROM tmp_q1_resumo;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 resumo: compatibilidades inseridas',
       (SELECT COUNT(*) FROM ESP1_ACAO WHERE Acao = 'INSERIDO'),
       Compatibilidades_inseridas
  FROM tmp_q1_resumo;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 resumo: compatibilidades atualizadas',
       (SELECT COUNT(*) FROM ESP1_ACAO WHERE Acao = 'ATUALIZADO'),
       Compatibilidades_atualizadas
  FROM tmp_q1_resumo;

-- Tabela de classificação mostrada.
SET @n_esp1 = (SELECT COUNT(*) FROM ESP1);
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 saída: linhas = pares esperados',
       (SELECT COUNT(*) FROM ESP1), COUNT(*)
  FROM tmp_q1_classificacao;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 saída: linhas iguais ao oráculo (todas as colunas)',
       @n_esp1, COUNT(*)
  FROM tmp_q1_classificacao S
  JOIN ESP1 E
    ON E.Matricula = S.Matricula
   AND E.Cod_oportunidade = S.Cod_oportunidade
   AND E.n = S.Qtd_areas_exigidas
   AND E.k = S.Qtd_areas_docente
   AND E.Percentual = S.Percentual_aderencia
   AND E.Grau = S.Grau_aderencia
   AND E.Classificacao = S.Classificacao
   AND E.Justificativa = S.Justificativa
  JOIN ESP1_ACAO A
    ON A.Matricula = S.Matricula
   AND A.Cod_oportunidade = S.Cod_oportunidade
   AND A.Acao = S.Acao
  JOIN DOCENTE D
    ON D.Matricula = S.Matricula
   AND D.Nome = S.Docente;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 saída: classificação fora das faixas de percentual', '0', COUNT(*)
  FROM tmp_q1_classificacao
 WHERE NOT ((Percentual_aderencia >= 80 AND Classificacao = 'ALTA')
         OR (Percentual_aderencia >= 50 AND Percentual_aderencia < 80 AND Classificacao = 'MEDIA')
         OR (Percentual_aderencia > 0 AND Percentual_aderencia < 50 AND Classificacao = 'BAIXA'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 saída: percentual diferente da fn', '0', COUNT(*)
  FROM tmp_q1_classificacao
 WHERE Percentual_aderencia <> fn_calcular_aderencia(Matricula, Cod_oportunidade);

-- As três classes aparecem no povoamento.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 saída: classes presentes', 'ALTA,BAIXA,MEDIA',
       GROUP_CONCAT(DISTINCT Classificacao ORDER BY Classificacao)
  FROM tmp_q1_classificacao;

-- Caso conferido à mão.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1: D001/DO01 gravado com grau e justificativa',
       '6.67 | Áreas correspondentes: A01 - Inteligência Artificial; A02 - Visão Computacional',
       CONCAT(Grau_aderencia, ' | ', Justificativa)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Matricula = 'D001' AND Cod_desafio_oportunidade = 'DO01';

-- Idempotência: a segunda execução só atualiza e não muda nada.
CREATE TEMPORARY TABLE APOS1 AS
SELECT * FROM DOCENTE_DESAFIO_OPORTUNIDADE;

CALL sp_classificar_oportunidades();

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 2ª execução: inseridas', '0', Compatibilidades_inseridas
  FROM tmp_q1_resumo;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 2ª execução: atualizadas = pares esperados',
       (SELECT COUNT(*) FROM ESP1), Compatibilidades_atualizadas
  FROM tmp_q1_resumo;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 2ª execução: linhas novas ou alteradas', '0', COUNT(*)
  FROM (SELECT * FROM DOCENTE_DESAFIO_OPORTUNIDADE
        EXCEPT
        SELECT * FROM APOS1) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q1 2ª execução: linhas sumidas ou alteradas', '0', COUNT(*)
  FROM (SELECT * FROM APOS1
        EXCEPT
        SELECT * FROM DOCENTE_DESAFIO_OPORTUNIDADE) t;

INSERT INTO MEDICAO (Item, Valor)
SELECT 'Q1: pares gravados por classificação',
       CONCAT('ALTA=', SUM(Classificacao = 'ALTA'),
              ' MEDIA=', SUM(Classificacao = 'MEDIA'),
              ' BAIXA=', SUM(Classificacao = 'BAIXA'))
  FROM ESP1;

ROLLBACK;


-- =====================================================================
-- PARTE 3 — fn_calcular_potencial_empresa (sobre o povoamento original)
-- =====================================================================

-- Oráculo para todo par empresa × setor de EMPRESA_SETOR_INDUSTRIAL.
CREATE TEMPORARY TABLE ORA2 AS
WITH OI AS (
    SELECT DISTINCT I.CNPJ, O.Cod_setor, O.Cod_desafio_oportunidade
      FROM EMPRESA_DESAFIO_OPORTUNIDADE I
      JOIN DESAFIO_OPORTUNIDADE O
        ON O.Cod_desafio_oportunidade = I.Cod_desafio_oportunidade
     WHERE O.Tipo = 'OPORTUNIDADE'
       AND I.Nivel_interesse > 0
),
DOCS AS (
    SELECT DISTINCT OI.CNPJ, OI.Cod_setor, C.Matricula
      FROM OI
      JOIN DOCENTE_DESAFIO_OPORTUNIDADE C
        ON C.Cod_desafio_oportunidade = OI.Cod_desafio_oportunidade
     WHERE C.Grau_aderencia >= 5.00
),
PARTICIPACAO AS (
    SELECT Matricula, Cod_projeto FROM DOCENTE_PROJETO_ACADEMICO
    UNION
    SELECT Matricula_coordenador, Cod_projeto FROM PROJETO_ACADEMICO
     WHERE Matricula_coordenador IS NOT NULL
),
PROJS AS (
    SELECT DISTINCT DOCS.CNPJ, DOCS.Cod_setor, PR.Cod_projeto
      FROM DOCS
      JOIN PARTICIPACAO P ON P.Matricula = DOCS.Matricula
      JOIN PROJETO_ACADEMICO PR
        ON PR.Cod_projeto = P.Cod_projeto
       AND PR.Situacao = 'CONCLUIDO'
),
CONTAGEM AS (
    SELECT ES.CNPJ, ES.Cod_setor,
           (SELECT COUNT(*) FROM OI
             WHERE OI.CNPJ = ES.CNPJ AND OI.Cod_setor = ES.Cod_setor)       AS a,
           (SELECT COUNT(*) FROM DOCS
             WHERE DOCS.CNPJ = ES.CNPJ AND DOCS.Cod_setor = ES.Cod_setor)   AS b,
           (SELECT COUNT(*) FROM PROJS
             WHERE PROJS.CNPJ = ES.CNPJ AND PROJS.Cod_setor = ES.Cod_setor) AS c
      FROM EMPRESA_SETOR_INDUSTRIAL ES
)
SELECT CNPJ, Cod_setor, a, b, c,
       40 * a + 10 * b + 5 * c AS Pontuacao,
       CASE WHEN 40 * a + 10 * b + 5 * c >= 100 THEN 'ALTO'
            WHEN 40 * a + 10 * b + 5 * c >= 50  THEN 'MEDIO'
            ELSE 'BAIXO' END   AS Classificacao
  FROM CONTAGEM;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'fn_potencial: pares empresa × setor no oráculo',
       (SELECT COUNT(*) FROM EMPRESA_SETOR_INDUSTRIAL), COUNT(*)
  FROM ORA2;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'fn_potencial: pares com fn <> 40a + 10b + 5c', '0', COUNT(*)
  FROM ORA2
 WHERE NOT (fn_calcular_potencial_empresa(CNPJ, Cod_setor) <=> Pontuacao);

-- Casos-limite do povoamento.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'fn_potencial: empresas sem interesse — pares com fn <> 0', '0', COUNT(*)
  FROM EMPRESA_SETOR_INDUSTRIAL
 WHERE CNPJ IN ('11000013000113', '11000014000114', '11000015000115', '11000046000146',
                '11000055000155', '11000056000156', '11000057000157', '11000058000158')
   AND fn_calcular_potencial_empresa(CNPJ, Cod_setor) <> 0;
-- 11000001000101 tem 3 datas de interesse em DO04 (S01): a oportunidade conta 1 vez.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'fn_potencial: 11000001000101/S01 — oportunidades distintas (histórico em DO04)',
       '3', a
  FROM ORA2
 WHERE CNPJ = '11000001000101' AND Cod_setor = 'S01';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('3', 'fn_potencial: 11000001000101/S01', '290',
        fn_calcular_potencial_empresa('11000001000101', 'S01'));

INSERT INTO MEDICAO (Item, Valor)
SELECT 'Q2: pares empresa × setor por classificação',
       CONCAT('ALTO=', SUM(Classificacao = 'ALTO'),
              ' MEDIO=', SUM(Classificacao = 'MEDIO'),
              ' BAIXO=', SUM(Classificacao = 'BAIXO'))
  FROM ORA2;


-- =====================================================================
-- PARTE 4 — sp_relatorio_potencial_parcerias (START TRANSACTION ... ROLLBACK)
-- =====================================================================

START TRANSACTION;

CALL teste_q2_todos_setores();

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: linhas do relatório de hoje',
       (SELECT COUNT(*) FROM ORA2), COUNT(*)
  FROM RELATORIO_PROSPECCAO
 WHERE Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: linhas do oráculo ausentes ou diferentes no relatório', '0', COUNT(*)
  FROM (SELECT CNPJ, Cod_setor, a, b, c, Pontuacao, Classificacao FROM ORA2
        EXCEPT
        SELECT CNPJ, Cod_setor, Qtd_oportunidades, Qtd_docentes, Qtd_projetos,
               Pontuacao, Classificacao
          FROM RELATORIO_PROSPECCAO WHERE Data_geracao = CURDATE()) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: linhas do relatório ausentes ou diferentes no oráculo', '0', COUNT(*)
  FROM (SELECT CNPJ, Cod_setor, Qtd_oportunidades, Qtd_docentes, Qtd_projetos,
               Pontuacao, Classificacao
          FROM RELATORIO_PROSPECCAO WHERE Data_geracao = CURDATE()
        EXCEPT
        SELECT CNPJ, Cod_setor, a, b, c, Pontuacao, Classificacao FROM ORA2) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: Pontuacao <> 40·oport. + 10·docentes + 5·projetos', '0', COUNT(*)
  FROM RELATORIO_PROSPECCAO
 WHERE Pontuacao <> 40 * Qtd_oportunidades + 10 * Qtd_docentes + 5 * Qtd_projetos;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: classes presentes', 'ALTO,BAIXO,MEDIO',
       GROUP_CONCAT(DISTINCT Classificacao ORDER BY Classificacao)
  FROM RELATORIO_PROSPECCAO
 WHERE Data_geracao = CURDATE();

-- S08 não tem empresas; S04 não tem desafios/oportunidades.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: S08 (sem empresas) — linhas gravadas', '0', COUNT(*)
  FROM RELATORIO_PROSPECCAO WHERE Cod_setor = 'S08';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: S04 (sem oportunidades) — empresas com 0 pontos e BAIXO',
       (SELECT COUNT(*) FROM EMPRESA_SETOR_INDUSTRIAL WHERE Cod_setor = 'S04'),
       COUNT(*)
  FROM RELATORIO_PROSPECCAO
 WHERE Cod_setor = 'S04' AND Data_geracao = CURDATE()
   AND Pontuacao = 0 AND Classificacao = 'BAIXO';

CALL sp_relatorio_potencial_parcerias('S08');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: S08 — linhas na saída', '0', COUNT(*) FROM tmp_q2_relatorio;

CALL teste_q2_setor_invalido();

-- Duplicado: repetir S01 no mesmo dia não cria linhas.
SET @linhas_hoje = (SELECT COUNT(*) FROM RELATORIO_PROSPECCAO WHERE Data_geracao = CURDATE());
CALL sp_relatorio_potencial_parcerias('S01');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: repetir S01 no mesmo dia — linhas de hoje', @linhas_hoje, COUNT(*)
  FROM RELATORIO_PROSPECCAO WHERE Data_geracao = CURDATE();

-- Duplicado com dados novos: sem docentes compatíveis em S01, a linha é
-- atualizada (Pontuacao = 40 × oportunidades) e não duplicada.
UPDATE DOCENTE_DESAFIO_OPORTUNIDADE C
  JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
   SET C.Grau_aderencia = 0.00
 WHERE O.Cod_setor = 'S01';
CALL sp_relatorio_potencial_parcerias('S01');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: S01 atualizado — linhas de hoje', @linhas_hoje, COUNT(*)
  FROM RELATORIO_PROSPECCAO WHERE Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: S01 atualizado — linhas com docentes, projetos ou pontuação errados', '0',
       COUNT(*)
  FROM RELATORIO_PROSPECCAO R
  JOIN ORA2 E
    ON E.CNPJ = R.CNPJ AND E.Cod_setor = R.Cod_setor
 WHERE R.Cod_setor = 'S01' AND R.Data_geracao = CURDATE()
   AND NOT (R.Qtd_oportunidades = E.a AND R.Qtd_docentes = 0 AND R.Qtd_projetos = 0
            AND R.Pontuacao = 40 * E.a
            AND R.Classificacao = IF(40 * E.a >= 100, 'ALTO', IF(40 * E.a >= 50, 'MEDIO', 'BAIXO')));

-- A saída da última chamada (S01) é igual ao que foi gravado.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2 saída: linhas de S01 iguais às gravadas (com o nome da empresa)',
       (SELECT COUNT(*) FROM EMPRESA_SETOR_INDUSTRIAL WHERE Cod_setor = 'S01'),
       COUNT(*)
  FROM tmp_q2_relatorio T
  JOIN RELATORIO_PROSPECCAO R
    ON R.CNPJ = T.CNPJ
   AND R.Cod_setor = 'S01'
   AND R.Data_geracao = CURDATE()
   AND R.Qtd_oportunidades = T.Qtd_oportunidades
   AND R.Qtd_docentes = T.Qtd_docentes
   AND R.Qtd_projetos = T.Qtd_projetos
   AND R.Pontuacao = T.Pontuacao
   AND R.Classificacao = T.Classificacao
  JOIN EMPRESA E
    ON E.CNPJ = T.CNPJ
   AND E.Razao_social = T.Empresa;

ROLLBACK;


-- =====================================================================
-- PARTE 5 — CENÁRIO CONTROLADO DA Q1 (START TRANSACTION ... ROLLBACK)
--
-- Docentes e áreas (expertise -> área):
--   TST_D1: A1, A2, A3, A4      TST_D2: A1, A2, A3
--   TST_D3: A1 (duas expertises: TST_E1 e TST_E1B), A2
--   TST_D4: A5                  TST_D5: nenhuma
-- Oportunidades (setor TST_S1):
--   TST_O1 ABERTO/OPORTUNIDADE exige A1..A5 (n=5): 80%, 60%, 40%, 20%
--   TST_O2 ABERTO/OPORTUNIDADE exige A1..A4 (n=4): 100%, 75%, 50%, 0%
--   TST_O3 EM_ANALISE/OPORTUNIDADE exige A1: ignorada (situação)
--   TST_O4 ABERTO/DESAFIO exige A1: ignorada (tipo)
--   TST_O5 ABERTO/OPORTUNIDADE sem área: fn = NULL, nada gravado
-- Compatibilidades pré-existentes:
--   TST_D2/TST_O1 (1.00): deve ser ATUALIZADA para 6.00
--   TST_D4/TST_O2 (3.00): aderência 0%, deve ficar INTACTA
-- As oportunidades abertas do povoamento são arquivadas na transação para
-- que os totais do resumo dependam só do cenário.
-- =====================================================================

START TRANSACTION;

UPDATE DESAFIO_OPORTUNIDADE
   SET Situacao = 'ARQUIVADO'
 WHERE Situacao = 'ABERTO'
   AND Tipo = 'OPORTUNIDADE';

INSERT INTO DEPARTAMENTO (Cod_departamento, Nome) VALUES
    ('TST', 'Departamento Teste');

INSERT INTO DOCENTE (Matricula, Cod_departamento, Nome, Email, Curriculo_resumido) VALUES
    ('TST_D1', 'TST', 'Teste Docente 1', 'tst_d1@teste.invalid', 'Docente fictício do teste'),
    ('TST_D2', 'TST', 'Teste Docente 2', 'tst_d2@teste.invalid', 'Docente fictício do teste'),
    ('TST_D3', 'TST', 'Teste Docente 3', 'tst_d3@teste.invalid', 'Docente fictício do teste'),
    ('TST_D4', 'TST', 'Teste Docente 4', 'tst_d4@teste.invalid', 'Docente fictício do teste'),
    ('TST_D5', 'TST', 'Teste Docente 5', 'tst_d5@teste.invalid', 'Docente fictício do teste');

INSERT INTO AREA_CONHECIMENTO (Cod_area, Nome, Descricao) VALUES
    ('TST_A1', 'Área Teste 1', 'Área fictícia do teste'),
    ('TST_A2', 'Área Teste 2', 'Área fictícia do teste'),
    ('TST_A3', 'Área Teste 3', 'Área fictícia do teste'),
    ('TST_A4', 'Área Teste 4', 'Área fictícia do teste'),
    ('TST_A5', 'Área Teste 5', 'Área fictícia do teste');

INSERT INTO EXPERTISE (Cod_expertise, Cod_area, Nome, Descricao) VALUES
    ('TST_E1',  'TST_A1', 'Expertise Teste 1',  'Expertise fictícia do teste'),
    ('TST_E1B', 'TST_A1', 'Expertise Teste 1B', 'Expertise fictícia do teste'),
    ('TST_E2',  'TST_A2', 'Expertise Teste 2',  'Expertise fictícia do teste'),
    ('TST_E3',  'TST_A3', 'Expertise Teste 3',  'Expertise fictícia do teste'),
    ('TST_E4',  'TST_A4', 'Expertise Teste 4',  'Expertise fictícia do teste'),
    ('TST_E5',  'TST_A5', 'Expertise Teste 5',  'Expertise fictícia do teste');

INSERT INTO DOCENTE_EXPERTISE (Matricula, Cod_expertise) VALUES
    ('TST_D1', 'TST_E1'), ('TST_D1', 'TST_E2'), ('TST_D1', 'TST_E3'), ('TST_D1', 'TST_E4'),
    ('TST_D2', 'TST_E1'), ('TST_D2', 'TST_E2'), ('TST_D2', 'TST_E3'),
    ('TST_D3', 'TST_E1'), ('TST_D3', 'TST_E1B'), ('TST_D3', 'TST_E2'),
    ('TST_D4', 'TST_E5');

INSERT INTO SETOR_INDUSTRIAL (Cod_setor, Nome, Descricao) VALUES
    ('TST_S1', 'Setor Teste 1', 'Setor fictício do teste');

INSERT INTO DESAFIO_OPORTUNIDADE
    (Cod_desafio_oportunidade, Cod_setor, Descricao, Data_identificacao,
     Prioridade, Situacao, Tipo) VALUES
    ('TST_O1', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'ABERTO',     'OPORTUNIDADE'),
    ('TST_O2', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'ABERTO',     'OPORTUNIDADE'),
    ('TST_O3', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'EM_ANALISE', 'OPORTUNIDADE'),
    ('TST_O4', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'ABERTO',     'DESAFIO'),
    ('TST_O5', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'ABERTO',     'OPORTUNIDADE');

INSERT INTO DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO (Cod_desafio_oportunidade, Cod_area) VALUES
    ('TST_O1', 'TST_A1'), ('TST_O1', 'TST_A2'), ('TST_O1', 'TST_A3'), ('TST_O1', 'TST_A4'), ('TST_O1', 'TST_A5'),
    ('TST_O2', 'TST_A1'), ('TST_O2', 'TST_A2'), ('TST_O2', 'TST_A3'), ('TST_O2', 'TST_A4'),
    ('TST_O3', 'TST_A1'),
    ('TST_O4', 'TST_A1');

INSERT INTO DOCENTE_DESAFIO_OPORTUNIDADE
    (Matricula, Cod_desafio_oportunidade, Grau_aderencia, Justificativa) VALUES
    ('TST_D2', 'TST_O1', 1.00, 'Registro pré-existente do teste'),
    ('TST_D4', 'TST_O2', 3.00, 'Registro pré-existente do teste');

-- fn: casos-limite.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('5', 'Cenário Q1 fn: TST_D3/TST_O1 (2 expertises em A1 contam 1 área)', '40.00',
        fn_calcular_aderencia('TST_D3', 'TST_O1'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('5', 'Cenário Q1 fn: TST_D5/TST_O1 (sem expertise)', '0.00',
        fn_calcular_aderencia('TST_D5', 'TST_O1'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('5', 'Cenário Q1 fn: TST_D1/TST_O5 (sem área exigida) é NULL', '1',
        fn_calcular_aderencia('TST_D1', 'TST_O5') IS NULL);

CALL sp_classificar_oportunidades();

-- Totais: 3 oportunidades abertas (O1, O2, O5); 80 docentes do povoamento
-- + 5 do cenário; 6 inseridas; 1 atualizada (TST_D2/TST_O1).
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 resumo: oportunidades analisadas', '3', Oportunidades_analisadas
  FROM tmp_q1_resumo;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 resumo: docentes avaliados', '85', Docentes_avaliados
  FROM tmp_q1_resumo;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 resumo: compatibilidades inseridas', '6', Compatibilidades_inseridas
  FROM tmp_q1_resumo;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 resumo: compatibilidades atualizadas', '1', Compatibilidades_atualizadas
  FROM tmp_q1_resumo;

-- Saída: Qtd exigidas | Qtd do docente | % | grau | classe | ação | justificativa.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 saída: linhas', '7', COUNT(*) FROM tmp_q1_classificacao;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 saída: TST_O1/TST_D1',
       '5|4|80.00|8.00|ALTA|INSERIDO|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2; TST_A3 - Área Teste 3; TST_A4 - Área Teste 4',
       CONCAT_WS('|', Qtd_areas_exigidas, Qtd_areas_docente, Percentual_aderencia,
                 Grau_aderencia, Classificacao, Acao, Justificativa)
  FROM tmp_q1_classificacao
 WHERE Cod_oportunidade = 'TST_O1' AND Matricula = 'TST_D1';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 saída: TST_O1/TST_D2',
       '5|3|60.00|6.00|MEDIA|ATUALIZADO|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2; TST_A3 - Área Teste 3',
       CONCAT_WS('|', Qtd_areas_exigidas, Qtd_areas_docente, Percentual_aderencia,
                 Grau_aderencia, Classificacao, Acao, Justificativa)
  FROM tmp_q1_classificacao
 WHERE Cod_oportunidade = 'TST_O1' AND Matricula = 'TST_D2';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 saída: TST_O1/TST_D3',
       '5|2|40.00|4.00|BAIXA|INSERIDO|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2',
       CONCAT_WS('|', Qtd_areas_exigidas, Qtd_areas_docente, Percentual_aderencia,
                 Grau_aderencia, Classificacao, Acao, Justificativa)
  FROM tmp_q1_classificacao
 WHERE Cod_oportunidade = 'TST_O1' AND Matricula = 'TST_D3';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 saída: TST_O1/TST_D4',
       '5|1|20.00|2.00|BAIXA|INSERIDO|Áreas correspondentes: TST_A5 - Área Teste 5',
       CONCAT_WS('|', Qtd_areas_exigidas, Qtd_areas_docente, Percentual_aderencia,
                 Grau_aderencia, Classificacao, Acao, Justificativa)
  FROM tmp_q1_classificacao
 WHERE Cod_oportunidade = 'TST_O1' AND Matricula = 'TST_D4';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 saída: TST_O2/TST_D1',
       '4|4|100.00|10.00|ALTA|INSERIDO|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2; TST_A3 - Área Teste 3; TST_A4 - Área Teste 4',
       CONCAT_WS('|', Qtd_areas_exigidas, Qtd_areas_docente, Percentual_aderencia,
                 Grau_aderencia, Classificacao, Acao, Justificativa)
  FROM tmp_q1_classificacao
 WHERE Cod_oportunidade = 'TST_O2' AND Matricula = 'TST_D1';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 saída: TST_O2/TST_D2',
       '4|3|75.00|7.50|MEDIA|INSERIDO|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2; TST_A3 - Área Teste 3',
       CONCAT_WS('|', Qtd_areas_exigidas, Qtd_areas_docente, Percentual_aderencia,
                 Grau_aderencia, Classificacao, Acao, Justificativa)
  FROM tmp_q1_classificacao
 WHERE Cod_oportunidade = 'TST_O2' AND Matricula = 'TST_D2';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 saída: TST_O2/TST_D3',
       '4|2|50.00|5.00|MEDIA|INSERIDO|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2',
       CONCAT_WS('|', Qtd_areas_exigidas, Qtd_areas_docente, Percentual_aderencia,
                 Grau_aderencia, Classificacao, Acao, Justificativa)
  FROM tmp_q1_classificacao
 WHERE Cod_oportunidade = 'TST_O2' AND Matricula = 'TST_D3';

-- Tabela gravada: grau | justificativa.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 gravado: TST_O1/TST_D1',
       '8.00|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2; TST_A3 - Área Teste 3; TST_A4 - Área Teste 4',
       CONCAT(Grau_aderencia, '|', Justificativa)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Cod_desafio_oportunidade = 'TST_O1' AND Matricula = 'TST_D1';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 gravado: TST_O1/TST_D2',
       '6.00|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2; TST_A3 - Área Teste 3',
       CONCAT(Grau_aderencia, '|', Justificativa)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Cod_desafio_oportunidade = 'TST_O1' AND Matricula = 'TST_D2';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 gravado: TST_O1/TST_D3',
       '4.00|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2',
       CONCAT(Grau_aderencia, '|', Justificativa)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Cod_desafio_oportunidade = 'TST_O1' AND Matricula = 'TST_D3';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 gravado: TST_O1/TST_D4',
       '2.00|Áreas correspondentes: TST_A5 - Área Teste 5',
       CONCAT(Grau_aderencia, '|', Justificativa)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Cod_desafio_oportunidade = 'TST_O1' AND Matricula = 'TST_D4';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 gravado: TST_O2/TST_D1',
       '10.00|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2; TST_A3 - Área Teste 3; TST_A4 - Área Teste 4',
       CONCAT(Grau_aderencia, '|', Justificativa)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Cod_desafio_oportunidade = 'TST_O2' AND Matricula = 'TST_D1';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 gravado: TST_O2/TST_D2',
       '7.50|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2; TST_A3 - Área Teste 3',
       CONCAT(Grau_aderencia, '|', Justificativa)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Cod_desafio_oportunidade = 'TST_O2' AND Matricula = 'TST_D2';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 gravado: TST_O2/TST_D3',
       '5.00|Áreas correspondentes: TST_A1 - Área Teste 1; TST_A2 - Área Teste 2',
       CONCAT(Grau_aderencia, '|', Justificativa)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Cod_desafio_oportunidade = 'TST_O2' AND Matricula = 'TST_D3';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 gravado: TST_D4/TST_O2 (0%) intacto',
       '3.00|Registro pré-existente do teste',
       CONCAT(Grau_aderencia, '|', Justificativa)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Cod_desafio_oportunidade = 'TST_O2' AND Matricula = 'TST_D4';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 gravado: linhas de TST_O3, TST_O4, TST_O5 ou TST_D5', '0', COUNT(*)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Cod_desafio_oportunidade IN ('TST_O3', 'TST_O4', 'TST_O5')
    OR Matricula = 'TST_D5';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Cenário Q1 gravado: total = base + 2 pré-existentes + 6 inseridas',
       CAST(SUBSTRING_INDEX(@contagens_base, ',', 1) AS UNSIGNED) + 2 + 6,
       COUNT(*)
  FROM DOCENTE_DESAFIO_OPORTUNIDADE;

ROLLBACK;


-- =====================================================================
-- PARTE 6 — CENÁRIO CONTROLADO DA Q2 (START TRANSACTION ... ROLLBACK)
--
-- Projetos (só CONCLUIDO conta):
--   TST_P1 CONCLUIDO coord D1, orient D2   TST_P2 EM_ANDAMENTO coord D1
--   TST_P3 CONCLUIDO coord D5              TST_P4 CONCLUIDO orient D5
--   TST_P5 CANCELADO orient D2
--   => D1 {P1}, D2 {P1}, D3 {}, D4 {}, D5 {P3, P4}
-- Oportunidades e compatibilidade (grau >= 5.00 conta):
--   TST_O1 S1 ABERTO      D1 8.00, D2 5.00, D3 4.99
--   TST_O2 S1 EM_ANALISE  D3 5.00, D4 6.00
--   TST_O3 S1 ATENDIDO    —
--   TST_O4 S1 ARQUIVADO   D1 7.00, D4 5.50
--   TST_O5 S1 ABERTO      D4 6.00
--   TST_O6 S1 ABERTO      D2 5.00
--   TST_O7 S1 ABERTO DESAFIO  D5 9.00 (ignorada)
--   TST_O8 S2 ABERTO      D5 9.00 (outro setor)
-- Empresas (setor S1, salvo E7) e interesses:
--   E1 O2 (2 datas), O3 -> 2|2|0|100|ALTO
--   E2 O1               -> 1|2|1|65|MEDIO  (4.99 fora; P1 uma vez; P2, P5 fora)
--   E3 O5               -> 1|1|0|50|MEDIO
--   E4 O3               -> 1|0|0|40|BAIXO
--   E5 O6, O3           -> 2|1|1|95|MEDIO  (projeto só por orientação)
--   E6 O5 (nível 0), O7 (DESAFIO), O8 (S2) -> 0|0|0|0|BAIXO
--   E7 só S2; O2        -> fn(E7, S1) = 60; fora do relatório de S1
--   E8 O1, O4           -> 2|3|1|115|ALTO  (D1 em 2 oportunidades conta 1 vez)
--   E9 O4               -> 1|2|1|65|MEDIO  (projeto só por coordenação)
-- =====================================================================

START TRANSACTION;

INSERT INTO DEPARTAMENTO (Cod_departamento, Nome) VALUES
    ('TST', 'Departamento Teste');

INSERT INTO DOCENTE (Matricula, Cod_departamento, Nome, Email, Curriculo_resumido) VALUES
    ('TST_D1', 'TST', 'Teste Docente 1', 'tst_d1@teste.invalid', 'Docente fictício do teste'),
    ('TST_D2', 'TST', 'Teste Docente 2', 'tst_d2@teste.invalid', 'Docente fictício do teste'),
    ('TST_D3', 'TST', 'Teste Docente 3', 'tst_d3@teste.invalid', 'Docente fictício do teste'),
    ('TST_D4', 'TST', 'Teste Docente 4', 'tst_d4@teste.invalid', 'Docente fictício do teste'),
    ('TST_D5', 'TST', 'Teste Docente 5', 'tst_d5@teste.invalid', 'Docente fictício do teste');

INSERT INTO SETOR_INDUSTRIAL (Cod_setor, Nome, Descricao) VALUES
    ('TST_S1', 'Setor Teste 1', 'Setor fictício do teste'),
    ('TST_S2', 'Setor Teste 2', 'Setor fictício do teste');

INSERT INTO PROJETO_ACADEMICO
    (Cod_projeto, Matricula_coordenador, Titulo, Descricao, Objetivos,
     Data_inicio, Data_fim, Resultados, Situacao) VALUES
    ('TST_P1', 'TST_D1', 'Projeto Teste 1', 'Projeto fictício do teste', 'Projeto fictício do teste', '2025-01-01', NULL, NULL, 'CONCLUIDO'),
    ('TST_P2', 'TST_D1', 'Projeto Teste 2', 'Projeto fictício do teste', 'Projeto fictício do teste', '2025-01-01', NULL, NULL, 'EM_ANDAMENTO'),
    ('TST_P3', 'TST_D5', 'Projeto Teste 3', 'Projeto fictício do teste', 'Projeto fictício do teste', '2025-01-01', NULL, NULL, 'CONCLUIDO'),
    ('TST_P4', NULL,     'Projeto Teste 4', 'Projeto fictício do teste', 'Projeto fictício do teste', '2025-01-01', NULL, NULL, 'CONCLUIDO'),
    ('TST_P5', NULL,     'Projeto Teste 5', 'Projeto fictício do teste', 'Projeto fictício do teste', '2025-01-01', NULL, NULL, 'CANCELADO');

INSERT INTO DOCENTE_PROJETO_ACADEMICO (Matricula, Cod_projeto) VALUES
    ('TST_D2', 'TST_P1'),
    ('TST_D5', 'TST_P4'),
    ('TST_D2', 'TST_P5');

INSERT INTO DESAFIO_OPORTUNIDADE
    (Cod_desafio_oportunidade, Cod_setor, Descricao, Data_identificacao,
     Prioridade, Situacao, Tipo) VALUES
    ('TST_O1', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'ABERTO',     'OPORTUNIDADE'),
    ('TST_O2', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'EM_ANALISE', 'OPORTUNIDADE'),
    ('TST_O3', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'ATENDIDO',   'OPORTUNIDADE'),
    ('TST_O4', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'ARQUIVADO',  'OPORTUNIDADE'),
    ('TST_O5', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'ABERTO',     'OPORTUNIDADE'),
    ('TST_O6', 'TST_S1', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'ABERTO',     'OPORTUNIDADE'),
    ('TST_O7', 'TST_S1', 'Desafio fictício do teste',      '2026-01-01', 'MEDIA', 'ABERTO',     'DESAFIO'),
    ('TST_O8', 'TST_S2', 'Oportunidade fictícia do teste', '2026-01-01', 'MEDIA', 'ABERTO',     'OPORTUNIDADE');

INSERT INTO DOCENTE_DESAFIO_OPORTUNIDADE
    (Matricula, Cod_desafio_oportunidade, Grau_aderencia, Justificativa) VALUES
    ('TST_D1', 'TST_O1', 8.00, 'Compatibilidade fictícia do teste'),
    ('TST_D2', 'TST_O1', 5.00, 'Compatibilidade fictícia do teste'),
    ('TST_D3', 'TST_O1', 4.99, 'Compatibilidade fictícia do teste'),
    ('TST_D3', 'TST_O2', 5.00, 'Compatibilidade fictícia do teste'),
    ('TST_D4', 'TST_O2', 6.00, 'Compatibilidade fictícia do teste'),
    ('TST_D1', 'TST_O4', 7.00, 'Compatibilidade fictícia do teste'),
    ('TST_D4', 'TST_O4', 5.50, 'Compatibilidade fictícia do teste'),
    ('TST_D4', 'TST_O5', 6.00, 'Compatibilidade fictícia do teste'),
    ('TST_D2', 'TST_O6', 5.00, 'Compatibilidade fictícia do teste'),
    ('TST_D5', 'TST_O7', 9.00, 'Compatibilidade fictícia do teste'),
    ('TST_D5', 'TST_O8', 9.00, 'Compatibilidade fictícia do teste');

INSERT INTO EMPRESA
    (CNPJ, Razao_social, Area_atuacao, Email, Nome_contato, Rua, Bairro, Cidade, Estado) VALUES
    ('99000000000001', 'Teste Empresa 1', 'Teste', 'tst_e1@teste.invalid', 'Contato Teste', 'Teste', 'Teste', 'Teste', 'XX'),
    ('99000000000002', 'Teste Empresa 2', 'Teste', 'tst_e2@teste.invalid', 'Contato Teste', 'Teste', 'Teste', 'Teste', 'XX'),
    ('99000000000003', 'Teste Empresa 3', 'Teste', 'tst_e3@teste.invalid', 'Contato Teste', 'Teste', 'Teste', 'Teste', 'XX'),
    ('99000000000004', 'Teste Empresa 4', 'Teste', 'tst_e4@teste.invalid', 'Contato Teste', 'Teste', 'Teste', 'Teste', 'XX'),
    ('99000000000005', 'Teste Empresa 5', 'Teste', 'tst_e5@teste.invalid', 'Contato Teste', 'Teste', 'Teste', 'Teste', 'XX'),
    ('99000000000006', 'Teste Empresa 6', 'Teste', 'tst_e6@teste.invalid', 'Contato Teste', 'Teste', 'Teste', 'Teste', 'XX'),
    ('99000000000007', 'Teste Empresa 7', 'Teste', 'tst_e7@teste.invalid', 'Contato Teste', 'Teste', 'Teste', 'Teste', 'XX'),
    ('99000000000008', 'Teste Empresa 8', 'Teste', 'tst_e8@teste.invalid', 'Contato Teste', 'Teste', 'Teste', 'Teste', 'XX'),
    ('99000000000009', 'Teste Empresa 9', 'Teste', 'tst_e9@teste.invalid', 'Contato Teste', 'Teste', 'Teste', 'Teste', 'XX');

INSERT INTO EMPRESA_SETOR_INDUSTRIAL (CNPJ, Cod_setor) VALUES
    ('99000000000001', 'TST_S1'), ('99000000000002', 'TST_S1'), ('99000000000003', 'TST_S1'),
    ('99000000000004', 'TST_S1'), ('99000000000005', 'TST_S1'), ('99000000000006', 'TST_S1'),
    ('99000000000007', 'TST_S2'),
    ('99000000000008', 'TST_S1'), ('99000000000009', 'TST_S1');

INSERT INTO EMPRESA_DESAFIO_OPORTUNIDADE
    (CNPJ, Cod_desafio_oportunidade, Data_interesse, Nivel_interesse) VALUES
    ('99000000000001', 'TST_O2', '2026-02-01', 4.00),
    ('99000000000001', 'TST_O2', '2026-03-01', 8.00),
    ('99000000000001', 'TST_O3', '2026-02-01', 7.00),
    ('99000000000002', 'TST_O1', '2026-02-01', 7.00),
    ('99000000000003', 'TST_O5', '2026-02-01', 7.00),
    ('99000000000004', 'TST_O3', '2026-02-01', 7.00),
    ('99000000000005', 'TST_O6', '2026-02-01', 7.00),
    ('99000000000005', 'TST_O3', '2026-02-01', 7.00),
    ('99000000000006', 'TST_O5', '2026-02-01', 0.00),
    ('99000000000006', 'TST_O7', '2026-02-01', 7.00),
    ('99000000000006', 'TST_O8', '2026-02-01', 7.00),
    ('99000000000007', 'TST_O2', '2026-02-01', 7.00),
    ('99000000000008', 'TST_O1', '2026-02-01', 7.00),
    ('99000000000008', 'TST_O4', '2026-02-01', 7.00),
    ('99000000000009', 'TST_O4', '2026-02-01', 7.00);

-- fn: pontuação de cada empresa de S1 e da E7, que não atua em S1.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('6', 'Cenário Q2 fn: Teste Empresa 1', '100',
        fn_calcular_potencial_empresa('99000000000001', 'TST_S1'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('6', 'Cenário Q2 fn: Teste Empresa 2', '65',
        fn_calcular_potencial_empresa('99000000000002', 'TST_S1'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('6', 'Cenário Q2 fn: Teste Empresa 3', '50',
        fn_calcular_potencial_empresa('99000000000003', 'TST_S1'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('6', 'Cenário Q2 fn: Teste Empresa 4', '40',
        fn_calcular_potencial_empresa('99000000000004', 'TST_S1'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('6', 'Cenário Q2 fn: Teste Empresa 5', '95',
        fn_calcular_potencial_empresa('99000000000005', 'TST_S1'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('6', 'Cenário Q2 fn: Teste Empresa 6', '0',
        fn_calcular_potencial_empresa('99000000000006', 'TST_S1'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('6', 'Cenário Q2 fn: Teste Empresa 8', '115',
        fn_calcular_potencial_empresa('99000000000008', 'TST_S1'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('6', 'Cenário Q2 fn: Teste Empresa 9', '65',
        fn_calcular_potencial_empresa('99000000000009', 'TST_S1'));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('6', 'Cenário Q2 fn: Teste Empresa 7 (só S2) em TST_S1', '60',
        fn_calcular_potencial_empresa('99000000000007', 'TST_S1'));

CALL sp_relatorio_potencial_parcerias('TST_S1');

-- Relatório gravado: oportunidades | docentes | projetos | pontuação | classe.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório TST_S1: linhas', '8', COUNT(*)
  FROM RELATORIO_PROSPECCAO
 WHERE Cod_setor = 'TST_S1' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório: Teste Empresa 1', '2|2|0|100|ALTO',
       CONCAT_WS('|', Qtd_oportunidades, Qtd_docentes, Qtd_projetos, Pontuacao, Classificacao)
  FROM RELATORIO_PROSPECCAO
 WHERE CNPJ = '99000000000001' AND Cod_setor = 'TST_S1' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório: Teste Empresa 2', '1|2|1|65|MEDIO',
       CONCAT_WS('|', Qtd_oportunidades, Qtd_docentes, Qtd_projetos, Pontuacao, Classificacao)
  FROM RELATORIO_PROSPECCAO
 WHERE CNPJ = '99000000000002' AND Cod_setor = 'TST_S1' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório: Teste Empresa 3', '1|1|0|50|MEDIO',
       CONCAT_WS('|', Qtd_oportunidades, Qtd_docentes, Qtd_projetos, Pontuacao, Classificacao)
  FROM RELATORIO_PROSPECCAO
 WHERE CNPJ = '99000000000003' AND Cod_setor = 'TST_S1' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório: Teste Empresa 4', '1|0|0|40|BAIXO',
       CONCAT_WS('|', Qtd_oportunidades, Qtd_docentes, Qtd_projetos, Pontuacao, Classificacao)
  FROM RELATORIO_PROSPECCAO
 WHERE CNPJ = '99000000000004' AND Cod_setor = 'TST_S1' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório: Teste Empresa 5', '2|1|1|95|MEDIO',
       CONCAT_WS('|', Qtd_oportunidades, Qtd_docentes, Qtd_projetos, Pontuacao, Classificacao)
  FROM RELATORIO_PROSPECCAO
 WHERE CNPJ = '99000000000005' AND Cod_setor = 'TST_S1' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório: Teste Empresa 6', '0|0|0|0|BAIXO',
       CONCAT_WS('|', Qtd_oportunidades, Qtd_docentes, Qtd_projetos, Pontuacao, Classificacao)
  FROM RELATORIO_PROSPECCAO
 WHERE CNPJ = '99000000000006' AND Cod_setor = 'TST_S1' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório: Teste Empresa 8', '2|3|1|115|ALTO',
       CONCAT_WS('|', Qtd_oportunidades, Qtd_docentes, Qtd_projetos, Pontuacao, Classificacao)
  FROM RELATORIO_PROSPECCAO
 WHERE CNPJ = '99000000000008' AND Cod_setor = 'TST_S1' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório: Teste Empresa 9', '1|2|1|65|MEDIO',
       CONCAT_WS('|', Qtd_oportunidades, Qtd_docentes, Qtd_projetos, Pontuacao, Classificacao)
  FROM RELATORIO_PROSPECCAO
 WHERE CNPJ = '99000000000009' AND Cod_setor = 'TST_S1' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 saída TST_S1: linhas', '8', COUNT(*) FROM tmp_q2_relatorio;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 saída TST_S1: Teste Empresa 7 (só S2) presente', '0', COUNT(*)
  FROM tmp_q2_relatorio
 WHERE CNPJ = '99000000000007';

CALL sp_relatorio_potencial_parcerias('TST_S2');

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório TST_S2: linhas', '1', COUNT(*)
  FROM RELATORIO_PROSPECCAO
 WHERE Cod_setor = 'TST_S2' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório TST_S2: Teste Empresa 7', '0|0|0|0|BAIXO',
       CONCAT_WS('|', Qtd_oportunidades, Qtd_docentes, Qtd_projetos, Pontuacao, Classificacao)
  FROM RELATORIO_PROSPECCAO
 WHERE CNPJ = '99000000000007' AND Cod_setor = 'TST_S2' AND Data_geracao = CURDATE();
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '6', 'Cenário Q2 relatório TST_S2: Teste Empresa 6 (interesse em O8, sem vínculo)', '0',
       COUNT(*)
  FROM RELATORIO_PROSPECCAO
 WHERE CNPJ = '99000000000006' AND Cod_setor = 'TST_S2';

ROLLBACK;


-- =====================================================================
-- PARTE 7 — BANCO DE VOLTA À LINHA DE BASE
-- =====================================================================

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '7', 'Contagens após os ROLLBACKs (14 tabelas alteradas pelo teste)',
       @contagens_base,
       CONCAT_WS(',',
           (SELECT COUNT(*) FROM DOCENTE_DESAFIO_OPORTUNIDADE),
           (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE),
           (SELECT COUNT(*) FROM RELATORIO_PROSPECCAO),
           (SELECT COUNT(*) FROM DEPARTAMENTO),
           (SELECT COUNT(*) FROM AREA_CONHECIMENTO),
           (SELECT COUNT(*) FROM EXPERTISE),
           (SELECT COUNT(*) FROM DOCENTE),
           (SELECT COUNT(*) FROM DOCENTE_EXPERTISE),
           (SELECT COUNT(*) FROM SETOR_INDUSTRIAL),
           (SELECT COUNT(*) FROM EMPRESA),
           (SELECT COUNT(*) FROM EMPRESA_SETOR_INDUSTRIAL),
           (SELECT COUNT(*) FROM EMPRESA_DESAFIO_OPORTUNIDADE),
           (SELECT COUNT(*) FROM PROJETO_ACADEMICO),
           (SELECT COUNT(*) FROM DOCENTE_PROJETO_ACADEMICO));
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '7', 'Registros fictícios (TST/9900...) restantes', '0',
       (SELECT COUNT(*) FROM DOCENTE WHERE Matricula LIKE 'TST%')
       + (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE WHERE Cod_desafio_oportunidade LIKE 'TST%')
       + (SELECT COUNT(*) FROM EMPRESA WHERE CNPJ LIKE '990000000000%')
       + (SELECT COUNT(*) FROM SETOR_INDUSTRIAL WHERE Cod_setor LIKE 'TST%');


-- =====================================================================
-- PARTE 8 — CONFERÊNCIA (Encontrado deve ser igual a Esperado)
-- =====================================================================

DROP PROCEDURE IF EXISTS teste_q2_setor_invalido;
DROP PROCEDURE IF EXISTS teste_q2_todos_setores;

SELECT Item AS Medicao, Valor FROM MEDICAO ORDER BY Id;

SELECT Id, Parte, Teste, Esperado, Encontrado,
       IF(Esperado <=> Encontrado, 'OK', 'FALHA') AS Situacao
  FROM RESULTADO ORDER BY Id;

SELECT CONCAT('FALHAS=', COUNT(*)) AS Resumo
  FROM RESULTADO WHERE NOT (Esperado <=> Encontrado);
