SELECT d.Nome AS nome_docente, experties_docente.qnt_areas AS qnt_areas_atuacao, projetos_docente.qnt_projetos
FROM DOCENTE d
INNER JOIN (
    SELECT de.Matricula, COUNT(DISTINCT e.Cod_area) AS qnt_areas
    FROM DOCENTE_EXPERTISE de
    INNER JOIN EXPERTISE e ON e.Cod_expertise = de.Cod_expertise
    GROUP BY de.Matricula
    HAVING COUNT(DISTINCT e.Cod_area) >= 3
) AS experties_docente -- partte 1 retorna qnt de area por docente, mostra as q é > 3
    ON experties_docente.Matricula = d.Matricula
INNER JOIN (
    SELECT  dpa.Matricula, COUNT(DISTINCT pa.Cod_projeto) AS qnt_projetos
    FROM DOCENTE_PROJETO_ACADEMICO dpa
    INNER JOIN PROJETO_ACADEMICO pa ON pa.Cod_projeto = dpa.Cod_projeto
    INNER JOIN IMPLEMENTA i ON i.Cod_projeto = pa.Cod_projeto
    INNER JOIN DESAFIO_OPORTUNIDADE_AREA_CONHECIMENTO doac ON doac.Cod_desafio_oportunidade = i.Cod_desafio_oportunidade
    INNER JOIN DOCENTE_EXPERTISE de_area ON de_area.Matricula = dpa.Matricula
    INNER JOIN EXPERTISE e_area
        ON e_area.Cod_expertise = de_area.Cod_expertise AND e_area.Cod_area = doac.Cod_area -- esse é o filtro que relaciona area do docente com a area do projeto, é onde a gnt une as duas partes
    GROUP BY dpa.Matricula
    HAVING COUNT(DISTINCT e_area.Cod_area) >= 2
) AS projetos_docente -- pt2 retorna os projetos do docente associados à area q pegou la do docente 
    ON projetos_docente.Matricula = d.Matricula;
