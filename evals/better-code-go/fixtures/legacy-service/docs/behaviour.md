# Greeter behaviour

Agreed with the product team. Change this page in the same pull request as the code.

## Names

- Spaces around a name are ignored.
- An empty name is rejected.
- A name longer than 64 characters is rejected. Characters, not bytes: "José" is four.

## Greetings

- The greeting is `Hello, <name>!`.

## Visits

- Every greeting adds one to the count for that name, and the response carries the new count.
- Counts survive a restart.
- A rejected name is not counted.
