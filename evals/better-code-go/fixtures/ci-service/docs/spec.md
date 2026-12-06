# Spec

- **GREET-1** An empty name, or one made only of spaces, is rejected with 400.
- **GREET-2** A name longer than 64 characters is rejected with 400.
- **GREET-3** A valid name is greeted as `Hello, <name>!`, with surrounding spaces removed.
