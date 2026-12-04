SELECT D.nome AS Docente,
	COUNT(DISTINCT E.Cod_expertise) AS Expertise,
	COUNT(DISTINCT AC.Cod_area) AS Area_Conhecimento,
	COUNT(DISTINCT PA.Cod_projeto) AS PROJETOS
from EXPERTISE E
JOIN AREA_CONHECIMENTO AC ON E.Cod_area = AC.Cod_area  
JOIN DOCENTE_EXPERTISE DE ON E.Cod_expertise = DE.Cod_expertise 
JOIN DOCENTE D ON DE.Matricula  = D.Matricula 
JOIN DOCENTE_PROJETO_ACADEMICO DPA ON D.Matricula = DPA.Matricula 
JOIN PROJETO_ACADEMICO PA ON DPA.Cod_projeto  = PA.Cod_projeto 
GROUP BY D.nome
HAVING COUNT(DISTINCT E.Cod_expertise) >= 3
    AND COUNT(DISTINCT PA.Cod_projeto) >= 2
ORDER BY D.nome;
