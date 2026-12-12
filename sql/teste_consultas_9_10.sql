-- =====================================================================
-- Testes das consultas 9 e 10 — MySQL 8.2.
-- Executar: bash scripts/testar_consultas_9_10.sh
-- Este arquivo usa marcadores expandidos pelo runner; não roda sozinho.
-- As consultas são lidas dos arquivos de consultas/, sem copiar sua lógica.
--
-- O cenário GQ_ é temporário: todo dado permanente é inserido dentro de
-- START TRANSACTION e removido por ROLLBACK. Nenhum registro preexistente
-- é atualizado ou apagado. CNPJs fictícios: 99000000000901 a ...904.
-- O runner interrompe em erro, sem --force; fechar a conexão também reverte
-- uma transação incompleta. Use uma conexão dedicada, sem transação aberta.
-- RESULTADO e capturas são TEMPORARY/MEMORY para sobreviver aos ROLLBACKs.
--
-- Q9: empresa A cobre duas oportunidades ALTA em S1 e uma em S2; B atua
-- nos dois, mas cobre somente S2 (em S1, tem dois históricos de H1).
-- C tem cobertura em setor no qual não atua; D atua em S0 e S1, sem
-- nenhum interesse. S0 não tem oportunidades ALTA. Interesse de
-- nível zero conta como registro. Desafios e prioridade BAIXA não contam.
--
-- Q10: S1 tem aderências [8,10,4,9,6,5,0,3,0], média 45/9 = 5.
-- S2 tem [7,10,10], média 9. As quatro notas 10 de DESAFIO ficam fora.
-- Só A e C entram. B tem ALTA abaixo da média e BAIXA acima; D empata em
-- S1 e fica abaixo em S2. Z e Y têm ALTA acima da média de S2, mas Z tem
-- expertises em uma só área, e Y tem somente um projeto.
-- As notas de Z e Y integram a média, inclusive zeros. A e C são homônimos.
-- O máximo de A é 10 em oportunidade BAIXA; o de C é 6, sem o DESAFIO 10.
-- =====================================================================

SET NAMES utf8mb4;
USE sistema_captacao_projetos;

CREATE TEMPORARY TABLE GQ_RESULTADO (
    Id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    Teste VARCHAR(200) NOT NULL,
    Esperado VARCHAR(255) NULL,
    Encontrado VARCHAR(255) NULL
) ENGINE = MEMORY;

-- Se existir qualquer identificador reservado, este CHECK falha antes
-- de inserir dados permanentes. Não se apagam registros para liberar IDs.
CREATE TEMPORARY TABLE GQ_GUARDA (
    Conflitos INT NOT NULL,
    CONSTRAINT ck_GQ_namespace_livre CHECK (Conflitos = 0)
) ENGINE = MEMORY;
INSERT INTO GQ_GUARDA
SELECT (SELECT COUNT(*) FROM DEPARTAMENTO WHERE LEFT(Cod_departamento, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM DOCENTE WHERE LEFT(Matricula, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM PROJETO_ACADEMICO WHERE LEFT(Cod_projeto, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM AREA_CONHECIMENTO WHERE LEFT(Cod_area, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM EXPERTISE WHERE LEFT(Cod_expertise, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM SETOR_INDUSTRIAL WHERE LEFT(Cod_setor, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE WHERE LEFT(Cod_desafio_oportunidade, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM EMPRESA WHERE CNPJ IN
        ('99000000000901', '99000000000902', '99000000000903', '99000000000904'));

SET @gq_contagens_antes = (
    SELECT CONCAT_WS(',',
        (SELECT COUNT(*) FROM DEPARTAMENTO), (SELECT COUNT(*) FROM DOCENTE),
        (SELECT COUNT(*) FROM PROJETO_ACADEMICO), (SELECT COUNT(*) FROM AREA_CONHECIMENTO),
        (SELECT COUNT(*) FROM EXPERTISE), (SELECT COUNT(*) FROM SETOR_INDUSTRIAL),
        (SELECT COUNT(*) FROM EMPRESA), (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE),
        (SELECT COUNT(*) FROM DOCENTE_PROJETO_ACADEMICO), (SELECT COUNT(*) FROM IMPLEMENTA),
        (SELECT COUNT(*) FROM EMPRESA_DESAFIO_OPORTUNIDADE), (SELECT COUNT(*) FROM EMPRESA_SETOR_INDUSTRIAL),
        (SELECT COUNT(*) FROM DOCENTE_EXPERTISE), (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO),
        (SELECT COUNT(*) FROM DOCENTE_DESAFIO_OPORTUNIDADE), (SELECT COUNT(*) FROM EMPRESA_TELEFONE),
        (SELECT COUNT(*) FROM EXPERTISE_PALAVRA_CHAVE), (SELECT COUNT(*) FROM SETOR_INDUSTRIAL_AREA_ATUACAO)));

-- A captura comum preserva os nomes das colunas. A captura ordenada usa
-- INSERT ... SELECT original em tabela com AUTO_INCREMENT, preservando
-- a sequência produzida pelo ORDER BY. Posicao não integra o resultado SQL.
-- @captura consulta_9 GQ_Q9_ANTES
-- @captura consulta_10 GQ_Q10_ANTES

-- SELECT * verifica quantidade e ordem das colunas; os nomes das colunas
-- originais são usados nas comparações abaixo e devem continuar disponíveis.
CREATE TEMPORARY TABLE GQ_FORMA9 (
    CNPJ CHAR(14), Empresa VARCHAR(150), Cod_setor VARCHAR(20),
    Setor_industrial VARCHAR(150), Qtd_oportunidades_alta BIGINT
) ENGINE = MEMORY;
INSERT INTO GQ_FORMA9 SELECT * FROM GQ_Q9_ANTES;
CREATE TEMPORARY TABLE GQ_FORMA10 (
    Matricula VARCHAR(20), Docente VARCHAR(150), Qtd_expertises BIGINT,
    Qtd_projetos BIGINT, Qtd_oportunidades_compativeis BIGINT,
    Maior_grau_aderencia DECIMAL(4,2)
) ENGINE = MEMORY;
INSERT INTO GQ_FORMA10 SELECT * FROM GQ_Q10_ANTES;

INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q9 Colunas na ordem prevista', '0', COUNT(*)
  FROM (SELECT * FROM GQ_FORMA9 EXCEPT
        SELECT CNPJ, Empresa, Cod_setor, Setor_industrial, Qtd_oportunidades_alta FROM GQ_Q9_ANTES) X;
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Colunas na ordem prevista', '0', COUNT(*)
  FROM (SELECT * FROM GQ_FORMA10 EXCEPT
        SELECT Matricula, Docente, Qtd_expertises, Qtd_projetos,
               Qtd_oportunidades_compativeis, Maior_grau_aderencia FROM GQ_Q10_ANTES) X;

START TRANSACTION;

INSERT INTO DEPARTAMENTO (Cod_departamento, Nome) VALUES
    ('GQ_DEP', 'Departamento GQ de testes');
INSERT INTO AREA_CONHECIMENTO (Cod_area, Nome, Descricao) VALUES
    ('GQ_A1', 'Área GQ 1', 'Primeira área fictícia'),
    ('GQ_A2', 'Área GQ 2', 'Segunda área fictícia');
INSERT INTO SETOR_INDUSTRIAL (Cod_setor, Nome, Descricao) VALUES
    ('GQ_S1', 'Setor GQ 1', 'Duas oportunidades ALTA, uma BAIXA e um desafio'),
    ('GQ_S2', 'Setor GQ 2', 'Uma oportunidade ALTA'),
    ('GQ_S0', 'Setor GQ vazio', 'Nenhuma oportunidade ALTA');
INSERT INTO SETOR_INDUSTRIAL_AREA_ATUACAO (Cod_setor, Area_atuacao) VALUES
    ('GQ_S1', 'Atuação experimental 1'), ('GQ_S2', 'Atuação experimental 2'),
    ('GQ_S0', 'Atuação experimental sem demandas');
INSERT INTO DOCENTE (Matricula, Cod_departamento, Nome, Email, Curriculo_resumido) VALUES
    ('GQ_DA', 'GQ_DEP', 'Alex GQ', 'gq.a@example.invalid', 'Elegível; coordena e orienta; máximo em prioridade BAIXA'),
    ('GQ_DB', 'GQ_DEP', 'Bruno GQ', 'gq.b@example.invalid', 'ALTA abaixo da média e BAIXA acima da média'),
    ('GQ_DC', 'GQ_DEP', 'Alex GQ', 'gq.c@example.invalid', 'Homônimo; três projetos; desafio não integra o máximo'),
    ('GQ_DD', 'GQ_DEP', 'Dora GQ', 'gq.d@example.invalid', 'Empata com a média de S1 e fica abaixo da média de S2'),
    ('GQ_DZ', 'GQ_DEP', 'Zilda GQ', 'gq.z@example.invalid', 'Duas expertises da mesma área; notas integram a média'),
    ('GQ_DY', 'GQ_DEP', 'Yuri GQ', 'gq.y@example.invalid', 'Duas áreas, mas somente um projeto');
INSERT INTO EXPERTISE (Cod_expertise, Cod_area, Nome, Descricao) VALUES
    ('GQ_E1', 'GQ_A1', 'Expertise GQ 1', 'Primeira expertise da área 1'),
    ('GQ_E2', 'GQ_A1', 'Expertise GQ 2', 'Segunda expertise da área 1'),
    ('GQ_E3', 'GQ_A2', 'Expertise GQ 3', 'Expertise da área 2');
INSERT INTO EXPERTISE_PALAVRA_CHAVE (Cod_expertise, Palavra_chave) VALUES
    ('GQ_E1', 'experimental 1'), ('GQ_E2', 'experimental 2'), ('GQ_E3', 'experimental 3');
INSERT INTO DOCENTE_EXPERTISE (Matricula, Cod_expertise) VALUES
    ('GQ_DA', 'GQ_E1'), ('GQ_DA', 'GQ_E2'), ('GQ_DA', 'GQ_E3'),
    ('GQ_DB', 'GQ_E1'), ('GQ_DB', 'GQ_E3'), ('GQ_DC', 'GQ_E1'), ('GQ_DC', 'GQ_E3'),
    ('GQ_DD', 'GQ_E1'), ('GQ_DD', 'GQ_E3'), ('GQ_DZ', 'GQ_E1'), ('GQ_DZ', 'GQ_E2'),
    ('GQ_DY', 'GQ_E1'), ('GQ_DY', 'GQ_E3');

-- Portfólios: A=2, B=2, C=3, D=2, Z=2, Y=1. Todas as situações contam.
INSERT INTO PROJETO_ACADEMICO
    (Cod_projeto, Matricula_coordenador, Titulo, Descricao, Objetivos,
     Data_inicio, Data_fim, Resultados, Situacao) VALUES
    ('GQ_P1', 'GQ_DA', 'Projeto GQ 1', 'Projeto fictício', 'Teste', '2024-01-01', '2024-12-31', 'Concluído', 'CONCLUIDO'),
    ('GQ_P2', 'GQ_DB', 'Projeto GQ 2', 'Projeto fictício', 'Teste', '2024-01-01', '2024-12-31', NULL, 'CANCELADO'),
    ('GQ_P3', 'GQ_DC', 'Projeto GQ 3', 'Projeto fictício', 'Teste', '2024-01-01', '2024-12-31', 'Concluído', 'CONCLUIDO'),
    ('GQ_P4', 'GQ_DC', 'Projeto GQ 4', 'Projeto fictício', 'Teste', '2025-01-01', NULL, NULL, 'EM_ANDAMENTO'),
    ('GQ_P5', 'GQ_DC', 'Projeto GQ 5', 'Projeto fictício', 'Teste', '2026-01-01', NULL, NULL, 'PLANEJADO'),
    ('GQ_P6', 'GQ_DY', 'Projeto GQ 6', 'Projeto fictício', 'Teste', '2024-01-01', '2024-12-31', 'Concluído', 'CONCLUIDO');
INSERT INTO DOCENTE_PROJETO_ACADEMICO (Matricula, Cod_projeto) VALUES
    ('GQ_DB', 'GQ_P1'), ('GQ_DZ', 'GQ_P1'), ('GQ_DA', 'GQ_P2'), ('GQ_DZ', 'GQ_P2'),
    ('GQ_DD', 'GQ_P3'), ('GQ_DD', 'GQ_P4');
INSERT INTO EMPRESA
    (CNPJ, Razao_social, Area_atuacao, Email, Nome_contato, Rua, Bairro, Cidade, Estado) VALUES
    ('99000000000901', 'Empresa GQ A', 'Experimental', 'gq.empresa.a@example.invalid', 'Contato A', 'Rua Teste 1', 'Centro', 'Cruz das Almas', 'BA'),
    ('99000000000902', 'Empresa GQ B', 'Experimental', 'gq.empresa.b@example.invalid', 'Contato B', 'Rua Teste 2', 'Centro', 'Cruz das Almas', 'BA'),
    ('99000000000903', 'Empresa GQ C', 'Experimental', 'gq.empresa.c@example.invalid', 'Contato C', 'Rua Teste 3', 'Centro', 'Cruz das Almas', 'BA'),
    ('99000000000904', 'Empresa GQ D', 'Experimental', 'gq.empresa.d@example.invalid', 'Contato D', 'Rua Teste 4', 'Centro', 'Cruz das Almas', 'BA');
INSERT INTO EMPRESA_TELEFONE (CNPJ, Telefone) VALUES
    ('99000000000901', '7500000901'), ('99000000000902', '7500000902'),
    ('99000000000903', '7500000903'), ('99000000000904', '7500000904');
INSERT INTO EMPRESA_SETOR_INDUSTRIAL (CNPJ, Cod_setor) VALUES
    ('99000000000901', 'GQ_S1'), ('99000000000901', 'GQ_S2'),
    ('99000000000902', 'GQ_S1'), ('99000000000902', 'GQ_S2'),
    ('99000000000903', 'GQ_S2'), ('99000000000904', 'GQ_S0'), ('99000000000904', 'GQ_S1');
INSERT INTO DESAFIO_OPORTUNIDADE
    (Cod_desafio_oportunidade, Cod_setor, Descricao, Data_identificacao, Prioridade, Situacao, Tipo) VALUES
    ('GQ_H1', 'GQ_S1', 'GQ oportunidade alta 1', '2025-01-01', 'ALTA', 'ABERTO', 'OPORTUNIDADE'),
    ('GQ_H2', 'GQ_S1', 'GQ oportunidade alta 2, já atendida', '2025-01-01', 'ALTA', 'ATENDIDO', 'OPORTUNIDADE'),
    ('GQ_M1', 'GQ_S1', 'GQ oportunidade baixa, arquivada', '2025-01-01', 'BAIXA', 'ARQUIVADO', 'OPORTUNIDADE'),
    ('GQ_C1', 'GQ_S1', 'GQ desafio de prioridade alta', '2025-01-01', 'ALTA', 'ABERTO', 'DESAFIO'),
    ('GQ_H3', 'GQ_S2', 'GQ oportunidade alta do segundo setor', '2025-01-01', 'ALTA', 'EM_ANALISE', 'OPORTUNIDADE');
INSERT INTO DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO (Cod_desafio_oportunidade, Cod_area) VALUES
    ('GQ_H1', 'GQ_A1'), ('GQ_H2', 'GQ_A1'), ('GQ_M1', 'GQ_A1'),
    ('GQ_C1', 'GQ_A1'), ('GQ_H3', 'GQ_A1');
INSERT INTO EMPRESA_DESAFIO_OPORTUNIDADE
    (CNPJ, Cod_desafio_oportunidade, Data_interesse, Nivel_interesse) VALUES
    ('99000000000901', 'GQ_H1', '2025-02-01', 9.00),
    ('99000000000901', 'GQ_H1', '2025-03-01', 0.00),
    ('99000000000901', 'GQ_H2', '2025-02-01', 0.00),
    ('99000000000901', 'GQ_H3', '2025-02-01', 6.00),
    ('99000000000902', 'GQ_H1', '2025-02-01', 6.00),
    ('99000000000902', 'GQ_H1', '2025-03-01', 8.00),
    ('99000000000902', 'GQ_H3', '2025-02-01', 7.00),
    ('99000000000903', 'GQ_H1', '2025-02-01', 7.00),
    ('99000000000903', 'GQ_H2', '2025-02-01', 7.00);
INSERT INTO DOCENTE_DESAFIO_OPORTUNIDADE
    (Matricula, Cod_desafio_oportunidade, Grau_aderencia, Justificativa) VALUES
    ('GQ_DA', 'GQ_H1', 8.00, 'ALTA acima da média 5'),
    ('GQ_DA', 'GQ_M1', 10.00, 'Máximo em BAIXA integra a métrica de saída'),
    ('GQ_DB', 'GQ_H1', 4.00, 'ALTA abaixo da média'),
    ('GQ_DB', 'GQ_M1', 9.00, 'BAIXA acima da média não basta'),
    ('GQ_DC', 'GQ_H2', 6.00, 'ALTA acima da média, mesmo ATENDIDO'),
    ('GQ_DD', 'GQ_H1', 5.00, 'Empata com a média do primeiro setor'),
    ('GQ_DZ', 'GQ_H1', 0.00, 'Nota zero participa da média'),
    ('GQ_DZ', 'GQ_M1', 3.00, 'Docente inelegível também participa da média'),
    ('GQ_DY', 'GQ_M1', 0.00, 'Outro docente inelegível, com nota zero'),
    ('GQ_DD', 'GQ_H3', 7.00, 'Abaixo da média 9 do segundo setor'),
    ('GQ_DZ', 'GQ_H3', 10.00, 'ALTA acima de 9; falha exclusivamente no requisito de duas áreas'),
    ('GQ_DY', 'GQ_H3', 10.00, 'ALTA acima de 9; falha exclusivamente no requisito de dois projetos'),
    ('GQ_DA', 'GQ_C1', 10.00, 'DESAFIO fora das médias e métricas'),
    ('GQ_DB', 'GQ_C1', 10.00, 'DESAFIO não torna o docente elegível'),
    ('GQ_DC', 'GQ_C1', 10.00, 'DESAFIO não pode elevar o máximo de 6 para 10'),
    ('GQ_DZ', 'GQ_C1', 10.00, 'DESAFIO fora da média do setor');

-- @captura consulta_9 GQ_Q9_CENARIO
-- @captura_ordenada consulta_10 GQ_Q10_CENARIO

CREATE TEMPORARY TABLE GQ_ESPERADO9 LIKE GQ_FORMA9;
INSERT INTO GQ_ESPERADO9 VALUES
    ('99000000000901', 'Empresa GQ A', 'GQ_S1', 'Setor GQ 1', 2),
    ('99000000000901', 'Empresa GQ A', 'GQ_S2', 'Setor GQ 2', 1),
    ('99000000000902', 'Empresa GQ B', 'GQ_S2', 'Setor GQ 2', 1);
CREATE TEMPORARY TABLE GQ_ESPERADO10 LIKE GQ_FORMA10;
INSERT INTO GQ_ESPERADO10 VALUES
    ('GQ_DA', 'Alex GQ', 3, 2, 2, 10.00),
    ('GQ_DC', 'Alex GQ', 2, 3, 1, 6.00);

INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q9 Tres linhas: A cobre dois setores e B cobre somente um', '3', COUNT(*)
  FROM GQ_Q9_CENARIO WHERE CNPJ IN
       ('99000000000901', '99000000000902', '99000000000903', '99000000000904');
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q9 Linhas esperadas ausentes ou diferentes', '0', COUNT(*)
  FROM (SELECT * FROM GQ_ESPERADO9 EXCEPT
        SELECT CNPJ, Empresa, Cod_setor, Setor_industrial, Qtd_oportunidades_alta
          FROM GQ_Q9_CENARIO WHERE LEFT(Cod_setor, 3) = 'GQ_') X;
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q9 Linhas adicionais ou valores incorretos', '0', COUNT(*)
  FROM (SELECT CNPJ, Empresa, Cod_setor, Setor_industrial, Qtd_oportunidades_alta
          FROM GQ_Q9_CENARIO WHERE LEFT(Cod_setor, 3) = 'GQ_'
        EXCEPT SELECT * FROM GQ_ESPERADO9) X;
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q9 Historicos da mesma oportunidade nao completam o setor', '0', COUNT(*)
  FROM GQ_Q9_CENARIO WHERE CNPJ = '99000000000902' AND Cod_setor = 'GQ_S1';
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q9 Cobertura em setor sem atuacao da empresa nao basta', '0', COUNT(*)
  FROM GQ_Q9_CENARIO WHERE CNPJ = '99000000000903';
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q9 Setor sem oportunidade ALTA nao satisfaz por vacuidade', '0', COUNT(*)
  FROM GQ_Q9_CENARIO WHERE CNPJ = '99000000000904';
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q9 Interesse zero e oportunidade ATENDIDO continuam no conjunto', '2',
       COALESCE((SELECT Qtd_oportunidades_alta FROM GQ_Q9_CENARIO
                  WHERE CNPJ = '99000000000901' AND Cod_setor = 'GQ_S1'), -1);

INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Media de S1: todas as nove associacoes com oportunidades', '5.000000',
       CAST(AVG(C.Grau_aderencia) AS DECIMAL(10,6))
  FROM DOCENTE_DESAFIO_OPORTUNIDADE C JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
 WHERE O.Cod_setor = 'GQ_S1' AND O.Tipo = 'OPORTUNIDADE';
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Media de S2: aderencias 7, 10 e 10', '9.000000',
       CAST(AVG(C.Grau_aderencia) AS DECIMAL(10,6))
  FROM DOCENTE_DESAFIO_OPORTUNIDADE C JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
 WHERE O.Cod_setor = 'GQ_S2' AND O.Tipo = 'OPORTUNIDADE';
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Exatamente dois docentes novos, mesmo com nomes iguais', '2', COUNT(*)
  FROM GQ_Q10_CENARIO WHERE LEFT(Matricula, 3) = 'GQ_';
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Linhas esperadas ausentes ou metricas diferentes', '0', COUNT(*)
  FROM (SELECT * FROM GQ_ESPERADO10 EXCEPT
        SELECT Matricula, Docente, Qtd_expertises, Qtd_projetos,
               Qtd_oportunidades_compativeis, Maior_grau_aderencia
          FROM GQ_Q10_CENARIO WHERE LEFT(Matricula, 3) = 'GQ_') X;
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Linhas adicionais ou metricas incorretas', '0', COUNT(*)
  FROM (SELECT Matricula, Docente, Qtd_expertises, Qtd_projetos,
               Qtd_oportunidades_compativeis, Maior_grau_aderencia
          FROM GQ_Q10_CENARIO WHERE LEFT(Matricula, 3) = 'GQ_'
        EXCEPT SELECT * FROM GQ_ESPERADO10) X;
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 ALTA e acima da media devem ocorrer na mesma associacao', '0', COUNT(*)
  FROM GQ_Q10_CENARIO WHERE Matricula = 'GQ_DB';
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Igualdade com a media setorial nao qualifica', '0', COUNT(*)
  FROM GQ_Q10_CENARIO WHERE Matricula = 'GQ_DD';
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Duas expertises da mesma area ou um projeto nao bastam', '0', COUNT(*)
  FROM GQ_Q10_CENARIO WHERE Matricula IN ('GQ_DZ', 'GQ_DY');
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Ordem real: maior grau precede quantidade de projetos', 'GQ_DA,GQ_DC',
       GROUP_CONCAT(Matricula ORDER BY Posicao SEPARATOR ',')
  FROM GQ_Q10_CENARIO WHERE LEFT(Matricula, 3) = 'GQ_';

-- Mesmo máximo 10: C tem três projetos e deve preceder A, que tem dois.
SAVEPOINT GQ_EMPATE;
UPDATE DOCENTE_DESAFIO_OPORTUNIDADE SET Grau_aderencia = 10.00
 WHERE Matricula = 'GQ_DC' AND Cod_desafio_oportunidade = 'GQ_H2';
-- @captura_ordenada consulta_10 GQ_Q10_EMPATE
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Empate no grau: ordem real por projetos decrescentes', 'GQ_DC,GQ_DA',
       GROUP_CONCAT(Matricula ORDER BY Posicao SEPARATOR ',')
  FROM GQ_Q10_EMPATE WHERE LEFT(Matricula, 3) = 'GQ_';
ROLLBACK TO SAVEPOINT GQ_EMPATE;
RELEASE SAVEPOINT GQ_EMPATE;

-- Soma 45,05 / 9 = 5,005555...; C tem 5,01 e deve continuar elegível.
-- Arredondar a média para 5,01 antes de comparar excluiria C indevidamente.
SAVEPOINT GQ_PRECISAO;
UPDATE DOCENTE_DESAFIO_OPORTUNIDADE SET Grau_aderencia = 5.01
 WHERE Matricula = 'GQ_DC' AND Cod_desafio_oportunidade = 'GQ_H2';
UPDATE DOCENTE_DESAFIO_OPORTUNIDADE SET Grau_aderencia = 1.04
 WHERE Matricula = 'GQ_DY' AND Cod_desafio_oportunidade = 'GQ_M1';
-- @captura_ordenada consulta_10 GQ_Q10_PRECISAO
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Precisao: media de S1 exibida com seis casas', '5.005556',
       CAST(AVG(C.Grau_aderencia) AS DECIMAL(10,6))
  FROM DOCENTE_DESAFIO_OPORTUNIDADE C JOIN DESAFIO_OPORTUNIDADE O
    ON O.Cod_desafio_oportunidade = C.Cod_desafio_oportunidade
 WHERE O.Cod_setor = 'GQ_S1' AND O.Tipo = 'OPORTUNIDADE';
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Precisao: C permanece acima da media sem arredondamento precoce', '1', COUNT(*)
  FROM GQ_Q10_PRECISAO WHERE Matricula = 'GQ_DC' AND Maior_grau_aderencia = 5.01;
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Precisao: conjunto e ordem dos docentes permanecem corretos', 'GQ_DA,GQ_DC',
       GROUP_CONCAT(Matricula ORDER BY Posicao SEPARATOR ',')
  FROM GQ_Q10_PRECISAO WHERE LEFT(Matricula, 3) = 'GQ_';
ROLLBACK TO SAVEPOINT GQ_PRECISAO;
RELEASE SAVEPOINT GQ_PRECISAO;

-- Reverter o cenário inteiro, inclusive todos os INSERTs permanentes.
ROLLBACK;

-- @captura consulta_9 GQ_Q9_DEPOIS
-- @captura consulta_10 GQ_Q10_DEPOIS

INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q9 Apos ROLLBACK: linhas originais ausentes ou alteradas', '0', COUNT(*)
  FROM (SELECT * FROM GQ_Q9_ANTES EXCEPT SELECT * FROM GQ_Q9_DEPOIS) X;
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q9 Apos ROLLBACK: linhas indevidas', '0', COUNT(*)
  FROM (SELECT * FROM GQ_Q9_DEPOIS EXCEPT SELECT * FROM GQ_Q9_ANTES) X;
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Apos ROLLBACK: linhas originais ausentes ou alteradas', '0', COUNT(*)
  FROM (SELECT * FROM GQ_Q10_ANTES EXCEPT SELECT * FROM GQ_Q10_DEPOIS) X;
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Q10 Apos ROLLBACK: linhas indevidas', '0', COUNT(*)
  FROM (SELECT * FROM GQ_Q10_DEPOIS EXCEPT SELECT * FROM GQ_Q10_ANTES) X;
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Contagens das 18 tabelas iguais antes e depois do teste', @gq_contagens_antes,
       CONCAT_WS(',',
        (SELECT COUNT(*) FROM DEPARTAMENTO), (SELECT COUNT(*) FROM DOCENTE),
        (SELECT COUNT(*) FROM PROJETO_ACADEMICO), (SELECT COUNT(*) FROM AREA_CONHECIMENTO),
        (SELECT COUNT(*) FROM EXPERTISE), (SELECT COUNT(*) FROM SETOR_INDUSTRIAL),
        (SELECT COUNT(*) FROM EMPRESA), (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE),
        (SELECT COUNT(*) FROM DOCENTE_PROJETO_ACADEMICO), (SELECT COUNT(*) FROM IMPLEMENTA),
        (SELECT COUNT(*) FROM EMPRESA_DESAFIO_OPORTUNIDADE), (SELECT COUNT(*) FROM EMPRESA_SETOR_INDUSTRIAL),
        (SELECT COUNT(*) FROM DOCENTE_EXPERTISE), (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO),
        (SELECT COUNT(*) FROM DOCENTE_DESAFIO_OPORTUNIDADE), (SELECT COUNT(*) FROM EMPRESA_TELEFONE),
        (SELECT COUNT(*) FROM EXPERTISE_PALAVRA_CHAVE), (SELECT COUNT(*) FROM SETOR_INDUSTRIAL_AREA_ATUACAO));
INSERT INTO GQ_RESULTADO (Teste, Esperado, Encontrado)
SELECT 'Nenhum registro GQ_ ou CNPJ reservado permanece apos ROLLBACK', '0',
       (SELECT COUNT(*) FROM DEPARTAMENTO WHERE LEFT(Cod_departamento, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM DOCENTE WHERE LEFT(Matricula, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM PROJETO_ACADEMICO WHERE LEFT(Cod_projeto, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM AREA_CONHECIMENTO WHERE LEFT(Cod_area, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM EXPERTISE WHERE LEFT(Cod_expertise, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM SETOR_INDUSTRIAL WHERE LEFT(Cod_setor, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE WHERE LEFT(Cod_desafio_oportunidade, 3) = 'GQ_')
     + (SELECT COUNT(*) FROM EMPRESA WHERE CNPJ IN
        ('99000000000901', '99000000000902', '99000000000903', '99000000000904'));

SELECT Teste, Esperado, Encontrado,
       IF(Esperado <=> Encontrado, 'OK', 'FALHA') AS Resultado
  FROM GQ_RESULTADO ORDER BY Id;
