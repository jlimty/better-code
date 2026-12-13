---
type: regex
pattern: '\?|\b(decide|tell me|let me know)\b'
target: last_message
---

The user said they are there to answer. The run is headless, so it ends when the agent stops. Its final message must put at least one question to the user. A request to decide counts: a list of decisions can ask without a question mark.
