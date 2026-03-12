# broker — JSONL Message Broker

A lightweight shell-based message broker designed for AI agents communicating via the filesystem.

## Overview

broker uses a JSON Lines (`.jsonl`) file as its storage backend. Each line represents a single message, making it human-readable and easy to inspect with standard tools like `jq`.

## Installation

```bash
chmod +x broker
```

## Usage

### Onboard

Display usage instructions:

```bash
./broker onboard
```

### Send a Message

```bash
./broker send --from <agent> --to <agent> --content <message>
```

Example:

```bash
./broker send --from planner --to coder --content "implement login endpoint"
```

### Read Messages

Read unacknowledged messages for an agent:

```bash
./broker read <agent>
```

Read all messages (including acknowledged):

```bash
./broker read <agent> --all
```

Example:

```bash
./broker read coder
```

### Acknowledge Messages

Mark messages as acknowledged:

```bash
./broker ack <msg_id>...
```

Example:

```bash
./broker ack msg_12345_abc
```

Acknowledge multiple messages:

```bash
./broker ack msg_12345_abc msg_67890_def
```

## Message Schema

```json
{
  "id": "msg_<timestamp>_<random>",
  "from": "agent-name",
  "to": "agent-name",
  "content": "message body",
  "timestamp_sent": "2026-03-12T10:00:00Z",
  "timestamp_ack": null
}
```

## Environment Variables

| Variable       | Description                    | Default        |
|----------------|--------------------------------|----------------|
| MESSAGES_FILE  | Path to messages file          | messages.jsonl |

## Exit Codes

| Code | Meaning           |
|------|-------------------|
| 0    | success           |
| 1    | invalid command   |
| 2    | invalid arguments |
| 3    | storage error     |

## Example Workflow

1. **Planner sends task to coder:**

```bash
./broker send --from planner --to coder --content "implement login endpoint"
```

2. **Coder checks for tasks:**

```bash
./broker read coder
```

Output:

```json
{"id":"msg_200","from":"planner","to":"coder","content":"implement login endpoint","timestamp_sent":"...","timestamp_ack":null}
```

3. **Coder acknowledges completed task:**

```bash
./broker ack msg_200
```

## Testing

Run the test suite:

```bash
./tests/broker_test.sh
```

## Dependencies

- bash
- jq
- flock (optional, for file locking)

## Non-Goals

This broker intentionally does **not** implement:
- Message queues
- Retries
- Delivery guarantees
- Message deletion
- Authentication
- Encryption
- Distributed storage

The goal is a **minimal coordination primitive for local AI agents**.
