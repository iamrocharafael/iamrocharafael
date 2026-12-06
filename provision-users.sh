#!/usr/bin/env bash

# ==============================================================================
# Script: criar_usuarios.sh
# Descrição: Provisionamento automatizado de usuários Linux a partir de CSV
#            com validação de duplicidade e geração de log.
# ==============================================================================

set -euo pipefail

ARQUIVO_CSV="${1:-usuarios.csv}"
LOG_FILE="/var/log/provisionamento_usuarios.log"

# Garante execução como root
if [[ "$EUID" -ne 0 ]]; then
    echo "Erro: este script precisa ser executado como root (sudo)." >&2
    exit 1
fi

# Valida existência do arquivo
if [[ ! -f "$ARQUIVO_CSV" ]]; then
    echo "Erro: arquivo '$ARQUIVO_CSV' não encontrado." >&2
    exit 1
fi

registrar_log() {
    local mensagem="$1"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $mensagem" | tee -a "$LOG_FILE"
}

registrar_log "Iniciando leitura do arquivo: $ARQUIVO_CSV"

# Lê o CSV ignorando o cabeçalho (tail -n +2) e removendo possíveis \r do Excel/Windows
tail -n +2 "$ARQUIVO_CSV" | tr -d '\r' | while IFS=',' read -r nome_completo login grupo; do
    # Ignora linhas vazias
    [[ -z "$login" ]] && continue

    # Remove espaços extras no login
    login=$(echo "$login" | xargs)
    grupo=$(echo "$grupo" | xargs)

    # 1. Validação de conta duplicada
    if id "$login" &>/dev/null; then
        registrar_log "IGNORADO: O usuário '$login' já existe no sistema."
        continue
    fi

    # 2. Garante que o grupo existe antes de associar
    if [[ -n "$grupo" ]] && ! getent group "$grupo" &>/dev/null; then
        groupadd "$grupo"
        registrar_log "INFO: Grupo '$grupo' criado."
    fi

    # 3. Gera senha temporária aleatória (12 caracteres)
    senha_temp=$(openssl rand -base64 9)

    # 4. Cria o usuário com diretório home e shell bash
    useradd -m -s /bin/bash -c "$nome_completo" ${grupo:+-G "$grupo"} "$login"

    # 5. Define a senha e força troca no primeiro login
    echo "${login}:${senha_temp}" | chpasswd
    chage -d 0 "$login"

    registrar_log "CRIADO: Usuário '$login' ($nome_completo) | Grupo: ${grupo:-nenhum} | Senha temp: $senha_temp"
done

registrar_log "Processamento concluído."
