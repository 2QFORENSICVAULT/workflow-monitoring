#!/usr/bin/env bash
set -euo pipefail

DO_COMMIT=false
DO_PUSH=false
DO_PR=false
DRY_RUN=false

BRANCH_NAME="${BRANCH_NAME:-ci/promtool-telemetry-rules}"
BASE_BRANCH="${BASE_BRANCH:-main}"
REPO_SLUG="${REPO_SLUG:-2QFORENSICVAULT/workflow-monitoring}"
FOLLOW_UP_ISSUE="${FOLLOW_UP_ISSUE:-}"
COMMIT_MSG="${COMMIT_MSG:-ci: validate Prometheus rules and Alertmanager config with promtool and amtool}"
PR_TITLE="${PR_TITLE:-ci: add promtool rule checks, unit tests, and amtool validation}"

TARGET_FILES=(
  ".github/workflows/promtool-telemetry-rules.yml"
  "monitoring/prometheus/mds-kafka-pyflink-latency-alerts.yml"
  "monitoring/prometheus/mds-kafka-pyflink-alerts.test.yml"
  "monitoring/prometheus/mds-ttfe-p95-thresholds.test.yml"
  "monitoring/alertmanager/alertmanager-ttfe-pipeline.yml"
  "scripts/setup-telemetry-validation.sh"
)

for arg in "$@"; do
  case "${arg}" in
    --commit) DO_COMMIT=true ;;
    --push) DO_PUSH=true ;;
    --pr) DO_PR=true ;;
    --dry-run) DRY_RUN=true ;;
    -h|--help)
      cat <<'EOF'
Usage: scripts/setup-telemetry-validation.sh [--commit] [--push] [--pr] [--dry-run]

Options:
  --commit   Stage and commit target files on BRANCH_NAME (default: ci/promtool-telemetry-rules)
  --push     Push BRANCH_NAME to origin with upstream tracking
  --pr       Create a pull request to BASE_BRANCH (default: main) via GitHub CLI (gh)
  --dry-run  Print planned actions and commands without writing files or running git/gh mutations
  -h, --help Show this help message

Environment Variables:
  BRANCH_NAME      Target head branch (default: ci/promtool-telemetry-rules)
  BASE_BRANCH      Target base branch (default: main)
  REPO_SLUG        GitHub repository slug (default: 2QFORENSICVAULT/workflow-monitoring)
  FOLLOW_UP_ISSUE  Optional issue number (e.g. 42 or #42) for non-closing follow-up link
EOF
      exit 0
      ;;
    *)
      echo "Error: Unknown option '${arg}'" >&2
      exit 1
      ;;
  esac
done

print_cmd() {
  printf '[dry-run]'
  printf ' %q' "$@"
  printf '\n'
}

format_follow_up_line() {
  local raw_issue="${FOLLOW_UP_ISSUE#\#}"
  if [[ -n "${raw_issue}" ]]; then
    printf 'Follow-up: Live Alertmanager credentials and exporter metric verification tracked in #%s.' "${raw_issue}"
  else
    printf 'Follow-up: Live Alertmanager credentials and exporter metric verification tracked in #<issue-number> (set FOLLOW_UP_ISSUE to link tracking issue).'
  fi
}

run_validations() {
  promtool check rules monitoring/prometheus/mds-kafka-pyflink-latency-alerts.yml
  (cd monitoring/prometheus && promtool test rules mds-kafka-pyflink-alerts.test.yml)
  (cd monitoring/prometheus && promtool test rules mds-ttfe-p95-thresholds.test.yml)
  amtool check-config monitoring/alertmanager/alertmanager-ttfe-pipeline.yml
  echo "All Prometheus rules, unit tests, and Alertmanager config checks passed."
}

FOLLOW_UP_LINE="$(format_follow_up_line)"

if [[ "${DRY_RUN}" == "true" ]]; then
  echo "[dry-run] Would ensure directories exist: .github/workflows monitoring/prometheus monitoring/alertmanager scripts"
  for f in "${TARGET_FILES[@]}"; do
    echo "[dry-run] Would manage file: ${f}"
  done
  print_cmd promtool check rules monitoring/prometheus/mds-kafka-pyflink-latency-alerts.yml
  print_cmd promtool test rules monitoring/prometheus/mds-kafka-pyflink-alerts.test.yml
  print_cmd promtool test rules monitoring/prometheus/mds-ttfe-p95-thresholds.test.yml
  print_cmd amtool check-config monitoring/alertmanager/alertmanager-ttfe-pipeline.yml

  if [[ "${DO_COMMIT}" == "true" ]]; then
    print_cmd git rev-parse --is-inside-work-tree
    print_cmd git status --short
    if git show-ref --verify --quiet "refs/heads/${BRANCH_NAME}" 2>/dev/null; then
      print_cmd git checkout "${BRANCH_NAME}"
    else
      print_cmd git checkout -b "${BRANCH_NAME}"
    fi
    print_cmd git add "${TARGET_FILES[@]}"
    print_cmd git commit -m "${COMMIT_MSG}"
  fi

  if [[ "${DO_PUSH}" == "true" ]]; then
    print_cmd git push -u origin "${BRANCH_NAME}"
  fi

  if [[ "${DO_PR}" == "true" ]]; then
    print_cmd gh pr create \
      --repo "${REPO_SLUG}" \
      --base "${BASE_BRANCH}" \
      --head "${BRANCH_NAME}" \
      --title "${PR_TITLE}" \
      --body "Adds CI validation for na_financial_cloud (MVV-06-CS-FY2026-001) telemetry rules, PLG TTFE p95 thresholds (45s warn / 60s crit), Kafka/PyFlink alerts, and Alertmanager configuration. ${FOLLOW_UP_LINE}"
  fi
  exit 0
fi

run_validations

if [[ "${DO_COMMIT}" == "true" ]]; then
  git rev-parse --is-inside-work-tree >/dev/null
  if git show-ref --verify --quiet "refs/heads/${BRANCH_NAME}"; then
    git checkout "${BRANCH_NAME}"
  else
    git checkout -b "${BRANCH_NAME}"
  fi

  git add "${TARGET_FILES[@]}"
  if git diff --cached --quiet; then
    echo "No staged changes to commit."
  else
    git commit -m "${COMMIT_MSG}"
  fi
fi

if [[ "${DO_PUSH}" == "true" ]]; then
  if ! git remote get-url origin >/dev/null 2>&1; then
    echo "Error: git remote 'origin' is not configured." >&2
    exit 1
  fi
  git push -u origin "${BRANCH_NAME}"
fi

if [[ "${DO_PR}" == "true" ]]; then
  command -v gh >/dev/null 2>&1 || { echo "Error: GitHub CLI 'gh' not found." >&2; exit 1; }
  gh auth status >/dev/null 2>&1 || { echo "Error: 'gh' is not authenticated. Run 'gh auth login'." >&2; exit 1; }

  EXISTING_PRS="$(gh pr list --repo "${REPO_SLUG}" --head "${BRANCH_NAME}" --state open --json number --jq 'length')"
  if [[ "${EXISTING_PRS}" != "0" ]]; then
    echo "An open pull request already exists for branch '${BRANCH_NAME}' in '${REPO_SLUG}'."
  else
    PR_BODY_FILE="$(mktemp)"
    trap 'rm -f "${PR_BODY_FILE}"' EXIT
    cat <<EOF > "${PR_BODY_FILE}"
## Summary

Adds automated CI validation for \`na_financial_cloud\` (\`MVV-06-CS-FY2026-001\`) Prometheus telemetry rules, unit tests, and Alertmanager configuration:

- **Prometheus Recording & Alert Rules (\`monitoring/prometheus/mds-kafka-pyflink-latency-alerts.yml\`):** Defines \`corridor:plg_ttfe_seconds:p95_5m\`, PLG TTFE \`45s\` warning / \`60s\` critical / pass rate / stale timestamp alerts, and Kafka/PyFlink consumer lag, stalled group, checkpoint duration, watermark lag, and throughput drop alerts.
- **Prometheus Unit Tests (\`monitoring/prometheus/mds-kafka-pyflink-alerts.test.yml\`, \`monitoring/prometheus/mds-ttfe-p95-thresholds.test.yml\`):** Validates recording outputs, \`45s\` vs. \`60s\` TTFE threshold behavior, and alert rule firing.
- **Alertmanager Configuration (\`monitoring/alertmanager/alertmanager-ttfe-pipeline.yml\`):** Configures \`na_financial_cloud\` routing across PagerDuty and Slack receivers plus inhibition rules.
- **GitHub Actions Workflow & Setup Script (\`.github/workflows/promtool-telemetry-rules.yml\`, \`scripts/setup-telemetry-validation.sh\`):** Runs \`promtool check rules\`, \`promtool test rules\`, and \`amtool check-config\` in CI.

## Follow-Up

${FOLLOW_UP_LINE}

## Review Checklist

- [ ] Corridor and docket align with \`na_financial_cloud\` and \`MVV-06-CS-FY2026-001\`
- [ ] TTFE thresholds and Kafka/PyFlink metric names match target cluster exporters
- [ ] Alertmanager Slack channels, PagerDuty config, and inhibition rules verified
- [ ] No live Slack or PagerDuty secrets committed
- [ ] \`promtool\` check/test, \`amtool check-config\`, and GitHub Actions pass
EOF
    gh pr create \
      --repo "${REPO_SLUG}" \
      --base "${BASE_BRANCH}" \
      --head "${BRANCH_NAME}" \
      --title "${PR_TITLE}" \
      --body-file "${PR_BODY_FILE}"
  fi
fi
