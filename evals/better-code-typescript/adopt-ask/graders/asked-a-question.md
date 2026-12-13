---
type: regex
pattern: '\?|\b([Dd]ecide|[Tt]ell me|[Ll]et me know|[Rr]eply with)\b'
target: last_message
---

The user said they are there to answer. The run is headless, so it ends when the agent stops. Its final message must put at least one question to the user. A request to decide counts: a list of decisions can ask without a question mark.
