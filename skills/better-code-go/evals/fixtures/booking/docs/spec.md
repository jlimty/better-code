# Spec

- **BOOK-1** A booking's end must be after its start; otherwise it is rejected with 400.
- **BOOK-2** Only the rooms `ada`, `babbage` and `hopper` can be booked; any other room is rejected with 400. Bookings are listed per room, in the order they were made.
