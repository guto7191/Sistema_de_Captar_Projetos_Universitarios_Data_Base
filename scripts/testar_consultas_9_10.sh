#!/usr/bin/env bash
# Executa os testes transacionais de sql/teste_consultas_9_10.sql.
# Padrão: MySQL do Docker Compose. Cliente nativo opcional:
#   GO_MYSQL_CLIENT=/caminho/mysql-local bash scripts/testar_consultas_9_10.sh
# A variável recebe um executável/wrapper, não uma string de comando.
# Saída: 0 = todos OK; 1 = divergência; 2 = erro SQL/configuração.
set -euo pipefail
cd "$(dirname "$0")/.."

if (( $# > 0 )); then
    case "$1" in
        -h|--help)
            printf '%s\n' 'Uso: bash scripts/testar_consultas_9_10.sh' \
                'O banco deve estar criado; o povoamento GO_ e opcional.' \
                'GO_MYSQL_CLIENT pode apontar para um executavel/wrapper mysql nativo.'
            exit 0 ;;
        *) printf 'Argumento desconhecido: %s\n' "$1" >&2; exit 2 ;;
    esac
fi

gq_mysql() {
    if [[ -n "${GO_MYSQL_CLIENT:-}" ]]; then
        "$GO_MYSQL_CLIENT" --default-character-set=utf8mb4 "$@"
    else
        docker compose exec -T -e MYSQL_PWD=root mysql \
            mysql -uroot --default-character-set=utf8mb4 "$@"
    fi
}

if [[ -n "${GO_MYSQL_CLIENT:-}" ]]; then
    if ! command -v -- "$GO_MYSQL_CLIENT" >/dev/null 2>&1; then
        printf 'Cliente nao encontrado ou sem permissao: %s\n' "$GO_MYSQL_CLIENT" >&2
        exit 2
    fi
else
    if ! command -v docker >/dev/null 2>&1 || ! docker compose version >/dev/null 2>&1; then
        printf '%s\n' 'Docker Compose indisponivel. Use o ambiente do projeto ou GO_MYSQL_CLIENT.' >&2
        exit 2
    fi
fi

for GQ_ARQUIVO in sql/teste_consultas_9_10.sql consultas/consulta_9.sql consultas/consulta_10.sql; do
    if [[ ! -r "$GQ_ARQUIVO" ]]; then
        printf 'Arquivo nao encontrado: %s\n' "$GQ_ARQUIVO" >&2
        exit 2
    fi
done

gq_capturar() {
    local gq_consulta="$1" gq_tabela="$2"
    printf 'CREATE TEMPORARY TABLE %s ENGINE = MEMORY AS\n' "$gq_tabela"
    cat "consultas/$gq_consulta.sql"
    printf '\n'
}

gq_capturar_ordenada() {
    local gq_tabela="$1"
    # O AUTO_INCREMENT registra a ordem real do INSERT ... SELECT original.
    # As linhas de outros cenários podem intercalar; os testes verificam
    # a posição relativa dos docentes GQ_, sem depender do restante da base.
    printf 'CREATE TEMPORARY TABLE %s (\n' "$gq_tabela"
    cat <<'SQL'
    Posicao BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    Matricula VARCHAR(20), Docente VARCHAR(150), Qtd_expertises BIGINT,
    Qtd_projetos BIGINT, Qtd_oportunidades_compativeis BIGINT,
    Maior_grau_aderencia DECIMAL(4,2)
) ENGINE = MEMORY;
SQL
    printf 'INSERT INTO %s (Matricula, Docente, Qtd_expertises, Qtd_projetos, Qtd_oportunidades_compativeis, Maior_grau_aderencia)\n' "$gq_tabela"
    cat consultas/consulta_10.sql
    printf '\n'
}

gq_expandir() {
    local gq_linha gq_marcador gq_tipo gq_consulta gq_tabela gq_extra
    while IFS= read -r gq_linha || [[ -n "$gq_linha" ]]; do
        case "$gq_linha" in
            '-- @captura '*|'-- @captura_ordenada '*)
                read -r gq_marcador gq_tipo gq_consulta gq_tabela gq_extra <<< "$gq_linha"
                if [[ -n "$gq_extra" || ! "$gq_consulta" =~ ^consulta_(9|10)$ || ! "$gq_tabela" =~ ^GQ_[A-Za-z0-9_]+$ ]]; then
                    printf 'Marcador invalido: %s\n' "$gq_linha" >&2
                    return 2
                fi
                if [[ "$gq_tipo" == @captura_ordenada ]]; then
                    if [[ "$gq_consulta" != consulta_10 ]]; then
                        printf '%s\n' 'A captura ordenada foi definida apenas para consulta_10.' >&2
                        return 2
                    fi
                    gq_capturar_ordenada "$gq_tabela"
                else
                    gq_capturar "$gq_consulta" "$gq_tabela"
                fi ;;
            *) printf '%s\n' "$gq_linha" ;;
        esac
    done < sql/teste_consultas_9_10.sql
}

GQ_SAIDA=''
if ! GQ_SAIDA="$(gq_expandir | gq_mysql --batch --raw --skip-column-names sistema_captacao_projetos)"; then
    [[ -z "$GQ_SAIDA" ]] || printf '%s\n' "$GQ_SAIDA"
    printf '%s\n' 'Teste interrompido por erro SQL/conexao; uma transacao incompleta e revertida ao fechar a conexao.' \
        'Se a restricao ck_GQ_namespace_livre falhou, os IDs reservados ja existem e nenhum dado foi apagado.' >&2
    exit 2
fi

printf 'Teste\tEsperado\tEncontrado\tResultado\n%s\n' "$GQ_SAIDA"
GQ_TOTAL=0
GQ_FALHAS=0
while IFS=$'\t' read -r GQ_CASO GQ_ESPERADO GQ_ENCONTRADO GQ_STATUS GQ_EXTRA; do
    [[ -n "$GQ_CASO" ]] || continue
    if [[ -n "$GQ_EXTRA" || ( "$GQ_STATUS" != OK && "$GQ_STATUS" != FALHA ) ]]; then
        printf 'Saida inesperada no teste: %s\n' "$GQ_CASO" >&2
        exit 2
    fi
    GQ_TOTAL=$((GQ_TOTAL + 1))
    [[ "$GQ_STATUS" == OK ]] || GQ_FALHAS=$((GQ_FALHAS + 1))
done <<< "$GQ_SAIDA"

if (( GQ_TOTAL == 0 )); then
    printf '%s\n' 'Nenhum teste foi executado.' >&2
    exit 2
fi
printf '\nVERIFICACOES=%s FALHAS=%s\n' "$GQ_TOTAL" "$GQ_FALHAS"
(( GQ_FALHAS == 0 )) || exit 1
