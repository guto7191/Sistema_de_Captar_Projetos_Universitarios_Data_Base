-- =====================================================================
-- Questão 1 — Procedure para identificação e classificação de
-- oportunidades de inovação
--
-- fn_calcular_aderencia(matrícula, oportunidade)
--   Percentual (0–100) das áreas exigidas pela oportunidade nas quais o
--   docente tem expertise. NULL se a oportunidade não exige nenhuma área.
--
-- sp_classificar_oportunidades()
--   Percorre as oportunidades abertas (cursor 1) e, para cada uma, todos
--   os docentes (cursor 2); grava a compatibilidade em
--   DOCENTE_DESAFIO_OPORTUNIDADE (insere ou atualiza) e mostra a
--   classificação e os totais.
--
-- Critérios:
--   * Oportunidade aberta: Situacao = 'ABERTO' AND Tipo = 'OPORTUNIDADE'
--     (o CHECK do DDL não tem 'Aberta').
--   * Docentes: todos, de todos os departamentos.
--   * Expertise numa área: DOCENTE_EXPERTISE -> EXPERTISE.Cod_area.
--   * Grau_aderencia gravado = ROUND(percentual / 10, 2) (domínio 0–10
--     do DDL); a classificação usa o percentual.
--   * Classificação (não gravada, só na saída):
--       >= 80% ALTA; >= 50% e < 80% MEDIA; < 50% BAIXA.
--   * Aderência 0% (ou NULL): o par não é gravado; um registro já
--     existente desse par fica como está.
--   * Justificativa: 'Áreas correspondentes: A01 - Nome; A02 - Nome'
--     (áreas exigidas atendidas, em ordem de Cod_area). Substitui a
--     justificativa anterior no UPDATE.
--   * Sem transação interna: quem chama controla (START TRANSACTION /
--     COMMIT ou ROLLBACK).
--
-- Saída (tabelas temporárias que continuam existindo após o CALL, na
-- mesma sessão; recriadas a cada chamada):
--   * tmp_q1_classificacao — um registro por par gravado (Acao =
--     INSERIDO ou ATUALIZADO).
--   * tmp_q1_resumo — oportunidades analisadas, docentes avaliados
--     (distintos), compatibilidades inseridas e atualizadas.
--
-- Carga: ./scripts/db.sh procedures
-- Uso:   CALL sp_classificar_oportunidades();
-- =====================================================================

SET NAMES utf8mb4;

USE sistema_captacao_projetos;

DROP PROCEDURE IF EXISTS sp_classificar_oportunidades;
DROP FUNCTION IF EXISTS fn_calcular_aderencia;

DELIMITER $$

CREATE FUNCTION fn_calcular_aderencia(
    p_matricula        VARCHAR(20),
    p_cod_oportunidade VARCHAR(20)
)
RETURNS DECIMAL(5,2)
NOT DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_exigidas  INT DEFAULT 0;
    DECLARE v_atendidas INT DEFAULT 0;

    SELECT COUNT(*)
      INTO v_exigidas
      FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO
     WHERE Cod_desafio_oportunidade = p_cod_oportunidade;

    IF v_exigidas = 0 THEN
        RETURN NULL;
    END IF;

    -- DISTINCT: o docente pode ter mais de uma expertise na mesma área.
    SELECT COUNT(DISTINCT X.Cod_area)
      INTO v_atendidas
      FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO X
      JOIN EXPERTISE E
        ON E.Cod_area = X.Cod_area
      JOIN DOCENTE_EXPERTISE DE
        ON DE.Cod_expertise = E.Cod_expertise
       AND DE.Matricula = p_matricula
     WHERE X.Cod_desafio_oportunidade = p_cod_oportunidade;

    RETURN ROUND(v_atendidas * 100 / v_exigidas, 2);
END$$


CREATE PROCEDURE sp_classificar_oportunidades()
BEGIN
    DECLARE v_fim_oportunidades  INT DEFAULT 0;
    DECLARE v_cod_oportunidade   VARCHAR(20);
    DECLARE v_qtd_exigidas       INT DEFAULT 0;
    DECLARE v_qtd_oportunidades  INT DEFAULT 0;
    DECLARE v_qtd_inseridas      INT DEFAULT 0;
    DECLARE v_qtd_atualizadas    INT DEFAULT 0;

    DECLARE cur_oportunidades CURSOR FOR
        SELECT Cod_desafio_oportunidade
          FROM DESAFIO_OPORTUNIDADE
         WHERE Situacao = 'ABERTO'
           AND Tipo = 'OPORTUNIDADE'
         ORDER BY Cod_desafio_oportunidade;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fim_oportunidades = 1;

    -- Tabelas de saída: recriadas a cada chamada e mantidas após o fim.
    DROP TEMPORARY TABLE IF EXISTS tmp_q1_docentes_avaliados;
    DROP TEMPORARY TABLE IF EXISTS tmp_q1_classificacao;
    DROP TEMPORARY TABLE IF EXISTS tmp_q1_resumo;

    CREATE TEMPORARY TABLE tmp_q1_docentes_avaliados (
        Matricula VARCHAR(20) NOT NULL PRIMARY KEY
    );

    CREATE TEMPORARY TABLE tmp_q1_classificacao (
        Cod_oportunidade     VARCHAR(20)  NOT NULL,
        Matricula            VARCHAR(20)  NOT NULL,
        Docente              VARCHAR(150) NOT NULL,
        Qtd_areas_exigidas   INT          NOT NULL,
        Qtd_areas_docente    INT          NOT NULL,
        Percentual_aderencia DECIMAL(5,2) NOT NULL,
        Grau_aderencia       DECIMAL(4,2) NOT NULL,
        Classificacao        VARCHAR(5)   NOT NULL,
        Acao                 VARCHAR(10)  NOT NULL,
        Justificativa        TEXT         NOT NULL,
        PRIMARY KEY (Cod_oportunidade, Matricula)
    );

    CREATE TEMPORARY TABLE tmp_q1_resumo (
        Oportunidades_analisadas    INT NOT NULL,
        Docentes_avaliados          INT NOT NULL,
        Compatibilidades_inseridas  INT NOT NULL,
        Compatibilidades_atualizadas INT NOT NULL
    );

    OPEN cur_oportunidades;

    laco_oportunidades: LOOP
        FETCH cur_oportunidades INTO v_cod_oportunidade;
        IF v_fim_oportunidades = 1 THEN
            LEAVE laco_oportunidades;
        END IF;

        SET v_qtd_oportunidades = v_qtd_oportunidades + 1;

        SELECT COUNT(*)
          INTO v_qtd_exigidas
          FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO
         WHERE Cod_desafio_oportunidade = v_cod_oportunidade;

        -- Bloco interno: cursor e handler próprios dos docentes.
        -- Todo SELECT ... INTO aqui dentro é agregado (sempre 1 linha),
        -- para não disparar o handler NOT FOUND do cursor de docentes.
        BEGIN
            DECLARE v_fim_docentes      INT DEFAULT 0;
            DECLARE v_matricula         VARCHAR(20);
            DECLARE v_nome              VARCHAR(150);
            DECLARE v_qtd_areas_docente INT DEFAULT 0;
            DECLARE v_percentual        DECIMAL(5,2);
            DECLARE v_grau              DECIMAL(4,2);
            DECLARE v_classificacao     VARCHAR(5);
            DECLARE v_justificativa     TEXT;
            DECLARE v_acao              VARCHAR(10);

            DECLARE cur_docentes CURSOR FOR
                SELECT Matricula, Nome
                  FROM DOCENTE
                 ORDER BY Matricula;

            DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fim_docentes = 1;

            OPEN cur_docentes;

            laco_docentes: LOOP
                FETCH cur_docentes INTO v_matricula, v_nome;
                IF v_fim_docentes = 1 THEN
                    LEAVE laco_docentes;
                END IF;

                INSERT IGNORE INTO tmp_q1_docentes_avaliados (Matricula)
                VALUES (v_matricula);

                SELECT COUNT(DISTINCT X.Cod_area)
                  INTO v_qtd_areas_docente
                  FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO X
                  JOIN EXPERTISE E
                    ON E.Cod_area = X.Cod_area
                  JOIN DOCENTE_EXPERTISE DE
                    ON DE.Cod_expertise = E.Cod_expertise
                   AND DE.Matricula = v_matricula
                 WHERE X.Cod_desafio_oportunidade = v_cod_oportunidade;

                SET v_percentual = fn_calcular_aderencia(v_matricula, v_cod_oportunidade);

                -- Sem área exigida (NULL) ou sem nenhuma área atendida (0%):
                -- o par não é gravado.
                IF v_percentual IS NULL OR v_percentual = 0 THEN
                    ITERATE laco_docentes;
                END IF;

                IF v_percentual >= 80 THEN
                    SET v_classificacao = 'ALTA';
                ELSEIF v_percentual >= 50 THEN
                    SET v_classificacao = 'MEDIA';
                ELSE
                    SET v_classificacao = 'BAIXA';
                END IF;

                SET v_grau = ROUND(v_percentual / 10, 2);

                SELECT CONCAT('Áreas correspondentes: ',
                              GROUP_CONCAT(DISTINCT CONCAT(AC.Cod_area, ' - ', AC.Nome)
                                           ORDER BY AC.Cod_area SEPARATOR '; '))
                  INTO v_justificativa
                  FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO X
                  JOIN AREA_CONHECIMENTO AC
                    ON AC.Cod_area = X.Cod_area
                  JOIN EXPERTISE E
                    ON E.Cod_area = X.Cod_area
                  JOIN DOCENTE_EXPERTISE DE
                    ON DE.Cod_expertise = E.Cod_expertise
                   AND DE.Matricula = v_matricula
                 WHERE X.Cod_desafio_oportunidade = v_cod_oportunidade;

                IF EXISTS (SELECT 1
                             FROM DOCENTE_DESAFIO_OPORTUNIDADE
                            WHERE Matricula = v_matricula
                              AND Cod_desafio_oportunidade = v_cod_oportunidade) THEN
                    UPDATE DOCENTE_DESAFIO_OPORTUNIDADE
                       SET Grau_aderencia = v_grau,
                           Justificativa  = v_justificativa
                     WHERE Matricula = v_matricula
                       AND Cod_desafio_oportunidade = v_cod_oportunidade;
                    SET v_qtd_atualizadas = v_qtd_atualizadas + 1;
                    SET v_acao = 'ATUALIZADO';
                ELSE
                    INSERT INTO DOCENTE_DESAFIO_OPORTUNIDADE
                        (Matricula, Cod_desafio_oportunidade, Grau_aderencia, Justificativa)
                    VALUES
                        (v_matricula, v_cod_oportunidade, v_grau, v_justificativa);
                    SET v_qtd_inseridas = v_qtd_inseridas + 1;
                    SET v_acao = 'INSERIDO';
                END IF;

                INSERT INTO tmp_q1_classificacao
                    (Cod_oportunidade, Matricula, Docente, Qtd_areas_exigidas,
                     Qtd_areas_docente, Percentual_aderencia, Grau_aderencia,
                     Classificacao, Acao, Justificativa)
                VALUES
                    (v_cod_oportunidade, v_matricula, v_nome, v_qtd_exigidas,
                     v_qtd_areas_docente, v_percentual, v_grau,
                     v_classificacao, v_acao, v_justificativa);
            END LOOP laco_docentes;

            CLOSE cur_docentes;
        END;
    END LOOP laco_oportunidades;

    CLOSE cur_oportunidades;

    INSERT INTO tmp_q1_resumo
        (Oportunidades_analisadas, Docentes_avaliados,
         Compatibilidades_inseridas, Compatibilidades_atualizadas)
    SELECT v_qtd_oportunidades,
           (SELECT COUNT(*) FROM tmp_q1_docentes_avaliados),
           v_qtd_inseridas,
           v_qtd_atualizadas;

    SELECT Cod_oportunidade, Matricula, Docente, Qtd_areas_exigidas,
           Qtd_areas_docente, Percentual_aderencia, Grau_aderencia,
           Classificacao, Acao, Justificativa
      FROM tmp_q1_classificacao
     ORDER BY Cod_oportunidade, Matricula;

    SELECT Oportunidades_analisadas, Docentes_avaliados,
           Compatibilidades_inseridas, Compatibilidades_atualizadas
      FROM tmp_q1_resumo;
END$$

DELIMITER ;
