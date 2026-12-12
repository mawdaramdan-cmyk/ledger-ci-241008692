#!/usr/bin/env bash

failures=0

check_structure() {
    local dir

    echo "Phase 1 - Structure"

    for dir in batches scripts tests/sample_batches; do
        if [[ -d "$dir" ]]; then
            echo "[PASS] Directory exists: $dir"
        else
            echo "[FAIL] Missing directory: $dir"
            ((failures++))
        fi
    done

    if [[ -f tests/expected_output.txt ]]; then
        echo "[PASS] Expected output file exists"
    else
        echo "[FAIL] Missing tests/expected_output.txt"
        ((failures++))
    fi
}

check_scripts() {
    local script first_line

    echo "Phase 2 - Script Hygiene & Syntax"

    for script in scripts/*.sh; do
        if [[ ! -f "$script" ]]; then
            echo "[FAIL] No shell scripts found"
            ((failures++))
            continue
        fi

        IFS= read -r first_line < "$script"

        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
            echo "[PASS] Valid shebang: $script"
        else
            echo "[FAIL] Invalid shebang: $script"
            ((failures++))
        fi

        if [[ -x "$script" ]]; then
            echo "[PASS] Executable: $script"
        else
            echo "[FAIL] Not executable: $script"
            ((failures++))
        fi

        if bash -n "$script"; then
            echo "[PASS] Syntax valid: $script"
        else
            echo "[FAIL] Syntax error: $script"
            ((failures++))
        fi
    done
}

check_secrets() {
    echo "Phase 3 - Secret Scan"

    if grep -rnE --exclude="check_ledger.sh" \
        'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/; then
        echo "[FAIL] Potential secret detected"
        ((failures++))
    else
        echo "[PASS] No secrets detected"
    fi
}

check_batches() {
    local filepath tx_id category status amount extra
    local row_failed
    local found_csv=0

    echo "Phase 4 - CSV Schema Validation"

    for filepath in batches/*.csv; do
        [[ -f "$filepath" ]] || continue
        found_csv=1

        if [[ ! -s "$filepath" ]]; then
            echo "[FAIL] Empty CSV file: $filepath"
            ((failures++))
            continue
        fi

        row_failed=0

        while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id$category$status$amount$extra" ]]; do
            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                echo "[FAIL] Invalid columns in $filepath"
                row_failed=1
                continue
            fi

            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                echo "[FAIL] Invalid status in $filepath: $status"
                row_failed=1
            fi

            if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
                echo "[FAIL] Invalid amount in $filepath: $amount"
                row_failed=1
            fi
        done < "$filepath"

        if (( row_failed == 0 )); then
            echo "[PASS] CSV valid: $filepath"
        else
            ((failures++))
        fi
    done

    if (( found_csv == 0 )); then
        echo "[FAIL] No CSV files found in batches/"
        ((failures++))
    fi
}

check_functional_test() {
    echo "Phase 5 - Automated Functional Test"

    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        echo "[PASS] Functional test passed"
    else
        echo "[FAIL] Functional test failed"
        ((failures++))
    fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
