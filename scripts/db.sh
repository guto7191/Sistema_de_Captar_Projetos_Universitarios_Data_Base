#!/usr/bin/env bash
# =====================================================================
# Automação do ambiente Docker (MySQL 8.2) do Sistema de Captação de
# Projetos Universitários.
#
# Uso: ./scripts/db.sh <comando> [argumentos]
# Ajuda: ./scripts/db.sh help
# Tutorial: docs/TUTORIAL_DOCKER.md
# =====================================================================
set -euo pipefail

# Sempre executar a partir da raiz do repositório.
cd "$(dirname "$0")/.."

readonly SERVICO="mysql"
readonly BANCO="sistema_captacao_projetos"
readonly SENHA_ROOT="root"          # igual ao docker-compose.yml
readonly DDL="sql/ddl.sql"
readonly TESTE="sql/teste_ddl.sql"
readonly POVOAMENTO="sql/povoamento.sql"
readonly TESTE_CONSULTAS="sql/teste_consultas.sql"
readonly PROCEDURES=(procedures/questao_1.sql procedures/questao_2.sql)
readonly TESTE_PROCEDURES="sql/teste_procedures.sql"

# ---------- saída colorida (desligada fora de terminal) ----------
if [[ -t 1 ]]; then
    COR_AZUL=$'\033[1;34m'; COR_VERDE=$'\033[1;32m'
    COR_AMARELO=$'\033[1;33m'; COR_VERMELHO=$'\033[1;31m'; COR_FIM=$'\033[0m'
else
    COR_AZUL=""; COR_VERDE=""; COR_AMARELO=""; COR_VERMELHO=""; COR_FIM=""
fi

info()  { echo "${COR_AZUL}==>${COR_FIM} $*"; }
ok()    { echo "${COR_VERDE}OK:${COR_FIM} $*"; }
aviso() { echo "${COR_AMARELO}AVISO:${COR_FIM} $*"; }
erro()  { echo "${COR_VERMELHO}ERRO:${COR_FIM} $*" >&2; exit 1; }

# ---------- verificações ----------
verificar_docker() {
    command -v docker >/dev/null 2>&1 \
        || erro "docker não encontrado. Instale o Docker Engine."
    docker compose version >/dev/null 2>&1 \
        || erro "plugin 'docker compose' não encontrado. Instale o Docker Compose v2."
    docker info >/dev/null 2>&1 \
        || erro "o daemon do Docker não respondeu. Ele está rodando? Seu usuário está no grupo 'docker'?"
}

verificar_rodando() {
    local estado
    estado="$(docker compose ps --format '{{.Health}}' "$SERVICO" 2>/dev/null || true)"
    [[ "$estado" == "healthy" ]] \
        || erro "o container não está rodando (ou ainda não está pronto). Use: ./scripts/db.sh up"
}

banco_existe() {
    [[ -n "$(mysql_exec -N -e "SHOW DATABASES LIKE '$BANCO';")" ]]
}

docente_existe() {
    [[ "$(mysql_exec -N "$BANCO" -e "SELECT COUNT(*) FROM DOCENTE WHERE Matricula = '$1';")" != "0" ]]
}

# Cliente mysql de dentro do container; o SQL chega pela entrada padrão.
mysql_exec() {
    docker compose exec -T -e MYSQL_PWD="$SENHA_ROOT" "$SERVICO" mysql -uroot --default-character-set=utf8mb4 "$@"
}

# ---------- comandos ----------
cmd_up() {
    info "Subindo o MySQL 8.2 (a primeira vez baixa a imagem)..."
    docker compose up -d --wait
    ok "MySQL pronto."
    echo "    Host: localhost  Porta: 3306  Usuário: root  Senha: $SENHA_ROOT"
    echo "    Próximo passo: ./scripts/db.sh ddl"
}

cmd_down() {
    info "Parando e removendo o container (os dados serão perdidos)..."
    docker compose down
    ok "Ambiente parado."
}

cmd_restart() {
    cmd_down
    cmd_up
}

cmd_ddl() {
    verificar_rodando
    info "Aplicando $DDL (recria o banco $BANCO do zero)..."
    mysql_exec < "$DDL"
    local tabelas triggers
    tabelas="$(mysql_exec -N -e "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = '$BANCO';")"
    triggers="$(mysql_exec -N -e "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = '$BANCO';")"
    ok "DDL aplicado: $tabelas tabelas (esperado 18), $triggers triggers (esperado 4)."
}

cmd_test() {
    verificar_rodando
    banco_existe || erro "o banco $BANCO não existe. Rode antes: ./scripts/db.sh ddl"
    info "Executando $TESTE..."
    aviso "os erros da PARTE 2 são esperados (cada um está anotado no arquivo)."
    # --force: continua após os erros esperados; a saída de erro é mantida.
    mysql_exec --force --table "$BANCO" < "$TESTE" || true
    ok "Teste concluído. Confira se Esperado = Encontrado na tabela acima."
}

cmd_seed() {
    verificar_rodando
    banco_existe || erro "o banco $BANCO não existe. Rode antes: ./scripts/db.sh ddl"
    # O povoamento continua os dados do teste (D001, P001...).
    if ! docente_existe D001; then
        aviso "dados do teste ausentes; executando $TESTE antes do povoamento."
        cmd_test
    fi
    docente_existe D004 \
        && erro "o banco já está povoado. Para recomeçar: ./scripts/db.sh reset"
    info "Executando $POVOAMENTO..."
    # Sem --force: qualquer erro aqui é um defeito do povoamento.
    mysql_exec "$BANCO" < "$POVOAMENTO"
    mysql_exec --table "$BANCO" -e "
        SELECT (SELECT COUNT(*) FROM DOCENTE)              AS Docentes,
               (SELECT COUNT(*) FROM PROJETO_ACADEMICO)    AS Projetos,
               (SELECT COUNT(*) FROM EMPRESA)              AS Empresas,
               (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE
                 WHERE Tipo = 'OPORTUNIDADE')              AS Oportunidades,
               (SELECT COUNT(*) FROM DESAFIO_OPORTUNIDADE
                 WHERE Tipo = 'DESAFIO')                   AS Desafios;"
    ok "Povoamento aplicado."
}

# Expande as linhas "-- @captura <consulta> <tabela>" de $TESTE_CONSULTAS
# para que o resultado da consulta do arquivo fique numa tabela temporária.
expandir_capturas() {
    local dir="$1"
    awk -v dir="$dir" '
        /^-- @captura [A-Za-z0-9_]+ [A-Za-z0-9_]+[[:space:]]*$/ {
            arquivo = dir "/" $3 ".sql"
            print "DROP TEMPORARY TABLE IF EXISTS " $4 ";"
            print "CREATE TEMPORARY TABLE " $4 " AS"
            while ((getline linha < arquivo) > 0) print linha
            close(arquivo)
            next
        }
        { print }
    ' "$TESTE_CONSULTAS"
}

cmd_test_consultas() {
    # CONSULTAS_DIR permite testar uma cópia das consultas (padrão: consultas).
    local dir="${CONSULTAS_DIR:-consultas}"
    local consulta
    for consulta in consulta_2 consulta_3 consulta_8; do
        [[ -r "$dir/$consulta.sql" ]] || erro "arquivo não encontrado: $dir/$consulta.sql"
    done
    verificar_rodando
    banco_existe || erro "o banco $BANCO não existe. Rode antes: ./scripts/db.sh reset"
    docente_existe D004 || erro "o banco não está povoado. Rode antes: ./scripts/db.sh reset"
    info "Executando $TESTE_CONSULTAS sobre $dir/consulta_2.sql, $dir/consulta_3.sql e $dir/consulta_8.sql..."
    # Sem --force: qualquer erro SQL é um defeito (das consultas ou do teste).
    local saida
    if ! saida="$(expandir_capturas "$dir" | mysql_exec --table "$BANCO")"; then
        echo "$saida"
        erro "o teste parou por um erro SQL (mensagem acima)."
    fi
    echo "$saida"
    if grep -q 'FALHAS=0' <<<"$saida"; then
        ok "Consultas 2, 3 e 8 validadas: nenhuma falha."
    else
        erro "há verificações com FALHA (tabela acima)."
    fi
}

# Quantidade de rotinas das questões 1 e 2 carregadas no banco.
rotinas_carregadas() {
    mysql_exec -N -e "SELECT COUNT(*) FROM information_schema.ROUTINES
                       WHERE ROUTINE_SCHEMA = '$BANCO'
                         AND ROUTINE_NAME IN ('fn_calcular_aderencia',
                                              'sp_classificar_oportunidades',
                                              'fn_calcular_potencial_empresa',
                                              'sp_relatorio_potencial_parcerias');"
}

cmd_procedures() {
    local arquivo
    for arquivo in "${PROCEDURES[@]}"; do
        [[ -r "$arquivo" ]] || erro "arquivo não encontrado: $arquivo"
    done
    verificar_rodando
    banco_existe || erro "o banco $BANCO não existe. Rode antes: ./scripts/db.sh reset"
    for arquivo in "${PROCEDURES[@]}"; do
        info "Carregando $arquivo..."
        # Sem --force: qualquer erro aqui é um defeito das rotinas.
        mysql_exec "$BANCO" < "$arquivo"
    done
    local funcoes procedures tabela
    funcoes="$(mysql_exec -N -e "SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = '$BANCO' AND ROUTINE_TYPE = 'FUNCTION';")"
    procedures="$(mysql_exec -N -e "SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = '$BANCO' AND ROUTINE_TYPE = 'PROCEDURE';")"
    tabela="$(mysql_exec -N -e "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = '$BANCO' AND TABLE_NAME = 'RELATORIO_PROSPECCAO';")"
    ok "Rotinas carregadas: $funcoes functions (esperado 2), $procedures procedures (esperado 2), RELATORIO_PROSPECCAO: $tabela (esperado 1)."
}

cmd_test_procedures() {
    [[ -r "$TESTE_PROCEDURES" ]] || erro "arquivo não encontrado: $TESTE_PROCEDURES"
    verificar_rodando
    banco_existe || erro "o banco $BANCO não existe. Rode antes: ./scripts/db.sh reset"
    docente_existe D004 || erro "o banco não está povoado. Rode antes: ./scripts/db.sh reset"
    [[ "$(rotinas_carregadas)" == "4" ]] \
        || erro "as functions/procedures não estão carregadas. Rode antes: ./scripts/db.sh procedures"
    info "Executando $TESTE_PROCEDURES..."
    # Sem --force: qualquer erro SQL é um defeito (das rotinas ou do teste).
    local saida
    if ! saida="$(mysql_exec --table "$BANCO" < "$TESTE_PROCEDURES")"; then
        echo "$saida"
        erro "o teste parou por um erro SQL (mensagem acima)."
    fi
    echo "$saida"
    if grep -q 'FALHAS=0' <<<"$saida"; then
        ok "Procedures das questões 1 e 2 validadas: nenhuma falha."
    else
        erro "há verificações com FALHA (tabela acima)."
    fi
}

cmd_reset() {
    cmd_ddl
    cmd_test
    cmd_seed
    cmd_procedures
}

cmd_shell() {
    verificar_rodando
    local alvo=()
    banco_existe && alvo=("$BANCO")
    info "Abrindo o console do MySQL (saia com 'exit')..."
    docker compose exec -e MYSQL_PWD="$SENHA_ROOT" "$SERVICO" mysql -uroot --default-character-set=utf8mb4 "${alvo[@]}"
}

cmd_sql() {
    local arquivo="${1:-}"
    [[ -n "$arquivo" ]] || erro "informe o arquivo. Ex.: ./scripts/db.sh sql consultas.sql"
    [[ -r "$arquivo" ]] || erro "arquivo não encontrado ou sem permissão de leitura: $arquivo"
    verificar_rodando
    local alvo=()
    banco_existe && alvo=("$BANCO")
    info "Executando $arquivo..."
    mysql_exec --table "${alvo[@]}" < "$arquivo"
}

cmd_logs()   { docker compose logs -f "$SERVICO"; }
cmd_status() { docker compose ps; }

cmd_help() {
    cat <<EOF
Uso: ./scripts/db.sh <comando> [argumentos]

Comandos:
  up            Sobe o MySQL 8.2 e espera ficar pronto
  down          Para e remove o container (os dados são perdidos)
  restart       down + up (o banco volta vazio)
  ddl           Aplica $DDL (recria o banco $BANCO)
  test          Executa $TESTE (inserções válidas e inválidas)
  seed          Executa $POVOAMENTO (roda o test antes, se preciso)
  test-consultas
                Valida consultas/consulta_2.sql, consulta_3.sql e consulta_8.sql ($TESTE_CONSULTAS)
  procedures    Carrega as functions/procedures das questões 1 e 2 (procedures/)
  test-procedures
                Valida as functions/procedures ($TESTE_PROCEDURES)
  reset         ddl + test + seed + procedures (recria e povoa o banco sem reiniciar o container)
  shell         Abre o console mysql no banco $BANCO
  sql <arquivo> Executa um arquivo .sql do host no banco
  logs          Mostra os logs do MySQL (Ctrl+C para sair)
  status        Mostra o estado do container
  help          Mostra esta ajuda

Tutorial completo: docs/TUTORIAL_DOCKER.md
EOF
}

# ---------- entrada ----------
main() {
    local comando="${1:-help}"
    shift || true

    case "$comando" in
        help|-h|--help) cmd_help; return 0 ;;
    esac

    verificar_docker

    case "$comando" in
        up)      cmd_up ;;
        down)    cmd_down ;;
        restart) cmd_restart ;;
        ddl)     cmd_ddl ;;
        test)    cmd_test ;;
        seed)    cmd_seed ;;
        test-consultas) cmd_test_consultas ;;
        procedures) cmd_procedures ;;
        test-procedures) cmd_test_procedures ;;
        reset)   cmd_reset ;;
        shell)   cmd_shell ;;
        sql)     cmd_sql "$@" ;;
        logs)    cmd_logs ;;
        status)  cmd_status ;;
        *)
            echo "Comando desconhecido: $comando" >&2
            echo >&2
            cmd_help >&2
            exit 1
            ;;
    esac
}

main "$@"
