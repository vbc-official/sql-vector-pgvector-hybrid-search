#!/usr/bin/env bash
set -euo pipefail

SKILL_ID="060"
SKILL_SLUG="sql-vector-pgvector-hybrid-search"
REPO_URL="https://github.com/vbc-official/sql-vector-pgvector-hybrid-search.git"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

show_help() {
  cat <<EOF
Usage: bash scripts/quickstart.sh [--info | --inputs | --checklist | --template FILE | --validate FILE | --install DIR]
Skill: [${SKILL_ID}] ${SKILL_SLUG}
EOF
}

show_info() {
  printf 'Skill ID: %s\n' "${SKILL_ID}"
  printf 'Slug:     %s\n' "${SKILL_SLUG}"
  printf 'Repo:     %s\n' "${REPO_URL}"
}

show_inputs() {
  printf 'Required inputs for %s:\n' "${SKILL_SLUG}"
  printf '  - %s: %s\n' "Embedding Model & Dimensions" "Vector dimensions (e.g., 384, 768, 1536) and distance metric (cosine, L2, inner product)."
  printf '  - %s: %s\n' "Corpus Size & Growth" "Document/chunk count and expected insert/update rate."
  printf '  - %s: %s\n' "Filter Predicates" "Mandatory metadata filters such as tenant_id, category, or published_at."
  printf '  - %s: %s\n' "Recall & Latency SLA" "Target recall@k (e.g., >= 0.95) and p95 query latency."
}

show_checklist() {
  printf 'Verification checklist for %s:\n' "${SKILL_SLUG}"
  printf '%s\n' "1. [ ] Table DDL with vector/halfvec column, generated tsvector column, HNSW index, and GIN index."
  printf '%s\n' "2. [ ] Parameterized hybrid search SQL query using CTEs and RRF."
  printf '%s\n' "3. [ ] Recall@K benchmark comparing HNSW vs exact scan on representative queries."
  printf '%s\n' "4. [ ] Memory sizing calculation for shared_buffers and maintenance_work_mem."
}

MODE="${1:---info}"
case "${MODE}" in
  --help|-h) show_help ;;
  --info) show_info ;;
  --inputs) show_inputs ;;
  --checklist) show_checklist ;;
  --template)
    OUT_FILE="${2:-input-template.json}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --template "${OUT_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --template "${OUT_FILE}"; fi
    ;;
  --validate)
    IN_FILE="${2:?Missing input JSON file path}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --validate "${IN_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --validate "${IN_FILE}"; fi
    ;;
  --install)
    TARGET_DIR="${2:-.agents/skills/${SKILL_SLUG}}"
    git clone "${REPO_URL}" "${TARGET_DIR}"
    ;;
  *)
    show_help
    exit 1
    ;;
esac
