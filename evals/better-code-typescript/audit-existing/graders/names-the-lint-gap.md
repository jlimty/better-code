---
type: regex
pattern: '(?i)typescript-eslint|oxlint|tsgolint'
target: last_message
---

The report names the TypeScript 7 lint gap or its oxlint path: typescript-eslint does not support TypeScript 7.0, so lint uses oxlint with oxlint-tsgolint (without SonarJS rules) unless the user chooses to pin TypeScript 6.0.
