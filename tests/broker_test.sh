#!/usr/bin/env bash

set -euo pipefail

BROKER="${BROKER:-./broker}"
TESTDIR="${TESTDIR:-/tmp/broker_test_$$}"
MESSAGES_FILE="$TESTDIR/messages.jsonl"

pass=0
fail=0

setup() {
    mkdir -p "$TESTDIR"
    rm -f "$MESSAGES_FILE" "$MESSAGES_FILE.lock"
    export MESSAGES_FILE
}

teardown() {
    rm -rf "$TESTDIR"
}

msg() {
    echo "[$1] $2"
}

pass_test() {
    msg "PASS" "$1"
    pass=$((pass + 1))
}

fail_test() {
    msg "FAIL" "$1"
    fail=$((fail + 1))
}

assert_eq() {
    local expected="$1"
    local actual="$2"
    local test_name="$3"
    if [[ "$expected" == "$actual" ]]; then
        pass_test "$test_name"
    else
        fail_test "$test_name"
        echo "  Expected: $expected"
        echo "  Actual:   $actual"
    fi
}

assert_file_contains() {
    local file="$1"
    local pattern="$2"
    local test_name="$3"
    if grep -q "$pattern" "$file" 2>/dev/null; then
        pass_test "$test_name"
    else
        fail_test "$test_name"
        echo "  File does not contain: $pattern"
    fi
}

test_onboard() {
    local output
    output=$("$BROKER" onboard)
    if echo "$output" | grep -q "broker — JSONL Message Broker"; then
        pass_test "onboard displays header"
    else
        fail_test "onboard displays header"
    fi
}

test_send_basic() {
    local output
    output=$("$BROKER" send --from alice --to bob --content "hello world")
    
    assert_eq "alice" "$(echo "$output" | jq -r '.from' 2>/dev/null)" "send sets from field"
    assert_eq "bob" "$(echo "$output" | jq -r '.to' 2>/dev/null)" "send sets to field"
    assert_eq "hello world" "$(echo "$output" | jq -r '.content' 2>/dev/null)" "send sets content field"
    assert_eq "null" "$(echo "$output" | jq -r '.timestamp_ack' 2>/dev/null)" "send sets timestamp_ack to null"
    local msg_id
    msg_id=$(echo "$output" | jq -r '.id' 2>/dev/null)
    if [[ "$msg_id" =~ ^msg_[0-9]+_[0-9a-f]+$ ]]; then
        pass_test "send generates message ID"
    else
        fail_test "send generates message ID"
    fi
}

test_send_persists() {
    "$BROKER" send --from alice --to bob --content "test message"
    
    local content
    content=$(cat "$MESSAGES_FILE")
    if echo "$content" | grep -q "test message"; then
        pass_test "send persists message to file"
    else
        fail_test "send persists message to file"
    fi
}

test_send_requires_args() {
    local output
    set +e
    output=$("$BROKER" send --from alice --to bob 2>&1)
    local exit_code=$?
    set -e
    
    assert_eq "2" "$exit_code" "send missing content returns exit 2"
}

test_send_requires_to() {
    local output
    set +e
    output=$("$BROKER" send --from alice --content "test" 2>&1)
    local exit_code=$?
    set -e
    
    assert_eq "2" "$exit_code" "send missing to returns exit 2"
}

test_send_requires_from() {
    local output
    set +e
    output=$("$BROKER" send --to bob --content "test" 2>&1)
    local exit_code=$?
    set -e
    
    assert_eq "2" "$exit_code" "send missing from returns exit 2"
}

test_read_requires_agent() {
    set +e
    "$BROKER" read 2>&1
    local exit_code=$?
    set -e
    
    assert_eq "2" "$exit_code" "read without agent returns exit 2"
}

test_read_empty() {
    rm -f "$MESSAGES_FILE"
    local output
    output=$("$BROKER" read nonexistent)
    
    assert_eq "" "$output" "read returns empty for nonexistent file"
}

test_read_unacknowledged() {
    rm -f "$MESSAGES_FILE" "$MESSAGES_FILE.lock"
    "$BROKER" send --from alice --to bob --content "msg1"
    "$BROKER" send --from alice --to bob --content "msg2"
    "$BROKER" send --from alice --to charlie --content "msg3"
    
    local output
    output=$("$BROKER" read bob)
    
    local count
    count=$(echo "$output" | grep -c '{')
    
    assert_eq "2" "$count" "read returns only unacknowledged messages"
}

test_read_filters_by_recipient() {
    rm -f "$MESSAGES_FILE" "$MESSAGES_FILE.lock"
    "$BROKER" send --from alice --to bob --content "for bob"
    "$BROKER" send --from alice --to charlie --content "for charlie"
    
    local output
    output=$("$BROKER" read bob)
    
    assert_eq "for bob" "$(echo "$output" | jq -r '.content')" "read filters by recipient"
}

test_read_all() {
    rm -f "$MESSAGES_FILE" "$MESSAGES_FILE.lock"
    "$BROKER" send --from alice --to bob --content "msg1"
    local msg_id=$(echo "$("$BROKER" send --from alice --to bob --content "msg2")" | jq -r '.id')
    "$BROKER" ack "$msg_id"
    
    local output
    output=$("$BROKER" read bob --all)
    
    local count
    count=$(echo "$output" | grep -c '{')
    
    assert_eq "2" "$count" "read --all returns all messages"
}

test_ack_single() {
    rm -f "$MESSAGES_FILE" "$MESSAGES_FILE.lock"
    local msg_id=$("$BROKER" send --from alice --to bob --content "test" | jq -r '.id')
    
    "$BROKER" ack "$msg_id"
    
    local output
    output=$("$BROKER" read bob)
    
    assert_eq "" "$output" "ack removes message from unacknowledged"
}

test_ack_persists() {
    rm -f "$MESSAGES_FILE" "$MESSAGES_FILE.lock"
    local msg_id=$("$BROKER" send --from alice --to bob --content "test" | jq -r '.id')
    
    "$BROKER" ack "$msg_id"
    
    local output
    output=$("$BROKER" read bob --all | jq -r '.timestamp_ack')
    
    if [[ "$output" != "null" ]]; then
        pass_test "ack persists timestamp_ack"
    else
        fail_test "ack persists timestamp_ack"
    fi
}

test_ack_multiple() {
    rm -f "$MESSAGES_FILE" "$MESSAGES_FILE.lock"
    local msg_id1=$("$BROKER" send --from alice --to bob --content "test1" | jq -r '.id')
    local msg_id2=$("$BROKER" send --from alice --to bob --content "test2" | jq -r '.id')
    local msg_id3=$("$BROKER" send --from alice --to bob --content "test3" | jq -r '.id')
    
    "$BROKER" ack "$msg_id1" "$msg_id2"
    
    local output
    output=$("$BROKER" read bob)
    local count
    count=$(echo "$output" | grep -c '{')
    
    assert_eq "1" "$count" "ack acknowledges multiple messages"
}

test_ack_already_acknowledged() {
    rm -f "$MESSAGES_FILE" "$MESSAGES_FILE.lock"
    local msg_id=$("$BROKER" send --from alice --to bob --content "test" | jq -r '.id')
    
    "$BROKER" ack "$msg_id"
    local ack_time=$("$BROKER" read bob --all | jq -r '.timestamp_ack')
    
    "$BROKER" ack "$msg_id"
    local ack_time2=$("$BROKER" read bob --all | jq -r '.timestamp_ack')
    
    assert_eq "$ack_time" "$ack_time2" "ack does not change already acknowledged"
}

test_ack_requires_id() {
    set +e
    "$BROKER" ack 2>&1
    local exit_code=$?
    set -e
    
    assert_eq "2" "$exit_code" "ack without ID returns exit 2"
}

test_id_unique() {
    local id1=$("$BROKER" send --from a --to b --content "1" | jq -r '.id')
    local id2=$("$BROKER" send --from a --to b --content "2" | jq -r '.id')
    local id3=$("$BROKER" send --from a --to b --content "3" | jq -r '.id')
    
    if [[ "$id1" != "$id2" ]] && [[ "$id2" != "$id3" ]]; then
        pass_test "generate_id creates unique IDs"
    else
        fail_test "generate_id creates unique IDs"
    fi
}

test_timestamp_format() {
    local output
    output=$("$BROKER" send --from a --to b --content "test")
    local timestamp
    timestamp=$(echo "$output" | jq -r '.timestamp_sent')
    
    if [[ "$timestamp" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]; then
        pass_test "timestamp follows ISO8601 format"
    else
        fail_test "timestamp follows ISO8601 format"
    fi
}

test_invalid_command() {
    set +e
    "$BROKER" nonexistent_command 2>&1
    local exit_code=$?
    set -e
    
    assert_eq "1" "$exit_code" "invalid command returns exit 1"
}

test_help() {
    set +e
    "$BROKER" help 2>&1
    local exit_code=$?
    set -e
    
    assert_eq "1" "$exit_code" "help returns exit 1"
    set +e
    output=$("$BROKER" --help 2>&1)
    exit_code=$?
    set -e
    assert_eq "1" "$exit_code" "--help returns exit 1"
}

run_tests() {
    setup
    
    msg "TEST" "Starting broker CLI tests"
    
    test_onboard
    test_send_basic
    test_send_persists
    test_send_requires_args
    test_send_requires_to
    test_send_requires_from
    test_read_requires_agent
    test_read_empty
    test_read_unacknowledged
    test_read_filters_by_recipient
    test_read_all
    test_ack_single
    test_ack_persists
    test_ack_multiple
    test_ack_already_acknowledged
    test_ack_requires_id
    test_id_unique
    test_timestamp_format
    test_invalid_command
    test_help
    
    teardown
    
    echo ""
    msg "SUMMARY" "Passed: $pass, Failed: $fail"
    
    if [[ $fail -gt 0 ]]; then
        exit 1
    fi
    exit 0
}

run_tests
