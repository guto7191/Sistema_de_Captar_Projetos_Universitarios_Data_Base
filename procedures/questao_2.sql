-- =====================================================================
-- Questão 2 — Function e Procedure para geração de relatório de
-- potencial de parceria industrial
--
-- RELATORIO_PROSPECCAO (tabela 19 do modelo lógico)
--   Um registro por empresa, setor e data de geração (PK). Criada aqui,
--   e não em sql/ddl.sql; CREATE TABLE IF NOT EXISTS para que recarregar
--   o arquivo não apague o histórico.
--
-- fn_calcular_potencial_empresa(CNPJ, setor)
--   40 pontos por oportunidade de interesse da empresa no setor
--   + 10 por docente distinto compatível com essas oportunidades
--   + 5 por projeto acadêmico distinto desses docentes.
--
-- sp_relatorio_potencial_parcerias(setor)
--   Percorre as empresas do setor (cursor 1) e, para cada uma, as
--   oportunidades de interesse (cursor 2); grava o resultado em
--   RELATORIO_PROSPECCAO e mostra o relatório.
--
-- Critérios:
--   * Empresas do setor: EMPRESA_SETOR_INDUSTRIAL (relacionamento ATUA).
--   * Oportunidades do setor: DESAFIO_OPORTUNIDADE.Cod_setor = setor e
--     Tipo = 'OPORTUNIDADE', qualquer Situacao.
--   * Interesse: linha em EMPRESA_DESAFIO_OPORTUNIDADE com
--     Nivel_interesse > 0; a oportunidade conta uma vez, mesmo com várias
--     datas de interesse.
--   * Docente compatível: DOCENTE_DESAFIO_OPORTUNIDADE com
--     Grau_aderencia >= 5.00 (aderência média ou alta, >= 50%).
--   * Projetos: coordenados (PROJETO_ACADEMICO.Matricula_coordenador) ou
--     orientados (DOCENTE_PROJETO_ACADEMICO), só Situacao = 'CONCLUIDO'.
--   * Classificação: >= 100 ALTO; >= 50 e < 100 MEDIO; < 50 BAIXO.
--   * Empresas sem interesse entram com 0 pontos (BAIXO).
--   * Mesma empresa, setor e data: o registro é atualizado
--     (ON DUPLICATE KEY UPDATE), sem duplicar.
--   * Setor inexistente: erro (SQLSTATE 45000). Setor sem empresas:
--     relatório vazio.
--   * A fn não confere se a empresa atua no setor; a procedure só a
--     chama para empresas do setor.
--   * Sem transação interna: quem chama controla.
--
-- Saída (tabela temporária mantida após o CALL, na mesma sessão):
--   * tmp_q2_relatorio — uma linha por empresa do setor.
--
-- Carga: ./scripts/db.sh procedures
-- Uso:   CALL sp_relatorio_potencial_parcerias('S01');
-- =====================================================================

SET NAMES utf8mb4;

USE sistema_captacao_projetos;

-- 19. RELATORIO_PROSPECCAO
CREATE TABLE IF NOT EXISTS RELATORIO_PROSPECCAO (
    CNPJ              CHAR(14)    NOT NULL,
    Cod_setor         VARCHAR(20) NOT NULL,
    Data_geracao      DATE        NOT NULL,
    Qtd_oportunidades INT         NOT NULL,
    Qtd_docentes      INT         NOT NULL,
    Qtd_projetos      INT         NOT NULL,
    Pontuacao         INT         NOT NULL,
    Classificacao     VARCHAR(5)  NOT NULL,
    CONSTRAINT pk_RELATORIO_PROSPECCAO
        PRIMARY KEY (CNPJ, Cod_setor, Data_geracao),
    CONSTRAINT fk_RELATORIO_PROSPECCAO_EMPRESA
        FOREIGN KEY (CNPJ)
        REFERENCES EMPRESA (CNPJ)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT fk_RELATORIO_PROSPECCAO_SETOR_INDUSTRIAL
        FOREIGN KEY (Cod_setor)
        REFERENCES SETOR_INDUSTRIAL (Cod_setor)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT ck_RELATORIO_PROSPECCAO_Classificacao
        CHECK (Classificacao IN ('ALTO', 'MEDIO', 'BAIXO'))
) ENGINE = InnoDB;

DROP PROCEDURE IF EXISTS sp_relatorio_potencial_parcerias;
DROP FUNCTION IF EXISTS fn_calcular_potencial_empresa;

DELIMITER $$

CREATE FUNCTION fn_calcular_potencial_empresa(
    p_cnpj      CHAR(14),
    p_cod_setor VARCHAR(20)
)
RETURNS INT
NOT DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_oportunidades INT DEFAULT 0;
    DECLARE v_docentes      INT DEFAULT 0;
    DECLARE v_projetos      INT DEFAULT 0;

    -- Oportunidades de interesse (OI) da empresa no setor.
    SELECT COUNT(DISTINCT O.Cod_desafio_oportunidade)
      INTO v_oportunidades
      FROM DESAFIO_OPORTUNIDADE O
      JOIN EMPRESA_DESAFIO_OPORTUNIDADE I
        ON I.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
     WHERE O.Cod_setor = p_cod_setor
       AND O.Tipo = 'OPORTUNIDADE'
       AND I.CNPJ = p_cnpj
       AND I.Nivel_interesse > 0;

    -- Docentes distintos compatíveis (grau >= 5.00) com as OI.
    SELECT COUNT(DISTINCT C.Matricula)
      INTO v_docentes
      FROM DOCENTE_DESAFIO_OPORTUNIDADE C
     WHERE C.Grau_aderencia >= 5.00
       AND C.Cod_desafio_oportunidade IN (
               SELECT O.Cod_desafio_oportunidade
                 FROM DESAFIO_OPORTUNIDADE O
                 JOIN EMPRESA_DESAFIO_OPORTUNIDADE I
                   ON I.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
                WHERE O.Cod_setor = p_cod_setor
                  AND O.Tipo = 'OPORTUNIDADE'
                  AND I.CNPJ = p_cnpj
                  AND I.Nivel_interesse > 0);

    -- Projetos concluídos distintos coordenados ou orientados por esses docentes.
    SELECT COUNT(DISTINCT PR.Cod_projeto)
      INTO v_projetos
      FROM (SELECT Matricula, Cod_projeto
              FROM DOCENTE_PROJETO_ACADEMICO
            UNION
            SELECT Matricula_coordenador, Cod_projeto
              FROM PROJETO_ACADEMICO
             WHERE Matricula_coordenador IS NOT NULL) P
      JOIN PROJETO_ACADEMICO PR
        ON PR.Cod_projeto = P.Cod_projeto
       AND PR.Situacao = 'CONCLUIDO'
     WHERE P.Matricula IN (
               SELECT C.Matricula
                 FROM DOCENTE_DESAFIO_OPORTUNIDADE C
                 JOIN DESAFIO_OPORTUNIDADE O
                   ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
                 JOIN EMPRESA_DESAFIO_OPORTUNIDADE I
                   ON I.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
                WHERE C.Grau_aderencia >= 5.00
                  AND O.Cod_setor = p_cod_setor
                  AND O.Tipo = 'OPORTUNIDADE'
                  AND I.CNPJ = p_cnpj
                  AND I.Nivel_interesse > 0);

    RETURN 40 * v_oportunidades + 10 * v_docentes + 5 * v_projetos;
END$$


CREATE PROCEDURE sp_relatorio_potencial_parcerias(IN p_cod_setor VARCHAR(20))
BEGIN
    DECLARE v_fim_empresas      INT DEFAULT 0;
    DECLARE v_cnpj              CHAR(14);
    DECLARE v_razao_social      VARCHAR(150);
    DECLARE v_data              DATE;
    DECLARE v_qtd_oportunidades INT DEFAULT 0;
    DECLARE v_qtd_docentes      INT DEFAULT 0;
    DECLARE v_qtd_projetos      INT DEFAULT 0;
    DECLARE v_pontuacao         INT DEFAULT 0;
    DECLARE v_classificacao     VARCHAR(5);

    DECLARE cur_empresas CURSOR FOR
        SELECT E.CNPJ, E.Razao_social
          FROM EMPRESA E
          JOIN EMPRESA_SETOR_INDUSTRIAL ES
            ON ES.CNPJ = E.CNPJ
         WHERE ES.Cod_setor = p_cod_setor
         ORDER BY E.CNPJ;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fim_empresas = 1;

    IF NOT EXISTS (SELECT 1 FROM SETOR_INDUSTRIAL WHERE Cod_setor = p_cod_setor) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Setor industrial inexistente';
    END IF;

    SET v_data = CURDATE();

    -- Tabelas de trabalho e de saída: recriadas a cada chamada.
    DROP TEMPORARY TABLE IF EXISTS tmp_q2_relatorio;
    DROP TEMPORARY TABLE IF EXISTS tmp_q2_docentes;

    CREATE TEMPORARY TABLE tmp_q2_relatorio (
        CNPJ              CHAR(14)     NOT NULL PRIMARY KEY,
        Empresa           VARCHAR(150) NOT NULL,
        Qtd_oportunidades INT          NOT NULL,
        Qtd_docentes      INT          NOT NULL,
        Qtd_projetos      INT          NOT NULL,
        Pontuacao         INT          NOT NULL,
        Classificacao     VARCHAR(5)   NOT NULL
    );

    CREATE TEMPORARY TABLE tmp_q2_docentes (
        Matricula VARCHAR(20) NOT NULL PRIMARY KEY
    );

    OPEN cur_empresas;

    laco_empresas: LOOP
        FETCH cur_empresas INTO v_cnpj, v_razao_social;
        IF v_fim_empresas = 1 THEN
            LEAVE laco_empresas;
        END IF;

        SET v_qtd_oportunidades = 0;
        DELETE FROM tmp_q2_docentes;

        -- Bloco interno: oportunidades em que a empresa demonstrou interesse.
        BEGIN
            DECLARE v_fim_oportunidades INT DEFAULT 0;
            DECLARE v_cod_oportunidade  VARCHAR(20);

            DECLARE cur_oportunidades_interesse CURSOR FOR
                SELECT DISTINCT O.Cod_desafio_oportunidade
                  FROM DESAFIO_OPORTUNIDADE O
                  JOIN EMPRESA_DESAFIO_OPORTUNIDADE I
                    ON I.Cod_desafio_oportunidade = O.Cod_desafio_oportunidade
                 WHERE O.Cod_setor = p_cod_setor
                   AND O.Tipo = 'OPORTUNIDADE'
                   AND I.CNPJ = v_cnpj
                   AND I.Nivel_interesse > 0
                 ORDER BY O.Cod_desafio_oportunidade;

            DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fim_oportunidades = 1;

            OPEN cur_oportunidades_interesse;

            laco_oportunidades: LOOP
                FETCH cur_oportunidades_interesse INTO v_cod_oportunidade;
                IF v_fim_oportunidades = 1 THEN
                    LEAVE laco_oportunidades;
                END IF;

                SET v_qtd_oportunidades = v_qtd_oportunidades + 1;

                -- Docentes compatíveis; INSERT IGNORE mantém só os distintos.
                INSERT IGNORE INTO tmp_q2_docentes (Matricula)
                SELECT Matricula
                  FROM DOCENTE_DESAFIO_OPORTUNIDADE
                 WHERE Cod_desafio_oportunidade = v_cod_oportunidade
                   AND Grau_aderencia >= 5.00;
            END LOOP laco_oportunidades;

            CLOSE cur_oportunidades_interesse;
        END;

        SELECT COUNT(*) INTO v_qtd_docentes FROM tmp_q2_docentes;

        -- tmp_q2_docentes aparece uma única vez no comando (erro 1137).
        SELECT COUNT(DISTINCT PR.Cod_projeto)
          INTO v_qtd_projetos
          FROM tmp_q2_docentes T
          JOIN (SELECT Matricula, Cod_projeto
                  FROM DOCENTE_PROJETO_ACADEMICO
                UNION
                SELECT Matricula_coordenador, Cod_projeto
                  FROM PROJETO_ACADEMICO
                 WHERE Matricula_coordenador IS NOT NULL) P
            ON P.Matricula = T.Matricula
          JOIN PROJETO_ACADEMICO PR
            ON PR.Cod_projeto = P.Cod_projeto
           AND PR.Situacao = 'CONCLUIDO';

        SET v_pontuacao = fn_calcular_potencial_empresa(v_cnpj, p_cod_setor);

        IF v_pontuacao >= 100 THEN
            SET v_classificacao = 'ALTO';
        ELSEIF v_pontuacao >= 50 THEN
            SET v_classificacao = 'MEDIO';
        ELSE
            SET v_classificacao = 'BAIXO';
        END IF;

        INSERT INTO RELATORIO_PROSPECCAO
            (CNPJ, Cod_setor, Data_geracao, Qtd_oportunidades, Qtd_docentes,
             Qtd_projetos, Pontuacao, Classificacao)
        VALUES
            (v_cnpj, p_cod_setor, v_data, v_qtd_oportunidades, v_qtd_docentes,
             v_qtd_projetos, v_pontuacao, v_classificacao) AS novo
        ON DUPLICATE KEY UPDATE
            Qtd_oportunidades = novo.Qtd_oportunidades,
            Qtd_docentes      = novo.Qtd_docentes,
            Qtd_projetos      = novo.Qtd_projetos,
            Pontuacao         = novo.Pontuacao,
            Classificacao     = novo.Classificacao;

        INSERT INTO tmp_q2_relatorio
            (CNPJ, Empresa, Qtd_oportunidades, Qtd_docentes, Qtd_projetos,
             Pontuacao, Classificacao)
        VALUES
            (v_cnpj, v_razao_social, v_qtd_oportunidades, v_qtd_docentes,
             v_qtd_projetos, v_pontuacao, v_classificacao);
    END LOOP laco_empresas;

    CLOSE cur_empresas;

    SELECT Empresa, Qtd_oportunidades, Qtd_docentes, Qtd_projetos,
           Pontuacao, Classificacao
      FROM tmp_q2_relatorio
     ORDER BY Pontuacao DESC, Empresa;
END$$

DELIMITER ;
