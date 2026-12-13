-- =====================================================================
-- Teste das consultas 2, 3 e 8 — Sistema de Captação e Prospecção de
-- Projetos Universitários
--
-- Executar com o banco povoado (ddl + teste_ddl + povoamento):
--   ./scripts/db.sh test-consultas
--
-- O arquivo NÃO roda sozinho no cliente mysql: as linhas
--   -- @captura <consulta> <tabela>
-- são trocadas pelo db.sh por
--   DROP TEMPORARY TABLE IF EXISTS <tabela>;
--   CREATE TEMPORARY TABLE <tabela> AS <conteúdo de consultas/<consulta>.sql>
-- Assim o teste usa as consultas dos arquivos, sem cópia.
--
-- Tudo roda numa única sessão. Observações do MySQL que moldam o teste:
--   * Uma tabela temporária só pode aparecer uma vez por comando
--     (erro 1137), por isso cada sentido de comparação é um teste.
--   * RESULTADO e MEDICAO são ENGINE=MEMORY (não transacionais): o que é
--     gravado nelas dentro das mutações sobrevive ao ROLLBACK.
--   * Em modo estrito, CREATE TABLE ... AS falha (erro 1260) se o
--     GROUP_CONCAT da consulta 3 truncar: o teste para com erro.
--
-- Partes:
--   0 Pré-condições e captura da linha de base
--   1 Estrutura e sanidade do resultado
--   2 Consultas de referência (oráculos escritos com EXISTS/NOT EXISTS)
--   3 Invariantes entre as consultas e o modelo
--   4 Casos conferidos à mão no povoamento
--   5 Mutações (START TRANSACTION ... ROLLBACK)
--   6 Medição dos pontos em aberto (só relatório, não conta falha)
--   7 Conferência (Encontrado deve ser igual a Esperado) e FALHAS=n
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
-- PARTE 0 — PRÉ-CONDIÇÕES E LINHA DE BASE
-- =====================================================================

-- Totais do cabeçalho de sql/povoamento.sql.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '0', 'Povoamento: docentes', '80', COUNT(*) FROM DOCENTE;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '0', 'Povoamento: projetos', '150', COUNT(*) FROM PROJETO_ACADEMICO;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '0', 'Povoamento: oportunidades', '76', COUNT(*)
  FROM DESAFIO_OPORTUNIDADE WHERE Tipo = 'OPORTUNIDADE';

-- Contagens das tabelas que as mutações alteram (conferidas no fim).
SET @contagens_base = (
    SELECT CONCAT_WS(',',
        (SELECT COUNT(*) FROM DOCENTE),
        (SELECT COUNT(*) FROM PROJETO_ACADEMICO),
        (SELECT COUNT(*) FROM DOCENTE_PROJETO_ACADEMICO),
        (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE),
        (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO),
        (SELECT COUNT(*) FROM DOCENTE_DESAFIO_OPORTUNIDADE),
        (SELECT COUNT(*) FROM DOCENTE_EXPERTISE),
        (SELECT COUNT(*) FROM IMPLEMENTA)));

-- @captura consulta_2 R2_base
-- @captura consulta_3 R3_base
-- @captura consulta_8 R8_base

SET @n2_base = (SELECT COUNT(*) FROM R2_base);
SET @n3_base = (SELECT COUNT(*) FROM R3_base);
SET @n8_base = (SELECT COUNT(*) FROM R8_base);


-- =====================================================================
-- PARTE 1 — ESTRUTURA E SANIDADE DO RESULTADO
-- =====================================================================

-- Forma: INSERT ... SELECT * falha se o número de colunas mudar; a
-- comparação com as colunas pelo nome pega troca de ordem ou de nome.
CREATE TEMPORARY TABLE FORMA3 (
    Matricula             VARCHAR(20),
    Docente               VARCHAR(150),
    Cod_oportunidade      VARCHAR(20),
    Oportunidade          TEXT,
    Grau_aderencia        DECIMAL(4,2),
    Projetos_relacionados TEXT
);
INSERT INTO FORMA3 SELECT * FROM R3_base;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q3: colunas na ordem e com os nomes esperados', '0', COUNT(*)
  FROM (SELECT * FROM FORMA3
        EXCEPT
        SELECT Matricula, Docente, Cod_oportunidade, Oportunidade,
               Grau_aderencia, Projetos_relacionados FROM R3_base) t;

CREATE TEMPORARY TABLE FORMA8 (
    Cod_oportunidade          VARCHAR(20),
    Oportunidade              TEXT,
    Matricula                 VARCHAR(20),
    Docente                   VARCHAR(150),
    Qtd_areas_exigidas        BIGINT,
    Qtd_areas_com_experiencia BIGINT
);
INSERT INTO FORMA8 SELECT * FROM R8_base;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q8: colunas na ordem e com os nomes esperados', '0', COUNT(*)
  FROM (SELECT * FROM FORMA8
        EXCEPT
        SELECT Cod_oportunidade, Oportunidade, Matricula, Docente,
               Qtd_areas_exigidas, Qtd_areas_com_experiencia FROM R8_base) t;

CREATE TEMPORARY TABLE FORMA2 (
    Cod_oportunidade     VARCHAR(20),
    Oportunidade         TEXT,
    Setor_industrial     VARCHAR(150),
    Qtd_areas_requeridas BIGINT,
    Docentes_compativeis TEXT
);
INSERT INTO FORMA2 SELECT * FROM R2_base;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q2: colunas na ordem e com os nomes esperados', '0', COUNT(*)
  FROM (SELECT * FROM FORMA2
        EXCEPT
        SELECT Cod_oportunidade, Oportunidade, Setor_industrial,
               Qtd_areas_requeridas, Docentes_compativeis FROM R2_base) t;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q2: oportunidades duplicadas', '0',
       COUNT(*) - COUNT(DISTINCT Cod_oportunidade) FROM R2_base;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q2: linhas com alguma coluna NULL ou lista de docentes vazia', '0', COUNT(*)
  FROM R2_base
 WHERE Cod_oportunidade IS NULL OR Oportunidade IS NULL OR Setor_industrial IS NULL
    OR Qtd_areas_requeridas IS NULL OR Docentes_compativeis IS NULL
    OR Docentes_compativeis = '';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q2: linhas com Qtd_areas_requeridas < 1', '0', COUNT(*)
  FROM R2_base WHERE Qtd_areas_requeridas < 1;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q2: maior Docentes_compativeis abaixo de group_concat_max_len', 'sim',
       IF(MAX(LENGTH(Docentes_compativeis)) < @@SESSION.group_concat_max_len, 'sim', 'não')
  FROM R2_base;
-- O separador ', ' só é seguro se nenhum nome de docente o contiver.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Nomes de docente que contêm o separador \', \'', '0', COUNT(*)
  FROM DOCENTE WHERE Nome LIKE '%, %';

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q3: pares (Matricula, Cod_oportunidade) duplicados', '0',
       COUNT(*) - COUNT(DISTINCT Matricula, Cod_oportunidade) FROM R3_base;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q8: pares (Matricula, Cod_oportunidade) duplicados', '0',
       COUNT(*) - COUNT(DISTINCT Matricula, Cod_oportunidade) FROM R8_base;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q3: linhas com alguma coluna NULL', '0', COUNT(*)
  FROM R3_base
 WHERE Matricula IS NULL OR Docente IS NULL OR Cod_oportunidade IS NULL
    OR Oportunidade IS NULL OR Grau_aderencia IS NULL
    OR Projetos_relacionados IS NULL;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q8: linhas com alguma coluna NULL', '0', COUNT(*)
  FROM R8_base
 WHERE Cod_oportunidade IS NULL OR Oportunidade IS NULL OR Matricula IS NULL
    OR Docente IS NULL OR Qtd_areas_exigidas IS NULL
    OR Qtd_areas_com_experiencia IS NULL;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q8: linhas com Qtd_areas_com_experiencia <> Qtd_areas_exigidas', '0', COUNT(*)
  FROM R8_base WHERE Qtd_areas_com_experiencia <> Qtd_areas_exigidas;

-- Regressão: linha de base do povoamento atual. A correção é garantida
-- pela parte 2; estes números só avisam que o resultado mudou.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
VALUES ('1', 'Q2: linhas (linha de base)', '69',  @n2_base),
       ('1', 'Q3: linhas (linha de base)', '109', @n3_base),
       ('1', 'Q8: linhas (linha de base)', '63',  @n8_base);

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Q3: maior Projetos_relacionados abaixo de group_concat_max_len', 'sim',
       IF(MAX(LENGTH(Projetos_relacionados)) < @@SESSION.group_concat_max_len, 'sim', 'não')
  FROM R3_base;

-- O separador '; ' só é seguro se nenhum título o contiver.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '1', 'Títulos de projeto que contêm o separador \'; \'', '0', COUNT(*)
  FROM PROJETO_ACADEMICO WHERE Titulo LIKE '%; %';


-- =====================================================================
-- PARTE 2 — CONSULTAS DE REFERÊNCIA (ORÁCULOS)
-- Escritas com EXISTS / NOT EXISTS, sem os CTEs das consultas, para não
-- repetir um eventual erro. Comparação de linhas completas nos dois
-- sentidos com EXCEPT: o esperado é 0 e 0.
-- =====================================================================

-- Limite alto só para montar os oráculos (as capturas usam o padrão).
SET SESSION group_concat_max_len = 1048576;

-- Projetos que comprovam a experiência: (docente compatível com
-- OPORTUNIDADE) × (projeto CONCLUÍDO que ele coordena ou orienta e que
-- implementou alguma demanda exigindo uma área exigida pela oportunidade).
CREATE TEMPORARY TABLE O3_PROJ AS
SELECT C.Matricula, C.Cod_desafio_oportunidade AS Cod_oportunidade, PR.Titulo
  FROM DOCENTE_DESAFIO_OPORTUNIDADE C
  JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
  JOIN PROJETO_ACADEMICO PR
    ON PR.Situacao = 'CONCLUIDO'
 WHERE O.Tipo = 'OPORTUNIDADE'
   AND (PR.Matricula_coordenador = C.Matricula
        OR EXISTS (SELECT 1 FROM DOCENTE_PROJETO_ACADEMICO DP
                    WHERE DP.Cod_projeto = PR.Cod_projeto
                      AND DP.Matricula = C.Matricula))
   AND EXISTS (SELECT 1
                 FROM IMPLEMENTA I
                 JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XI
                   ON XI.Cod_desafio_oportunidade = I.Cod_desafio_oportunidade
                WHERE I.Cod_projeto = PR.Cod_projeto
                  AND XI.Cod_area IN (SELECT XO.Cod_area
                                        FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XO
                                       WHERE XO.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade));

CREATE TEMPORARY TABLE O3 AS
SELECT T.Matricula, D.Nome AS Docente, T.Cod_oportunidade,
       O.Descricao AS Oportunidade, C.Grau_aderencia,
       GROUP_CONCAT(DISTINCT T.Titulo ORDER BY T.Titulo SEPARATOR '; ')
                                    AS Projetos_relacionados
  FROM O3_PROJ T
  JOIN DOCENTE D ON D.Matricula = T.Matricula
  JOIN DESAFIO_OPORTUNIDADE O ON O.Cod_desafio_oportunidade = T.Cod_oportunidade
  JOIN DOCENTE_DESAFIO_OPORTUNIDADE C
    ON C.Matricula = T.Matricula AND C.Cod_desafio_oportunidade = T.Cod_oportunidade
 GROUP BY T.Matricula, D.Nome, T.Cod_oportunidade, O.Descricao, C.Grau_aderencia;

-- Divisão relacional: não existe área exigida sem projeto que a comprove.
CREATE TEMPORARY TABLE O8 AS
SELECT C.Cod_desafio_oportunidade AS Cod_oportunidade,
       O.Descricao                AS Oportunidade,
       C.Matricula,
       D.Nome                     AS Docente,
       (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XO
         WHERE XO.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade)
                                  AS Qtd_areas_exigidas,
       (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XO
         WHERE XO.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
           AND EXISTS (SELECT 1
                         FROM PROJETO_ACADEMICO PR
                         JOIN IMPLEMENTA I ON I.Cod_projeto = PR.Cod_projeto
                         JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XI
                           ON XI.Cod_desafio_oportunidade = I.Cod_desafio_oportunidade
                        WHERE PR.Situacao = 'CONCLUIDO'
                          AND XI.Cod_area = XO.Cod_area
                          AND (PR.Matricula_coordenador = C.Matricula
                               OR EXISTS (SELECT 1 FROM DOCENTE_PROJETO_ACADEMICO DP
                                           WHERE DP.Cod_projeto = PR.Cod_projeto
                                             AND DP.Matricula = C.Matricula))))
                                  AS Qtd_areas_com_experiencia
  FROM DOCENTE_DESAFIO_OPORTUNIDADE C
  JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
  JOIN DOCENTE D ON D.Matricula = C.Matricula
 WHERE O.Tipo = 'OPORTUNIDADE'
   AND EXISTS (SELECT 1 FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XO
                WHERE XO.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade)
   AND NOT EXISTS (
        SELECT 1 FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XO
         WHERE XO.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
           AND NOT EXISTS (
                SELECT 1
                  FROM PROJETO_ACADEMICO PR
                  JOIN IMPLEMENTA I ON I.Cod_projeto = PR.Cod_projeto
                  JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XI
                    ON XI.Cod_desafio_oportunidade = I.Cod_desafio_oportunidade
                 WHERE PR.Situacao = 'CONCLUIDO'
                   AND XI.Cod_area = XO.Cod_area
                   AND (PR.Matricula_coordenador = C.Matricula
                        OR EXISTS (SELECT 1 FROM DOCENTE_PROJETO_ACADEMICO DP
                                    WHERE DP.Cod_projeto = PR.Cod_projeto
                                      AND DP.Matricula = C.Matricula))));

-- Q2: OPORTUNIDADE com área exigida e sem área exigida que nenhum
-- docente domine. Docentes: quem domina alguma área exigida.
CREATE TEMPORARY TABLE O2 AS
SELECT O.Cod_desafio_oportunidade AS Cod_oportunidade,
       O.Descricao                AS Oportunidade,
       S.Nome                     AS Setor_industrial,
       (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XO
         WHERE XO.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade)
                                  AS Qtd_areas_requeridas,
       (SELECT GROUP_CONCAT(D.Nome ORDER BY D.Nome SEPARATOR ', ')
          FROM DOCENTE D
         WHERE EXISTS (SELECT 1
                         FROM DOCENTE_EXPERTISE DE
                         JOIN EXPERTISE E ON E.Cod_expertise = DE.Cod_expertise
                         JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XO
                           ON XO.Cod_area = E.Cod_area
                        WHERE DE.Matricula = D.Matricula
                          AND XO.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade))
                                  AS Docentes_compativeis
  FROM DESAFIO_OPORTUNIDADE O
  JOIN SETOR_INDUSTRIAL S ON S.Cod_setor = O.Cod_setor
 WHERE O.Tipo = 'OPORTUNIDADE'
   AND EXISTS (SELECT 1 FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XO
                WHERE XO.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade)
   AND NOT EXISTS (
        SELECT 1 FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XO
         WHERE XO.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
           AND NOT EXISTS (SELECT 1
                             FROM DOCENTE_EXPERTISE DE
                             JOIN EXPERTISE E ON E.Cod_expertise = DE.Cod_expertise
                            WHERE E.Cod_area = XO.Cod_area));

SET SESSION group_concat_max_len = DEFAULT;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q2: linhas da consulta que faltam no oráculo', '0', COUNT(*)
  FROM (SELECT Cod_oportunidade, Oportunidade, Setor_industrial,
               Qtd_areas_requeridas, Docentes_compativeis FROM R2_base
        EXCEPT
        SELECT Cod_oportunidade, Oportunidade, Setor_industrial,
               Qtd_areas_requeridas, Docentes_compativeis FROM O2) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q2: linhas do oráculo que faltam na consulta', '0', COUNT(*)
  FROM (SELECT Cod_oportunidade, Oportunidade, Setor_industrial,
               Qtd_areas_requeridas, Docentes_compativeis FROM O2
        EXCEPT
        SELECT Cod_oportunidade, Oportunidade, Setor_industrial,
               Qtd_areas_requeridas, Docentes_compativeis FROM R2_base) t;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q3: linhas da consulta que faltam no oráculo', '0', COUNT(*)
  FROM (SELECT Matricula, Docente, Cod_oportunidade, Oportunidade,
               Grau_aderencia, Projetos_relacionados FROM R3_base
        EXCEPT
        SELECT Matricula, Docente, Cod_oportunidade, Oportunidade,
               Grau_aderencia, Projetos_relacionados FROM O3) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q3: linhas do oráculo que faltam na consulta', '0', COUNT(*)
  FROM (SELECT Matricula, Docente, Cod_oportunidade, Oportunidade,
               Grau_aderencia, Projetos_relacionados FROM O3
        EXCEPT
        SELECT Matricula, Docente, Cod_oportunidade, Oportunidade,
               Grau_aderencia, Projetos_relacionados FROM R3_base) t;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q8: linhas da consulta que faltam no oráculo', '0', COUNT(*)
  FROM (SELECT Cod_oportunidade, Oportunidade, Matricula, Docente,
               Qtd_areas_exigidas, Qtd_areas_com_experiencia FROM R8_base
        EXCEPT
        SELECT Cod_oportunidade, Oportunidade, Matricula, Docente,
               Qtd_areas_exigidas, Qtd_areas_com_experiencia FROM O8) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '2', 'Q8: linhas do oráculo que faltam na consulta', '0', COUNT(*)
  FROM (SELECT Cod_oportunidade, Oportunidade, Matricula, Docente,
               Qtd_areas_exigidas, Qtd_areas_com_experiencia FROM O8
        EXCEPT
        SELECT Cod_oportunidade, Oportunidade, Matricula, Docente,
               Qtd_areas_exigidas, Qtd_areas_com_experiencia FROM R8_base) t;


-- =====================================================================
-- PARTE 3 — INVARIANTES
-- =====================================================================

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Q2: linhas que não são do tipo OPORTUNIDADE', '0', COUNT(*)
  FROM R2_base R
  JOIN DESAFIO_OPORTUNIDADE O ON O.Cod_desafio_oportunidade = R.Cod_oportunidade
 WHERE O.Tipo <> 'OPORTUNIDADE';
-- Cobertura coletiva: nenhuma linha tem área exigida sem docente.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Q2: linhas com área exigida sem nenhum docente', '0', COUNT(*)
  FROM R2_base R
 WHERE EXISTS (SELECT 1 FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO X
                WHERE X.Cod_desafio_oportunidade = R.Cod_oportunidade
                  AND NOT EXISTS (SELECT 1 FROM DOCENTE_EXPERTISE DE
                                    JOIN EXPERTISE E ON E.Cod_expertise = DE.Cod_expertise
                                   WHERE E.Cod_area = X.Cod_area));
-- Q2 é mais ampla que a Q8: toda oportunidade da Q8 tem docente com
-- projeto em todas as áreas, mas nem sempre com expertise cadastrada,
-- então só se mede a sobreposição.
SET @n8_oport = (SELECT COUNT(DISTINCT Cod_oportunidade) FROM R8_base);
INSERT INTO MEDICAO (Item, Valor)
SELECT 'Oportunidades da Q8 que também estão na Q2',
       CONCAT(COUNT(DISTINCT R8.Cod_oportunidade), ' de ', @n8_oport)
  FROM R8_base R8 JOIN R2_base R2 ON R2.Cod_oportunidade = R8.Cod_oportunidade;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Pares da Q8 que não estão na Q3 (Q8 deve estar contida na Q3)', '0', COUNT(*)
  FROM R8_base R8
 WHERE NOT EXISTS (SELECT 1 FROM R3_base R3
                    WHERE R3.Matricula = R8.Matricula
                      AND R3.Cod_oportunidade = R8.Cod_oportunidade);

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Há pares só na Q3 (o HAVING da Q8 filtra algo)', 'sim',
       IF(COUNT(*) >= 1, 'sim', 'não')
  FROM R3_base R3
 WHERE NOT EXISTS (SELECT 1 FROM R8_base R8
                    WHERE R8.Matricula = R3.Matricula
                      AND R8.Cod_oportunidade = R3.Cod_oportunidade);
INSERT INTO MEDICAO (Item, Valor)
SELECT 'Pares só na Q3 (cobertura parcial das áreas)', COUNT(*)
  FROM R3_base R3
 WHERE NOT EXISTS (SELECT 1 FROM R8_base R8
                    WHERE R8.Matricula = R3.Matricula
                      AND R8.Cod_oportunidade = R3.Cod_oportunidade);

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Q3: pares sem compatibilidade com uma OPORTUNIDADE', '0', COUNT(*)
  FROM R3_base R
 WHERE NOT EXISTS (SELECT 1 FROM DOCENTE_DESAFIO_OPORTUNIDADE C
                     JOIN DESAFIO_OPORTUNIDADE O
                       ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
                    WHERE O.Tipo = 'OPORTUNIDADE'
                      AND C.Matricula = R.Matricula
                      AND C.Cod_desafio_oportunidade = R.Cod_oportunidade);
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Q8: pares sem compatibilidade com uma OPORTUNIDADE', '0', COUNT(*)
  FROM R8_base R
 WHERE NOT EXISTS (SELECT 1 FROM DOCENTE_DESAFIO_OPORTUNIDADE C
                     JOIN DESAFIO_OPORTUNIDADE O
                       ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
                    WHERE O.Tipo = 'OPORTUNIDADE'
                      AND C.Matricula = R.Matricula
                      AND C.Cod_desafio_oportunidade = R.Cod_oportunidade);

-- Sem portfólio (povoamento.sql, casos-limite P2).
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Q3: docentes sem portfólio (D018, D063, D075, D080)', '0', COUNT(*)
  FROM R3_base WHERE Matricula IN ('D018', 'D063', 'D075', 'D080');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Q8: docentes sem portfólio (D018, D063, D075, D080)', '0', COUNT(*)
  FROM R8_base WHERE Matricula IN ('D018', 'D063', 'D075', 'D080');

-- Sem docente compatível (povoamento.sql, casos-limite P6).
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Q3: oportunidades sem docente compatível', '0', COUNT(*)
  FROM R3_base
 WHERE Cod_oportunidade IN ('DO03', 'DO11', 'DO27', 'DO41', 'DO54', 'DO68',
                            'DO82', 'DO92', 'DO103', 'DO113', 'DO115');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Q8: oportunidades sem docente compatível', '0', COUNT(*)
  FROM R8_base
 WHERE Cod_oportunidade IN ('DO03', 'DO11', 'DO27', 'DO41', 'DO54', 'DO68',
                            'DO82', 'DO92', 'DO103', 'DO113', 'DO115');

-- A expertise cadastrada não é usada: há docente compatível com
-- expertise em todas as áreas exigidas que fica fora da Q8 (ex.: D031/DO05).
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '3', 'Q8: há docente com expertise em todas as áreas que fica de fora', 'sim',
       IF(COUNT(*) >= 1, 'sim', 'não')
  FROM DOCENTE_DESAFIO_OPORTUNIDADE C
  JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
 WHERE O.Tipo = 'OPORTUNIDADE'
   AND NOT EXISTS (
        SELECT 1 FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO X
         WHERE X.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
           AND NOT EXISTS (SELECT 1 FROM DOCENTE_EXPERTISE DE
                             JOIN EXPERTISE E ON E.Cod_expertise = DE.Cod_expertise
                            WHERE DE.Matricula = C.Matricula
                              AND E.Cod_area = X.Cod_area))
   AND NOT EXISTS (SELECT 1 FROM R8_base R
                    WHERE R.Matricula = C.Matricula
                      AND R.Cod_oportunidade = C.Cod_desafio_oportunidade);


-- =====================================================================
-- PARTE 4 — CASOS CONFERIDOS À MÃO NO POVOAMENTO
-- =====================================================================

-- Q2: A18 (Nanotecnologia) não tem expertise (povoamento.sql, P1/P6).
-- DO41 e DO113 exigem só A18; DO11, DO27, DO54, DO68 e DO82 exigem A18
-- junto com áreas cobertas e também ficam de fora.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: oportunidades que exigem A18 (sem docente)', '0', COUNT(*)
  FROM R2_base
 WHERE Cod_oportunidade IN ('DO11', 'DO27', 'DO41', 'DO54', 'DO68', 'DO82', 'DO113');
-- DO42 exige A03 e A12: 15 docentes dominam alguma das duas.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: DO42 com 2 áreas e 15 docentes', '2/15',
       COALESCE((SELECT CONCAT(Qtd_areas_requeridas, '/',
                               1 + LENGTH(Docentes_compativeis)
                                 - LENGTH(REPLACE(Docentes_compativeis, ', ', ',')))
                   FROM R2_base WHERE Cod_oportunidade = 'DO42'),
                'ausente');
-- DO103 não tem compatibilidade registrada (P6), mas A01 e A11 têm
-- docentes com expertise: a Q2 usa expertise, não DOCENTE_DESAFIO_OPORTUNIDADE.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Q2: DO103 presente (expertise cobre A01 e A11)', 'sim',
       IF(EXISTS (SELECT 1 FROM R2_base WHERE Cod_oportunidade = 'DO103'), 'sim', 'não');

-- D001/DO01: DO01 exige A01, A02, A03 (teste_ddl.sql). D001 coordena P001,
-- que implementou a própria DO01 (A01, A02, A03); também orienta P017
-- (DO15: A03) e coordena P042 (DO04 e DO123: A02, A03).
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D001/DO01 na Q8 com 3 de 3 áreas', '3/3',
       COALESCE((SELECT CONCAT(Qtd_areas_com_experiencia, '/', Qtd_areas_exigidas)
                   FROM R8_base WHERE Matricula = 'D001' AND Cod_oportunidade = 'DO01'),
                'ausente');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D001/DO01 na Q3: títulos dos projetos relacionados',
       'Detecção de defeitos em embalagens; Inspeção de embalagens por visão computacional; Inspeção visual de garrafas em linha de envase',
       COALESCE((SELECT Projetos_relacionados
                   FROM R3_base WHERE Matricula = 'D001' AND Cod_oportunidade = 'DO01'),
                'ausente');

-- DO42 exige A03 e A12 (povoamento.sql:1520). D024 só coordena P044
-- (povoamento.sql:607), que implementou DO127 (só A03, povoamento.sql:1985):
-- cobertura parcial. D033 coordena P053, que implementou DO71 (A03 e A12,
-- povoamento.sql:1999): cobertura total.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D024/DO42 na Q3 (cobre A03)', 'sim',
       IF(EXISTS (SELECT 1 FROM R3_base WHERE Matricula = 'D024' AND Cod_oportunidade = 'DO42'), 'sim', 'não');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D024/DO42 na Q3: só o projeto P044',
       'Sequenciamento da produção em fábrica de autopeças',
       COALESCE((SELECT Projetos_relacionados
                   FROM R3_base WHERE Matricula = 'D024' AND Cod_oportunidade = 'DO42'),
                'ausente');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D024/DO42 fora da Q8 (falta A12)', 'não',
       IF(EXISTS (SELECT 1 FROM R8_base WHERE Matricula = 'D024' AND Cod_oportunidade = 'DO42'), 'sim', 'não');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D033/DO42 na Q8 (cobre A03 e A12)', 'sim',
       IF(EXISTS (SELECT 1 FROM R8_base WHERE Matricula = 'D033' AND Cod_oportunidade = 'DO42'), 'sim', 'não');

-- Só coordenação: D038 nunca orienta; coordena P073, que implementou
-- DO126 (A07 e A08, povoamento.sql:1977). DO23 exige A07 e A08; DO26 só A07.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D038 não orienta nenhum projeto', '0', COUNT(*)
  FROM DOCENTE_PROJETO_ACADEMICO WHERE Matricula = 'D038';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D038/DO23 na Q8 (só por coordenação)', 'sim',
       IF(EXISTS (SELECT 1 FROM R8_base WHERE Matricula = 'D038' AND Cod_oportunidade = 'DO23'), 'sim', 'não');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D038/DO26 na Q8 (só por coordenação)', 'sim',
       IF(EXISTS (SELECT 1 FROM R8_base WHERE Matricula = 'D038' AND Cod_oportunidade = 'DO26'), 'sim', 'não');

-- Só orientação: D056 nunca coordena; orienta P107 (povoamento.sql:1085),
-- que implementou DO39 (A02, povoamento.sql:1988).
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D056 não coordena nenhum projeto', '0', COUNT(*)
  FROM PROJETO_ACADEMICO WHERE Matricula_coordenador = 'D056';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D056/DO39 na Q8 (só por orientação)', 'sim',
       IF(EXISTS (SELECT 1 FROM R8_base WHERE Matricula = 'D056' AND Cod_oportunidade = 'DO39'), 'sim', 'não');

-- Projeto relacionado não concluído: D007 é compatível com DO07
-- (povoamento.sql:1640) e só tem P009, EM_ANDAMENTO (povoamento.sql:487).
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D007/DO07 fora da Q3 (P009 está EM_ANDAMENTO)', 'não',
       IF(EXISTS (SELECT 1 FROM R3_base WHERE Matricula = 'D007' AND Cod_oportunidade = 'DO07'), 'sim', 'não');

-- Expertise sem projeto: D031 é compatível com DO05 (povoamento.sql:1635),
-- domina E14 (A06, a única área de DO05), mas seus projetos não têm
-- implementação.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D031/DO05 fora da Q3 (expertise sem projeto)', 'não',
       IF(EXISTS (SELECT 1 FROM R3_base WHERE Matricula = 'D031' AND Cod_oportunidade = 'DO05'), 'sim', 'não');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'D031/DO05 fora da Q8 (expertise sem projeto)', 'não',
       IF(EXISTS (SELECT 1 FROM R8_base WHERE Matricula = 'D031' AND Cod_oportunidade = 'DO05'), 'sim', 'não');

-- O povoamento não tem projeto sem coordenador que esteja CONCLUÍDO e
-- tenha implementação: o caso é coberto pela mutação M6.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '4', 'Projetos sem coordenador, concluídos e com implementação', '0', COUNT(*)
  FROM PROJETO_ACADEMICO PR
 WHERE PR.Matricula_coordenador IS NULL AND PR.Situacao = 'CONCLUIDO'
   AND EXISTS (SELECT 1 FROM IMPLEMENTA I WHERE I.Cod_projeto = PR.Cod_projeto);


-- =====================================================================
-- PARTE 5 — MUTAÇÕES (START TRANSACTION ... ROLLBACK)
-- Só DML dentro das transações (DDL faria commit implícito). As
-- capturas criam tabelas temporárias, que não fazem commit.
-- =====================================================================

-- ---------- MQ2a: DO42 passa a exigir A18 (nenhum docente) ----------
START TRANSACTION;
INSERT INTO DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO (Cod_desafio_oportunidade, Cod_area)
VALUES ('DO42', 'A18');
-- @captura consulta_2 R2_m
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'MQ2a: DO42 + A18 some da Q2', 'não',
       IF(EXISTS (SELECT 1 FROM R2_m WHERE Cod_oportunidade = 'DO42'), 'sim', 'não');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'MQ2a: Q2 perde só a DO42', @n2_base - 1, COUNT(*) FROM R2_m;
ROLLBACK;

-- ---------- MQ2b: um docente passa a dominar A18 ----------
-- DO41 e DO113 (só A18) e DO11, DO27, DO54, DO68, DO82 (A18 + áreas
-- cobertas) entram; D018 não tem expertise e passa a constar nelas.
START TRANSACTION;
INSERT INTO EXPERTISE (Cod_expertise, Cod_area, Nome, Descricao)
VALUES ('E900', 'A18', 'Nanomateriais (teste)', 'Expertise criada só pela mutação MQ2b.');
INSERT INTO DOCENTE_EXPERTISE (Matricula, Cod_expertise) VALUES ('D018', 'E900');
-- @captura consulta_2 R2_m
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'MQ2b: com expertise em A18, as 7 oportunidades entram', '7', COUNT(*)
  FROM R2_m
 WHERE Cod_oportunidade IN ('DO11', 'DO27', 'DO41', 'DO54', 'DO68', 'DO82', 'DO113');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'MQ2b: DO41 lista só o docente novo',
       (SELECT Nome FROM DOCENTE WHERE Matricula = 'D018'),
       COALESCE((SELECT Docentes_compativeis FROM R2_m WHERE Cod_oportunidade = 'DO41'),
                'ausente');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'MQ2b: Q2 ganha exatamente 7 linhas', @n2_base + 7, COUNT(*) FROM R2_m;
ROLLBACK;

-- ---------- MQ2c: DO42 vira DESAFIO ----------
START TRANSACTION;
UPDATE DESAFIO_OPORTUNIDADE SET Tipo = 'DESAFIO' WHERE Cod_desafio_oportunidade = 'DO42';
-- @captura consulta_2 R2_m
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'MQ2c: DO42 como DESAFIO some da Q2', 'não',
       IF(EXISTS (SELECT 1 FROM R2_m WHERE Cod_oportunidade = 'DO42'), 'sim', 'não');
ROLLBACK;

-- ---------- M1: projeto que sustenta D024/DO42 deixa de estar concluído ----------
START TRANSACTION;
UPDATE PROJETO_ACADEMICO SET Situacao = 'EM_ANDAMENTO' WHERE Cod_projeto = 'P044';
-- @captura consulta_3 R3_m
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M1: P044 EM_ANDAMENTO tira D024/DO42 da Q3', 'não',
       IF(EXISTS (SELECT 1 FROM R3_m WHERE Matricula = 'D024' AND Cod_oportunidade = 'DO42'), 'sim', 'não');
ROLLBACK;

-- ---------- M2: DO42 passa a exigir uma área que ninguém cobre (A18) ----------
-- D033 cobre A03 e A12 por P053, que implementou DO71 (não a DO42).
START TRANSACTION;
INSERT INTO DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO (Cod_desafio_oportunidade, Cod_area)
VALUES ('DO42', 'A18');
-- @captura consulta_3 R3_m
-- @captura consulta_8 R8_m
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M2: DO42 + A18 tira D033/DO42 da Q8', 'não',
       IF(EXISTS (SELECT 1 FROM R8_m WHERE Matricula = 'D033' AND Cod_oportunidade = 'DO42'), 'sim', 'não');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M2: D033/DO42 continua na Q3', 'sim',
       IF(EXISTS (SELECT 1 FROM R3_m WHERE Matricula = 'D033' AND Cod_oportunidade = 'DO42'), 'sim', 'não');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M2: Q3 mantém o número de linhas', @n3_base, COUNT(*) FROM R3_m;
ROLLBACK;

-- ---------- M2b: a mesma mudança na DO01 (medição do ponto a) ----------
-- P001, de D001, implementou a própria DO01. Como as áreas de um projeto
-- são as das demandas que ele implementou, acrescentar A18 à DO01 também
-- "dá" A18 ao P001, e D001/DO01 continua na Q8.
START TRANSACTION;
INSERT INTO DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO (Cod_desafio_oportunidade, Cod_area)
VALUES ('DO01', 'A18');
-- @captura consulta_8 R8_m
INSERT INTO MEDICAO (Item, Valor)
SELECT '(a) M2b: DO01 + A18 (área sem nenhum projeto) — D001/DO01 continua na Q8?',
       IF(EXISTS (SELECT 1 FROM R8_m WHERE Matricula = 'D001' AND Cod_oportunidade = 'DO01'), 'sim', 'não');
ROLLBACK;

-- ---------- M3: DO42 vira DESAFIO ----------
SET @n3_do42 = (SELECT COUNT(*) FROM R3_base WHERE Cod_oportunidade = 'DO42');
START TRANSACTION;
UPDATE DESAFIO_OPORTUNIDADE SET Tipo = 'DESAFIO' WHERE Cod_desafio_oportunidade = 'DO42';
-- @captura consulta_3 R3_m
-- @captura consulta_8 R8_m
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M3: DO42 como DESAFIO some da Q3', '0', COUNT(*)
  FROM R3_m WHERE Cod_oportunidade = 'DO42';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M3: DO42 como DESAFIO some da Q8', '0', COUNT(*)
  FROM R8_m WHERE Cod_oportunidade = 'DO42';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M3: Q3 perde só as linhas de DO42', @n3_base - @n3_do42, COUNT(*) FROM R3_m;
ROLLBACK;

-- ---------- M4: compatibilidade D033/DO42 apagada ----------
START TRANSACTION;
DELETE FROM DOCENTE_DESAFIO_OPORTUNIDADE
 WHERE Matricula = 'D033' AND Cod_desafio_oportunidade = 'DO42';
-- @captura consulta_3 R3_m
-- @captura consulta_8 R8_m
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M4: sem compatibilidade, D033/DO42 some da Q3', 'não',
       IF(EXISTS (SELECT 1 FROM R3_m WHERE Matricula = 'D033' AND Cod_oportunidade = 'DO42'), 'sim', 'não');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M4: sem compatibilidade, D033/DO42 some da Q8', 'não',
       IF(EXISTS (SELECT 1 FROM R8_m WHERE Matricula = 'D033' AND Cod_oportunidade = 'DO42'), 'sim', 'não');
ROLLBACK;

-- ---------- M5 a M11: cenário controlado com dados novos ----------
-- Demandas novas (setor S01):
--   DO900 OPORTUNIDADE: A05          DO904 DESAFIO: A05
--   DO902 OPORTUNIDADE: A05, A06     DO905 DESAFIO: A06
--   DO903 OPORTUNIDADE: A05, A06     DO906 DESAFIO: A05
-- Docentes e projetos (todos CONCLUÍDOS, exceto P905):
--   M5  D900 coordena P900 (DO904 em duas datas + DO906)  compatível com DO900
--   M6  D901 só orienta P901 (sem coordenador, DO904)      compatível com DO900
--   M7  D902 coordena P902 (DO904) e P903 (DO905)          compatível com DO902
--   M8  D904 coordena P904 (DO904) e P905 EM_ANDAMENTO (DO905), compatível com DO902
--   M9  P900: reimplementação (2 datas) e A05 por duas demandas
--   M10 D903 domina E12 (A05) e E14 (A06), sem projeto     compatível com DO903
--   M11 D905 coordena P906 (DO904)                         compatível só com DO904 (DESAFIO)
START TRANSACTION;

INSERT INTO DOCENTE (Matricula, Cod_departamento, Nome, Email, Curriculo_resumido) VALUES
    ('D900', 'DCC', 'Teste M5 Coordena', 'teste.m5@teste.br',  'Fixture do teste das consultas'),
    ('D901', 'DCC', 'Teste M6 Orienta',  'teste.m6@teste.br',  'Fixture do teste das consultas'),
    ('D902', 'DCC', 'Teste M7 Soma',     'teste.m7@teste.br',  'Fixture do teste das consultas'),
    ('D903', 'DCC', 'Teste M10 Expert',  'teste.m10@teste.br', 'Fixture do teste das consultas'),
    ('D904', 'DCC', 'Teste M8 Parcial',  'teste.m8@teste.br',  'Fixture do teste das consultas'),
    ('D905', 'DCC', 'Teste M11 Desafio', 'teste.m11@teste.br', 'Fixture do teste das consultas');

INSERT INTO DESAFIO_OPORTUNIDADE
    (Cod_desafio_oportunidade, Cod_setor, Descricao, Data_identificacao, Prioridade, Situacao, Tipo)
VALUES
    ('DO900', 'S01', 'Teste: oportunidade A05',      '2022-01-01', 'ALTA', 'ABERTO', 'OPORTUNIDADE'),
    ('DO902', 'S01', 'Teste: oportunidade A05+A06',  '2022-01-01', 'ALTA', 'ABERTO', 'OPORTUNIDADE'),
    ('DO903', 'S01', 'Teste: oportunidade expertise','2022-01-01', 'ALTA', 'ABERTO', 'OPORTUNIDADE'),
    ('DO904', 'S01', 'Teste: desafio A05',           '2022-01-01', 'ALTA', 'ABERTO', 'DESAFIO'),
    ('DO905', 'S01', 'Teste: desafio A06',           '2022-01-01', 'ALTA', 'ABERTO', 'DESAFIO'),
    ('DO906', 'S01', 'Teste: outro desafio A05',     '2022-01-01', 'ALTA', 'ABERTO', 'DESAFIO');

INSERT INTO DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO (Cod_desafio_oportunidade, Cod_area) VALUES
    ('DO900', 'A05'),
    ('DO902', 'A05'), ('DO902', 'A06'),
    ('DO903', 'A05'), ('DO903', 'A06'),
    ('DO904', 'A05'),
    ('DO905', 'A06'),
    ('DO906', 'A05');

INSERT INTO PROJETO_ACADEMICO
    (Cod_projeto, Matricula_coordenador, Titulo, Descricao, Objetivos,
     Data_inicio, Data_fim, Resultados, Situacao)
VALUES
    ('P900', 'D900', 'Teste M5 projeto coordenado', 'Fixture', 'Fixture', '2022-02-01', '2022-12-01', 'Fixture', 'CONCLUIDO'),
    ('P901', NULL,   'Teste M6 projeto orientado',  'Fixture', 'Fixture', '2022-02-01', '2022-12-01', 'Fixture', 'CONCLUIDO'),
    ('P902', 'D902', 'Teste M7 projeto A05',        'Fixture', 'Fixture', '2022-02-01', '2022-12-01', 'Fixture', 'CONCLUIDO'),
    ('P903', 'D902', 'Teste M7 projeto A06',        'Fixture', 'Fixture', '2022-02-01', '2022-12-01', 'Fixture', 'CONCLUIDO'),
    ('P904', 'D904', 'Teste M8 projeto A05',        'Fixture', 'Fixture', '2022-02-01', '2022-12-01', 'Fixture', 'CONCLUIDO'),
    ('P905', 'D904', 'Teste M8 projeto A06',        'Fixture', 'Fixture', '2022-02-01', NULL,         NULL,      'EM_ANDAMENTO'),
    ('P906', 'D905', 'Teste M11 projeto A05',       'Fixture', 'Fixture', '2022-02-01', '2022-12-01', 'Fixture', 'CONCLUIDO');

INSERT INTO DOCENTE_PROJETO_ACADEMICO (Matricula, Cod_projeto) VALUES ('D901', 'P901');

INSERT INTO IMPLEMENTA (CNPJ, Cod_projeto, Cod_desafio_oportunidade, Data_inicio, Situacao) VALUES
    ('11000001000101', 'P900', 'DO904', '2023-01-10', 'CONCLUIDO'),
    ('11000001000101', 'P900', 'DO906', '2023-01-10', 'CONCLUIDO'),
    ('11000001000101', 'P900', 'DO904', '2024-01-10', 'CONCLUIDO'),
    ('11000001000101', 'P901', 'DO904', '2023-01-10', 'CONCLUIDO'),
    ('11000001000101', 'P902', 'DO904', '2023-01-10', 'CONCLUIDO'),
    ('11000001000101', 'P903', 'DO905', '2023-01-10', 'CONCLUIDO'),
    ('11000001000101', 'P904', 'DO904', '2023-01-10', 'CONCLUIDO'),
    ('11000001000101', 'P905', 'DO905', '2023-01-10', 'EM_ANDAMENTO'),
    ('11000001000101', 'P906', 'DO904', '2023-01-10', 'CONCLUIDO');

INSERT INTO DOCENTE_EXPERTISE (Matricula, Cod_expertise) VALUES
    ('D903', 'E12'), ('D903', 'E14');

INSERT INTO DOCENTE_DESAFIO_OPORTUNIDADE (Matricula, Cod_desafio_oportunidade, Grau_aderencia, Justificativa) VALUES
    ('D900', 'DO900', 8.00, 'Fixture M5'),
    ('D901', 'DO900', 7.00, 'Fixture M6'),
    ('D902', 'DO902', 9.00, 'Fixture M7'),
    ('D904', 'DO902', 6.00, 'Fixture M8'),
    ('D903', 'DO903', 5.00, 'Fixture M10'),
    ('D905', 'DO904', 9.50, 'Fixture M11');

-- @captura consulta_3 R3_m
-- @captura consulta_8 R8_m

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M5: D900/DO900 na Q8 (só coordenação)', '1/1',
       COALESCE((SELECT CONCAT(Qtd_areas_com_experiencia, '/', Qtd_areas_exigidas)
                   FROM R8_m WHERE Matricula = 'D900' AND Cod_oportunidade = 'DO900'), 'ausente');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M6: D901/DO900 na Q8 (só orientação, projeto sem coordenador)', '1/1',
       COALESCE((SELECT CONCAT(Qtd_areas_com_experiencia, '/', Qtd_areas_exigidas)
                   FROM R8_m WHERE Matricula = 'D901' AND Cod_oportunidade = 'DO900'), 'ausente');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M7: D902/DO902 na Q8 (áreas somadas entre 2 projetos)', '2/2',
       COALESCE((SELECT CONCAT(Qtd_areas_com_experiencia, '/', Qtd_areas_exigidas)
                   FROM R8_m WHERE Matricula = 'D902' AND Cod_oportunidade = 'DO902'), 'ausente');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M7: D902/DO902 na Q3 com os 2 projetos', 'Teste M7 projeto A05; Teste M7 projeto A06',
       COALESCE((SELECT Projetos_relacionados
                   FROM R3_m WHERE Matricula = 'D902' AND Cod_oportunidade = 'DO902'), 'ausente');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M8: D904/DO902 na Q3 só com o projeto concluído', 'Teste M8 projeto A05',
       COALESCE((SELECT Projetos_relacionados
                   FROM R3_m WHERE Matricula = 'D904' AND Cod_oportunidade = 'DO902'), 'ausente');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M8: D904/DO902 fora da Q8 (A06 só em projeto EM_ANDAMENTO)', 'não',
       IF(EXISTS (SELECT 1 FROM R8_m WHERE Matricula = 'D904' AND Cod_oportunidade = 'DO902'), 'sim', 'não');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M9: D900/DO900 aparece uma vez na Q3', '1', COUNT(*)
  FROM R3_m WHERE Matricula = 'D900' AND Cod_oportunidade = 'DO900';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M9: título de P900 sem repetição', 'Teste M5 projeto coordenado',
       COALESCE((SELECT Projetos_relacionados
                   FROM R3_m WHERE Matricula = 'D900' AND Cod_oportunidade = 'DO900'), 'ausente');
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M10: D903 (só expertise) fora da Q3', '0', COUNT(*)
  FROM R3_m WHERE Matricula = 'D903';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M10: D903 (só expertise) fora da Q8', '0', COUNT(*)
  FROM R8_m WHERE Matricula = 'D903';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M11: compatibilidade com DESAFIO (D905/DO904) fora da Q3', '0', COUNT(*)
  FROM R3_m WHERE Matricula = 'D905';
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M11: compatibilidade com DESAFIO (D905/DO904) fora da Q8', '0', COUNT(*)
  FROM R8_m WHERE Matricula = 'D905';
-- O cenário só acrescenta: D900, D901, D902 e D904 na Q3; D900, D901 e D902 na Q8.
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M5–M11: Q3 ganha exatamente 4 linhas', @n3_base + 4, COUNT(*) FROM R3_m;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M5–M11: Q8 ganha exatamente 3 linhas', @n8_base + 3, COUNT(*) FROM R8_m;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M5–M11: linhas da base preservadas na Q3', '0', COUNT(*)
  FROM (SELECT * FROM R3_base EXCEPT SELECT * FROM R3_m) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'M5–M11: linhas da base preservadas na Q8', '0', COUNT(*)
  FROM (SELECT * FROM R8_base EXCEPT SELECT * FROM R8_m) t;

ROLLBACK;

-- ---------- M12: muitos títulos longos (medição de truncamento) ----------
-- Capturar a Q3 aqui faria o CREATE ... AS falhar (erro 1260). Por isso
-- mede-se o tamanho completo da lista com um limite alto e compara-se com
-- o limite padrão da sessão.
SET @limite_padrao = @@SESSION.group_concat_max_len;
START TRANSACTION;
INSERT INTO DOCENTE (Matricula, Cod_departamento, Nome, Email, Curriculo_resumido)
VALUES ('D906', 'DCC', 'Teste M12 Longo', 'teste.m12@teste.br', 'Fixture do teste das consultas');
INSERT INTO DESAFIO_OPORTUNIDADE
    (Cod_desafio_oportunidade, Cod_setor, Descricao, Data_identificacao, Prioridade, Situacao, Tipo)
VALUES ('DO907', 'S01', 'Teste: oportunidade M12', '2022-01-01', 'ALTA', 'ABERTO', 'OPORTUNIDADE');
INSERT INTO DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO (Cod_desafio_oportunidade, Cod_area)
VALUES ('DO907', 'A05');
INSERT INTO PROJETO_ACADEMICO
    (Cod_projeto, Matricula_coordenador, Titulo, Descricao, Objetivos,
     Data_inicio, Data_fim, Resultados, Situacao)
WITH RECURSIVE N (i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM N WHERE i < 12)
SELECT CONCAT('P9', LPAD(i + 10, 2, '0')), 'D906',
       RPAD(CONCAT('Teste M12 projeto ', LPAD(i, 2, '0'), ' '), 150, 'x'),
       'Fixture', 'Fixture', '2022-02-01', '2022-12-01', 'Fixture', 'CONCLUIDO'
  FROM N;
INSERT INTO IMPLEMENTA (CNPJ, Cod_projeto, Cod_desafio_oportunidade, Data_inicio, Situacao)
SELECT '11000001000101', Cod_projeto, 'DO907', '2023-01-10', 'CONCLUIDO'
  FROM PROJETO_ACADEMICO WHERE Matricula_coordenador = 'D906';
INSERT INTO DOCENTE_DESAFIO_OPORTUNIDADE (Matricula, Cod_desafio_oportunidade, Grau_aderencia, Justificativa)
VALUES ('D906', 'DO907', 8.00, 'Fixture M12');
SET SESSION group_concat_max_len = 1048576;
INSERT INTO MEDICAO (Item, Valor)
SELECT 'M12: 12 títulos de 150 caracteres — tamanho da lista completa',
       CONCAT(LENGTH(GROUP_CONCAT(DISTINCT Titulo ORDER BY Titulo SEPARATOR '; ')),
              ' bytes (limite padrão: ', @limite_padrao, ')')
  FROM PROJETO_ACADEMICO WHERE Matricula_coordenador = 'D906';
SET SESSION group_concat_max_len = DEFAULT;
ROLLBACK;

-- ---------- Depois dos ROLLBACKs: o banco voltou ao estado inicial ----------
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Contagens das tabelas iguais às da base após os ROLLBACKs', @contagens_base,
       CONCAT_WS(',',
        (SELECT COUNT(*) FROM DOCENTE),
        (SELECT COUNT(*) FROM PROJETO_ACADEMICO),
        (SELECT COUNT(*) FROM DOCENTE_PROJETO_ACADEMICO),
        (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE),
        (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO),
        (SELECT COUNT(*) FROM DOCENTE_DESAFIO_OPORTUNIDADE),
        (SELECT COUNT(*) FROM DOCENTE_EXPERTISE),
        (SELECT COUNT(*) FROM IMPLEMENTA));

-- @captura consulta_2 R2_pos
-- @captura consulta_3 R3_pos
-- @captura consulta_8 R8_pos

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Q2 após os ROLLBACKs: linhas da base que sumiram', '0', COUNT(*)
  FROM (SELECT * FROM R2_base EXCEPT SELECT * FROM R2_pos) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Q2 após os ROLLBACKs: linhas novas', '0', COUNT(*)
  FROM (SELECT * FROM R2_pos EXCEPT SELECT * FROM R2_base) t;

INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Q3 após os ROLLBACKs: linhas da base que sumiram', '0', COUNT(*)
  FROM (SELECT * FROM R3_base EXCEPT SELECT * FROM R3_pos) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Q3 após os ROLLBACKs: linhas novas', '0', COUNT(*)
  FROM (SELECT * FROM R3_pos EXCEPT SELECT * FROM R3_base) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Q8 após os ROLLBACKs: linhas da base que sumiram', '0', COUNT(*)
  FROM (SELECT * FROM R8_base EXCEPT SELECT * FROM R8_pos) t;
INSERT INTO RESULTADO (Parte, Teste, Esperado, Encontrado)
SELECT '5', 'Q8 após os ROLLBACKs: linhas novas', '0', COUNT(*)
  FROM (SELECT * FROM R8_pos EXCEPT SELECT * FROM R8_base) t;


-- =====================================================================
-- PARTE 6 — MEDIÇÃO DOS PONTOS EM ABERTO (não conta como falha)
-- =====================================================================

-- Evidências: cada (par compatível com OPORTUNIDADE, área exigida,
-- projeto CONCLUÍDO do docente, demanda implementada que exige a área).
CREATE TEMPORARY TABLE EV AS
SELECT C.Matricula, C.Cod_desafio_oportunidade AS Cod_oportunidade,
       XO.Cod_area, PR.Cod_projeto,
       I.Cod_desafio_oportunidade AS Demanda, I.Situacao AS Sit_impl
  FROM DOCENTE_DESAFIO_OPORTUNIDADE C
  JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
   AND O.Tipo = 'OPORTUNIDADE'
  JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XO
    ON XO.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
  JOIN PROJETO_ACADEMICO PR
    ON PR.Situacao = 'CONCLUIDO'
   AND (PR.Matricula_coordenador = C.Matricula
        OR EXISTS (SELECT 1 FROM DOCENTE_PROJETO_ACADEMICO DP
                    WHERE DP.Cod_projeto = PR.Cod_projeto
                      AND DP.Matricula = C.Matricula))
  JOIN IMPLEMENTA I
    ON I.Cod_projeto = PR.Cod_projeto
  JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO XI
    ON XI.Cod_desafio_oportunidade = I.Cod_desafio_oportunidade
   AND XI.Cod_area = XO.Cod_area;

-- Por par: áreas comprovadas sob cada critério alternativo.
--   (a) sem os projetos que implementaram a própria oportunidade
--   (b1) sem as implementações CANCELADO
--   (b2) só com implementações CONCLUIDO
CREATE TEMPORARY TABLE EV_PAR AS
SELECT Matricula, Cod_oportunidade,
       COUNT(DISTINCT Cod_area)                                                 AS Areas_atual,
       COUNT(DISTINCT CASE WHEN Demanda <> Cod_oportunidade THEN Cod_area END) AS Areas_a,
       COUNT(DISTINCT CASE WHEN Sit_impl <> 'CANCELADO'     THEN Cod_area END) AS Areas_b1,
       COUNT(DISTINCT CASE WHEN Sit_impl = 'CONCLUIDO'      THEN Cod_area END) AS Areas_b2
  FROM EV
 GROUP BY Matricula, Cod_oportunidade;

SELECT 'PARTE 6 — Pares que SAIRIAM da Q3 sob cada critério' AS Relatorio;
SELECT E.Matricula, E.Cod_oportunidade,
       IF(E.Areas_a  = 0, 'sai', '') AS `(a) sem autorreferência`,
       IF(E.Areas_b1 = 0, 'sai', '') AS `(b1) sem CANCELADO`,
       IF(E.Areas_b2 = 0, 'sai', '') AS `(b2) só CONCLUIDO`
  FROM EV_PAR E
  JOIN R3_base R ON R.Matricula = E.Matricula AND R.Cod_oportunidade = E.Cod_oportunidade
 WHERE E.Areas_a = 0 OR E.Areas_b1 = 0 OR E.Areas_b2 = 0
 ORDER BY E.Cod_oportunidade, E.Matricula;

SELECT 'PARTE 6 — Pares que SAIRIAM da Q8 sob cada critério' AS Relatorio;
SELECT E.Matricula, E.Cod_oportunidade, R.Qtd_areas_exigidas,
       IF(E.Areas_a  < R.Qtd_areas_exigidas, CONCAT('sai (', E.Areas_a,  ')'), '') AS `(a) sem autorreferência`,
       IF(E.Areas_b1 < R.Qtd_areas_exigidas, CONCAT('sai (', E.Areas_b1, ')'), '') AS `(b1) sem CANCELADO`,
       IF(E.Areas_b2 < R.Qtd_areas_exigidas, CONCAT('sai (', E.Areas_b2, ')'), '') AS `(b2) só CONCLUIDO`
  FROM EV_PAR E
  JOIN R8_base R ON R.Matricula = E.Matricula AND R.Cod_oportunidade = E.Cod_oportunidade
 WHERE E.Areas_a < R.Qtd_areas_exigidas
    OR E.Areas_b1 < R.Qtd_areas_exigidas
    OR E.Areas_b2 < R.Qtd_areas_exigidas
 ORDER BY E.Cod_oportunidade, E.Matricula;

INSERT INTO MEDICAO (Item, Valor)
SELECT '(a) Q3: pares que só se sustentam pela própria oportunidade',
       SUM(E.Areas_a = 0)
  FROM EV_PAR E JOIN R3_base R
    ON R.Matricula = E.Matricula AND R.Cod_oportunidade = E.Cod_oportunidade;
INSERT INTO MEDICAO (Item, Valor)
SELECT '(a) Q8: pares que perdem a cobertura total sem a própria oportunidade',
       SUM(E.Areas_a < R.Qtd_areas_exigidas)
  FROM EV_PAR E JOIN R8_base R
    ON R.Matricula = E.Matricula AND R.Cod_oportunidade = E.Cod_oportunidade;
INSERT INTO MEDICAO (Item, Valor)
SELECT '(b1) Q3: pares que dependem de implementação CANCELADO', SUM(E.Areas_b1 = 0)
  FROM EV_PAR E JOIN R3_base R
    ON R.Matricula = E.Matricula AND R.Cod_oportunidade = E.Cod_oportunidade;
INSERT INTO MEDICAO (Item, Valor)
SELECT '(b1) Q8: pares que dependem de implementação CANCELADO',
       SUM(E.Areas_b1 < R.Qtd_areas_exigidas)
  FROM EV_PAR E JOIN R8_base R
    ON R.Matricula = E.Matricula AND R.Cod_oportunidade = E.Cod_oportunidade;
INSERT INTO MEDICAO (Item, Valor)
SELECT '(b2) Q3: pares que sairiam exigindo implementação CONCLUIDO', SUM(E.Areas_b2 = 0)
  FROM EV_PAR E JOIN R3_base R
    ON R.Matricula = E.Matricula AND R.Cod_oportunidade = E.Cod_oportunidade;
INSERT INTO MEDICAO (Item, Valor)
SELECT '(b2) Q8: pares que sairiam exigindo implementação CONCLUIDO',
       SUM(E.Areas_b2 < R.Qtd_areas_exigidas)
  FROM EV_PAR E JOIN R8_base R
    ON R.Matricula = E.Matricula AND R.Cod_oportunidade = E.Cod_oportunidade;

-- (c) Ordenação: posição com o ORDER BY atual (código como texto) contra
-- a ordem numérica do código. Matricula desempata nos dois lados.
INSERT INTO MEDICAO (Item, Valor)
SELECT '(c) Q3: linhas que mudam de posição com ordem numérica do código',
       CONCAT(SUM(p_texto <> p_num), ' de ', COUNT(*))
  FROM (SELECT ROW_NUMBER() OVER (ORDER BY Docente, Cod_oportunidade, Matricula) AS p_texto,
               ROW_NUMBER() OVER (ORDER BY Docente,
                                           CAST(SUBSTRING(Cod_oportunidade, 3) AS UNSIGNED),
                                           Matricula) AS p_num
          FROM R3_base) t;
INSERT INTO MEDICAO (Item, Valor)
SELECT '(c) Q8: linhas que mudam de posição com ordem numérica do código',
       CONCAT(SUM(p_texto <> p_num), ' de ', COUNT(*))
  FROM (SELECT ROW_NUMBER() OVER (ORDER BY Cod_oportunidade, Docente, Matricula) AS p_texto,
               ROW_NUMBER() OVER (ORDER BY CAST(SUBSTRING(Cod_oportunidade, 3) AS UNSIGNED),
                                           Docente, Matricula) AS p_num
          FROM R8_base) t;
INSERT INTO MEDICAO (Item, Valor)
SELECT '(c) Docentes com nome repetido (desempate indefinido no ORDER BY da Q3)',
       COUNT(*) - COUNT(DISTINCT Nome)
  FROM DOCENTE;

-- (d) Truncamento: maior lista atual (a M12 já registrou o caso extremo).
INSERT INTO MEDICAO (Item, Valor)
SELECT '(d) Q3: maior Projetos_relacionados atual',
       CONCAT(MAX(LENGTH(Projetos_relacionados)), ' bytes (limite: ',
              @@SESSION.group_concat_max_len, ')')
  FROM R3_base;


-- =====================================================================
-- PARTE 7 — CONFERÊNCIA (Encontrado deve ser igual a Esperado)
-- =====================================================================

SELECT Item AS Medicao, Valor FROM MEDICAO ORDER BY Id;

SELECT Id, Parte, Teste, Esperado, Encontrado,
       IF(Esperado <=> Encontrado, 'OK', 'FALHA') AS Situacao
  FROM RESULTADO ORDER BY Id;

SELECT CONCAT('FALHAS=', COUNT(*)) AS Resumo
  FROM RESULTADO WHERE NOT (Esperado <=> Encontrado);
