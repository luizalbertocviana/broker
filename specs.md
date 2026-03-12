# broker — JSONL Message Broker (Shell Script)

## 1. Overview

`broker` is a lightweight shell-based message broker designed for **AI agents communicating via the filesystem**.

The broker uses a **JSON Lines (`.jsonl`) file** as its storage backend.
Each line represents a single message.

The tool provides a minimal interface to:

* send messages between agents
* read messages addressed to an agent
* acknowledge messages by ID
* onboard agents with usage instructions

Design goals:

* simplicity
* filesystem-native operation
* agent-friendly interface
* easy debugging and inspection
* compatibility with common CLI tools (`jq`, `grep`, etc.)

---

# 2. Storage Model

## Message Store

The broker uses a single storage file:

```
messages.jsonl
```

Each line is a JSON object representing one message.

Example:

```json
{"id":"msg_1710241200_ab12","from":"agent-a","to":"agent-b","content":"hello","timestamp_sent":"2026-03-12T10:00:00Z","timestamp_ack":null}
```

Properties of the storage:

* append-only writes for message creation
* human readable
* safe for version control
* easy to parse with `jq`

---

# 3. Message Schema

Each message must contain the following fields.

| Field          | Type                   | Description                       |
| -------------- | ---------------------- | --------------------------------- |
| id             | string                 | Unique message identifier         |
| from           | string                 | Sender agent                      |
| to             | string                 | Recipient agent                   |
| content        | string                 | Message body                      |
| timestamp_sent | ISO8601 string         | When the message was sent         |
| timestamp_ack  | ISO8601 string or null | When the message was acknowledged |

---

## Optional Fields

These fields may be included when useful.

| Field    | Type    | Description                             |
| -------- | ------- | --------------------------------------- |
| thread   | string  | Conversation thread identifier          |
| type     | string  | Message type (task, response, log, etc) |
| priority | integer | Message priority                        |
| metadata | object  | Arbitrary structured metadata           |

Example extended message:

```json
{
"id":"msg_1710241300_cd89",
"from":"planner",
"to":"coder",
"type":"task",
"thread":"feature-auth",
"priority":1,
"content":"implement login endpoint",
"timestamp_sent":"2026-03-12T10:02:11Z",
"timestamp_ack":null,
"metadata":{"repo":"auth-service"}
}
```

---

# 4. CLI Interface

The broker script exposes the following commands.

---

# 4.1 Onboard

Displays instructions explaining how agents should use the broker.

```
broker onboard
```

Output should include:

* command reference
* message schema
* usage examples
* workflow guidelines

Purpose: allow **AI agents to automatically learn how to interact with the broker**.

---

# 4.2 Send Message

Creates a new message.

```
broker send \
  --from agent-a \
  --to agent-b \
  --content "hello"
```

### Behavior

The broker must:

1. generate a unique message ID
2. set `timestamp_sent`
3. set `timestamp_ack` to `null`
4. append the message to the JSONL file

### Example stored message

```json
{"id":"msg_1710241200_ab12","from":"agent-a","to":"agent-b","content":"hello","timestamp_sent":"2026-03-12T11:00:00Z","timestamp_ack":null}
```

---

# 4.3 Read Messages

Retrieves messages addressed to a specific agent.

```
broker read agent-b
```

### Default Behavior

Returns **only unacknowledged messages**.

Filter condition:

```
to == agent-b
AND timestamp_ack == null
```

---

### Read All Messages

To include acknowledged messages:

```
broker read agent-b --all
```

Filter condition:

```
to == agent-b
```

---

### Output Format

Each message is printed as a JSON object.

Example:

```json
{"id":"msg_101","from":"planner","to":"coder","content":"implement login","timestamp_sent":"...","timestamp_ack":null}
{"id":"msg_102","from":"tester","to":"coder","content":"add tests","timestamp_sent":"...","timestamp_ack":null}
```

---

# 4.4 Acknowledge Messages

Marks one or more messages as acknowledged.

```
broker ack msg_101
```

Multiple messages can be acknowledged at once:

```
broker ack msg_101 msg_102 msg_103
```

---

## Behavior

For each provided message ID:

If:

```
timestamp_ack == null
```

then:

```
timestamp_ack = current_timestamp
```

If a message is already acknowledged, it should remain unchanged.

---

# 5. File Handling

## Send Operations

Sending a message must:

* append a new JSON line
* not modify existing messages

---

## Ack Operations

Acknowledging messages requires rewriting the file:

1. read the entire file
2. update relevant messages
3. write results to a temporary file
4. atomically replace the original file

Example implementation pattern:

```
mktemp
mv temp messages.jsonl
```

---

# 6. Timestamp Format

All timestamps must follow:

```
ISO 8601 UTC
```

Example:

```
2026-03-12T11:02:45Z
```

---

# 7. Message ID Generation

Message IDs must be unique.

Recommended format:

```
msg_<unix_timestamp>_<random>
```

Example:

```
msg_1710241200_ab12
```

---

# 8. Concurrency Expectations

The broker is intended for **lightweight local multi-agent usage**.

Expected concurrency:

* many readers
* few writers

Send operations should use **file locking** if possible.

Example:

```
flock messages.jsonl
```

---

# 9. Exit Codes

| Code | Meaning           |
| ---- | ----------------- |
| 0    | success           |
| 1    | invalid command   |
| 2    | invalid arguments |
| 3    | storage error     |

---

# 10. Example Workflow

Planner agent creates a task.

```
broker send \
  --from planner \
  --to coder \
  --content "implement login endpoint"
```

Coder checks for tasks.

```
broker read coder
```

Output:

```json
{"id":"msg_200","from":"planner","to":"coder","content":"implement login endpoint","timestamp_ack":null}
```

Coder finishes task and acknowledges it.

```
broker ack msg_200
```

---

# 11. Non-Goals

This broker intentionally does **not implement**:

* message queues
* retries
* delivery guarantees
* message deletion
* authentication
* encryption
* distributed storage

The goal is a **minimal coordination primitive for local AI agents**.

---

# 12. Suggested Implementation Tools

Recommended utilities:

```
bash
jq
flock
mktemp
date
```

---

# 13. Possible Future Extensions

Potential additions:

```
broker read --since TIMESTAMP
broker stats
broker tail
broker threads
broker purge
broker retry
```
